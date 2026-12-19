-- RajitAPP 0060: perfiles pendientes. Un pendiente es un jugador SIN cuenta (user_id null) creado al
-- importar la convocatoria de WhatsApp con un mote que no corresponde a nadie. Puede tener asistencia,
-- alineación e informes; no vota ni es miembro (me()/is_member() dependen de user_id). Al darse de alta,
-- el jugador nuevo puede reclamarlo y quedarse con su historial. Sin relación con votos ni recibos.
-- Distinto de los precreados de invitación (0011/0057: user_id null, pending = false).

alter table public.players add column pending boolean not null default false;
alter table public.players add constraint players_pending_no_user check (not pending or (user_id is null and not profile_completed));

-- Mote normalizado: minúsculas, sin acentos, espacios recortados.
create function public.norm_mote(p text) returns text
language sql immutable set search_path = '' as $$
  select lower(translate(btrim(p), 'ÁÉÍÓÚÜÑÀÈÌÒÙáéíóúüñàèìòù', 'AEIOUUNAEIOUaeiouunaeiou'))
$$;
revoke execute on function public.norm_mote(text) from public, anon, authenticated;

-- p_entries: [{"player_id": uuid | "create_name": mote, "status": "approved"|"absent"|"noreply", "reason": motivo|null}]
-- create_name crea (o reutiliza por mote normalizado) un pendiente y procesa la entrada como suya.
create or replace function public.apply_whatsapp_roster(p_match uuid, p_entries jsonb, p_aliases jsonb default '[]')
returns int language plpgsql security definer set search_path = '' as $$
declare
  v_coach uuid;
  v_n int := 0;
  v_rows int;
  v_e jsonb;
  v_name text;
  v_id uuid;
  v_out jsonb := '[]';
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select coach_player_id into v_coach from public.matches where id = p_match for update;
  if not found then raise exception 'partido no disponible'; end if;
  if jsonb_typeof(p_entries) is distinct from 'array' or jsonb_array_length(p_entries) > 60 then
    raise exception 'lista de convocatoria no válida (máximo 60)';
  end if;
  p_aliases := coalesce(p_aliases, '[]');
  if jsonb_typeof(p_aliases) <> 'array' or jsonb_array_length(p_aliases) > 60 then
    raise exception 'lista de alias no válida (máximo 60)';
  end if;

  -- Resuelve create_name -> player_id (pendiente). Serializa la creación de pendientes.
  for v_e in select value from jsonb_array_elements(p_entries) loop
    if jsonb_typeof(v_e) <> 'object' then raise exception 'jugador no válido'; end if;
    if v_e ? 'create_name' and v_e->>'create_name' is not null then
      if v_e->>'player_id' is not null then raise exception 'jugador no válido'; end if;
      v_name := btrim(v_e->>'create_name');
      if char_length(v_name) not between 1 and 40 then raise exception 'mote no válido (1-40 caracteres)'; end if;
      perform pg_advisory_xact_lock(hashtext('rajitapp.pending_players'));
      select id into v_id from public.players
       where pending and user_id is null and public.norm_mote(display_name) = public.norm_mote(v_name)
       order by created_at limit 1;
      if v_id is null then
        insert into public.players (username, display_name, pending)
        values ('pend_' || substr(md5(gen_random_uuid()::text), 1, 10), v_name, true)
        returning id into v_id;
      end if;
      v_e := (v_e - 'create_name') || jsonb_build_object('player_id', v_id);
      v_id := null;
    end if;
    v_out := v_out || jsonb_build_array(v_e);
  end loop;
  p_entries := v_out;

  if exists (select 1 from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)
              where e.player_id is null
                 or not exists (select 1 from public.players p where p.id = e.player_id)) then
    raise exception 'jugador no válido';
  end if;
  if exists (select 1 from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text) where status is null or status not in ('approved', 'absent', 'noreply')) then
    raise exception 'estado no válido';
  end if;
  if exists (select 1 from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)
              where reason is not null and reason not in ('viaje', 'lesion', 'familia', 'trabajo', 'otro')) then
    raise exception 'motivo de ausencia no válido';
  end if;
  if (select count(*) <> count(distinct player_id) from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)) then
    raise exception 'jugador repetido';
  end if;

  insert into public.match_signups as s (match_id, player_id, signup_role, status)
  select p_match, e.player_id, 'player', 'approved' from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text) where e.status = 'approved'
  on conflict (match_id, player_id) do update set status = 'approved', absence_reason = null
   where s.status in ('pending', 'rejected', 'absent');
  get diagnostics v_rows = row_count;
  v_n := v_n + v_rows;

  insert into public.match_signups as s (match_id, player_id, signup_role, status, absence_reason)
  select p_match, e.player_id, 'player', 'absent', e.reason from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)
   where e.status = 'absent'
     and e.player_id is distinct from v_coach
     and not exists (select 1 from public.attendance a where a.match_id = p_match and a.player_id = e.player_id)
  on conflict (match_id, player_id) do update set status = 'absent', absence_reason = excluded.absence_reason
   where s.status <> 'attended';
  get diagnostics v_rows = row_count;
  v_n := v_n + v_rows;

  insert into public.match_signups as s (match_id, player_id, signup_role, status, absence_reason)
  select p_match, e.player_id, 'player', 'absent', null from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)
   where e.status = 'noreply'
     and e.player_id is distinct from v_coach
     and not exists (select 1 from public.attendance a where a.match_id = p_match and a.player_id = e.player_id)
  on conflict (match_id, player_id) do update set status = 'absent', absence_reason = null
   where s.status = 'rejected' or (s.status = 'absent' and s.absence_reason is null);
  get diagnostics v_rows = row_count;
  v_n := v_n + v_rows;

  -- Alias: {"alias", "player"} o {"alias", "create_name"} (liga el alias al pendiente de ese mote).
  if exists (select 1 from jsonb_array_elements(p_aliases) x where jsonb_typeof(x.value) <> 'object') then
    raise exception 'jugador no válido en alias';
  end if;
  v_out := '[]';
  for v_e in select value from jsonb_array_elements(p_aliases) loop
    if v_e->>'player' is null and v_e->>'create_name' is not null then
      select id into v_id from public.players
       where pending and user_id is null and public.norm_mote(display_name) = public.norm_mote(v_e->>'create_name')
       order by created_at limit 1;
      v_e := v_e || jsonb_build_object('player', v_id);
      v_id := null;
    end if;
    v_out := v_out || jsonb_build_array(v_e);
  end loop;
  p_aliases := v_out;
  if exists (select 1 from jsonb_to_recordset(p_aliases) x(alias text, player uuid)
              where x.player is null or not exists (select 1 from public.players p where p.id = x.player)) then
    raise exception 'jugador no válido en alias';
  end if;
  insert into public.player_aliases (alias, player_id)
  select distinct on (x.alias) x.alias, x.player from jsonb_to_recordset(p_aliases) x(alias text, player uuid)
  on conflict (alias) do update set player_id = excluded.player_id;

  return v_n;
