-- 0109 Reinicio por temporada: valor de mercado, clasificación, Wrapped y forma arrancan de cero en cada temporada
-- (season_windows de 0098). El histórico se conserva (market_value_history, form_history, records, museo, cartas sin tocar).
-- Con UNA sola temporada la ventana es (-infinity, infinity) y todo da exactamente lo mismo que antes.
-- Cada función copia su última versión (market_ledger 0077, market_values 0095, match_wrapped 0077,
-- challenge_free_value 0090, goal_materialize 0102, trophy_status_v2 0087, season_rankings/_live y season_wrapped 0088,
-- form_series/player_form 0091) y cambia SOLO el filtro de temporada. Firmas, definer, search_path y grants iguales.
-- Año del front (año natural) -> temporada: season_of(least(current_date, 31/12 de ese año)); null = la actual.
-- Diferido: cartas por temporada, etiqueta 'season' del Wrapped (sigue siendo años), `season` de records_book,
-- market_values(p_year) con año (filtra siempre a la temporada actual).

-- 1. Reinicia a 100 € al cambiar de temporada (extras y pagos van a la temporada de su partido).
create or replace function public.market_ledger(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, value_after numeric, avg_score numeric)
language plpgsql stable security definer set search_path = '' as $$
declare
  v record;
  v_prev uuid;
  v_sid smallint;
  v_val numeric(10,2);
begin
  for v in select mm.*, w.id sid from public.market_moves(p_year) mm
             left join public.season_windows() w on mm.played_on >= w.lo and mm.played_on < w.hi
           order by mm.player_id, mm.played_on, mm.jornada nulls last, mm.match_id loop
    if v_prev is distinct from v.player_id or v_sid is distinct from v.sid then
      v_val := 100; v_prev := v.player_id; v_sid := v.sid;
    end if;
    v_val := greatest(0, v_val + v.delta);
    player_id := v.player_id; match_id := v.match_id; jornada := v.jornada; played_on := v.played_on;
    delta := v.delta; value_after := v_val; avg_score := v.avg_score;
    return next;
  end loop;
end $$;
revoke execute on function public.market_ledger(int) from public, anon, authenticated;

-- 2. Solo filas de la temporada actual (sin filas = 100).
create or replace function public.market_values(p_year int default null)
returns table (player_id uuid, value numeric, prev_value numeric, delta_last numeric, pct_last numeric,
               trend text, trend_matches int, accel text, status text, form_avg numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
  with cs as (
    select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(current_date)
  ), l0 as (
    select l.player_id, l.value_after,
           l.value_after - coalesce(lag(l.value_after) over w, 100) as d,
           row_number() over (partition by l.player_id
             order by l.played_on desc, l.jornada desc nulls first, l.match_id desc) as rn
    from public.market_ledger(p_year) l
    join cs on l.played_on >= cs.lo and l.played_on < cs.hi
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
    select distinct on (f.player_id) f.player_id, f.avg_score from public.market_moves_sport(null) f
    join cs on f.played_on >= cs.lo and f.played_on < cs.hi
    where f.avg_score is not null
    order by f.player_id, f.played_on desc, f.jornada desc nulls first, f.match_id desc
  )
  select p.id,
         coalesce(agg.v, 100.00)::numeric(10,2),
         coalesce(agg.v - agg.d1, 100.00)::numeric(10,2),
         agg.d1::numeric(10,2),
         case when agg.v - agg.d1 <> 0 then round(100 * agg.d1 / (agg.v - agg.d1), 1) end,
         case when agg.d1 > 0 then 'up' when agg.d1 < 0 then 'down' else 'flat' end,
         coalesce(streak.k, 0),
         case when abs(agg.d1) < abs(agg.d2) then 'slow' else 'keep' end,
         public.market_status(coalesce(agg.v, 100)), form.avg_score
  from public.players p
  left join agg on agg.player_id = p.id
  left join streak on streak.player_id = p.id
  left join form on form.player_id = p.id
  where p.active;
end $$;
revoke execute on function public.market_values(int) from public, anon, authenticated;
grant execute on function public.market_values(int) to authenticated;

-- 4. El delta del partido no cruza temporadas (primer partido de la temporada: desde 100).
create or replace function public.match_wrapped(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_m public.matches;
  v_live boolean;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_m from public.matches m where m.id = p_match and m.published;
  if not found then return null; end if;
  if v_m.finished and public.results_visible(p_match) then v_live := false;
  elsif public.live_summary_visible(p_match) then v_live := true;
  else return null;
  end if;

  return jsonb_build_object(
    'live', v_live,
    'match', jsonb_build_object('jornada', v_m.jornada, 'played_on', v_m.played_on, 'opponent', v_m.opponent,
                                'goals_for', v_m.goals_for, 'goals_against', v_m.goals_against, 'finished', v_m.finished),
    'awards', (
      with rated as (
        select r.target_id from public.match_results_core(p_match, v_live) r
         where r.kind = 'player' and r.n_ratings >= public.anon_threshold()
      )
      select jsonb_build_object(
        'mvp', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'mvp'), '[]'),
        'vaya_dia', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'vaya_dia'), '[]'),
        'dandy', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'dandy'), '[]'))
      from public.match_award_winners(p_match, v_live) w
      join rated on rated.target_id = w.target_id
      join public.players p on p.id = w.target_id),
    'players', (
      with res as (
        select r.target_id, r.avg_score, r.n_ratings, r.badges
          from public.match_results_core(p_match, v_live) r
         where r.kind = 'player' and r.n_ratings >= public.anon_threshold()
      ), led as (
        select l.player_id, l.match_id, l.value_after,
               l.value_after - coalesce(lag(l.value_after) over (partition by l.player_id
                 order by l.played_on, l.jornada nulls last, l.match_id), 100) as d
          from public.market_ledger(null) l
          join (select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(v_m.played_on)) sw on l.played_on >= sw.lo and l.played_on < sw.hi
      )
      select coalesce(jsonb_agg(jsonb_build_object(
               'player_id', p.id, 'name', p.display_name, 'avatar_path', p.avatar_path, 'positions', p.positions,
               'avg_score', res.avg_score, 'n', res.n_ratings,
               'badges', coalesce((select jsonb_agg(jsonb_build_object('key', b.key, 'label', b.label, 'emoji', b.emoji,
                                                                      'n', (e.value)::int) order by (e.value)::int desc, b.key)
                                     from jsonb_each(res.badges) e join public.badges b on b.key = e.key), '[]'),
               'goals', coalesce(mr.goals, 0), 'assists', coalesce(mr.assists, 0),
               'yellow_cards', coalesce(mr.yellow_cards, 0), 'red_card', coalesce(mr.red_card, false),
               'market', case when led.player_id is not null then
                 jsonb_build_object('value_after', led.value_after, 'delta', led.d::numeric(10,2)) end)
             order by res.avg_score desc nulls last, p.display_name), '[]')
        from public.attendance a
        join public.players p on p.id = a.player_id
        left join res on res.target_id = a.player_id
        left join public.match_reports mr on mr.match_id = a.match_id and mr.player_id = a.player_id
        left join led on led.player_id = a.player_id and led.match_id = a.match_id
       where a.match_id = p_match and a.role = 'played')
  );
