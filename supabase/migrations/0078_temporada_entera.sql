-- 0078: el Wrapped de temporada y la clasificación abarcan TODA la temporada (todos los partidos de
-- `matches`, que cruza 2026 -> 2027), no el año natural. Mismas firmas y grants: `p_year` se ignora
-- (se conserva por compatibilidad con el front y otros RPCs). Solo se quita el filtro por año; el
-- anonimato no cambia (stat_rows/live_stat_rows, k, votación cerrada). season_wrapped.trophies =
-- trofeos desbloqueados desde el primer partido de la temporada. Sin tocar: match_wrapped, trofeos anuales, jugador del mes y mercado
-- (el front ya llama market_values(null) = toda la temporada).

create or replace function public.season_rankings(p_year int)
returns table (player_id uuid, display_name text, avatar_path text, played bigint, rated bigint,
               avg_score numeric, mvp bigint, dandy bigint, vaya_dia bigint, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.stat_rows()
  ), pl as (
    select a.player_id, count(*) n
      from public.attendance a join public.matches m on m.id = a.match_id
     where a.role = 'played' and m.published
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
  with s as (
    select * from public.live_stat_rows()
  ), pl as (
    select a.player_id, count(*) n
      from public.attendance a join public.matches m on m.id = a.match_id
     where a.role = 'played' and m.published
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
  with s as (
    select * from public.stat_rows() where target_id = p_player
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
     where m.published and m.finished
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
      join public.matches m on m.id = r.match_id and m.published
      left join public.attendance a using (match_id, player_id)
     where r.player_id = p_player
  ), ast as (
    select coalesce(sum(ma.counted) filter (where ma.assister_id = p_player), 0) given,
           coalesce(sum(ma.counted) filter (where ma.scorer_id = p_player), 0) received
      from public.match_assists ma
      join public.matches m on m.id = ma.match_id and m.published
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
      from public.stat_rows() group by target_id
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
                  from public.matches where published),
    'display_name', (select display_name from public.players where id = p_player),
    'played', (select count(*) from public.attendance a join public.matches m on m.id = a.match_id
                where a.player_id = p_player and a.role = 'played' and m.published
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
                      and pt.unlocked_at >= (select min(played_on) from public.matches where published)) end
  ) end
$$;
revoke execute on function public.season_wrapped(int, uuid) from public, anon, authenticated;
grant execute on function public.season_wrapped(int, uuid) to authenticated;
