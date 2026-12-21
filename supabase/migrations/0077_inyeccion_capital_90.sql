-- 0077 (decidido por el dueño): inyección de capital de +90 €. Todos los jugadores (con o sin partidos,
-- cuentas y pendientes, también los nuevos) parten de 100 € en vez de 10 €. Movimientos y suelo 0 sin
-- cambios; el histórico incluye la base nueva. Solo cambia la base en market_ledger, market_values y
-- match_wrapped (delta del primer partido). market_status (umbrales) no cambia.
-- Acumula en orden cronológico desde 100 € con suelo en 0.
create or replace function public.market_ledger(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, value_after numeric, avg_score numeric)
language plpgsql stable security definer set search_path = '' as $$
declare
  v record;
  v_prev uuid;
  v_val numeric(10,2);
begin
  for v in select * from public.market_moves(p_year) mm
           order by mm.player_id, mm.played_on, mm.jornada nulls last, mm.match_id loop
    if v_prev is distinct from v.player_id then v_val := 100; v_prev := v.player_id; end if;
    v_val := greatest(0, v_val + v.delta);
    player_id := v.player_id; match_id := v.match_id; jornada := v.jornada; played_on := v.played_on;
    delta := v.delta; value_after := v_val; avg_score := v.avg_score;
    return next;
  end loop;
end $$;
revoke execute on function public.market_ledger(int) from public, anon, authenticated;

create or replace function public.market_values(p_year int default null)
returns table (player_id uuid, value numeric, prev_value numeric, delta_last numeric, pct_last numeric,
               trend text, trend_matches int, accel text, status text, form_avg numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
  with l0 as (
    select l.player_id, l.value_after,
           l.value_after - coalesce(lag(l.value_after) over w, 100) as d,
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
