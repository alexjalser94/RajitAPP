-- RajitAPP 0126 (v1.0.26): Química v2. Sobre 0093 (última versión de las tres funciones), MISMAS fuentes públicas:
-- attendance, marcador, match_assists.counted, DT de match_signups y retos resueltos (challenge_results: importe efectivo,
-- 0124). Sigue sin leer ratings/award_votes/month_votes/ballots ni stat_rows.
-- * affinity_pairs() mantiene firma y valores (trofeos 0097/0103); el cálculo pasa a affinity_pairs_in(lo, hi).
-- * player_affinities / affinity_rankings admiten p_season (season_windows, 0098); null = todo el histórico.
-- * Conexiones: socio/cliente/desagradecido exigen >= 2 asistencias; los empates salen todos. Oliver y Benji exige
--   asistencias en los dos sentidos.
-- * Retos: bestia negra / víctima (>= 2), archienemigo (>= 3 disputados), tu ruina / tu cajero (>= 2 y balance != 0).
--   Solo cuentan 'win' y 'draw'; anulados y pendientes no.

create function public.affinity_pairs_in(p_lo date, p_hi date)
returns table (a uuid, b uuid, n int, assists int, idx int)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.affinity_params() p),
  ms as materialized (
    select m.id, m.goals_for > m.goals_against win,
           exists (select 1 from public.attendance x where x.match_id = m.id and x.starter) lineup
      from public.matches m where m.published and m.finished and not m.cancelled and m.played_on >= p_lo and m.played_on < p_hi
  ), pl as materialized (
    select a.player_id, a.match_id, a.starter, ms.win, ms.lineup
      from public.attendance a
      join ms on ms.id = a.match_id
      join public.players p on p.id = a.player_id and p.active and not p.pending
     where a.role = 'played'
  ), own as (select player_id, avg(win::int) wr from pl group by player_id
  ), co as (
    select x.player_id a, y.player_id b, count(*)::int n, avg(x.win::int) wt,
           count(*) filter (where x.lineup) ls, count(*) filter (where x.lineup and x.starter = y.starter) la
      from pl x join pl y on y.match_id = x.match_id and x.player_id < y.player_id
     group by 1, 2
  ), asg as (
    select least(ma.assister_id, ma.scorer_id) a, greatest(ma.assister_id, ma.scorer_id) b, sum(ma.counted)::int k
      from public.match_assists ma join ms on ms.id = ma.match_id
     group by 1, 2
  )
  select co.a, co.b, co.n, coalesce(asg.k, 0),
         (round(((prm.p->>'w_a')::numeric * least(100, 50 + 50 * coalesce(asg.k, 0) / (co.n * (prm.p->>'assist_cap')::numeric))
               + (prm.p->>'w_w')::numeric * least(100, greatest(0, 50 + 50 * (co.wt - (oa.wr + ob.wr) / 2)))
               + (prm.p->>'w_s')::numeric * case when co.ls > 0 then 100.0 * co.la / co.ls else 50 end)
               / (prm.p->>'round_to')::numeric) * (prm.p->>'round_to')::numeric)::int
    from co cross join prm
    join own oa on oa.player_id = co.a
    join own ob on ob.player_id = co.b
    left join asg on asg.a = co.a and asg.b = co.b
$$;
revoke execute on function public.affinity_pairs_in(date, date) from public, anon, authenticated;

create or replace function public.affinity_pairs()
returns table (a uuid, b uuid, n int, assists int, idx int)
language sql stable security definer set search_path = '' as $$
  select * from public.affinity_pairs_in('-infinity', 'infinity')
$$;
revoke execute on function public.affinity_pairs() from public, anon, authenticated;

drop function public.player_affinities(uuid);
drop function public.affinity_rankings();

