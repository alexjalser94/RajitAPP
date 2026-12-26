begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

-- 0144 Fichas de récords (datos de records_motor_test).
delete from public.matches;
delete from public.seasons;
insert into public.seasons (label, starts_on, ends_on) values ('2001/02', '2001-08-01', '2002-06-30'), ('2002/03', '2002-08-01', '2003-06-30');
create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rm' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.p(n), ('a1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rm_' || n, 'RM' || n, '{MC}', 'x/a.png', true
  from generate_series(1, 6) n;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), case when i < 10 then i else 1 end, case when i < 10 then date '2001-09-01' + 7 * i else date '2002-09-01' end,
       '00:00', 'RM' || i, true, true, 5, 5, now() - interval '5 days', pg_temp.p(1) from generate_series(1, 10) i;
-- p1: la tabla. p2: M1 marca, M2 sin informe, M3 marca. p3: M9 marca y M10 (otra temporada) marca. p4 y p5: notas en M1.
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(p), 'played'
  from (values (1, 1), (2, 1), (4, 1), (5, 1), (8, 1), (9, 1), (1, 2), (2, 2), (3, 2), (9, 3), (10, 3), (1, 4), (1, 5)) v(i, p);
insert into public.match_reports (match_id, player_id, goals, assists)
select pg_temp.m(i), pg_temp.p(p), g, 0
  from (values (1, 1, 1), (2, 1, 1), (4, 1, 1), (5, 1, 1), (8, 1, 1), (9, 1, 0), (1, 2, 1), (3, 2, 1), (9, 3, 1), (10, 3, 1)) v(i, p, g);
insert into public.ballots (match_id, voter_id) select pg_temp.m(1), pg_temp.p(v) from generate_series(1, 5) v;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.m(1), pg_temp.p(4), 'player'::public.rating_kind, 10 from generate_series(1, 4)
union all select pg_temp.m(1), pg_temp.p(5), 'player', 7 from generate_series(1, 5);
select set_config('request.jwt.claims', '{"sub":"a1410000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Rachas
create temp table rr as select * from public.record_rows_calc();
create function pg_temp.run(n int) returns text language sql as $$
  select string_agg('J' || r.mo || '=' || r.value, ' ' order by r.mo) from rr r where r.key = 'racha_goles' and r.player_id = pg_temp.p(n) $$;
select is(pg_temp.run(1), 'J1=1 J2=2 J4=3 J5=4 J8=1', 'spec §12.1: una ausencia pausa, dos rompen, jugar sin marcar corta');
select is(pg_temp.run(2), 'J1=1 J3=2', 'jugar sin informe: ni suma ni rompe');

update public.records_cache set at = '-infinity' where id = 1;
create temp table s as select id, row_number() over (order by starts_on) n from public.seasons;
create temp table d as select public.record_detail('goles_total') j;
select is((select (j->>'value')::numeric from d), 5::numeric, 'marca absoluta');
select is((select j->'holders'->0->>'player_id' from d), pg_temp.p(1)::text, 'dueño');
select is((select jsonb_agg((e->>'rank')::int) from d, jsonb_array_elements(j->'top') e), '[1,2,2]'::jsonb, 'top con empates (1,2,2)');
select ok((select jsonb_array_length(j->'history') > 0 and (j->'held'->0->>'jornadas')::int between 1 and 10 from d), 'historial y jornadas en propiedad');
select is((select (public.record_detail('goles_total', (select id from s where n = 2))->>'value')::numeric), 1::numeric,
          'por temporada: solo lo sumado en ella');
select is((select jsonb_array_length(public.record_detail('goles_total', (select id from s where n = 2))->'history')), 0, 'sin historial por temporada');
select is(public.record_detail('no_existe'), null, 'clave desconocida');
select ok((select not (j::text ~ '"(n|votes|count)"') from d), 'sin muestras ni recuentos');
select is((select (e->>'value')::numeric || '/' || (e->>'distance') || '/' || (e->>'holds')
             from jsonb_array_elements(public.player_records(pg_temp.p(2))) e where e->>'key' = 'racha_goles'),
          '2/2/false', 'marca propia y distancia al absoluto');
select is((select (e->>'improved')::int from jsonb_array_elements(public.player_records(pg_temp.p(1))) e where e->>'key' = 'racha_goles'),
          3, 'mejoras propias');
select ok((select bool_and(e->>'player_id' is null) from jsonb_array_elements(public.player_records(pg_temp.p(1))) e), 'sin ids ajenos');
select ok(has_function_privilege('authenticated', 'public.record_detail(text, smallint)', 'execute')
          and has_function_privilege('authenticated', 'public.player_records(uuid, smallint)', 'execute'), 'RPC de miembros');
select ok(not has_function_privilege('anon', 'public.record_detail(text, smallint)', 'execute')
          and not has_function_privilege('anon', 'public.player_records(uuid, smallint)', 'execute'), 'anon no');
select ok(not has_function_privilege('authenticated', 'public.record_best(smallint)', 'execute'), 'record_best interna');
select ok(not has_table_privilege('authenticated', 'public.record_rows', 'select')
          and not has_table_privilege('authenticated', 'public.record_events', 'select'), 'caché sin grants');
select set_config('request.jwt.claims', '{}', true);
select throws_ok($$select public.record_detail('goles_total')$$, '42501', null, 'ficha: solo miembros');
select throws_ok($$select public.player_records(pg_temp.p(1))$$, '42501', null, 'personales: solo miembros');

select * from finish();
rollback;