end $$;
revoke execute on function public.apply_whatsapp_roster(uuid, jsonb, jsonb) from public, anon, authenticated;
grant execute on function public.apply_whatsapp_roster(uuid, jsonb, jsonb) to authenticated;

-- Pendientes reclamables: solo para quien aún no ha completado su perfil (o el admin).
create function public.pending_players()
returns table (id uuid, display_name text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.display_name from public.players p
   where p.pending and p.user_id is null
     and (public.is_admin() or exists (select 1 from public.players m
            where m.user_id = auth.uid() and m.active and not m.profile_completed and not m.pending))
   order by public.norm_mote(p.display_name), p.id
$$;
revoke execute on function public.pending_players() from public, anon, authenticated;
grant execute on function public.pending_players() to authenticated;

-- Reclamar un pendiente: la cuenta recién creada (sin actividad) pasa a ser ese pendiente.
create function public.claim_pending_player(p_pending uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_me public.players;
  v_t public.players;
begin
  if auth.uid() is null then raise exception 'sin permiso' using errcode = '42501'; end if;
  -- Bloqueo en orden de id para evitar interbloqueos.
  perform 1 from public.players
   where id in (p_pending, (select id from public.players where user_id = auth.uid()))
   order by id for update;
  select * into v_me from public.players where user_id = auth.uid() and active;
  if not found or v_me.profile_completed or v_me.pending then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  select * into v_t from public.players where id = p_pending;
  if not found or not v_t.pending or v_t.user_id is not null then
    raise exception 'Ese perfil ya no está disponible.';
  end if;
  if exists (select 1 from public.attendance where player_id = v_me.id)
     or exists (select 1 from public.match_signups where player_id = v_me.id)
     or exists (select 1 from public.ballots where voter_id = v_me.id)
     or exists (select 1 from public.month_ballots where voter_id = v_me.id)
     or exists (select 1 from public.matches where coach_player_id = v_me.id or created_by = v_me.id)
     or exists (select 1 from public.match_lineup_positions where player_id = v_me.id)
     or exists (select 1 from public.player_aliases where player_id = v_me.id)
     or exists (select 1 from public.suggestions where player_id = v_me.id)
     or exists (select 1 from public.honorary_trophies where player_id = v_me.id)
     or exists (select 1 from public.invites where player_id = v_me.id and used_at is null) then
    raise exception 'Tu perfil ya tiene actividad.';
  end if;
  -- Borrar primero (unique user_id/username). Arrastra solo filas propias sin historial
  -- (notifications, player_trophies, invitación ya usada que lo precreó).
  delete from public.players where id = v_me.id;
  update public.players
     set user_id = auth.uid(), username = v_me.username, display_name = v_me.display_name,
         is_admin = is_admin or v_me.is_admin, pending = false, profile_completed = false
   where id = p_pending;
  return p_pending;
end $$;
revoke execute on function public.claim_pending_player(uuid) from public, anon, authenticated;
grant execute on function public.claim_pending_player(uuid) to authenticated;
