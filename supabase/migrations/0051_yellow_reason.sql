-- Motivo de las amarillas: yellow_talk = cuántas de las amarillas fueron por hablar (0-2);
-- el resto (yellow_cards - yellow_talk) por patada u otro motivo. Los informes antiguos quedan a 0.
alter table public.match_reports
  add column yellow_talk smallint not null default 0
    constraint match_reports_yellow_talk_range check (yellow_talk between 0 and 2),
  add constraint match_reports_yellow_talk_le_cards check (yellow_talk <= yellow_cards);

-- set_match_report: copia íntegra de 0046 + p_yellow_talk (null = conservar, recortado a las amarillas).
drop function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int);
create function public.set_match_report(p_match uuid, p_goals int, p_yellow int, p_red boolean,
                                        p_player uuid default null, p_own_goals int default 0,
                                        p_assists int default 0, p_red_reason text default null,
                                        p_pen_committed int default 0, p_pen_missed int default 0,
                                        p_pen_scored int default 0, p_pen_won int default 0,
                                        p_fk_goals int default 0, p_bicycle_goals int default 0,
                                        p_conceded int default 0, p_assists_to jsonb default null,
                                        p_normal_goals int default null, p_bicycle_revision int default null,
                                        p_pen_saved int default null, p_yellow_talk int default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_target uuid;
  v_role public.attendance_role;
  v_gk boolean;
  v_for int;
  v_against int;
  v_assists int;
  v_report public.match_reports;
  v_goals int;
  v_approved int;
  v_pending int;
  v_revision int;
  v_pc int := coalesce(p_pen_committed, 0);
  v_pm int := coalesce(p_pen_missed, 0);
  v_ps int := coalesce(p_pen_scored, 0);
  v_pw int := coalesce(p_pen_won, 0);
  v_fk int := coalesce(p_fk_goals, 0);
  v_bi int := coalesce(p_bicycle_goals, 0);
  v_conc int := coalesce(p_conceded, 0);
  v_sv int;
  v_yt int;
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
  if not public.is_admin() and public.report_edit_closed(p_match) then
    raise exception 'La temporada ha terminado: ya no se pueden editar los informes. Pide a un administrador que lo corrija.';
  end if;
  select a.role, a.goalkeeper into v_role, v_gk from public.attendance a
   where a.match_id = p_match and a.player_id = v_target;
  if not found then raise exception 'no estás en la alineación'; end if;

  select * into v_report from public.match_reports r
   where r.match_id = p_match and r.player_id = v_target;
  v_revision := coalesce(v_report.bicycle_revision, 0);
  v_sv := coalesce(p_pen_saved, v_report.pen_saved, 0);
  if v_sv not between 0 and 10 then raise exception 'Indica una cantidad válida de penaltis parados.'; end if;
  if v_sv > 0 and (v_role <> 'played' or not v_gk) then
    raise exception 'solo el portero que jugó anota penaltis parados';
  end if;
  if p_normal_goals is not null then
    if p_bicycle_revision is distinct from v_revision then
      raise exception 'La solicitud de chilena ha cambiado. Recarga el partido.';
    end if;
    if p_normal_goals not between 0 and 30 or v_ps not between 0 and 10
       or v_fk not between 0 and 10 or v_bi not between 0 and 10 then
      raise exception 'Indica una cantidad válida para cada tipo de gol.';
    end if;
    v_goals := p_normal_goals + v_ps + v_fk + v_bi;
  else
    v_goals := coalesce(p_goals, 0);
    if v_goals < v_ps + v_fk + v_bi then
      raise exception 'Los goles de penalti, falta y chilena superan tus goles.';
    end if;
    if v_revision > 0 and v_bi <> v_report.bicycle_goals + v_report.bicycle_pending then
      raise exception 'La solicitud de chilena ha cambiado. Recarga el partido.';
    end if;
  end if;
  v_approved := least(coalesce(v_report.bicycle_goals, 0), v_bi);
  v_pending := v_bi - v_approved;
  if v_bi <> coalesce(v_report.bicycle_goals + v_report.bicycle_pending, 0) then
    v_revision := v_revision + 1;
  end if;

  if p_assists_to is not null then
    if jsonb_typeof(p_assists_to) <> 'array' or jsonb_array_length(p_assists_to) > 30 then
      raise exception 'formato de asistencias inválido';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e
                where jsonb_typeof(e) <> 'object'
                   or jsonb_typeof(e->'scorer') is distinct from 'string'
                   or jsonb_typeof(e->'n') is distinct from 'number'
                   or (e->>'scorer') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                   or (e->>'n')::numeric not between 1 and 30
                   or mod((e->>'n')::numeric, 1) <> 0) then
      raise exception 'formato de asistencias inválido';
    end if;
    if (select count(*) <> count(distinct (e->>'scorer')::uuid) from jsonb_array_elements(p_assists_to) e) then
      raise exception 'goleador repetido en las asistencias';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e where (e->>'scorer')::uuid = v_target) then
      raise exception 'no puedes asistirte a ti mismo';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e
                where not exists (select 1 from public.attendance a where a.match_id = p_match
                                    and a.player_id = (e->>'scorer')::uuid and a.role = 'played')) then
      raise exception 'el goleador no jugó el partido';
    end if;
    if not public.is_admin() then
      if exists (select 1 from jsonb_array_elements(p_assists_to) e
                  where not exists (select 1 from public.match_reports r where r.match_id = p_match
                                      and r.player_id = (e->>'scorer')::uuid)) then
        raise exception 'Un compañero aún no ha declarado esos goles. Pídele que rellene su informe primero.';
      end if;
      if exists (select 1 from jsonb_array_elements(p_assists_to) e
                   join public.match_reports r on r.match_id = p_match and r.player_id = (e->>'scorer')::uuid
                  where (e->>'n')::int
                        + coalesce((select sum(ma.n) from public.match_assists ma
                                     where ma.match_id = p_match and ma.scorer_id = r.player_id
                                       and ma.assister_id <> v_target), 0)
                        > coalesce(r.goals, 0)) then
        raise exception 'No puedes darle más asistencias de las que goles declaró.';
      end if;
    end if;
    select coalesce(sum((e->>'n')::int), 0) into v_assists from jsonb_array_elements(p_assists_to) e;
  else
    select coalesce(r.assists, 0) into v_assists from public.match_reports r
     where r.match_id = p_match and r.player_id = v_target;
    v_assists := coalesce(v_assists, 0);
    if coalesce(p_assists, 0) <> v_assists then
      raise exception 'Indica a quién diste cada asistencia';
    end if;
  end if;

  if v_role <> 'played' and (v_goals > 0 or coalesce(p_own_goals, 0) > 0) then
    raise exception 'solo quien jugó anota goles';
  end if;
  if v_role <> 'played' and v_assists > 0 then
    raise exception 'solo quien jugó anota asistencias';
  end if;
  if v_role <> 'played' and (v_pc + v_pm + v_ps + v_pw + v_fk + v_bi + v_conc) > 0 then
    raise exception 'solo quien jugó anota penaltis, faltas, chilenas o encajados';
  end if;
  if v_conc > 0 and not v_gk then
    raise exception 'solo el portero anota goles encajados';
  end if;
  v_yt := least(coalesce(p_yellow_talk, v_report.yellow_talk, 0), coalesce(p_yellow, 0));
  if p_yellow_talk is not null and p_yellow_talk not between 0 and coalesce(p_yellow, 0) then
    raise exception 'Las amarillas por hablar no pueden superar tus amarillas.';
  end if;
  if coalesce(p_red, false) and p_red_reason is not null and p_red_reason not in ('hablar', 'patada', 'otra') then
    raise exception 'motivo de roja no válido';
  end if;
  insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card, own_goals, assists, red_reason,
                                    pen_committed, pen_missed, pen_scored, pen_won, fk_goals, bicycle_goals, bicycle_pending,
                                    bicycle_revision, goals_conceded, pen_saved, yellow_talk)
  values (p_match, v_target, v_goals, coalesce(p_yellow, 0), coalesce(p_red, false),
          coalesce(p_own_goals, 0), v_assists,
          case when coalesce(p_red, false) then p_red_reason end,
          v_pc, v_pm, v_ps, v_pw, v_fk, v_approved, v_pending, v_revision, v_conc, v_sv, v_yt)
  on conflict (match_id, player_id) do update
    set goals = excluded.goals, yellow_cards = excluded.yellow_cards, red_card = excluded.red_card,
        own_goals = excluded.own_goals, assists = excluded.assists, red_reason = excluded.red_reason,
        pen_committed = excluded.pen_committed, pen_missed = excluded.pen_missed,
        pen_scored = excluded.pen_scored, pen_won = excluded.pen_won, fk_goals = excluded.fk_goals,
        bicycle_goals = excluded.bicycle_goals, bicycle_pending = excluded.bicycle_pending,
        bicycle_revision = excluded.bicycle_revision, goals_conceded = excluded.goals_conceded,
        pen_saved = excluded.pen_saved, yellow_talk = excluded.yellow_talk;
  if p_assists_to is not null then
    delete from public.match_assists where match_id = p_match and assister_id = v_target;
    insert into public.match_assists (match_id, assister_id, scorer_id, n)
    select p_match, v_target, (e->>'scorer')::uuid, (e->>'n')::int from jsonb_array_elements(p_assists_to) e;
  end if;
  if (select sum(goals) from public.match_reports where match_id = p_match) > v_for then
    raise exception 'Los goles de los jugadores superan el marcador (%).', v_for;
  end if;
  if (select sum(own_goals) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles en propia superan los goles en contra (%).', v_against;
  end if;
  if (select sum(assists) from public.match_reports where match_id = p_match) > v_for then
    raise exception 'Las asistencias superan los goles del marcador (%).', v_for;
  end if;
  -- Goleadores con informe: no reciben más asistencias que goles (también si el goleador baja sus goles).
  if exists (select 1 from public.match_assists ma
               join public.match_reports r on r.match_id = ma.match_id and r.player_id = ma.scorer_id
              where ma.match_id = p_match
              group by ma.scorer_id, r.goals having sum(ma.n) > r.goals) then
    raise exception 'Un goleador recibe más asistencias que goles ha marcado.';
  end if;
  -- Tope, no igualdad: puede haber goles encajados sin portero informado.
  if (select sum(goals_conceded) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles encajados superan los goles en contra (%).', v_against;
  end if;
end $$;

revoke execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int)
  from public, anon, authenticated;
grant execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int)
  to authenticated;