end $$;
revoke all on function public.match_wrapped(uuid) from public, anon, authenticated;
grant execute on function public.match_wrapped(uuid) to authenticated;

-- 5. Valor libre dentro de la temporada del partido del reto; solo restan los pendientes de esa temporada.
create or replace function public.challenge_free_value(p_player uuid, p_match uuid) returns numeric
language sql stable security definer set search_path = '' as $$
  with sw as (
    select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(coalesce((select m.played_on from public.matches m where m.id = p_match), current_date))
  )
  select coalesce((select l.value_after from public.market_ledger(null) l join sw on l.played_on >= sw.lo and l.played_on < sw.hi
                    where l.player_id = p_player
                    order by l.played_on desc, l.jornada desc nulls first, l.match_id desc limit 1), 100)
         - coalesce((select sum(r.stake) from public.challenges c
                       join public.matches cm on cm.id = c.match_id
                       join sw on cm.played_on >= sw.lo and cm.played_on < sw.hi
                       cross join lateral public.challenge_results(c.match_id) r
                      where c.status = 'accepted' and c.match_id <> p_match and p_player in (c.sender_id, c.receiver_id)
                        and r.challenge_id = c.id and r.state = 'pending_result'), 0)
$$;
revoke execute on function public.challenge_free_value(uuid, uuid) from public, anon, authenticated;

-- 6. goal_materialize (0102): la línea base de 'valor' es el valor de la temporada del objetivo (no la anterior).
create or replace function public.goal_materialize(p_season int) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  prm jsonb := public.goal_params();
  v_since timestamptz := public.goal_since();
  v_w record;
  v_pl uuid[];
  v_base uuid[];
  v_cand jsonb;
  v_pid uuid;
  v_used text[];
  v_diffs text[] := array['facil', 'media', 'dificil', 'legendaria'];
  v_d text;
  v_i int;
  v_n int;
  v_c record;
  v_opts jsonb;
begin
  update public.season_goals g set status = 'expired'
   where g.season_id = p_season and g.slot = 5 and g.status = 'offered'
     and now() >= g.assigned_at + make_interval(days => (prm->>'commit_days')::int);
  if exists (select 1 from public.museum_certifications c where c.season_id = p_season) then return; end if;
  select x.lo, x.hi, x.prev into v_w
    from (select sw.id, sw.lo, sw.hi, lag(sw.id) over (order by sw.starts_on) prev from public.season_windows() sw) x
   where x.id = p_season;
  if not found or current_date < v_w.lo or current_date >= v_w.hi then return; end if;

  select coalesce(array_agg(p.id), '{}') into v_pl from public.players p
   where p.active and not p.pending and p.user_id is not null and p.profile_completed
     and not exists (select 1 from public.season_goals g where g.season_id = p_season and g.player_id = p.id);
  if cardinality(v_pl) = 0 then return; end if;
  perform pg_advisory_xact_lock(hashtext('goals:' || p_season));
  select coalesce(array_agg(p.id), '{}') into v_pl from public.players p
   where p.id = any(v_pl)
     and not exists (select 1 from public.season_goals g where g.season_id = p_season and g.player_id = p.id);
  if cardinality(v_pl) = 0 then return; end if;

  select coalesce(array_agg(m.id), '{}') into v_base
    from public.matches m, public.season_windows() sw
   where sw.id = coalesce(v_w.prev, p_season) and m.published and m.finished and not m.cancelled
     and m.played_on >= sw.lo and m.played_on < sw.hi
     and (v_w.prev is not null or m.played_on < v_since::date)
     and public.results_visible(m.id);

  -- planned (pp): partidos por jugar del calendario. Si el calendario aún está incompleto (menos que la temporada
  -- anterior, o que planned_default en la primera), se usa ese total menos los ya pasados antes del corte/alta;
  -- min_played se exige sobre el calendario REAL (sin partidos por jugar no hay objetivos).
  with fb as (
    select coalesce((select count(*)::int from public.matches m, public.season_windows() sw
                      where sw.id = v_w.prev and not m.cancelled and m.played_on >= sw.lo and m.played_on < sw.hi),
                    (prm->>'planned_default')::int) n
  ), pl as (
    select x.id, greatest(x.pp, fb.n - x.before) pp from fb, (
      select p.id,
             (select count(*) from public.matches m
               where not m.cancelled and m.played_on >= v_w.lo and m.played_on < v_w.hi
                 and m.played_on >= greatest(v_since, p.created_at)::date)::int pp,
             (select count(*) from public.matches m
               where not m.cancelled and m.played_on >= v_w.lo and m.played_on < v_w.hi
                 and m.played_on < greatest(v_since, p.created_at)::date)::int before
        from public.players p where p.id = any(v_pl)) x
     where x.pp >= (prm->>'min_played')::int
  ), b as materialized (
    -- Sin 'valor' (el objetivo de valor usa el valor actual de led): una sola pasada de market_ledger.
    select * from public.goal_metrics(v_base, array(select pl.id from pl),
                                      array(select distinct c.metric from public.goal_catalog() c where c.metric <> 'valor'))
  ), led as materialized (
    -- ponytail: valor actual al materializar (no al corte); la primera prensa tras la migración materializa a todos.
    select distinct on (l.player_id) l.player_id, l.value_after
      from public.market_ledger(null) l
     where l.player_id in (select pl.id from pl)
       and l.played_on >= v_w.lo and l.played_on < v_w.hi
     order by l.player_id, l.played_on desc, l.jornada desc nulls last, l.match_id desc
  ), v as (
    select pl.id, pl.pp,
           coalesce((select b.value from b where b.player_id = pl.id and b.metric = '_played'), 0) played,
           coalesce((select b.value from b where b.player_id = pl.id and b.metric = '_ratings'), 0) ratings,
           coalesce((select led.value_after from led where led.player_id = pl.id), 100) cur
      from pl
  ), cand as (
    select v.id player_id, v.pp, v.cur, c.key, c.family, c.kind, c.commit_only, c.per_match, d.diff,
           v.played >= (prm->>'min_history')::int hist, bm.value bval, v.ratings, v.played,
           case c.kind
             when 'count' then greatest((prm->'floor'->>d.diff)::numeric,
               ceil(case when v.played >= (prm->>'min_history')::int then coalesce(bm.value, 0) / v.played
                         else (prm->'generic_rate'->>c.key)::numeric end
                    * v.pp * (prm->'mult'->>d.diff)::numeric))
             when 'fixed' then (prm->'sport_target'->>d.diff)::numeric
             when 'avg' then case when v.played >= (prm->>'min_history')::int and bm.value is not null
                                  then least((prm->>'avg_cap')::numeric, round(bm.value + (prm->'avg_delta'->>d.diff)::numeric, 1))
                                  else (prm->'avg_generic'->>d.diff)::numeric end
             when 'zero' then 0
             when 'nonneg' then 0
             when 'reduce' then case when v.ratings >= (prm->>'badge_min_ratings')::numeric
                                      and bm.value >= (prm->>'badge_min_freq')::numeric
                                     then round(bm.value * (1 - (prm->'badge_cut'->>d.diff)::numeric), 4) end
             when 'valor' then (select min(s.x::numeric) from jsonb_array_elements_text(prm->'valor_steps') s(x)
                                 where s.x::numeric > v.cur + 10)
           end t
      from v
      cross join public.goal_catalog() c
      cross join unnest(c.diffs) d(diff)
      left join b bm on bm.player_id = v.id and bm.metric = c.metric
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'player_id', c.player_id, 'key', c.key, 'family', c.family, 'diff', c.diff, 'commit_only', c.commit_only,
           'params', jsonb_build_object('t', c.t, 'cmp', case when c.kind in ('zero', 'reduce') then '<=' else '>=' end,
                                        'planned', c.pp),
           'baseline', jsonb_build_object('src', case when not c.hist then 'generic' when v_w.prev is null then 'early' else 'prev' end,
                                          'played', c.played, 'value', c.bval))), '[]'::jsonb)
    into v_cand
    from cand c
   where c.t is not null
     and case c.kind
           when 'count' then c.t > 0 and (not c.per_match or c.t <= c.pp)
           when 'fixed' then true
           when 'avg' then c.t > 0
           when 'zero' then c.hist and coalesce(c.bval, 0) > 0
           when 'nonneg' then true
           when 'reduce' then c.t > 0
           when 'valor' then c.diff = case when c.t - c.cur <= (prm->'valor_gap'->>'facil')::numeric then 'facil'
                                           when c.t - c.cur <= (prm->'valor_gap'->>'media')::numeric then 'media'
                                           when c.t - c.cur <= (prm->'valor_gap'->>'dificil')::numeric then 'dificil'
                                           else 'legendaria' end
         end;

  for v_pid in select distinct (e->>'player_id')::uuid from jsonb_array_elements(v_cand) e loop
    v_used := '{}';
    for v_i in 1..4 loop
      v_d := v_diffs[v_i];
      select count(*) into v_n from jsonb_to_recordset(v_cand) k(player_id uuid, family text, diff text, commit_only boolean)
       where k.player_id = v_pid and k.diff = v_d and not k.commit_only and k.family <> all(v_used);
      continue when v_n = 0;
      select k.* into v_c
        from jsonb_to_recordset(v_cand) k(player_id uuid, key text, family text, diff text, commit_only boolean, params jsonb, baseline jsonb)
       where k.player_id = v_pid and k.diff = v_d and not k.commit_only and k.family <> all(v_used)
       order by k.key offset floor(public.goal_hash(p_season, v_pid, 'slot' || v_i) * v_n)::int limit 1;
      insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, baseline, status)
      values (p_season, v_pid, v_i, v_c.key, v_d, v_c.params, v_c.baseline, 'active')
      on conflict do nothing;
      v_used := v_used || v_c.family;
    end loop;
    v_opts := '[]'::jsonb;
    foreach v_d in array array['media', 'dificil', 'legendaria'] loop
      select count(*) into v_n from jsonb_to_recordset(v_cand) k(player_id uuid, family text, diff text)
       where k.player_id = v_pid and k.diff = v_d and k.family <> all(v_used);
      continue when v_n = 0;
      select k.* into v_c
        from jsonb_to_recordset(v_cand) k(player_id uuid, key text, family text, diff text, params jsonb, baseline jsonb)
       where k.player_id = v_pid and k.diff = v_d and k.family <> all(v_used)
       order by k.key offset floor(public.goal_hash(p_season, v_pid, 'commit' || v_d) * v_n)::int limit 1;
      v_opts := v_opts || jsonb_build_array(jsonb_build_object('key', v_c.key, 'difficulty', v_d,
                                                               'params', v_c.params, 'baseline', v_c.baseline));
      v_used := v_used || v_c.family;
    end loop;
    if jsonb_array_length(v_opts) > 0 then
      insert into public.season_goals (season_id, player_id, slot, params, status)
      values (p_season, v_pid, 5, jsonb_build_object('options', v_opts), 'offered')
      on conflict do nothing;
    end if;
  end loop;
