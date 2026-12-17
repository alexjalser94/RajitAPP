-- RajitAPP 0026: penaltis, faltas, chilenas y goles encajados (portero) en el informe propio.
-- Sin relación con votos ni recibos.
alter table public.match_reports
  add column pen_committed smallint not null default 0 check (pen_committed between 0 and 10),
  add column pen_missed smallint not null default 0 check (pen_missed between 0 and 10),
  add column pen_scored smallint not null default 0 check (pen_scored between 0 and 10),
  add column pen_won smallint not null default 0 check (pen_won between 0 and 10),
  add column fk_goals smallint not null default 0 check (fk_goals between 0 and 10),
  add column bicycle_goals smallint not null default 0 check (bicycle_goals between 0 and 10),
  add column goals_conceded smallint not null default 0 check (goals_conceded between 0 and 30);

drop function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text);

-- Mismos 8 primeros parámetros que 0022 (llamadas antiguas, posicionales o con nombre, siguen valiendo).
create function public.set_match_report(p_match uuid, p_goals int, p_yellow int, p_red boolean,
                                        p_player uuid default null, p_own_goals int default 0,
                                        p_assists int default 0, p_red_reason text default null,
                                        p_pen_committed int default 0, p_pen_missed int default 0,
                                        p_pen_scored int default 0, p_pen_won int default 0,
                                        p_fk_goals int default 0, p_bicycle_goals int default 0,
                                        p_conceded int default 0)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_target uuid;
  v_role public.attendance_role;
  v_gk boolean;
  v_for int;
  v_against int;
  v_pc int := coalesce(p_pen_committed, 0);
  v_pm int := coalesce(p_pen_missed, 0);
  v_ps int := coalesce(p_pen_scored, 0);
  v_pw int := coalesce(p_pen_won, 0);
  v_fk int := coalesce(p_fk_goals, 0);
  v_bi int := coalesce(p_bicycle_goals, 0);
  v_conc int := coalesce(p_conceded, 0);
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  v_target := coalesce(p_player, v_me);
  if v_target <> v_me and not public.is_admin() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  -- Bloquea el partido: dos informes simultáneos no pueden saltarse los topes.
  select goals_for, goals_against into v_for, v_against from public.matches
   where id = p_match and published and finished for update;
  if not found then raise exception 'partido no disponible'; end if;
  select a.role, a.goalkeeper into v_role, v_gk from public.attendance a
   where a.match_id = p_match and a.player_id = v_target;
  if not found then raise exception 'no estás en la alineación'; end if;
  if v_role <> 'played' and (coalesce(p_goals, 0) > 0 or coalesce(p_own_goals, 0) > 0) then
    raise exception 'solo quien jugó anota goles';
  end if;
  if v_role <> 'played' and coalesce(p_assists, 0) > 0 then
    raise exception 'solo quien jugó anota asistencias';
  end if;
  if v_role <> 'played' and (v_pc + v_pm + v_ps + v_pw + v_fk + v_bi + v_conc) > 0 then
    raise exception 'solo quien jugó anota penaltis, faltas, chilenas o encajados';
  end if;
  if coalesce(p_goals, 0) < v_ps + v_fk + v_bi then
    raise exception 'Los goles de penalti, falta y chilena superan tus goles.';
  end if;
  if v_conc > 0 and not v_gk then
    raise exception 'solo el portero anota goles encajados';
  end if;
  if coalesce(p_red, false) and p_red_reason is not null and p_red_reason not in ('hablar', 'patada', 'otra') then
    raise exception 'motivo de roja no válido';
  end if;
  insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card, own_goals, assists, red_reason,
                                    pen_committed, pen_missed, pen_scored, pen_won, fk_goals, bicycle_goals, goals_conceded)
  values (p_match, v_target, coalesce(p_goals, 0), coalesce(p_yellow, 0), coalesce(p_red, false),
          coalesce(p_own_goals, 0), coalesce(p_assists, 0),
          case when coalesce(p_red, false) then p_red_reason end,
          v_pc, v_pm, v_ps, v_pw, v_fk, v_bi, v_conc)
  on conflict (match_id, player_id) do update
    set goals = excluded.goals, yellow_cards = excluded.yellow_cards, red_card = excluded.red_card,
        own_goals = excluded.own_goals, assists = excluded.assists, red_reason = excluded.red_reason,
        pen_committed = excluded.pen_committed, pen_missed = excluded.pen_missed,
        pen_scored = excluded.pen_scored, pen_won = excluded.pen_won, fk_goals = excluded.fk_goals,
        bicycle_goals = excluded.bicycle_goals, goals_conceded = excluded.goals_conceded;
  if (select sum(goals) from public.match_reports where match_id = p_match) > v_for then
    raise exception 'Los goles de los jugadores superan el marcador (%).', v_for;
  end if;
  if (select sum(own_goals) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles en propia superan los goles en contra (%).', v_against;
  end if;
  if (select sum(assists) from public.match_reports where match_id = p_match) > v_for then
    raise exception 'Las asistencias superan los goles del marcador (%).', v_for;
  end if;
  -- Tope, no igualdad: puede haber goles encajados sin portero informado.
  if (select sum(goals_conceded) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles encajados superan los goles en contra (%).', v_against;
  end if;
end $$;

revoke execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int)
  from public, anon, authenticated;
grant execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int)
  to authenticated;
