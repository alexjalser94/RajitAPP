-- RajitAPP 0027: motivo de ausencia, alias de WhatsApp e importación de la convocatoria.
-- El texto de WhatsApp no se guarda: la RPC solo recibe uuid y valores cerrados.
-- Sin relación con votos ni recibos. El motivo solo lo leen el propio jugador y el admin
-- (RLS de match_signups); match_signup_roster no lo expone.

alter table public.match_signups
  add column absence_reason text check (absence_reason in ('viaje', 'lesion', 'familia', 'trabajo', 'otro'));

create table public.player_aliases (
  alias text primary key check (char_length(alias) between 1 and 40 and alias = lower(alias)),
  player_id uuid not null references public.players on delete cascade
);
alter table public.player_aliases enable row level security;
revoke all on public.player_aliases from public, anon, authenticated;
grant select on public.player_aliases to authenticated;
create policy player_aliases_select on public.player_aliases for select to authenticated
  using (public.is_admin());

-- p_entries: [{"player_id": uuid, "status": "approved"|"absent", "reason": motivo|null}]
-- p_aliases: [{"alias": texto en minúsculas, "player": uuid}]
create function public.apply_whatsapp_roster(p_match uuid, p_entries jsonb, p_aliases jsonb default '[]')
returns int language plpgsql security definer set search_path = '' as $$
declare
  v_coach uuid;
  v_n int := 0;
  v_rows int;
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

  if exists (select 1 from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)
              where e.player_id is null
                 or not exists (select 1 from public.players p where p.id = e.player_id)) then
    raise exception 'jugador no válido';
  end if;
  if exists (select 1 from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text) where status is null or status not in ('approved', 'absent')) then
    raise exception 'estado no válido';
  end if;
  if exists (select 1 from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)
              where reason is not null and reason not in ('viaje', 'lesion', 'familia', 'trabajo', 'otro')) then
    raise exception 'motivo de ausencia no válido';
  end if;
  if (select count(*) <> count(distinct player_id) from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)) then
    raise exception 'jugador repetido';
  end if;

  -- Apuntados: respeta signup_role existente y no toca 'attended'.
  insert into public.match_signups as s (match_id, player_id, signup_role, status)
  select p_match, e.player_id, 'player', 'approved' from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text) where e.status = 'approved'
  on conflict (match_id, player_id) do update set status = 'approved', absence_reason = null
   where s.status in ('pending', 'rejected', 'absent');
  get diagnostics v_rows = row_count;
  v_n := v_n + v_rows;

  -- Ausentes: se omite quien ya está en la alineación o es el DT.
  insert into public.match_signups as s (match_id, player_id, signup_role, status, absence_reason)
  select p_match, e.player_id, 'player', 'absent', e.reason from jsonb_to_recordset(p_entries) e(player_id uuid, status text, reason text)
   where e.status = 'absent'
     and e.player_id is distinct from v_coach
     and not exists (select 1 from public.attendance a where a.match_id = p_match and a.player_id = e.player_id)
  on conflict (match_id, player_id) do update set status = 'absent', absence_reason = excluded.absence_reason
   where s.status <> 'attended';
  get diagnostics v_rows = row_count;
  v_n := v_n + v_rows;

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
