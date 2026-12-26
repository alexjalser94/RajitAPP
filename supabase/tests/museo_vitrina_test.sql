begin;
create extension if not exists pgtap schema extensions;
select plan(35);

-- 0152 Vitrina. Temporadas 911-914 (la 914 está a media gala). p1..p4 jugadores, p5 admin; p4 ya no está en la plantilla.
delete from public.seasons;
delete from public.matches;
delete from public.month_award_results;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (911, '2021/22', '2021-07-01', '2022-06-30'), (912, '2022/23', '2022-07-01', '2023-06-30'),
 (913, '2023/24', '2023-07-01', '2024-06-30'), (914, '2024/25', '2024-07-01', '2025-06-30');
insert into auth.users (id, email)
select ('a1520000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'vi' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, active)
select ('b1520000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1520000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'vi' || n, 'VI' || lpad(n::text, 2, '0'), '{MC}'::public.player_position[], 'x/a.png', true, n = 5, n <> 4
  from generate_series(1, 5) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1520000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1520000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;
create function pg_temp.v(n int) returns jsonb language sql as $$ select public.player_showcase(pg_temp.p(n)) $$;
create function pg_temp.leg(n int) returns text language sql as $$
  select string_agg(l->>'key', ',' order by l->>'key') from jsonb_array_elements(pg_temp.v(n)->'legends') l $$;
create function pg_temp.rk(k text, n int) returns text language sql as $$
  select (x->>'rank') || ':' || (x->>'value') from jsonb_array_elements(public.palmares_rankings()) e, jsonb_array_elements(e->'rows') x
   where e->>'key' = k and x->>'player_id' = pg_temp.p(n)::text $$;

-- Primera temporada: juegan p1, p2 y p4; dirige p5. p3 llega en la segunda.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, coach_player_id, voting_closes_at, created_by)
values ('c1520000-0000-0000-0000-000000000001', 1, '2021-10-01', '00:00', 'R1', true, true, false, 1, 1, pg_temp.p(5), now() - interval '1 minute', pg_temp.p(5)),
       ('c1520000-0000-0000-0000-000000000002', 1, '2022-10-01', '00:00', 'R2', true, true, false, 1, 1, null, now() - interval '1 minute', pg_temp.p(5));
insert into public.attendance (match_id, player_id, role)
select 'c1520000-0000-0000-0000-000000000001'::uuid, pg_temp.p(n), 'played'::public.attendance_role from unnest(array[1, 2, 4]) n
union all select 'c1520000-0000-0000-0000-000000000002', pg_temp.p(3), 'played'::public.attendance_role;

select pg_temp.as_user(1);
select is(pg_temp.leg(1), null, 'primera temporada sin certificar: nadie es Fundador');
insert into public.museum_certifications (season_id, certified_at, certified_by) select n, now(), pg_temp.p(5) from generate_series(911, 914) n;

-- p1: Oro, Plomo, Plomo | p2: Plomo, Oro, Oro | p4: Bota de 911. 914 en directo: solo se ha revelado el Balón de Bronce.
insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, metric, sort, shame, revealed_at) values
 (911, 'balon_oro', 'auto', array[pg_temp.p(1)], array[pg_temp.p(1), pg_temp.p(3)], 80, 990, false, now()),
 (911, 'balon_plomo', 'auto', array[pg_temp.p(2)], '{}', 20, 980, true, now()),
 (911, 'bota_oro', 'auto', array[pg_temp.p(1), pg_temp.p(4)], '{}', 7, 5, false, now()),
 (911, 'los_7_magnificos', 'auto', array[pg_temp.p(1), pg_temp.p(3)], '{}', null, 960, false, now()),
 (911, 'infravalorado', 'vote', array[pg_temp.p(1)], array[pg_temp.p(1), pg_temp.p(2)], null, 510, false, now()),
 (912, 'balon_oro', 'auto', array[pg_temp.p(2)], '{}', 80, 990, false, now()),
 (912, 'balon_plomo', 'auto', array[pg_temp.p(1)], '{}', 20, 980, true, now()),
 (913, 'balon_oro', 'auto', array[pg_temp.p(2)], '{}', 80, 990, false, now()),
 (914, 'balon_bronce', 'auto', array[pg_temp.p(3)], '{}', 60, 970, false, now()),
 (914, 'balon_oro', 'auto', array[pg_temp.p(3)], array[pg_temp.p(1), pg_temp.p(3)], 81, 990, false, null),
 (914, 'balon_plomo', 'auto', array[pg_temp.p(2)], array[pg_temp.p(1), pg_temp.p(2)], 21, 980, true, null);
insert into public.month_award_results (month, awards) values ('2022-10-01', jsonb_build_array(
  jsonb_build_object('key', 'bota', 'value', 3, 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(3)))),
  jsonb_build_object('key', 'paquete', 'value', 3, 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1))))));

