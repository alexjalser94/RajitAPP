-- RajitAPP 0064: asistencia autogestionada.
-- 1) apply_whatsapp_roster (= 0060): 'approved' de WhatsApp prevalece sobre cualquier estado salvo 'attended'
--    (approved existente: limpia absence_reason). 'absent' igual que 0060; 'noreply' sigue sin pisar nada útil.
-- 2) set_my_attendance: el jugador confirma o cancela su asistencia (no DT, no si ya está en attendance).
-- 3) set_match_lineup (= 0059): titulares también entre inscritos confirmados (player, approved/attended) sin attendance.
--    Limpieza de posiciones huérfanas cuando una inscripción deja de estar confirmada.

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
   where s.status <> 'attended' and (s.status, s.absence_reason) is distinct from ('approved', null);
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

create function public.set_my_attendance(p_match uuid, p_going boolean, p_reason text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_role text;
  v_status text;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  -- Bloqueo del partido primero (patrón 0056): serializa con apply_whatsapp_roster y set_match_lineup.
  perform 1 from public.matches
   where id = p_match and played_on >= current_date and not finished for update;
  if not found then raise exception 'partido no disponible para inscripcion'; end if;
  if p_going is null then raise exception 'respuesta no válida'; end if;
  if p_reason is not null and (p_going or p_reason not in ('viaje', 'lesion', 'familia', 'trabajo', 'otro')) then
    raise exception 'motivo de ausencia no válido';
  end if;
  if exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'ya estás en la alineación';
  end if;
  select signup_role, status into v_role, v_status from public.match_signups
   where match_id = p_match and player_id = v_me for update;
  if v_status = 'attended' then raise exception 'ya estás en la alineación'; end if;
  if p_going and v_role = 'coach' then raise exception 'El DT lo confirma el admin.'; end if;
  insert into public.match_signups as s (match_id, player_id, signup_role, status, absence_reason)
  values (p_match, v_me, 'player', case when p_going then 'approved' else 'absent' end, p_reason)
  on conflict (match_id, player_id) do update set status = excluded.status, absence_reason = excluded.absence_reason;
end $$;
revoke execute on function public.set_my_attendance(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.set_my_attendance(uuid, boolean, text) to authenticated;

create or replace function public.set_match_lineup(p_match uuid, p_slots jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_match public.matches;
  v_n int;
begin
  if not public.is_admin() then
    raise exception 'Solo el admin puede editar la alineación.';
  end if;
  -- Bloqueo del partido primero (patrón 0056).
  select * into v_match from public.matches where id = p_match for update;
  if not found or not v_match.published then
    raise exception 'Partido no encontrado o sin publicar.';
  end if;
  if v_match.finished then
    raise exception 'El partido ya está terminado.';
  end if;
  if p_slots is null or jsonb_typeof(p_slots) <> 'array' then
    raise exception 'Alineación no válida.';
  end if;
  v_n := jsonb_array_length(p_slots);
  if v_n > 7 then
    raise exception 'La alineación admite como máximo 7 titulares.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where jsonb_typeof(e) <> 'object' or jsonb_typeof(e->'player_id') <> 'string'
                 or jsonb_typeof(e->'x') <> 'number' or jsonb_typeof(e->'y') <> 'number') then
    raise exception 'Alineación no válida.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where (e->>'x')::numeric not between 0 and 100 or (e->>'y')::numeric not between 0 and 100) then
    raise exception 'Posición fuera del campo.';
  end if;
  if (select count(distinct e->>'player_id') from jsonb_array_elements(p_slots) e) <> v_n then
    raise exception 'Jugador repetido en la alineación.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where not exists (select 1 from public.attendance a
                                 where a.match_id = p_match and a.role = 'played'
                                   and a.player_id::text = e->>'player_id')
                and not exists (select 1 from public.match_signups s
                                 where s.match_id = p_match and s.signup_role = 'player'
                                   and s.status in ('approved', 'attended')
                                   and s.player_id::text = e->>'player_id')) then
    raise exception 'Solo pueden ser titulares los jugadores de la alineación.';
  end if;

  delete from public.match_lineup_positions where match_id = p_match;
  insert into public.match_lineup_positions (match_id, player_id, x, y)
  select p_match, (e->>'player_id')::uuid, round((e->>'x')::numeric)::smallint, round((e->>'y')::numeric)::smallint
    from jsonb_array_elements(p_slots) e;

  -- attendance_frozen (0025) permite cambiar starter aun con votos.
  update public.attendance a
     set starter = exists (select 1 from jsonb_array_elements(p_slots) e where e->>'player_id' = a.player_id::text)
   where a.match_id = p_match and a.role = 'played';
end $$;
revoke execute on function public.set_match_lineup(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.set_match_lineup(uuid, jsonb) to authenticated;

-- Un inscrito titular sin attendance que deja de estar confirmado (o deja de ser jugador) pierde su posición,
-- salvo que juegue según attendance.
create function public.lineup_positions_clean_signup() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (tg_op = 'DELETE' or new.status not in ('approved', 'attended') or new.signup_role <> 'player')
     and not exists (select 1 from public.attendance a
                      where a.match_id = old.match_id and a.player_id = old.player_id and a.role = 'played') then
    delete from public.match_lineup_positions where match_id = old.match_id and player_id = old.player_id;
  end if;
  return null;
end $$;
revoke execute on function public.lineup_positions_clean_signup() from public, anon, authenticated;

create trigger lineup_positions_clean_signup after delete or update of status, signup_role on public.match_signups
  for each row execute function public.lineup_positions_clean_signup();
