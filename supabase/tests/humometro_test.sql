begin;
create extension if not exists pgtap schema extensions;
select plan(86);

-- 0111 Humómetro. Temporada propia 911 (actual). M1..M5 resueltos (votación cerrada, 3 recibos de p10-p12).
-- p1 M1-M3 (8/4/6 vs 4/8/6; M1 sin informe) | p2 M1 8,5 vs 3,20 | p3 M1 con 2 notas, 2 goles + 1 en propia |
-- p4 M1 en el banquillo lesionado | p5 M1 sin asistencia | p6-p8 M1-M5 nota real 6 (premios) | p9 admin.
-- F futuro abierto; C cancelado; N sin hora; Y ayer sin terminar.
delete from public.seasons;
delete from public.matches;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (911, '2026/27', current_date - 100, current_date + 100);

insert into auth.users (id, email)
select ('a1110000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'hu' || n || '@rajitapp.vercel.app' from generate_series(1, 12) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1110000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1110000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'hu' || n, 'HU' || lpad(n::text, 2, '0'), '{MC}'::public.player_position[], 'x/a.png', true, n = 9
  from generate_series(1, 12) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1110000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1110000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1110000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;

insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, current_date - 40 + i * 7, '00:00'::time, 'H' || i, true, true, false, 1, 0, now() - interval '1 minute', pg_temp.p(9)
  from generate_series(1, 5) i;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by) values
  (pg_temp.m(10), current_date + 2, '20:00', 'Futuro', true, false, false, 0, 0, now() + interval '5 days', pg_temp.p(9)),
  (pg_temp.m(11), current_date + 2, '20:00', 'Cancelado', true, false, true, 0, 0, now() + interval '5 days', pg_temp.p(9)),
  (pg_temp.m(12), current_date + 2, null, 'Sin hora', true, false, false, 0, 0, now() + interval '5 days', pg_temp.p(9)),
  (pg_temp.m(13), current_date - 1, '20:00', 'Ayer', true, false, false, 0, 0, now() + interval '1 day', pg_temp.p(9));
insert into public.match_signups (match_id, player_id, status, signup_role)
select pg_temp.m(10), pg_temp.p(n), case n when 6 then 'pending' else 'approved' end,
       case n when 4 then 'coach' when 5 then 'spectator' else 'player' end
  from unnest(array[1, 2, 3, 4, 5, 6, 7]) n;
insert into public.attendance (match_id, player_id, role) values (pg_temp.m(10), pg_temp.p(7), 'injured_bench');

-- (jugador, partido, pronóstico, nota real constante con 3 notas; null = sin notas)
create temp table plan_t (p int, i int, e numeric, s numeric);
insert into plan_t values
  (1, 1, 8, 4), (1, 2, 4, 8), (1, 3, 6, 6), (2, 1, 8.5, null), (3, 1, 6, null), (4, 1, 7, null), (5, 1, 7, null),
  (6, 1, 5, 6), (6, 2, 5, 6), (6, 3, 5, 6), (6, 4, 5, 6), (6, 5, 5, 6),
  (7, 1, 7, 6), (7, 2, 5, 6), (7, 3, 7, 6), (7, 4, 5, 6), (7, 5, 6, 6),
  (8, 1, 3, 6), (8, 2, 7, 6), (8, 3, 5, 6), (8, 4, 5, 6), (8, 5, 5, 6);
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(p), (case when p = 4 then 'injured_bench' else 'played' end)::public.attendance_role
  from plan_t where p <> 5;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 5) i, generate_series(10, 12) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(i), pg_temp.p(p), 'player', s, '{}'::text[] from plan_t, generate_series(1, 3) v where s is not null;
insert into public.ratings (match_id, target_id, kind, score, badges)  -- p2: 3,3,3,3,4 = 3,20; p3: solo 2 notas
select pg_temp.m(1), pg_temp.p(2), 'player'::public.rating_kind, x, '{}'::text[] from unnest(array[3, 3, 3, 3, 4]) x
union all select pg_temp.m(1), pg_temp.p(3), 'player', 7, '{}'::text[] from generate_series(1, 2);
insert into public.ratings (match_id, target_id, kind, score, badges)  -- p4 lesionado con notas: no cuentan
select pg_temp.m(1), pg_temp.p(4), 'player', 7, '{}'::text[] from generate_series(1, 3);
insert into public.match_reports (match_id, player_id, goals, own_goals, assists) values
  (pg_temp.m(1), pg_temp.p(3), 2, 1, 0), (pg_temp.m(1), pg_temp.p(2), 0, 0, 1);
insert into public.match_expectations (match_id, player_id, rating, goals, assists)
select pg_temp.m(i), pg_temp.p(p), e, case when p = 3 then 2 else 0 end, 0 from plan_t;

