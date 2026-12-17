-- Valor de mercado y estado de forma. Todo se DERIVA de datos ya visibles para cualquier
-- miembro: stat_rows() (umbral k, votación cerrada), match_award_winners() vía stat_rows,
-- marcador de matches y match_reports (lectura como attendance). Nada lee ratings ni
-- award_votes directamente ni se relaciona con ballots. No se guarda ningún valor.

-- Penaltis parados por el portero (solo portero que jugó).
alter table public.match_reports
  add column pen_saved smallint not null default 0 check (pen_saved between 0 and 10);

drop function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int);

-- Copia de 0034 + p_pen_saved. null (llamadas antiguas) conserva el valor guardado.
create function public.set_match_report(p_match uuid, p_goals int, p_yellow int, p_red boolean,
                                        p_player uuid default null, p_own_goals int default 0,
                                        p_assists int default 0, p_red_reason text default null,
                                        p_pen_committed int default 0, p_pen_missed int default 0,
                                        p_pen_scored int default 0, p_pen_won int default 0,
                                        p_fk_goals int default 0, p_bicycle_goals int default 0,
                                        p_conceded int default 0, p_assists_to jsonb default null,
                                        p_normal_goals int default null, p_bicycle_revision int default null,
                                        p_pen_saved int default null)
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
  if coalesce(p_red, false) and p_red_reason is not null and p_red_reason not in ('hablar', 'patada', 'otra') then
    raise exception 'motivo de roja no válido';
  end if;
  insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card, own_goals, assists, red_reason,
                                    pen_committed, pen_missed, pen_scored, pen_won, fk_goals, bicycle_goals, bicycle_pending,
                                    bicycle_revision, goals_conceded, pen_saved)
  values (p_match, v_target, v_goals, coalesce(p_yellow, 0), coalesce(p_red, false),
          coalesce(p_own_goals, 0), v_assists,
          case when coalesce(p_red, false) then p_red_reason end,
          v_pc, v_pm, v_ps, v_pw, v_fk, v_approved, v_pending, v_revision, v_conc, v_sv)
  on conflict (match_id, player_id) do update
    set goals = excluded.goals, yellow_cards = excluded.yellow_cards, red_card = excluded.red_card,
        own_goals = excluded.own_goals, assists = excluded.assists, red_reason = excluded.red_reason,
        pen_committed = excluded.pen_committed, pen_missed = excluded.pen_missed,
        pen_scored = excluded.pen_scored, pen_won = excluded.pen_won, fk_goals = excluded.fk_goals,
        bicycle_goals = excluded.bicycle_goals, bicycle_pending = excluded.bicycle_pending,
        bicycle_revision = excluded.bicycle_revision, goals_conceded = excluded.goals_conceded,
        pen_saved = excluded.pen_saved;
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

revoke execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int)
  from public, anon, authenticated;
grant execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int)
  to authenticated;

-- Estatus por valor: [0,2) Exfutbolista ... [80,100] Candidato, >100 Patrimonio.
create function public.market_status(p_value numeric)
returns text language sql immutable set search_path = '' as $$
  select case
    when p_value > 100 then 'Patrimonio de la humanidad'
    when p_value >= 80 then 'Candidato al Balón de Oro'
    when p_value >= 60 then 'Galáctico municipal'
    when p_value >= 40 then 'Jugador franquicia'
    when p_value >= 25 then 'Titular indiscutible'
    when p_value >= 15 then 'Futbolista de barrio'
    when p_value >= 10 then 'Cono con ficha federativa'
    when p_value >= 5 then 'Paquete certificado'
    when p_value >= 2 then 'Transferible'
    else 'Exfutbolista'
  end
$$;
revoke execute on function public.market_status(numeric) from public, anon, authenticated;
grant execute on function public.market_status(numeric) to authenticated;

-- Movimiento de valor por partido y jugador que JUGÓ (DT y espectadores no cambian).
-- Solo partidos publicados, terminados y con resultados visibles (results_visible, k=3).
-- Traducción de match_reports (0026/0034):
--   chilenas = bicycle_goals (aprobadas): +15 € cada una, fuera del resto de reglas de gol;
--   resto = goals - bicycle_goals (normal_goals + pen_scored + fk_goals + bicycle_pending);
--   falta = gol normal; own_goals no suma.
--   Portero que marca: 3 € por gol (en lugar de 1,50 €; sin doblete/hat-trick).
--   resto = 1: 1 € si fue de penalti, si no 1,50 €; = 2: 3,50 € (doblete);
--   >= 3: 6 € + 1,50 € por cada gol desde el cuarto (hat-trick).
--   Asistencias +0,20 €; penaltis parados (portero) +5 € cada uno.
--   Tarjetas (solo la de mayor castigo): roja por 'hablar' -10; otra roja -7;
--   2 amarillas -5; 1 amarilla -1 (no hay motivo de amarilla en los datos).
-- Media sin valor visible para ese jugador (por debajo de k) = 0 €.
create function public.market_moves(p_year int default null)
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
            when r.yellow_cards = 1 then 1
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

