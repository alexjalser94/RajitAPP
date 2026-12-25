begin;
create extension if not exists pgtap schema extensions;
select plan(32);

-- 0093 Afinidades. p1,p2 juegan M1-M5 juntos (p2 falta a M6); p3 juega 4 con p1; p4 DT de M1-M3; M7 cancelado.
insert into auth.users (id, email)
select ('a9300000-0000-0000-0000-00000000000' || n)::uuid, 'af' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9300000-0000-0000-0000-00000000000' || n)::uuid, ('a9300000-0000-0000-0000-00000000000' || n)::uuid,
       'af' || n, 'AF' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 5) n;

create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9300000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c9300000-0000-0000-0000-00000000000' || n)::uuid $$;

select set_config('request.jwt.claims', '{"sub":"a9300000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is(public.player_affinities(pg_temp.p(1))->'enough', 'false'::jsonb, 'sin partidos: sin datos suficientes');

insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at)
select pg_temp.m(i), i, current_date - 30 + i, '00:00', 'AF' || i, true, i <> 7, i = 7,
       case when i in (1, 2, 3, 6, 7) then 2 else 0 end, case when i in (4, 5) then 1 else 0 end, now() - interval '1 minute'
  from generate_series(1, 7) i;
insert into public.attendance (match_id, player_id, role, starter)
select pg_temp.m(i), pg_temp.p(p), 'played', i <= 5
  from generate_series(1, 7) i, generate_series(1, 3) p
 where p = 1 or (p = 2 and i <> 6) or (p = 3 and i <= 4);
insert into public.match_assists (match_id, assister_id, scorer_id, n, counted) values
 (pg_temp.m(1), pg_temp.p(2), pg_temp.p(1), 2, 2),
 (pg_temp.m(7), pg_temp.p(1), pg_temp.p(2), 5, 5);  -- cancelado: no cuenta
insert into public.match_signups (match_id, player_id, signup_role, status)
select pg_temp.m(i), pg_temp.p(4), 'coach', 'approved' from generate_series(1, 3) i;

create temp table a1 as select public.player_affinities(pg_temp.p(1)) j;
create temp table a2 as select public.player_affinities(pg_temp.p(2)) j;
create function pg_temp.rel(t jsonb, k text) returns uuid language sql as $$
  select (r->>'player_id')::uuid from jsonb_array_elements(t->'relations') r where r->>'key' = k $$;
create function pg_temp.idx(t jsonb, o uuid) returns int language sql as $$
  select (r->>'index')::int from jsonb_array_elements(t->'pairs') r where (r->>'player_id')::uuid = o $$;

select is((select n from public.affinity_pairs() where a = pg_temp.p(1) and b = pg_temp.p(2)), 5, 'cancelado y ausencia no cuentan: 5 juntos');
select is((select assists from public.affinity_pairs() where a = pg_temp.p(1) and b = pg_temp.p(2)), 2, 'asistencias del cancelado fuera');
select is(pg_temp.idx((select j from a1), pg_temp.p(2)), 70, 'índice p1-p2 = 70 (redondeado a 5)');
select is(pg_temp.idx((select j from a2), pg_temp.p(1)), pg_temp.idx((select j from a1), pg_temp.p(2)), 'simétrico: i-j = j-i');
select is(pg_temp.idx((select j from a1), pg_temp.p(3)), null, 'mínimo 5: p3 (4 juntos) no evaluable');
select ok(not exists (select 1 from jsonb_array_elements((select j from a1)->'pairs') r where (r->>'player_id')::uuid = pg_temp.p(4)),
          'el DT sin jugar no genera pareja');
select is((select j from a1)->'enough', 'true'::jsonb, 'p1 con datos');
select is(pg_temp.rel((select j from a1), 'socio_favorito'), pg_temp.p(2), 'socio favorito');
select is(pg_temp.rel((select j from a2), 'cliente_habitual'), pg_temp.p(1), 'cliente habitual');
select is(pg_temp.rel((select j from a2), 'desagradecido'), pg_temp.p(1), 'desagradecido (2 dadas, 0 devueltas)');
select is(pg_temp.rel((select j from a1), 'cliente_habitual'), null, 'sin cliente habitual (solo en cancelado)');
select is(pg_temp.rel((select j from a1), 'hermano'), pg_temp.p(2), 'hermano de otra madre');
select is(pg_temp.rel((select j from a1), 'padrino'), pg_temp.p(4), 'padrino: DT con 3 partidos');
select is(pg_temp.rel((select j from a1), 'gafe'), pg_temp.p(2), 'gafe: gana menos con él que su tasa');
select ok(not ((select j from a1)::text ~ '"(n|assists|given|got|rate)"'), 'sin cifras de origen');