-- market_moves: copia de 0040 salvo la amarilla sola: -2 si fue por hablar, -1 si no.
create or replace function public.market_moves(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, avg_score numeric)
language sql stable security definer set search_path = '' as $$
  select a.player_id, m.id, m.jornada::int, m.played_on,
    (case
       when s.avg_score is null then 0
       when s.avg_score < 1 then -5 when s.avg_score < 3 then -3 when s.avg_score < 5 then -1
       when s.avg_score <= 6 then 0 when s.avg_score < 7 then 1 when s.avg_score < 8 then 2
       when s.avg_score < 9 then 3 when s.avg_score < 10 then 5 else 10 end
     + case when coalesce(s.mvp, false) then 4 else 0 end
     - case when coalesce(s.vaya_dia, false) then 4 else 0 end
     + case when coalesce(s.dandy, false) then 2 else 0 end
     + case when a.goalkeeper and m.goals_against = 0 then 2
            when m.goals_against > 3 then case when a.goalkeeper then -2 else -1 end
            else 0 end
     + 15 * coalesce(r.bicycle_goals, 0)
     + case when a.goalkeeper then 3 * g.n
            when g.n >= 3 then 6 + 1.5 * (g.n - 3)
            when g.n = 2 then 3.5
            when g.n = 1 then case when r.pen_scored >= 1 then 1 else 1.5 end
            else 0 end
     + 0.2 * coalesce(r.assists, 0)
     + 5 * coalesce(r.pen_saved, 0)
     - case when r.red_card and r.red_reason = 'hablar' then 10
            when r.red_card then 7
            when r.yellow_cards >= 2 then 5
            when r.yellow_cards = 1 then case when r.yellow_talk = 1 then 2 else 1 end
            else 0 end)::numeric(10,2),
    s.avg_score
  from public.matches m
  join public.attendance a on a.match_id = m.id and a.role = 'played'
  left join public.stat_rows() s on s.match_id = m.id and s.target_id = a.player_id
  left join public.match_reports r on r.match_id = m.id and r.player_id = a.player_id
  cross join lateral (select coalesce(r.goals - r.bicycle_goals, 0) as n) g
  where m.finished and public.results_visible(m.id)
    and (p_year is null or extract(year from m.played_on) = p_year)
$$;
revoke execute on function public.market_moves(int) from public, anon, authenticated;