-- 1 tabla y permisos
select ok((select relrowsecurity from pg_class where oid = 'public.match_expectations'::regclass), 'RLS activa');
select is((select count(*)::int from pg_policies where tablename = 'match_expectations'), 0, 'sin políticas');
select ok(not has_table_privilege('authenticated', 'public.match_expectations', 'select'), 'authenticated no lee la tabla');
select ok(not has_table_privilege('authenticated', 'public.match_expectations', 'insert'), 'authenticated no escribe la tabla');
select ok(not has_function_privilege('authenticated', 'public.humo_params()', 'execute'), 'humo_params interna');
select ok(not has_function_privilege('authenticated', 'public.humo_label(numeric)', 'execute'), 'humo_label interna');
select ok(not has_function_privilege('authenticated', 'public.humo_rows(uuid, uuid)', 'execute'), 'humo_rows interna');
select ok(not has_function_privilege('authenticated', 'public.humo_stats(smallint)', 'execute'), 'humo_stats interna');
select ok(not has_function_privilege('authenticated', 'public.contract_confidence(numeric, numeric, numeric, numeric, numeric)', 'execute'), 'confianza(5) interna');
select ok(has_function_privilege('authenticated', 'public.set_my_expectation(uuid, numeric, int, int, boolean)', 'execute')
          and not has_function_privilege('anon', 'public.set_my_expectation(uuid, numeric, int, int, boolean)', 'execute'), 'set_my_expectation: solo authenticated');
select ok(has_function_privilege('authenticated', 'public.my_expectation(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.my_expectation(uuid)', 'execute'), 'my_expectation: solo authenticated');
select ok(has_function_privilege('authenticated', 'public.match_expectations(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.match_expectations(uuid)', 'execute'), 'match_expectations: solo authenticated');
select ok(has_function_privilege('authenticated', 'public.player_humometer(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.player_humometer(uuid)', 'execute'), 'player_humometer: solo authenticated');

-- 2 etiquetas (d = real - pronóstico, sobre la cifra redondeada)
select is(public.humo_label(3.00), 'falso_humilde', '+3,00');
select is(public.humo_label(2.99), 'por_encima', '+2,99');
select is(public.humo_label(1.00), 'sorpresa', '+1,00');
select is(public.humo_label(0.99), 'realista', '+0,99');
select is(public.humo_label(-0.99), 'realista', '-0,99');
select is(public.humo_label(-1.00), 'optimista', '-1,00');
select is(public.humo_label(-2), 'vendedor', '-2');
select is(public.humo_label(-3), 'charlatan', '-3');
select is(public.humo_label(-4), 'estafador', '-4');
select is(public.humo_label(-5.00), 'promesas', '-5,00');
select is(public.humo_label(-4.995), 'promesas', '-4,995 redondea a -5,00');
select is(public.humo_label(null), null, 'null');

-- 3 guardar y rechazos (como p1, convocado)
set local role authenticated;
select pg_temp.as_user(1);
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 7.5, 1, 0)$$, 'p1 pronostica');
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 0, 0, 0)$$, '0/0/0 válido y re-guardar sustituye');
select is(public.my_expectation(pg_temp.m(10))->'mine', '{"rating":0.0,"goals":0,"assists":0,"mvp":null}'::jsonb, 'una sola fila: la última');
select is(public.my_expectation(pg_temp.m(10))->>'state', 'open', 'abierto antes del kickoff');
-- MVP (0118): opcional en la RPC (cliente anterior), sin borrar lo declarado
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0, true)$$, 'declara MVP sí');
select is(public.my_expectation(pg_temp.m(10))->'mine'->'mvp', 'true'::jsonb, 'MVP sí guardado');
select is(public.my_expectation(pg_temp.m(10))->'result', 'null'::jsonb, 'sin resultado (ni MVP real) antes del cierre');
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0)$$, 'cliente anterior: sin p_mvp');
select is(public.my_expectation(pg_temp.m(10))->'mine'->'mvp', 'true'::jsonb, 'omitirlo conserva lo declarado');
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0, false)$$, 'cambia a MVP no');
select is(public.my_expectation(pg_temp.m(10))->'mine'->'mvp', 'false'::jsonb, 'MVP no guardado');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 10.5, 0, 0)$$, 'La nota debe estar entre -2 y 10 en pasos de 0,5.', 'nota 10,5');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), -2.5, 0, 0)$$, 'La nota debe estar entre -2 y 10 en pasos de 0,5.', 'nota -2,5');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7.3, 0, 0)$$, 'La nota debe estar entre -2 y 10 en pasos de 0,5.', 'nota 7,3');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, -1, 0)$$, 'Goles y asistencias: entre 0 y 20.', 'goles -1');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 21)$$, 'Goles y asistencias: entre 0 y 20.', 'asistencias 21');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, null, 0)$$, 'Confirma la nota, los goles y las asistencias.', 'nulo no es 0');
select throws_ok($$select public.set_my_expectation(pg_temp.m(11), 7, 0, 0)$$, 'El partido está cancelado.', 'cancelado');
select throws_ok($$select public.set_my_expectation(pg_temp.m(12), 7, 0, 0)$$, 'El partido aún no tiene hora de inicio.', 'sin kickoff');
select throws_ok($$select public.set_my_expectation(pg_temp.m(13), 7, 0, 0)$$, 'El Humómetro se cierra al empezar el partido.', 'kickoff pasado');
select throws_ok($$select public.set_my_expectation(pg_temp.m(1), 7, 0, 0)$$, 'El Humómetro se cierra al empezar el partido.', 'partido terminado');
reset role;
select set_config('t.pk', (select played_on::text || ' ' || kickoff::text from public.matches where id = pg_temp.m(10)), true);
update public.matches set played_on = ((now() + interval '1 millisecond') at time zone 'Europe/Madrid')::date,
       kickoff = ((now() + interval '1 millisecond') at time zone 'Europe/Madrid')::time where id = pg_temp.m(10);
