-- Goles en propia (de un jugador nuestro en nuestra puerta: cuentan en goals_against)
-- y tope de goles informados frente al marcador. Sin relación con votos.
alter table public.match_reports
  add column own_goals smallint not null default 0 check (own_goals between 0 and 10);

drop function public.set_match_report(uuid, int, int, boolean, uuid);

create function public.set_match_report(p_match uuid, p_goals int, p_yellow int, p_red boolean,
                                        p_player uuid default null, p_own_goals int default 0)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_target uuid;
  v_role public.attendance_role;
  v_for int;
  v_against int;
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  v_target := coalesce(p_player, v_me);
  if v_target <> v_me and not public.is_admin() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  -- Bloquea el partido: dos informes simultáneos no pueden saltarse el tope.
  select goals_for, goals_against into v_for, v_against from public.matches
   where id = p_match and published and finished for update;
  if not found then raise exception 'partido no disponible'; end if;
  select a.role into v_role from public.attendance a
   where a.match_id = p_match and a.player_id = v_target;
  if not found then raise exception 'no estás en la alineación'; end if;
  if v_role <> 'played' and (coalesce(p_goals, 0) > 0 or coalesce(p_own_goals, 0) > 0) then
    raise exception 'solo quien jugó anota goles';
  end if;
  insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card, own_goals)
  values (p_match, v_target, coalesce(p_goals, 0), coalesce(p_yellow, 0), coalesce(p_red, false),
          coalesce(p_own_goals, 0))
  on conflict (match_id, player_id) do update
    set goals = excluded.goals, yellow_cards = excluded.yellow_cards, red_card = excluded.red_card,
        own_goals = excluded.own_goals;
  if (select sum(goals) from public.match_reports where match_id = p_match) > v_for then
    raise exception 'Los goles de los jugadores superan el marcador (%).', v_for;
  end if;
  if (select sum(own_goals) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles en propia superan los goles en contra (%).', v_against;
  end if;
end $$;

revoke execute on function public.set_match_report(uuid, int, int, boolean, uuid, int) from public, anon, authenticated;
grant execute on function public.set_match_report(uuid, int, int, boolean, uuid, int) to authenticated;