-- {enough, relations: [{key, player_id}] (varias por clave si hay empate), pairs: [{player_id, index}]}. Sin cifras de origen.
create function public.player_affinities(p_player uuid, p_season smallint default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v jsonb;
  v_lo date := '-infinity';
  v_hi date := 'infinity';
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_season is not null then
    select w.lo, w.hi into v_lo, v_hi from public.season_windows() w where w.id = p_season;
    if not found then raise exception 'Temporada no válida.'; end if;
  end if;
  with prm as (select public.affinity_params() p),
  ok as materialized (select id from public.players where active and not pending),
  ms as materialized (select m.id, m.goals_for > m.goals_against win from public.matches m
                       where m.published and m.finished and not m.cancelled and m.played_on >= v_lo and m.played_on < v_hi),
  mine as (
    select case when ap.a = p_player then ap.b else ap.a end other, ap.idx
      from public.affinity_pairs_in(v_lo, v_hi) ap cross join prm
     where p_player in (ap.a, ap.b) and ap.n >= (prm.p->>'min_pairs')::int
  ), pl as materialized (
    select a.match_id, a.player_id, a.starter, ms.win
      from public.attendance a join ms on ms.id = a.match_id where a.role = 'played'
  ), luck as (  -- victorias juntos frente a la tasa propia de p_player
    select y.player_id other, avg(x.win::int) - (select avg(win::int) from pl where player_id = p_player) d
      from pl x join pl y on y.match_id = x.match_id and y.player_id <> x.player_id
      join ok on ok.id = y.player_id
     where x.player_id = p_player
     group by 1 having count(*) >= (select (p->>'min_luck')::int from prm)
  ), ga as (  -- asistencias dadas (>0) y recibidas con cada compañero
    select o other,
           sum(case when ma.assister_id = p_player then ma.counted else 0 end) given,
           sum(case when ma.scorer_id = p_player then ma.counted else 0 end) got
      from public.match_assists ma join ms on ms.id = ma.match_id
      cross join lateral (select case when ma.assister_id = p_player then ma.scorer_id else ma.assister_id end o) l
      join ok on ok.id = l.o
     where p_player in (ma.assister_id, ma.scorer_id)
     group by 1
  ), dt as (  -- tasa de titularidad de p_player con cada DT
    select s.player_id other, avg(x.starter::int) rate
      from pl x
      join public.match_signups s on s.match_id = x.match_id and s.signup_role = 'coach'
                                 and s.status in ('approved', 'attended') and s.player_id <> p_player
      join ok on ok.id = s.player_id
     where x.player_id = p_player
       and exists (select 1 from public.attendance z where z.match_id = x.match_id and z.starter)
     group by 1 having count(*) >= (select (p->>'min_coach')::int from prm)
  ), cr as (  -- una sola llamada a challenge_results (importe efectivo)
    select o.other, count(*) n,
           count(*) filter (where c.winner_id = p_player) won,
           count(*) filter (where c.winner_id = o.other) lost,
           coalesce(sum(case when c.winner_id = p_player then c.stake when c.winner_id = o.other then -c.stake end), 0) bal
      from public.challenge_results(null) c
      join ms on ms.id = c.match_id
      cross join lateral (select case when c.sender_id = p_player then c.receiver_id else c.sender_id end other) o
      join ok on ok.id = o.other
     where c.state in ('win', 'draw') and p_player in (c.sender_id, c.receiver_id)
     group by 1
  ), cand as (  -- candidatos de cada etiqueta con su criterio (mayor = mejor)
    select 'socio_favorito' k, other, got::numeric s from ga where got >= 2
    union all select 'cliente_habitual', other, given from ga where given >= 2
    union all select 'desagradecido', other, given from ga where given >= 2 and got = 0
    union all select 'oliver_benji', other, given + got from ga where given > 0 and got > 0
    union all select 'talisman', other, d from luck where d > 0
    union all select 'gafe', other, -d from luck where d < 0
    union all select 'padrino', other, rate from dt where rate > 0
    union all select 'entrenador_favorito', other, -rate from dt where rate < 1
    union all select 'bestia_negra', other, lost from cr where lost >= 2
    union all select 'victima_favorita', other, won from cr where won >= 2
    union all select 'archienemigo', other, n from cr where n >= 3
    union all select 'tu_ruina', other, -bal from cr where n >= 2 and bal < 0
    union all select 'tu_cajero', other, bal from cr where n >= 2 and bal > 0
  ), rel as (
    select k, other from (select k, other, rank() over (partition by k order by s desc) r from cand) t where r = 1
    union all (select 'hermano', other from mine where idx > 50 order by idx desc, other limit 1)
    union all (select 'enemigo_intimo', other from mine where idx < 50 order by idx, other limit 1)
  )
  select jsonb_build_object(
           'enough', exists (select 1 from mine),
           'relations', coalesce((select jsonb_agg(jsonb_build_object('key', k, 'player_id', other) order by k, other) from rel), '[]'),
           'pairs', coalesce((select jsonb_agg(jsonb_build_object('player_id', other, 'index', idx) order by idx desc, other)
                                from mine), '[]'))
    into v;
  return v;
end $$;
revoke execute on function public.player_affinities(uuid, smallint) from public, anon;
grant execute on function public.player_affinities(uuid, smallint) to authenticated;

-- Rankings y mapa: parejas evaluables con índice redondeado; listas ordenadas sin sumas ni conteos.
create function public.affinity_rankings(p_season smallint default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v jsonb;
  v_lo date := '-infinity';
  v_hi date := 'infinity';
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_season is not null then
    select w.lo, w.hi into v_lo, v_hi from public.season_windows() w where w.id = p_season;
    if not found then raise exception 'Temporada no válida.'; end if;
  end if;
  with prm as (select public.affinity_params() p),
  ok as materialized (select id from public.players where active and not pending),
  ms as materialized (select m.id from public.matches m
                       where m.published and m.finished and not m.cancelled and m.played_on >= v_lo and m.played_on < v_hi),
  ap as materialized (select x.* from public.affinity_pairs_in(v_lo, v_hi) x cross join prm
                       where x.n >= (prm.p->>'min_pairs')::int),
  per as (
    select a pid, idx from ap union all select b, idx from ap
  ), avgp as (  -- queridos/menos (§10): >= 5 parejas evaluables y cubierto el 50 % de los compañeros activos
    select pid, avg(idx) m from per group by pid
    having count(*) >= 5 and 2 * count(*) >= (select count(*) - 1 from ok)
  ), mutual as (  -- asistencias en los dos sentidos
    select ap.a, ap.b, sum(ma.counted) k
      from ap join public.match_assists ma on least(ma.assister_id, ma.scorer_id) = ap.a
                                         and greatest(ma.assister_id, ma.scorer_id) = ap.b
      join ms on ms.id = ma.match_id
     group by 1, 2
    having bool_or(ma.counted > 0 and ma.assister_id = ap.a) and bool_or(ma.counted > 0 and ma.assister_id = ap.b)
  ), dt as (
    select x.player_id, s.player_id coach_id, avg(x.starter::int) rate, count(*) n
      from public.attendance x
      join ms on ms.id = x.match_id
      join public.match_signups s on s.match_id = x.match_id and s.signup_role = 'coach'
                                 and s.status in ('approved', 'attended') and s.player_id <> x.player_id
      join ok p on p.id = x.player_id
      join ok c on c.id = s.player_id
     where x.role = 'played' and exists (select 1 from public.attendance z where z.match_id = x.match_id and z.starter)
     group by 1, 2 having count(*) >= (select (p->>'min_coach')::int from prm)
  ), duel as (  -- una sola llamada a challenge_results
    select least(c.sender_id, c.receiver_id) a, greatest(c.sender_id, c.receiver_id) b, count(*) n
      from public.challenge_results(null) c
      join ms on ms.id = c.match_id
      join ok s on s.id = c.sender_id
      join ok r on r.id = c.receiver_id
     where c.state in ('win', 'draw')
     group by 1, 2 having count(*) >= 3
  )
  select jsonb_build_object(
    'pairs', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b, 'index', idx) order by idx desc, a, b) from ap), '[]'),
    'inseparables', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from ap where idx > 50 order by idx desc, a, b limit 5) t), '[]'),
    'oliver_benji', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from mutual order by k desc, a, b limit 5) t), '[]'),
    'archienemigos', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from duel order by n desc, a, b limit 5) t), '[]'),
    'enchufados', coalesce((select jsonb_agg(jsonb_build_object('player_id', player_id, 'coach_id', coach_id)) from
                     (select player_id, coach_id from dt where rate > 0 order by rate desc, n desc, player_id, coach_id limit 5) t), '[]'),
    'mas_queridos', coalesce((select jsonb_agg(pid) from (select pid from avgp order by m desc, pid limit 5) t), '[]'),
    'menos_queridos', coalesce((select jsonb_agg(pid) from (select pid from avgp order by m, pid limit 5) t), '[]'))
  into v;
  return v;
end $$;
revoke execute on function public.affinity_rankings(smallint) from public, anon;
grant execute on function public.affinity_rankings(smallint) to authenticated;