select pg_sleep(0.01);
set local role authenticated;
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0)$$, 'El Humómetro se cierra al empezar el partido.', 'kickoff recién pasado (clock_timestamp)');
reset role;
update public.matches set played_on = current_setting('t.pk')::timestamp::date,
       kickoff = current_setting('t.pk')::timestamp::time where id = pg_temp.m(10);
set local role authenticated;
select pg_temp.as_user(4);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0)$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'DT solo');
select pg_temp.as_user(5);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0)$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'espectador');
select pg_temp.as_user(6);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0)$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'pendiente de aprobación');
select pg_temp.as_user(7);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 0, 0)$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'banquillo lesionado');
select throws_ok($$select * from public.match_expectations$$, '42501', null, 'select directo denegado');

-- 4 privacidad antes del cierre (p2 no ve el de p1)
select pg_temp.as_user(2);
select is(public.match_expectations(pg_temp.m(10)), null, 'nadie ve pronósticos antes del cierre');
select is(public.my_expectation(pg_temp.m(10))->'mine', 'null'::jsonb, 'my_expectation solo devuelve lo propio');

-- 5 resolución (M1)
select is(public.my_expectation(pg_temp.m(1))->'result', '{"real_rating":3.20,"real_goals":0,"real_assists":1,"d_rating":-5.30,"d_goals":0,"d_assists":1,"label":"promesas","real_mvp":false}'::jsonb,
  'p2: 8,5 vs 3,20 = -5,30 promesas');
select pg_temp.as_user(3);
select is(public.my_expectation(pg_temp.m(1))->'result'->>'real_rating', null, 'k = 2: sin nota real');
select is(public.my_expectation(pg_temp.m(1))->'result'->>'label', null, 'k = 2: sin etiqueta');
select is((public.my_expectation(pg_temp.m(1))->'result'->>'d_goals')::int, 0, 'gol en propia no cuenta: 2 vs 2');
select pg_temp.as_user(1);
select is(public.my_expectation(pg_temp.m(1))->'result'->>'real_goals', null, 'sin informe: goles null, no 0');
select is(public.my_expectation(pg_temp.m(2))->'result'->>'label', 'falso_humilde', '4 vs 8 = +4 falso humilde');
select pg_temp.as_user(4);
select is(public.my_expectation(pg_temp.m(1))->>'state', 'void', 'banquillo lesionado: anulado');
select pg_temp.as_user(5);
select is(public.my_expectation(pg_temp.m(1))->>'state', 'void', 'fuera de la alineación: anulado');
select is(public.match_expectations(pg_temp.m(1))->'worst', jsonb_build_array(pg_temp.p(2)), 'mayor brecha: p2');
select is(public.match_expectations(pg_temp.m(2))->'best', jsonb_build_array(pg_temp.p(1)), 'mayor sorpresa: p1');
select ok(not exists (select 1 from jsonb_array_elements(public.match_expectations(pg_temp.m(1))->'items') x
                       where x->>'player_id' in (pg_temp.p(4)::text, pg_temp.p(5)::text)), 'anulados fuera de la tabla');
select ok(public.match_expectations(pg_temp.m(1))::text !~ '(n_ratings|comment|ballot|"id")', 'sin claves de votos ni recibos');