-- permisos
select ok(not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), f || ' interna')
  from unnest(array['public.palmares_rows()', 'public.palmares_month_rows()', 'public.legend_special_rows()']) f;
select ok(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), f || ' solo miembros')
  from unnest(array['public.player_showcase(uuid)', 'public.set_showcase(int, text)', 'public.palmares_rankings()', 'public.museum_legends()']) f;
select ok(not has_table_privilege('authenticated', 'public.museum_showcase', 'select, insert, update, delete')
          and (select relrowsecurity from pg_class where oid = 'public.museum_showcase'::regclass), 'museum_showcase cerrada');
select set_config('request.jwt.claims', '{}', true);
select throws_ok('select public.palmares_rankings()', '42501', null, 'rankings: sin sesión, no');
select throws_ok('select pg_temp.v(1)', '42501', null, 'vitrina: sin sesión, no');
select pg_temp.as_user(1);

-- vitrina
select is((pg_temp.v(1)->>'positive') || '/' || (pg_temp.v(1)->>'negative'), '3/1', 'p1: 3 positivos y 1 negativo; la selección no suma');
select is(jsonb_array_length(pg_temp.v(1)->'awards'), 5, 'p1: la selección sí se enseña');
select is(pg_temp.v(3)->'nominations', '[{"season_id":911,"label":"2021/22","key":"balon_oro","shame":false}]'::jsonb, 'p3: nominado, no ganador');
select is(pg_temp.v(2)->'nominations'->0->>'key', 'infravalorado', 'p2: nominado a un votado');
select is((pg_temp.v(4)->>'positive')::int, 1, 'quien deja la plantilla conserva su premio');
select ok(not exists (select 1 from jsonb_array_elements(pg_temp.v(1)->'awards') a where a->>'source' = 'vote' and a ? 'metric'), 'votado: sin métrica');
select is(pg_temp.v(1)->'balance', '[]'::jsonb, 'sin gala terminada no hay balance');
select is(pg_temp.v(3)->'monthly', '[{"month":"2022-10","key":"bota","shame":false}]'::jsonb, 'mensuales aparte');

-- a media gala: nada de lo que falta por revelar
select ok(not exists (select 1 from generate_series(1, 5) n, jsonb_array_elements((pg_temp.v(n)->'awards') || (pg_temp.v(n)->'nominations')) a
                       where a->>'season_id' = '914' and a->>'key' <> 'balon_bronce'), 'sin revelar: ni ganadores ni nominados');
select is(pg_temp.rk('rey_museo', 3), null, 'sin revelar: no cuenta en los rankings');
select is(pg_temp.leg(3), null, 'p3 no es Fundador');

-- leyendas especiales
select is(pg_temp.leg(1), 'caida_imperio,doble_nacionalidad,fundador', 'p1: Oro y después Plomo');
select is(pg_temp.leg(2), 'ave_fenix_balones,doble_nacionalidad,fundador', 'p2: Plomo y después Oro; el Plomo sin revelar no cuenta');
select is(pg_temp.leg(5), 'fundador', 'el DT también es Fundador');
select ok(exists (select 1 from jsonb_array_elements(public.museum_legends()) l where l->>'key' = 'caida_imperio' and (l->>'special')::boolean
                   and jsonb_array_length(l->'holders') = 1), 'museum_legends con las especiales');
select ok(not exists (select 1 from public.legend_rows() where legend_key in ('fundador', 'doble_nacionalidad', 'ave_fenix_balones', 'caida_imperio')),
          'fuera de legend_rows: ni contrato vitalicio ni carta Icono');

-- rankings
select is(pg_temp.rk('laureados', 1) || ' ' || pg_temp.rk('laureados', 2), '1:3 2:2', 'más laureados, sin mensuales');
select is(pg_temp.rk('rey_museo', 2), '1:2', 'rey del Museo: 2 Oros');
select is(pg_temp.rk('dinastia', 2) || coalesce(pg_temp.rk('dinastia', 1), ''), '1:2', 'dinastía: mismo premio en 2 temporadas');
select is(pg_temp.rk('mes_condenados', 1), '1:1', 'mensuales en su propio ranking');

-- destacado
select throws_ok($$select public.set_showcase(912, 'balon_oro')$$, 'Ese premio no está en tu vitrina.', 'no se destaca un premio ajeno');
select pg_temp.as_user(3);
select throws_ok($$select public.set_showcase(914, 'balon_oro')$$, 'Ese premio no está en tu vitrina.', 'ganado sin revelar: mismo error');
select pg_temp.as_user(1);
select public.set_showcase(911, 'bota_oro');
select public.set_showcase(911, 'balon_oro');
select is(pg_temp.v(1)->'featured'->>'key', 'balon_oro', 'destacado: el último elegido');
select public.set_showcase();
select is(pg_temp.v(1)->'featured', 'null'::jsonb, 'destacado quitado');

select * from finish();
rollback;
