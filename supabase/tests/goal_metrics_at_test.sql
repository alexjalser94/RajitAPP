begin;
create extension if not exists pgtap schema extensions;
select plan(18);

-- goal_metrics_at con datos fijos: M1..M4 (en orden), cortes final (4), mitad (2) y penúltimo (3).
-- p1: juega los 4, titular en M1-M2, actas con goles 1,2,0,3. p2: alta el día de M2, lesionado en M2, juega M3 sin acta.
insert into auth.users (id, email)
select ('a1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'gm' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'gm' || n, 'GM' || n, '{MC}'::public.player_position[], 'x/a.png', true,
       case n when 1 then timestamptz '2020-01-01' else timestamptz '2026-01-08 12:00' end
  from generate_series(1, 2) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at)
select pg_temp.m(j), date '2026-01-01' + 7 * (j - 1), '10:00', 'GM' || j, true, true, now() - interval '1 day' from generate_series(1, 4) j;
insert into public.attendance (match_id, player_id, role, starter)
select pg_temp.m(j), pg_temp.p(1), 'played'::public.attendance_role, j <= 2 from generate_series(1, 4) j
union all select pg_temp.m(3), pg_temp.p(2), 'played', false;
insert into public.match_reports (match_id, player_id, goals)
select pg_temp.m(j), pg_temp.p(1), (array[1, 2, 0, 3])[j] from generate_series(1, 4) j;
insert into public.match_signups (match_id, player_id, signup_role, status, absence_reason)
values (pg_temp.m(2), pg_temp.p(2), 'player', 'absent', 'lesion');

create temp table gm as
select * from public.goal_metrics_at(array[pg_temp.m(1), pg_temp.m(2), pg_temp.m(3), pg_temp.m(4)],
                                     array[pg_temp.p(1), pg_temp.p(2)], array['goles', 'partidos', 'titular'], array[4, 2, 3]);
create function pg_temp.v(pl int, k text, c int) returns numeric language sql as $$
  select value from gm where player_id = pg_temp.p(pl) and metric = k and cut = c $$;

select ok(not has_function_privilege('authenticated', 'public.goal_metrics_at(uuid[], uuid[], text[], int[])', 'execute'), 'interna');
select is((select array_agg(distinct cut order by cut) from gm), array[2, 3, 4], 'solo los cortes pedidos');
-- final
select is(pg_temp.v(1, 'goles', 4), 6::numeric, 'final: goles p1');
select is(pg_temp.v(1, '_played', 4), 4::numeric, 'final: jugados p1');
select is(pg_temp.v(1, '_reports', 4), 4::numeric, 'final: actas p1');
select is(pg_temp.v(1, 'titular', 4), 2::numeric, 'final: titular p1');
select is(pg_temp.v(2, '_eligible', 4), 3::numeric, 'final: elegibles p2 (desde su alta)');
-- mitad
select is(pg_temp.v(1, 'goles', 2), 3::numeric, 'mitad: goles p1');
select is(pg_temp.v(1, 'partidos', 2), 2::numeric, 'mitad: partidos p1');
select is(pg_temp.v(2, '_played', 2), 0::numeric, 'mitad: p2 sin jugar');
select is(pg_temp.v(2, '_eligible', 2), 1::numeric, 'mitad: p2 elegible solo en M2');
select is(pg_temp.v(2, '_lesion', 2), 1::numeric, 'mitad: p2 lesionado en M2');
-- penúltimo
select is(pg_temp.v(1, 'goles', 3), 3::numeric, 'penúltimo: goles p1 (M3 a 0)');
select is(pg_temp.v(1, '_played', 3), 3::numeric, 'penúltimo: jugados p1');
select is(pg_temp.v(2, 'partidos', 3), 1::numeric, 'penúltimo: partidos p2');
select is(pg_temp.v(2, '_reports', 3), 0::numeric, 'penúltimo: p2 sin acta');
select ok(pg_temp.v(2, 'goles', 3) is null, 'sin acta no hay goles (fila ausente)');
select is((select count(*)::int from gm where metric in ('valor', 'retos', 'delta_sport', 'misiones', 'misiones_leg')), 0,
          'fuentes caras no pedidas: sin filas');

select * from finish();
rollback;