-- 5b MVP (0118): p6 lo declara y lo gana en M1; p7 lo declara y no; el resto no declaró
reset role;
insert into public.award_votes (match_id, target_id, award)
select pg_temp.m(1), pg_temp.p(6), 'mvp'::public.award from generate_series(1, 3);
update public.match_expectations set mvp = true where match_id = pg_temp.m(1) and player_id in (pg_temp.p(6), pg_temp.p(7));
create function pg_temp.item(n int) returns jsonb language sql as $$
  select jsonb_build_object('exp', x->'exp_mvp', 'real', x->'real_mvp')
    from jsonb_array_elements(public.match_expectations(pg_temp.m(1))->'items') x where x->>'player_id' = pg_temp.p(n)::text $$;
set local role authenticated;
select is(pg_temp.item(6), '{"exp":true,"real":true}'::jsonb, 'p6: dijo sí y fue MVP');
select is(pg_temp.item(7), '{"exp":true,"real":false}'::jsonb, 'p7: dijo sí y no lo fue');
select is(pg_temp.item(1), '{"exp":null,"real":false}'::jsonb, 'p1: fila antigua sin declarar');
select pg_temp.as_user(6);
select is(public.my_expectation(pg_temp.m(1))->'result'->'real_mvp', 'true'::jsonb, 'my_expectation: p6 fue MVP');
reset role;
update public.matches set voting_closes_at = now() + interval '1 day' where id = pg_temp.m(1);
set local role authenticated;
select is(public.match_expectations(pg_temp.m(1)), null, 'votación abierta: ni declaración ni MVP');
select is(public.my_expectation(pg_temp.m(1))->'result', 'null'::jsonb, 'votación abierta: el ganador tampoco se entera');
reset role;
update public.matches set voting_closes_at = now() - interval '1 minute' where id = pg_temp.m(1);
delete from public.award_votes where match_id = pg_temp.m(1);
set local role authenticated;
select is(public.my_expectation(gen_random_uuid())->'mine', 'null'::jsonb, 'sin fila: mine null, sin error');

-- 6 estadísticas y premios
select is((select jsonb_build_object('n', j->'n', 'bias', j->'bias', 'mae', j->'mae', 'precision', j->'precision',
                                     'consolidated', j->'consolidated', 'ranked', j->'ranked')
             from public.player_humometer(pg_temp.p(1)) j),
  '{"n":3,"bias":0.00,"mae":2.67,"precision":77.78,"consolidated":true,"ranked":false}'::jsonb, 'p1: H 0, MAE 2,67, precisión 77,78');
select is((select (j->'n')::int from public.player_humometer(pg_temp.p(4)) j), 0, 'anulados fuera de las estadísticas');
select is(public.player_humometer(pg_temp.p(6))->'awards',
  jsonb_build_object('vendedor', '[]'::jsonb, 'humilde', jsonb_build_array(pg_temp.p(6)), 'realista', jsonb_build_array(pg_temp.p(7))),
  'sin H > 0 no hay vendedor; empate de H desempata el MAE; realista = menor MAE');
reset role;
update public.match_expectations set rating = case match_id when pg_temp.m(1) then 4 when pg_temp.m(2) then 6 else rating end
 where player_id = pg_temp.p(8);
set local role authenticated;
select is(public.player_humometer(pg_temp.p(6))->'awards'->'humilde', jsonb_build_array(pg_temp.p(6), pg_temp.p(8)), 'empate total: compartido');

-- 7 contrato
reset role;
select is(public.contract_confidence(79, 72, 65, 80, null), 74.68, 'sin Humómetro: igual que antes');
select is(public.contract_confidence(79, 72, 65, 80, 100), 75.95, 'con H = 100');
select pg_temp.as_user(9);
create temp table cs as select * from public.contract_series(911::smallint) where player_id = pg_temp.p(6);
select is((select confidence from cs where ord = 4), (select public.contract_confidence(n, f, m, a) from cs where ord = 4), '4 resueltos: no cambia');
select is((select confidence from cs where ord = 5), (select public.contract_confidence(n, f, m, a, 100 * (1 - 1 / 12.0)) from cs where ord = 5), '5 resueltos: entra H');

-- 8 prensa (como admin)
select lives_ok($$select public.press_generate()$$, 'press_generate');
select is((select count(*)::int from public.news where kind = 'humo' and match_id = pg_temp.m(1)), 1, 'una sola noticia humo por partido');
select is((select params->>'type' || ':' || (player_ids[1] = pg_temp.p(2))::text from public.news where event_key = 'humo:' || pg_temp.m(1)),
  'promesas:true', 'prioridad promesas sobre humilde');
select is((select params->>'type' from public.news where event_key = 'humo:' || pg_temp.m(2)), 'humilde', 'M2: humilde');
select ok(not exists (select 1 from public.news where kind = 'humo' and match_id = pg_temp.m(10)), 'sin noticia antes del cierre');

select * from finish();
rollback;
