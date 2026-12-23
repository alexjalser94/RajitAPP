-- 0093 Afinidades (opción A, decidida por el dueño): mapa social DERIVADO (no se guarda) SOLO de datos ya públicos.
-- * Fuentes: attendance (played/starter), marcador de partidos publicados, terminados y NO cancelados, match_assists.counted,
--   match_signups coach approved/attended (DT, como match_signup_roster) y challenge_results (retos aceptados con resultado).
--   Jamás lee ratings/award_votes/month_votes/ballots ni stat_rows: sin notas, chapas ni votos cruzados, sin excepción de autor.
-- * En vivo (sin instantáneas ni ventanas), temporada única (0078: todos los partidos). Solo jugadores activos y no pendientes.
--   Ausencia/espectador/DT sin jugar no generan coincidencia (no restan).
-- * Índice simétrico 0-100 (50 neutro) por pareja i<j con >= min_pairs partidos jugados juntos:
--   0,50 A (asistencias mutuas por partido, 50 sin asistencias, techo assist_cap) + 0,30 W (50 + 50(victorias juntos
--   - media de sus tasas propias)) + 0,20 S (% de partidos con alineación en que ambos tenían el mismo rol titular/suplente;
--   50 sin alineación). Publicado redondeado a múltiplos de round_to. Constantes en affinity_params() (a calibrar).
-- * Internas sin grant: affinity_params, affinity_pairs. RPC a miembros: player_affinities, affinity_rankings
--   (solo ids, etiquetas e índice redondeado; nunca conteos de origen). Etiquetas/bandas en lib/affinity.ts.

create function public.affinity_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"w_a":0.50,"w_w":0.30,"w_s":0.20,"assist_cap":1.0,"min_pairs":5,"min_coach":3,
           "min_luck":5,"round_to":5}'::jsonb
$$;
revoke execute on function public.affinity_params() from public, anon, authenticated;

-- Parejas a<b con n partidos jugados juntos (todas, también < min_pairs: el filtro lo aplican las RPC).
create function public.affinity_pairs()
returns table (a uuid, b uuid, n int, assists int, idx int)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.affinity_params() p),
  ms as materialized (
    select m.id, m.goals_for > m.goals_against win,
           exists (select 1 from public.attendance x where x.match_id = m.id and x.starter) lineup
      from public.matches m where m.published and m.finished and not m.cancelled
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
revoke execute on function public.affinity_pairs() from public, anon, authenticated;

-- Relaciones de un jugador: {enough, relations: [{key, player_id}], pairs: [{player_id, index}]}. Sin cifras de origen.
create function public.player_affinities(p_player uuid)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  with prm as (select public.affinity_params() p),
  ok as materialized (select id from public.players where active and not pending),
  ms as materialized (select m.id, m.goals_for > m.goals_against win
                        from public.matches m where m.published and m.finished and not m.cancelled),
  ap as materialized (select * from public.affinity_pairs()),
  mine as (
    select case when ap.a = p_player then ap.b else ap.a end other, ap.n, ap.idx
      from ap cross join prm where p_player in (ap.a, ap.b) and ap.n >= (prm.p->>'min_pairs')::int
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
  ), cr as (
    select case when c.winner_id = p_player then 'victima_favorita' else 'bestia_negra' end k,
           case when c.sender_id = p_player then c.receiver_id else c.sender_id end other
      from public.challenge_results(null) c
     where c.state = 'win' and p_player in (c.sender_id, c.receiver_id)
  ), rel as (
    (select 'socio_favorito' k, other from ga where got > 0 order by got desc, other limit 1)
    union all (select 'cliente_habitual', other from ga where given > 0 order by given desc, other limit 1)
    union all (select 'desagradecido', other from ga where given - got >= 2 order by given - got desc, other limit 1)
    union all (select 'talisman', other from luck where d > 0 order by d desc, other limit 1)
    union all (select 'gafe', other from luck where d < 0 order by d, other limit 1)
    union all (select 'padrino', other from dt order by rate desc, other limit 1)
    union all (select 'entrenador_favorito', other from dt order by rate, other limit 1)
    union all (select 'bestia_negra', cr.other from cr join ok on ok.id = cr.other where k = 'bestia_negra'
                group by cr.other order by count(*) desc, cr.other limit 1)
    union all (select 'victima_favorita', cr.other from cr join ok on ok.id = cr.other where k = 'victima_favorita'
                group by cr.other order by count(*) desc, cr.other limit 1)
    union all (select 'hermano', other from mine where idx > 50 order by idx desc, other limit 1)
    union all (select 'enemigo_intimo', other from mine where idx < 50 order by idx, other limit 1)
  )
  select jsonb_build_object(
           'enough', exists (select 1 from mine),
           'relations', coalesce((select jsonb_agg(jsonb_build_object('key', k, 'player_id', other)) from rel), '[]'),
           'pairs', coalesce((select jsonb_agg(jsonb_build_object('player_id', other, 'index', idx) order by idx desc, other)
                                from mine), '[]'))
    into v;
  return v;
end $$;
revoke execute on function public.player_affinities(uuid) from public, anon;
grant execute on function public.player_affinities(uuid) to authenticated;

-- Rankings y mapa: parejas evaluables con índice redondeado; listas ordenadas sin sumas ni conteos.
create function public.affinity_rankings()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  with prm as (select public.affinity_params() p),
  ap as materialized (select x.* from public.affinity_pairs() x cross join prm where x.n >= (prm.p->>'min_pairs')::int),
  per as (
    select a pid, idx from ap union all select b, idx from ap
  ), avgp as (select pid, avg(idx) m from per group by pid)
  select jsonb_build_object(
    'pairs', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b, 'index', idx) order by idx desc, a, b) from ap), '[]'),
    'inseparables', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from ap where idx > 50 order by idx desc, a, b limit 5) t), '[]'),
    'oliver_benji', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from ap where assists > 0 order by assists::numeric / n desc, a, b limit 5) t), '[]'),
    'mas_queridos', coalesce((select jsonb_agg(pid) from (select pid from avgp order by m desc, pid limit 5) t), '[]'),
    'menos_queridos', coalesce((select jsonb_agg(pid) from (select pid from avgp order by m, pid limit 5) t), '[]'))
  into v;
  return v;
end $$;
revoke execute on function public.affinity_rankings() from public, anon;
grant execute on function public.affinity_rankings() to authenticated;