end $$;
revoke execute on function public.goal_materialize(int) from public, anon, authenticated;

-- 7. trophy_status_v2 (0087, copia íntegra): mercado solo de la temporada actual.
create or replace function public.trophy_status_v2(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with sr as materialized (
    select * from public.stat_rows()
  ), la as materialized (
    -- Mercado: market_ledger(null) UNA sola vez (todos los jugadores, incluidos pendientes).
    -- 0109: solo la temporada actual (sin falsos Lehman/Bitcoin/Todo a cien al reiniciar a 100).
    select l.* from public.market_ledger(null) l, (select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(current_date)) cs where l.played_on >= cs.lo and l.played_on < cs.hi
  ), led as (
    -- Filas propias en orden canónico.
    select l.value_after, row_number() over (order by l.played_on, l.jornada nulls last, l.match_id) n
      from la l where l.player_id = p_player
  ), gm as (
    -- Partidos de la temporada en orden canónico; lineup = hay alguien que jugó.
    select m.id, m.goals_for, m.goals_against,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id) rn,
           exists (select 1 from public.attendance a where a.match_id = m.id and a.role = 'played') lineup,
           exists (select 1 from public.attendance a where a.match_id = m.id and a.starter) has_starters
      from public.matches m where m.published and m.finished
  ), rep as (
    -- Informes propios en partidos publicados y terminados.
    select r.* from public.match_reports r join gm on gm.id = r.match_id where r.player_id = p_player
  ), pm as (
    -- Partidos jugados por el jugador, en orden, con informe (0 si falta) y premios de stat_rows.
    select gm.id match_id, gm.rn, gm.goals_against, gm.has_starters, a.goalkeeper, a.starter,
           row_number() over (order by gm.rn) prn,
           coalesce(rep.goals, 0) goals, coalesce(rep.assists, 0) assists, coalesce(rep.own_goals, 0) own_goals,
           coalesce(rep.yellow_cards, 0) yellows, coalesce(rep.red_card, false) red,
           coalesce(rep.goals_conceded, 0) conceded,
           coalesce(s.mvp, false) mvp, coalesce(s.vaya_dia, false) vaya_dia
      from gm join public.attendance a on a.match_id = gm.id and a.player_id = p_player and a.role = 'played'
      left join rep on rep.match_id = gm.id
      left join sr s on s.match_id = gm.id and s.target_id = p_player
  ), pm_run as (
    -- Racha que acaba en cada partido jugado para cada condición.
    select pm.*,
           pm.prn - coalesce(max(pm.prn) filter (where pm.goals = 0) over w, 0) run_goal,
           pm.prn - coalesce(max(pm.prn) filter (where pm.assists = 0) over w, 0) run_assist,
           pm.prn - coalesce(max(pm.prn) filter (where pm.goals = 0 or pm.assists = 0) over w, 0) run_both,
           pm.prn - coalesce(max(pm.prn) filter (where pm.goals > 0) over w, 0) run_dry,
           pm.prn - coalesce(max(pm.prn) filter (where pm.yellows > 0 or pm.red) over w, 0) run_clean,
           pm.prn - coalesce(max(pm.prn) filter (where not (pm.goalkeeper and pm.goals_against = 0)) over w, 0) run_gk0
      from pm window w as (order by pm.prn rows unbounded preceding)
  ), bench as (
    -- Eterno suplente: solo partidos jugados con alineación de titulares.
    select q.n - coalesce(max(q.n) filter (where q.starter) over (order by q.n rows unbounded preceding), 0) run
      from (select pm.starter, row_number() over (order by pm.prn) n from pm where pm.has_starters) q
  ), seq as (
    -- Asistencia: partidos con alineación desde el primero que jugó; faltar = no jugar.
    select q.*, q.n - coalesce(max(q.n) filter (where not q.played) over w, 0) run_play,
           q.n - coalesce(max(q.n) filter (where q.played) over w, 0) run_miss
      from (select gm.rn, pm.match_id is not null played, row_number() over (order by gm.rn) n
              from gm left join pm on pm.match_id = gm.id
             where gm.lineup and gm.rn >= (select min(pm.rn) from pm)) q
    window w as (order by q.n rows unbounded preceding)
  ), spec as (
    -- Espectador (attended) en partidos de la temporada.
    select gm.rn from gm join public.match_signups ms on ms.match_id = gm.id and ms.player_id = p_player
     where ms.signup_role = 'spectator' and ms.status = 'attended'
  ), grada as (
    -- Racha como espectador que acaba en cada partido global.
    select gm.rn, gm.rn - coalesce(max(gm.rn) filter (where spec.rn is null) over (order by gm.rn rows unbounded preceding), 0) run
      from gm left join spec on spec.rn = gm.rn
  ), tot as (
    select coalesce(sum(goals), 0) goals, coalesce(sum(assists), 0) assists,
           coalesce(sum(yellow_cards), 0) yellows, coalesce(sum(yellow_talk), 0) talk
      from rep
  ), perf as (
    select coalesce(bool_or(goals >= 3), false) hat, coalesce(bool_or(goals >= 5), false) manita,
           coalesce(bool_or(assists >= 3), false) cartero,
           coalesce(max(run_goal), 0) run_goal, coalesce(max(run_assist), 0) run_assist,
           coalesce(max(run_both), 0) run_both, coalesce(max(run_dry), 0) run_dry,
           coalesce(max(run_clean), 0) run_clean, coalesce(max(run_gk0), 0) run_gk0,
           coalesce(bool_or(goals >= 1 and vaya_dia), false) paquete,
           coalesce(bool_or(goals >= 1 and own_goals >= 1), false) doble,
           coalesce(bool_or(goals >= 3 and mvp), false) mesias,
           coalesce(bool_or(goalkeeper and conceded >= 10), false) cajero,
           coalesce(bool_or(goalkeeper and conceded >= 7), false) siete,
           coalesce(bool_or(goalkeeper and goals >= 1 and conceded >= 5), false) neuer,
           coalesce(bool_or(goalkeeper and goals_against = 0 and mvp), false) iker,
           coalesce(bool_or(red and vaya_dia), false) servicio,
           count(*) played
      from pm_run
  ), att as (
    select coalesce(max(run_play), 0) run_play, coalesce(max(run_miss), 0) run_miss,
           coalesce(bool_or(prev_miss >= 5 and played), false) prodigo,
           (select count(*) from gm where gm.lineup) lineups,
           (select count(*) from spec) spectator,
           (select coalesce(max(run), 0) from bench) run_bench,
           exists (select 1 from pm join grada g on g.rn = pm.rn - 1 where pm.vaya_dia and g.run >= 3) grada
      from (select seq.*, lag(seq.run_miss) over (order by seq.n) prev_miss from seq) s
  ), dtm as (
    -- Entrenador: partidos de la temporada dirigidos por p_player (matches.coach_player_id), en orden.
    -- grp = derrotas acumuladas: un "tramo" de Ancelotti es la racha de partidos dirigidos entre dos
    -- derrotas (los empates no la cortan).
    select q.*, q.n - coalesce(max(q.n) filter (where not q.loss) over w, 0) run_loss,
           count(*) filter (where q.loss) over w grp
      from (select gm.id, gm.goals_for - gm.goals_against diff, gm.goals_against > gm.goals_for loss,
                   row_number() over (order by gm.rn) n
              from gm join public.matches m on m.id = gm.id where m.coach_player_id = p_player) q
    window w as (order by q.n rows unbounded preceding)
  ), dt as (
    -- Medias de stat_rows (solo jugadores, k >= 3, votación cerrada); vestuario/maletas exigen >= 3 filas
    -- y TODAS las medias del partido > 7 (< 5).
    select count(*) filter (where diff = 1) >= 3 cholo,
           coalesce((select max(w) from (select count(*) filter (where d.diff > 0) w from dtm d where not d.loss group by d.grp) g), 0) >= 5 ancelotti,
           coalesce(max(run_loss), 0) >= 5 neville,
           coalesce(bool_or(diff <= -5), false) experimento,
           coalesce(bool_or(diff >= 5), false) mano,
           coalesce(bool_or(diff > 0 and s.n >= 3 and s.all_hi), false) vestuario,
           coalesce(bool_or(diff < 0 and s.n >= 3 and s.all_lo), false) maletas
      from dtm left join lateral (select count(*) n, bool_and(sr.avg_score > 7) all_hi, bool_and(sr.avg_score < 5) all_lo
                                    from sr where sr.match_id = dtm.id) s on true
  ), dtp as (
    -- Como jugador, agrupado por el DT del partido (sin DT no cuenta). Suplente = jugó y no fue titular,
    -- solo en partidos con alineación de titulares.
    select coalesce(bool_or(c.starts >= 5), false) enchufado, coalesce(bool_or(c.bench >= 3), false) veto
      from (select count(*) filter (where pm.starter) starts, count(*) filter (where pm.has_starters and not pm.starter) bench
              from pm join public.matches m on m.id = pm.match_id
             where m.coach_player_id is not null group by m.coach_player_id) c
  ), xi as (
    -- Amiguismo: mismo conjunto exacto de 7 titulares (ordenado por player_id) en >= 3 partidos de p_player como DT.
    select coalesce(max(c), 0) >= 3 amiguismo
      from (select count(*) c from (
              select array_agg(a.player_id order by a.player_id) s
                from dtm join public.attendance a on a.match_id = dtm.id and a.starter
               group by dtm.id having count(*) = 7) x group by x.s) y
  ), sp as (
    -- Filas de stat_rows del jugador (k >= 3, votación cerrada) en orden canónico.
    select s.match_id, s.avg_score, s.mvp, s.vaya_dia, s.pos_badges, s.neg_badges, row_number() over (order by gm.rn) n
      from sr s join gm on gm.id = s.match_id where s.target_id = p_player
  ), rt as materialized (
    -- Única lectura de ratings: notas crudas (sin filtro 0084) y chapas recibidas en partidos de sp.
    select r.match_id, r.score, r.badges
      from sp join public.ratings r on r.match_id = sp.match_id and r.target_id = p_player and r.kind = 'player'
  ), rm as (
    select match_id, min(score) lo, max(score) hi, bool_or(score < 0) neg from rt group by match_id
  ), bc as (
    -- Recuento por partido y chapa.
    select rt.match_id, b.key, b.kind, count(*) n
      from rt cross join unnest(rt.badges) k join public.badges b on b.key = k group by rt.match_id, b.key, b.kind
  ), spw as (
    select sp.*, lead(sp.mvp) over w nmvp, lead(sp.vaya_dia) over w nvd, lead(sp.avg_score) over w navg,
           count(*) filter (where sp.avg_score < 5) over (order by sp.n rows between 3 preceding and 1 preceding) low3,
           coalesce(sp.avg_score < lag(sp.avg_score) over w, false) drop_
      from sp window w as (order by sp.n)
  ), vot as (
    select coalesce(bool_or(rm.lo = 10), false) pueblo, coalesce(bool_or(rm.hi < 5), false) non_grata,
           coalesce(bool_or(rm.hi = 10 and rm.neg), false) incomprendido,
           (select coalesce(bool_or((mvp and nvd) or (vaya_dia and nmvp)), false) from spw) montana,
           (select coalesce(bool_or(mvp and low3 = 3), false) from spw) flor,
           (select coalesce(max(n - mx), 0) >= 4 from (select n, coalesce(max(n) filter (where not drop_) over (order by n rows unbounded preceding), 0) mx from spw) d) guatemala,
           (select coalesce(bool_or(avg_score < 3 and navg > 8), false) from spw) resucitado
      from rm
  ), chp as (
    select (select coalesce(max(c), 0) from (select count(*) c from bc group by match_id) x) >= 5 arbol,
           (select coalesce(bool_or(pos_badges >= 3 and neg_badges >= 3), false) from sp) jekyll,
           coalesce(bool_or(key = 'desaparecido' and n >= 5), false) expediente,
           coalesce(sum(n) filter (where key = 'pulmon'), 0) pulmon, coalesce(sum(n) filter (where key = 'turra'), 0) turra,
           coalesce(sum(n) filter (where key = 'inofensivo'), 0) inofensivo, coalesce(sum(n) filter (where key = 'dos_zurdos'), 0) zurdos,
           coalesce(sum(n) filter (where key = 'muro'), 0) muro, coalesce(sum(n) filter (where key = 'animador'), 0) animador,
           count(distinct key) = (select count(*) from public.badges) panini,
           count(distinct key) filter (where kind = 'negative') = (select count(*) from public.badges where kind = 'negative') calvario,
           count(distinct key) filter (where kind = 'positive') = (select count(*) from public.badges where kind = 'positive') perfecto,
           (select coalesce(sum(neg_badges), 0) from sp) >= 100 desgracias,
           (select coalesce(sum(pos_badges), 0) from sp) >= 100 mimado,
           -- Misma chapa negativa en 5 filas consecutivas de sp (islas por chapa).
           (select coalesce(max(c), 0) >= 5 from (select count(*) c from (
              select bc.key, sp.n - row_number() over (partition by bc.key order by sp.n) g
                from bc join sp on sp.match_id = bc.match_id where bc.kind = 'negative') i group by i.key, i.g) y) sospechoso
      from bc
  ), mkt as (
    -- d5 = value_after(i) - value_after(i-5) (100 si i-5 no existe): cambio neto en las 5 filas i-4..i.
    -- Solo cuenta con >= 5 filas (n >= 5). lo_prev = mínimo de las filas anteriores (Todo a cien).
    select coalesce(max(value_after), 100) mx, coalesce(min(value_after), 100) mn,
           coalesce(bool_or(value_after = 0), false) zero, coalesce(bool_or(value_after = 27), false) c27,
           coalesce(bool_or(value_after >= 100 and lo_prev < 50), false) cien,
           coalesce(bool_or(n >= 5 and d5 >= 25), false) bitcoin, coalesce(bool_or(n >= 5 and d5 <= -25), false) lehman
      from (select led.*, min(value_after) over (order by n rows between unbounded preceding and 1 preceding) lo_prev,
                   value_after - coalesce(lag(value_after, 5) over (order by n), 100) d5 from led) x
  ), fin as (
    -- Valor final de la temporada de los jugadores activos con cuenta (sin filas = 100); solo con season_over().
    select p.id, coalesce(f.value_after, 100) v
      from public.players p
      left join (select distinct on (l.player_id) l.player_id, l.value_after from la l
                  order by l.player_id, l.played_on desc, l.jornada desc nulls first, l.match_id desc) f on f.player_id = p.id
     where p.active and p.user_id is not null and public.season_over()
  ), rich as (
    select coalesce((select v >= (select max(v) from fin) from fin where id = p_player), false) top,
           coalesce((select v <= (select min(v) from fin) from fin where id = p_player), false) bottom
  ), ma as (
    -- Asistencias contadas (informe visible) entre p_player y otros en partidos de la temporada.
    select a.match_id, a.assister_id, a.scorer_id, a.counted
      from public.match_assists a join gm on gm.id = a.match_id
     where a.counted > 0 and (a.assister_id = p_player or a.scorer_id = p_player)
  ), sec as (
    select (select coalesce(bool_or(avg_score = 6.66), false) from sp) diablo,
           (select coalesce(bool_or(n2 >= 3), false) from (select count(*) filter (where score = -2) n2 from rt group by match_id) b) bestia,
           (select count(*) >= 7 and coalesce(sum(goals + assists) filter (where prn <= 7), 0) = 0 from pm) bond,
           (select coalesce(bool_or(mvp and avg_score = 10), false) from sp) neo,
           (select coalesce(bool_or(vaya_dia and avg_score < 0), false) from sp) innombrable,
           (select bool_or(s.mvp) and bool_or(s.dandy) and bool_or(s.vaya_dia)
                   and count(distinct s.match_id) filter (where s.mvp or s.dandy) >= 2
              from sr s where s.target_id = p_player and s.match_id in (select id from gm)) multiverso,
           (select coalesce(bool_or(goals >= 1 and assists >= 1 and red), false) from pm) trinidad,
           exists (select 1 from ma a join ma b on b.match_id = a.match_id and b.assister_id = a.scorer_id and b.scorer_id = a.assister_id
                    where a.assister_id = p_player) circulo,
           exists (select 1 from ma a where a.assister_id = p_player group by a.scorer_id
                    having sum(a.counted) >= 3
                       and not exists (select 1 from ma b where b.assister_id = a.scorer_id and b.scorer_id = p_player)) amor,
           (select coalesce(bool_or(avg_score = lag1 and avg_score = lag2), false)
              from (select avg_score, lag(avg_score) over (order by n) lag1, lag(avg_score, 2) over (order by n) lag2 from sp) e) plano
  )
  select t.key, coalesce(v.ok, false)
    from public.trophies t
    left join (select v.k, v.ok from perf, tot, att, dt, dtp, xi, vot, chp, mkt, rich, sec, lateral (values
      -- Rendimiento
      ('hat_trick', perf.hat), ('la_manita', perf.manita), ('el_cartero', perf.cartero),
      ('cristiano_ronaldo', perf.run_goal >= 5), ('mesut_ozil', perf.run_assist >= 5),
      ('hombre_orquesta', perf.run_both >= 3), ('paquete_con_suerte', perf.paquete),
      ('doble_personalidad', perf.doble), ('el_mesias', perf.mesias),
      ('se_busca_delantero', perf.run_dry >= 10),
      ('el_balon_es_mio', tot.goals >= 10 and tot.assists = 0),
      ('ong_futbolistica', tot.assists >= 10 and tot.goals = 0),
      -- Asistencia
      ('funcionario_futbol', att.run_play >= 10), ('socio_fundador', att.run_play >= 20),
      ('matrimonio_perfecto', public.season_over() and att.lineups > 0 and perf.played = att.lineups),
      ('jugador_de_temporada', att.run_miss >= 3), ('hijo_prodigo', att.prodigo),
      ('turista_deportivo', att.spectator >= 5 and att.spectator > perf.played),
      ('mejor_desde_grada', att.grada), ('eterno_suplente', att.run_bench >= 5),
      -- Porteros y disciplina
      ('casillas', perf.run_gk0 >= 3), ('cajero_automatico', perf.cajero), ('el_7_1', perf.siete),
      ('neuer_mercadillo', perf.neuer), ('san_iker', perf.iker),
      ('pepe', tot.yellows >= 5), ('coleccionista_cromos', tot.yellows >= 10),
      ('el_abogado', tot.talk >= 3), ('ciudadano_ejemplar', perf.run_clean >= 15),
      ('servicio_comunitario', perf.servicio),
      -- Entrenador
      ('el_cholo', dt.cholo), ('ancelotti', dt.ancelotti), ('gary_neville', dt.neville),
      ('el_experimento', dt.experimento), ('mano_de_dios', dt.mano),
      ('vestuario_contigo', dt.vestuario), ('haz_las_maletas', dt.maletas),
      ('el_enchufado', dtp.enchufado), ('veto_presidencial', dtp.veto),
      ('amiguismo_institucional', xi.amiguismo),
      -- Votaciones
      ('el_pueblo_ha_hablado', vot.pueblo), ('persona_non_grata', vot.non_grata),
      ('el_incomprendido', vot.incomprendido), ('montana_rusa', vot.montana),
      ('flor_de_un_dia', vot.flor), ('guatemala_guatepeor', vot.guatemala), ('el_resucitado', vot.resucitado),
      -- Chapas
      ('arbol_de_navidad', chp.arbol), ('jekyll_hyde', chp.jekyll), ('expediente_x', chp.expediente),
      ('forrest_gump', chp.pulmon >= 30), ('el_encantador_de_serpientes', chp.turra >= 30),
      ('el_espantapajaros', chp.inofensivo >= 30), ('pinocho', chp.zurdos >= 30),
      ('muralla_china', chp.muro >= 30), ('payaso_de_la_clase', chp.animador >= 30),
      ('album_panini', chp.panini), ('el_calvario', chp.calvario), ('el_nino_perfecto', chp.perfecto),
      ('sospechoso_habitual', chp.sospechoso), ('coleccionista_desgracias', chp.desgracias),
      ('nino_mimado', chp.mimado),
      -- Mercado
      ('nuevo_messi', mkt.mx >= 150), ('clausula_antijeques', mkt.mx >= 200), ('fichaje_del_siglo', mkt.mx >= 250),
      ('black_friday', mkt.mn < 50), ('producto_descatalogado', mkt.mn < 25), ('wallapop', mkt.mn < 10),
      ('activo_toxico', mkt.zero), ('todo_a_cien', mkt.cien), ('el_bitcoin', mkt.bitcoin), ('lehman_brothers', mkt.lehman),
      ('florentino_perez', rich.top), ('la_gran_estafa', rich.bottom),
      -- Secretos
      ('club_27', mkt.c27), ('seis_seis_seis', sec.diablo), ('numero_bestia', sec.bestia), ('james_bond', sec.bond),
      ('neo', sec.neo), ('el_innombrable', sec.innombrable), ('el_multiverso', coalesce(sec.multiverso, false)),
      ('santisima_trinidad', sec.trinidad), ('circulo_de_la_vida', sec.circulo),
      ('amor_no_correspondido', sec.amor), ('encefalograma_plano', sec.plano)
    ) v(k, ok)) v on v.k = t.key
   where t.sort between 71 and 155