-- Acumula en orden cronológico desde 10 € con suelo en 0.
create function public.market_ledger(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, value_after numeric, avg_score numeric)
language plpgsql stable security definer set search_path = '' as $$
declare
  v record;
  v_prev uuid;
  v_val numeric(10,2);
begin
  for v in select * from public.market_moves(p_year) mm
           order by mm.player_id, mm.played_on, mm.jornada nulls last, mm.match_id loop
    if v_prev is distinct from v.player_id then v_val := 10; v_prev := v.player_id; end if;
    v_val := greatest(0, v_val + v.delta);
    player_id := v.player_id; match_id := v.match_id; jornada := v.jornada; played_on := v.played_on;
    delta := v.delta; value_after := v_val; avg_score := v.avg_score;
    return next;
  end loop;
end $$;
revoke execute on function public.market_ledger(int) from public, anon, authenticated;

-- Valor actual de cada jugador activo y su tendencia (estilo Futbolfantasy, por partidos):
--   d = cambio efectivo de cada partido (value_after - valor anterior; respeta el suelo);
--   prev_value/delta_last/pct_last del último partido jugado y visible (pct null si prev = 0);
--   trend = signo de delta_last; trend_matches = partidos consecutivos con ese mismo signo;
--   accel = 'slow' si |d| del último < |d| del penúltimo, si no 'keep'.
-- form_avg: media del último partido visible con nota (flecha de forma; null = sin flecha).
create function public.market_values(p_year int default null)
returns table (player_id uuid, value numeric, prev_value numeric, delta_last numeric, pct_last numeric,
               trend text, trend_matches int, accel text, status text, form_avg numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
  with l0 as (
    select l.player_id, l.value_after,
           l.value_after - coalesce(lag(l.value_after) over w, 10) as d,
           row_number() over (partition by l.player_id
             order by l.played_on desc, l.jornada desc nulls first, l.match_id desc) as rn
    from public.market_ledger(p_year) l
    window w as (partition by l.player_id order by l.played_on, l.jornada nulls last, l.match_id)
  ),
  agg as (
    select l0.player_id,
           max(l0.value_after) filter (where l0.rn = 1) as v,
           max(l0.d) filter (where l0.rn = 1) as d1,
           max(l0.d) filter (where l0.rn = 2) as d2,
           count(*) as n
    from l0 group by l0.player_id
  ),
  streak as (
    select agg.player_id,
           coalesce((select min(x.rn) from l0 x where x.player_id = agg.player_id
                       and sign(x.d) <> sign(agg.d1)) - 1, agg.n)::int as k
    from agg
  ),
  form as (
    select distinct on (f.player_id) f.player_id, f.avg_score from public.market_moves(null) f
    where f.avg_score is not null
    order by f.player_id, f.played_on desc, f.jornada desc nulls first, f.match_id desc
  )
  select p.id,
         coalesce(agg.v, 10.00)::numeric(10,2),
         coalesce(agg.v - agg.d1, 10.00)::numeric(10,2),
         agg.d1::numeric(10,2),
         case when agg.v - agg.d1 <> 0 then round(100 * agg.d1 / (agg.v - agg.d1), 1) end,
         case when agg.d1 > 0 then 'up' when agg.d1 < 0 then 'down' else 'flat' end,
         coalesce(streak.k, 0),
         case when abs(agg.d1) < abs(agg.d2) then 'slow' else 'keep' end,
         public.market_status(coalesce(agg.v, 10)), form.avg_score
  from public.players p
  left join agg on agg.player_id = p.id
  left join streak on streak.player_id = p.id
  left join form on form.player_id = p.id
  where p.active;
end $$;
revoke execute on function public.market_values(int) from public, anon, authenticated;
grant execute on function public.market_values(int) to authenticated;

create function public.market_value_history(p_player uuid)
returns table (match_id uuid, jornada int, played_on date, delta numeric, value_after numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query select l.match_id, l.jornada, l.played_on, l.delta, l.value_after
    from public.market_ledger(null) l where l.player_id = p_player
    order by l.played_on desc, l.jornada desc nulls first, l.match_id desc;
end $$;
revoke execute on function public.market_value_history(uuid) from public, anon, authenticated;
grant execute on function public.market_value_history(uuid) to authenticated;