create temp table rk as select public.affinity_rankings() j;
select is((select jsonb_array_length(j->'pairs') from rk), 1, 'ranking: una pareja evaluable');
select is((select j->'oliver_benji' from rk), '[]'::jsonb, 'Oliver y Benji exige reciprocidad');
select is((select j->'enchufados'->0->>'coach_id' from rk)::uuid, pg_temp.p(4), 'los enchufados');
select is((select j->'mas_queridos' from rk), '[]'::jsonb, 'queridos: hacen falta 5 parejas');

-- Reciprocidad, empates, temporadas y retos (R01-R05).
insert into public.match_assists (match_id, assister_id, scorer_id, n, counted) values
 (pg_temp.m(2), pg_temp.p(1), pg_temp.p(2), 1, 1), (pg_temp.m(2), pg_temp.p(3), pg_temp.p(1), 2, 2);
select is((select array_agg((r->>'player_id')::uuid order by r->>'player_id')
             from jsonb_array_elements(public.player_affinities(pg_temp.p(1))->'relations') r where r->>'key' = 'socio_favorito'),
          array[pg_temp.p(2), pg_temp.p(3)], 'empate de socio: salen los dos');
select is(public.affinity_rankings()->'oliver_benji'->0->>'b', pg_temp.p(2)::text, 'Oliver y Benji recíproco');

-- Retos resueltos simulados: p1 pierde 2 con p2 (-6), empata 1; uno anulado no cuenta.
create or replace function public.challenge_results_core(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable security definer set search_path = '' as $$
  select gen_random_uuid(), ('c9300000-0000-0000-0000-00000000000' || t.m)::uuid,
         'b9300000-0000-0000-0000-000000000001'::uuid, 'b9300000-0000-0000-0000-000000000002'::uuid,
         'killers', t.stake::numeric, t.state,
         case when t.state = 'win' then 'b9300000-0000-0000-0000-000000000002'::uuid end, 0::numeric, 0::numeric
    from (values (1, 'win', 5), (2, 'win', 1), (3, 'draw', 3), (4, 'void', 10)) t(m, state, stake)
$$;
create temp table c1 as select public.player_affinities(pg_temp.p(1)) j;
create temp table c2 as select public.player_affinities(pg_temp.p(2)) j;
select ok(pg_temp.rel((select j from c1), 'bestia_negra') = pg_temp.p(2)
      and pg_temp.rel((select j from c2), 'victima_favorita') = pg_temp.p(1), 'R01/R02');
select is(pg_temp.rel((select j from c1), 'archienemigo'), pg_temp.p(2), 'R03: 3 disputados con el empate');
select ok(pg_temp.rel((select j from c1), 'tu_ruina') = pg_temp.p(2)
      and pg_temp.rel((select j from c2), 'tu_cajero') = pg_temp.p(1)
      and pg_temp.rel((select j from c1), 'tu_cajero') is null, 'R04/R05');
select is(public.affinity_rankings()->'archienemigos'->0->>'a', pg_temp.p(1)::text, 'ranking de archienemigos');

insert into public.seasons (label, starts_on, ends_on) values ('2090/91', '2090-09-01', '2091-06-30');
select is(public.player_affinities(pg_temp.p(1), (select id from public.seasons where label = '2090/91'))->'relations',
          '[]'::jsonb, 'temporada sin partidos: nada');
select throws_ok($$select public.affinity_rankings((-1)::smallint)$$, 'P0001', 'Temporada no válida.', 'temporada inexistente');

-- Permisos y fuentes
select ok(not has_function_privilege('authenticated', 'public.affinity_pairs()', 'execute')
      and not has_function_privilege('authenticated', 'public.affinity_params()', 'execute'), 'internas sin grant');
select ok(has_function_privilege('authenticated', 'public.player_affinities(uuid,smallint)', 'execute')
      and not has_function_privilege('anon', 'public.player_affinities(uuid,smallint)', 'execute')
      and has_function_privilege('authenticated', 'public.affinity_rankings(smallint)', 'execute')
      and not has_function_privilege('anon', 'public.affinity_rankings(smallint)', 'execute'), 'RPC solo authenticated');
select ok((select bool_and(strpos(d, 'ratings') = 0 and strpos(d, 'award_votes') = 0 and strpos(d, 'ballots') = 0
                       and strpos(d, 'month_votes') = 0 and strpos(d, 'stat_rows') = 0)
             from (select pg_get_functiondef(f::regprocedure) d from unnest(array[
               'public.affinity_pairs()', 'public.affinity_pairs_in(date,date)', 'public.player_affinities(uuid,smallint)',
               'public.affinity_rankings(smallint)']) f) t),
          'no leen votos, notas ni recibos');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000000","role":"authenticated"}', true);
select throws_ok($$select public.affinity_rankings()$$, '42501', 'sin permiso', 'no miembro: sin permiso');

select * from finish();
rollback;