$$;
revoke all on function public.trophy_status_v2(uuid) from public, anon, authenticated;

-- 8/9. Clasificación y Wrapped de la temporada del año pedido (año natural del front; null = actual).
-- 'season' del Wrapped sigue saliendo de los años de sus partidos (etiqueta: diferido).
create or replace function public.season_rankings(p_year int)
returns table (player_id uuid, display_name text, avatar_path text, played bigint, rated bigint,
               avg_score numeric, mvp bigint, dandy bigint, vaya_dia bigint, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with sw as (
    select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(least(current_date, make_date(least(greatest(coalesce(p_year, 9999), 1), 9999), 12, 31)))
  ), s as (
    select r.* from public.stat_rows() r join sw on r.played_on >= sw.lo and r.played_on < sw.hi
  ), pl as (
    select a.player_id, count(*) n
      from public.attendance a join public.matches m on m.id = a.match_id
      join sw on m.played_on >= sw.lo and m.played_on < sw.hi
     where a.role = 'played' and m.published and not m.cancelled
     group by a.player_id
  )
  select p.id, p.display_name, p.avatar_path, coalesce(pl.n, 0),
         count(s.match_id), round(avg(s.avg_score), 2),
         count(*) filter (where s.mvp), count(*) filter (where s.dandy), count(*) filter (where s.vaya_dia),
         coalesce(sum(s.pos_badges), 0)::bigint, coalesce(sum(s.neg_badges), 0)::bigint
    from public.players p
    left join pl on pl.player_id = p.id
    left join s on s.target_id = p.id
   where public.is_member() and (pl.n is not null or s.match_id is not null)
   group by p.id, p.display_name, p.avatar_path, pl.n
   order by 6 desc nulls last, 2
$$;
create or replace function public.season_rankings_live(p_year int)
returns table (player_id uuid, display_name text, avatar_path text, played bigint, rated bigint,
               avg_score numeric, mvp bigint, dandy bigint, vaya_dia bigint, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with sw as (
    select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(least(current_date, make_date(least(greatest(coalesce(p_year, 9999), 1), 9999), 12, 31)))
  ), s as (
    select r.* from public.live_stat_rows() r join public.matches m on m.id = r.match_id
      join sw on m.played_on >= sw.lo and m.played_on < sw.hi
  ), pl as (
    select a.player_id, count(*) n
      from public.attendance a join public.matches m on m.id = a.match_id
      join sw on m.played_on >= sw.lo and m.played_on < sw.hi
     where a.role = 'played' and m.published and not m.cancelled
     group by a.player_id
  )
  select p.id, p.display_name, p.avatar_path, coalesce(pl.n, 0),
         count(s.match_id), round(avg(s.avg_score), 2),
         count(*) filter (where s.mvp), count(*) filter (where s.dandy), count(*) filter (where s.vaya_dia),
         coalesce(sum(s.pos_badges), 0)::bigint, coalesce(sum(s.neg_badges), 0)::bigint
    from public.players p
    left join pl on pl.player_id = p.id
    left join s on s.target_id = p.id
   where public.is_member() and (pl.n is not null or s.match_id is not null)
   group by p.id, p.display_name, p.avatar_path, pl.n
   order by 6 desc nulls last, 2
$$;
revoke execute on function public.season_rankings_live(int) from public, anon, authenticated;
grant execute on function public.season_rankings_live(int) to authenticated;

create or replace function public.season_wrapped(p_year int, p_player uuid default public.me()) returns jsonb
language sql stable security definer set search_path = '' as $$
  with sw as (
    select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(least(current_date, make_date(least(greatest(coalesce(p_year, 9999), 1), 9999), 12, 31)))
  ), s as (
    select * from public.stat_rows() where target_id = p_player and played_on >= (select lo from sw) and played_on < (select hi from sw)
  ), rk as (
    select r.player_id, rank() over (order by r.avg_score desc) pos
      from public.season_rankings(p_year) r where r.avg_score is not null
  ), bd as (
    select b.key, b.label, b.emoji, count(*) n
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
      cross join lateral unnest(r.badges) k
      join public.badges b on b.key = k
     group by b.key, b.label, b.emoji
     order by n desc, b.key
     limit 3
  ), mine as (
    select coalesce(p_player = public.me(), false) ok
  ), ym as (
    -- Partidos publicados y terminados de la temporada, en orden.
    select m.*, row_number() over (order by m.played_on, m.id) rn
      from public.matches m
     where m.published and m.finished and m.played_on >= (select lo from sw) and m.played_on < (select hi from sw)
  ), rep as (
    select coalesce(sum(r.goals), 0) goals, coalesce(sum(r.own_goals), 0) own_goals,
           coalesce(sum(r.yellow_cards), 0) yellows, count(*) filter (where r.red_card) reds,
           count(*) filter (where r.red_reason = 'hablar') red_hablar,
           count(*) filter (where r.red_reason = 'patada') red_patada,
           count(*) filter (where r.red_card and (r.red_reason is null or r.red_reason = 'otra')) red_otra,
           coalesce(sum(r.pen_committed), 0) pen_committed, coalesce(sum(r.pen_missed), 0) pen_missed,
           coalesce(sum(r.pen_scored), 0) pen_scored, coalesce(sum(r.pen_won), 0) pen_won,
           coalesce(sum(r.fk_goals), 0) fk_goals, coalesce(sum(r.bicycle_goals), 0) bicycle_goals,
           coalesce(sum(r.goals_conceded) filter (where a.goalkeeper), 0) conceded,
           count(*) filter (where a.goalkeeper) gk_matches
      from public.match_reports r
      join public.matches m on m.id = r.match_id and m.published and not m.cancelled and m.played_on >= (select lo from sw) and m.played_on < (select hi from sw)
      left join public.attendance a using (match_id, player_id)
     where r.player_id = p_player
  ), ast as (
    select coalesce(sum(ma.counted) filter (where ma.assister_id = p_player), 0) given,
           coalesce(sum(ma.counted) filter (where ma.scorer_id = p_player), 0) received
      from public.match_assists ma
      join public.matches m on m.id = ma.match_id and m.published and not m.cancelled and m.played_on >= (select lo from sw) and m.played_on < (select hi from sw)
     where p_player in (ma.assister_id, ma.scorer_id)
  ), att as (
    -- gaps-and-islands sobre el orden de partidos terminados.
    select ym.rn - row_number() over (order by ym.rn) grp
      from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player and a.role = 'played'
  ), win as (
    select ym.rn - row_number() over (order by ym.rn) grp from ym where ym.goals_for > ym.goals_against
  ), riv as (
    select opponent, count(*) pj, sum(goals_for) gf, sum(goals_against) gc,
           sum(goals_for - goals_against) dif
      from ym group by opponent
  ), agg as (
    -- Mismo criterio que trophy_status (GOAT / El elegido).
    select target_id, count(*) rated, avg(avg_score) a, count(*) filter (where mvp) mvps
      from public.stat_rows() where played_on >= (select lo from sw) and played_on < (select hi from sw) group by target_id
  ), goat as (
    select g.target_id from agg g where g.rated >= 5 and g.a = (select max(a) from agg where rated >= 5)
  ), elegido as (
    select g.target_id from agg g where g.mvps > 0 and g.mvps = (select max(mvps) from agg)
       and g.a = (select max(a) from agg where mvps = g.mvps)
  )
  select case when public.is_member() then jsonb_build_object(
    'year', p_year,
    'season', (select case when min(extract(year from played_on)) = max(extract(year from played_on))
                           then min(extract(year from played_on))::int::text
                           else min(extract(year from played_on))::int || '/' || lpad((max(extract(year from played_on))::int % 100)::text, 2, '0') end
                  from public.matches where published and not cancelled and played_on >= (select lo from sw) and played_on < (select hi from sw)),
    'display_name', (select display_name from public.players where id = p_player),
    'played', (select count(*) from public.attendance a join public.matches m on m.id = a.match_id
                where a.player_id = p_player and a.role = 'played' and m.published and not m.cancelled
                   and m.played_on >= (select lo from sw) and m.played_on < (select hi from sw)
                 ),
    'rated', (select count(*) from s),
    'avg_score', (select round(avg(avg_score), 2) from s),
    'best', (select jsonb_build_object('played_on', played_on, 'opponent', opponent, 'score', avg_score)
               from s order by avg_score desc, played_on limit 1),
    'worst', (select jsonb_build_object('played_on', played_on, 'opponent', opponent, 'score', avg_score)
                from s order by avg_score, played_on limit 1),
    'badges', (select coalesce(jsonb_agg(jsonb_build_object('key', key, 'label', label, 'emoji', emoji, 'n', n)), '[]') from bd),
    'awards', (select jsonb_build_object('mvp', count(*) filter (where mvp), 'dandy', count(*) filter (where dandy),
                                         'vaya_dia', count(*) filter (where vaya_dia)) from s),
    'rank', (select pos from rk where player_id = p_player),
    'ranked', (select count(*) from rk)
  ) || jsonb_build_object(
    'team_record', (select jsonb_build_object('pj', count(*),
                      'g', count(*) filter (where goals_for > goals_against),
                      'e', count(*) filter (where goals_for = goals_against),
                      'p', count(*) filter (where goals_for < goals_against),
                      'gf', coalesce(sum(goals_for), 0), 'gc', coalesce(sum(goals_against), 0)) from ym),
    'toughest_rival', (select case when count(*) > 0 then jsonb_build_object(
                         'worst', (select jsonb_build_object('opponent', opponent, 'pj', pj, 'gf', gf, 'gc', gc)
                                     from riv order by dif, gc desc, opponent limit 1),
                         'best', (select jsonb_build_object('opponent', opponent, 'pj', pj, 'gf', gf, 'gc', gc)
                                    from riv order by dif desc, gf desc, opponent limit 1)) end from riv),
    'season_awards', jsonb_build_object(
       'goat', (select jsonb_build_object('names', jsonb_agg(p.display_name order by p.display_name),
                                          'me', bool_or(p.id = p_player))
                  from goat g join public.players p on p.id = g.target_id having count(*) > 0),
       'elegido', (select jsonb_build_object('names', jsonb_agg(p.display_name order by p.display_name),
                                             'me', bool_or(p.id = p_player))
                     from elegido g join public.players p on p.id = g.target_id having count(*) > 0)),
    'best_streak', jsonb_build_object(
       'attendance', case when (select ok from mine) then
                       (select coalesce(max(n), 0) from (select count(*) n from att group by grp) q) end,
       'wins', (select coalesce(max(n), 0) from (select count(*) n from win group by grp) q)),
    'reports', case when (select ok from mine) then (select to_jsonb(rep) || jsonb_build_object(
                  'assists_given', ast.given, 'assists_received', ast.received) from rep, ast) end,
    'coach', case when (select ok from mine) then (select jsonb_build_object('pj', count(*),
                  'g', count(*) filter (where goals_for > goals_against),
                  'e', count(*) filter (where goals_for = goals_against),
                  'p', count(*) filter (where goals_for < goals_against))
                from ym where coach_player_id = p_player) end,
    'spectator', case when (select ok from mine) then (select count(*) from public.match_signups ms
                  join ym on ym.id = ms.match_id
                 where ms.player_id = p_player and ms.signup_role = 'spectator' and ms.status = 'attended') end,
    -- Solo el número, y solo de partidos con umbral cumplido (filas de stat_rows).
    'comments', case when (select ok from mine) then
                  (select count(*) from s join public.ratings r on r.match_id = s.match_id
                     and r.target_id = p_player and r.kind = 'player'
                   where nullif(btrim(r.comment), '') is not null) end,
    -- Trofeos desbloqueados desde el primer partido de la temporada (player_trophies, sin recalcular ni descripción).
    'trophies', case when (select ok from mine) then
                  (select coalesce(jsonb_agg(jsonb_build_object('key', t.key, 'label', t.label, 'emoji', t.emoji)
                                             order by t.sort, t.key), '[]')
                     from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
                    where pt.player_id = p_player
                      and pt.unlocked_at >= (select min(played_on) from public.matches where published and not cancelled and played_on >= (select lo from sw) and played_on < (select hi from sw))
                      and pt.unlocked_at < (select hi from sw)) end
  ) end
$$;
revoke execute on function public.season_wrapped(int, uuid) from public, anon, authenticated;
grant execute on function public.season_wrapped(int, uuid) to authenticated;

-- 10/11. Forma: la ventana de F no cruza temporadas (ord sigue global); player_form solo la temporada actual.
-- F tras cada partido: ventana de los últimos 5 jugados, pesos 35/25/20/12/8 renormalizados con 3-4; < 3 = null.
-- Devuelve también las columnas de perf_rows para que player_form no lo calcule dos veces.
create or replace function public.form_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, r numeric, f numeric,
               score numeric, n int, mvp boolean, dandy boolean, vaya boolean, pos bigint, neg bigint)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.form_params() p), pr as materialized (
    select p.*, w.id sid from public.perf_rows() p
      left join public.season_windows() w on p.played_on >= w.lo and p.played_on < w.hi)
  select x.player_id, x.match_id, x.played_on, x.jornada, x.ord, x.r,
         case when w.cnt >= (prm.p->>'min_matches')::int then w.s / w.sw end,
         x.score, x.n, x.mvp, x.dandy, x.vaya, x.pos, x.neg
    from pr x cross join prm
    cross join lateral (
      select count(*) cnt, sum(q.r * (prm.p->'weights'->>(x.ord - q.ord))::numeric) s,
             sum((prm.p->'weights'->>(x.ord - q.ord))::numeric) sw
        from pr q
       where q.player_id = x.player_id and q.sid is not distinct from x.sid and q.ord between x.ord - (prm.p->>'window')::int + 1 and x.ord) w
$$;
revoke execute on function public.form_series() from public, anon, authenticated;

create or replace function public.player_form(p_player uuid default null)
returns table (player_id uuid, form int, form_raw numeric, trend int, n int, rusty boolean,
               last_scores numeric[], habitual numeric, recent numeric, streaks jsonb)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.form_params() p),
  -- 0109: solo la temporada actual, ord renumerado desde 1.
  pr as materialized (
    select f.player_id, f.match_id, f.played_on, f.jornada,
           row_number() over (partition by f.player_id order by f.ord)::int ord,
           f.r, f.f, f.score, f.n, f.mvp, f.dandy, f.vaya, f.pos, f.neg
      from public.form_series() f, (select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(current_date)) cs
     where f.played_on >= cs.lo and f.played_on < cs.hi),
  fs as (select * from pr),
  tm as (
    select m.id from public.matches m
     where m.published and m.finished and not m.cancelled
     order by m.played_on desc, m.jornada desc nulls last, m.id desc
     limit (select (p->>'rusty_team_matches')::int from prm)
  ), pl as (
    select p.id from public.players p
     where public.is_member() and p.active and (p_player is null or p.id = p_player)
  ), pf as (
    select x.*, lag(x.score) over (partition by x.player_id order by x.ord) prev_score from pr x
  ), agg as (
    select pf.player_id, count(*)::int n,
           (array_agg(pf.score order by pf.ord desc))[1:5] last5,
           jsonb_build_object(
             'ge8', public.form_run(array_agg(pf.score >= 8 order by pf.ord desc)),
             'lt5', public.form_run(array_agg(pf.score < 5 order by pf.ord desc)),
             'ge6', public.form_run(array_agg(pf.score >= 6 order by pf.ord desc)),
             'mvp', public.form_run(array_agg(pf.mvp order by pf.ord desc)),
             'dandy', public.form_run(array_agg(pf.dandy order by pf.ord desc)),
             'vaya', public.form_run(array_agg(pf.vaya order by pf.ord desc)),
             'improving', public.form_run(array_agg(pf.score > pf.prev_score order by pf.ord desc)),
             'worsening', public.form_run(array_agg(pf.score < pf.prev_score order by pf.ord desc)),
             'noneg', public.form_run(array_agg(pf.neg = 0 order by pf.ord desc)),
             'pos_gt_neg', public.form_run(array_agg(pf.pos > pf.neg order by pf.ord desc)),
             'neg_gt_pos', public.form_run(array_agg(pf.neg > pf.pos order by pf.ord desc))) streaks
      from pf group by pf.player_id
  )
  select pl.id,
         round(cur.f)::int, cur.f,
         case when cur.f is not null and old.f is not null then round(cur.f)::int - round(old.f)::int end,
         coalesce(a.n, 0),
         coalesce(a.n, 0) >= 1 and (select count(*) from tm) = (select (p->>'rusty_team_matches')::int from prm)
           and not exists (select 1 from tm join public.attendance at on at.match_id = tm.id
                            where at.player_id = pl.id and at.role = 'played'),
         a.last5,
         case when coalesce(a.n, 0) >= (prm.p->>'window')::int + (prm.p->>'habitual_min')::int then
           (select avg(h.score) from pr h where h.player_id = pl.id and h.ord <= a.n - (prm.p->>'window')::int) end,
         (select avg(h.score) from pr h where h.player_id = pl.id and h.ord > a.n - (prm.p->>'window')::int),
         a.streaks
    from pl cross join prm
    left join agg a on a.player_id = pl.id
    left join fs cur on cur.player_id = pl.id and cur.ord = a.n
    left join fs old on old.player_id = pl.id and old.ord = a.n - (prm.p->>'trend_gap')::int
$$;
revoke execute on function public.player_form(uuid) from public, anon;
grant execute on function public.player_form(uuid) to authenticated;
