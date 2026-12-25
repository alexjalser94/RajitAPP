begin;
create extension if not exists pgtap schema extensions;
select plan(148);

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
select ok(not has_function_privilege('authenticated', 'public.humo_delta(numeric)', 'execute')
          and not has_function_privilege('authenticated', 'public.humo_cats()', 'execute'), 'humo_delta y humo_cats internas');
select ok(not has_function_privilege('authenticated', 'public.humo_rows(uuid, uuid)', 'execute'), 'humo_rows interna');
select ok(not has_function_privilege('authenticated', 'public.humo_stats(smallint)', 'execute'), 'humo_stats interna');
select ok(not has_function_privilege('authenticated', 'public.contract_confidence(numeric, numeric, numeric, numeric, numeric)', 'execute'), 'confianza(5) interna');
select ok(has_function_privilege('authenticated', 'public.set_my_expectation(uuid, numeric, text, jsonb)', 'execute')
          and not has_function_privilege('anon', 'public.set_my_expectation(uuid, numeric, text, jsonb)', 'execute'), 'set_my_expectation: solo authenticated');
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

-- 2b importe por error (0123): cada límite, con el signo indiferente
select is(public.humo_delta(t.e), t.d, 'error ' || t.e || ' -> ' || t.d)
  from (values (0, 2), (0.25, 2), (-0.25, 2), (0.254, 2), (0.255, 1), (0.26, 1), (0.5, 1), (0.51, 0.5), (1, 0.5), (1.01, 0), (2, 0), (-2.01, -0.5),
               (3, -0.5), (3.01, -1), (4, -1), (-4, -1), (4.01, -2), (12, -2)) t(e, d);
select is(public.humo_delta(null), null, 'sin nota real no hay importe');

-- 3 guardar y rechazos (como p1, convocado)
set local role authenticated;
select pg_temp.as_user(1);
reset role;
insert into public.match_expectations (match_id, player_id, rating, goals, assists, mvp) values (pg_temp.m(10), pg_temp.p(1), 5, 1, 1, true);
set local role authenticated;
select is(public.my_expectation(pg_temp.m(10))->'mine',
  '{"rating":5.0,"goals":1,"assists":1,"mvp":true,"rules_version":1,"position":null,"extras":null}'::jsonb, 'pronóstico v1 abierto');
select is(public.my_expectation(pg_temp.m(10))->'positions', '["MED"]'::jsonb, 'posiciones registradas');
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 7.5, 'MED', '{"goles":2,"mvp":false}')$$, 'p1 lo edita');
select is(public.my_expectation(pg_temp.m(10))->'mine',
  '{"rating":7.5,"goals":2,"assists":null,"mvp":false,"rules_version":2,"position":"MED","extras":{"goles":2,"mvp":false}}'::jsonb,
  'editar lo pasa a v2 y rellena goals/mvp');
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 0, 'MED', '{"rojas":0,"nvp":true}')$$, 'cero y No son válidos; re-guardar sustituye');
select is(public.my_expectation(pg_temp.m(10))->'mine',
  '{"rating":0.0,"goals":null,"assists":null,"mvp":null,"rules_version":2,"position":"MED","extras":{"rojas":0,"nvp":true}}'::jsonb,
  'una sola fila: la última');
select is(public.my_expectation(pg_temp.m(10))->>'state', 'open', 'abierto antes del kickoff');
select is(public.my_expectation(pg_temp.m(10))->'result', 'null'::jsonb, 'sin resultado antes del cierre');
select throws_ok(format('select public.set_my_expectation(pg_temp.m(10), 7, %L, %L)', t.pos, t.x), 'P0001', t.err, t.d)
  from (values
    ('MED', '{"goles":1}', 'Elige exactamente dos categorías distintas.', 'una categoría'),
    ('MED', '{"goles":1,"goles":2}', 'Elige exactamente dos categorías distintas.', 'la misma dos veces'),
    ('MED', '{"goles":1,"mvp":true,"rojas":0}', 'Elige exactamente dos categorías distintas.', 'tres'),
    ('MED', '[1,2]', 'Elige exactamente dos categorías distintas.', 'no es un objeto'),
    ('MED', null, 'Elige exactamente dos categorías distintas.', 'sin categorías'),
    ('MED', '{"goles":1,"nada":1}', 'Alguna categoría no está disponible para tu posición.', 'inventada'),
    ('MED', '{"goles":1,"encajados":1}', 'Alguna categoría no está disponible para tu posición.', 'de portero siendo MED'),
    ('POR', '{"encajados":1,"mvp":true}', 'Elige una de tus posiciones registradas.', 'posición no registrada'),
    (null, '{"goles":1,"mvp":true}', 'Elige una de tus posiciones registradas.', 'sin posición'),
    ('MED', '{"goles":-1,"mvp":true}', 'Confirma un valor válido en las dos categorías.', 'negativo'),
    ('MED', '{"goles":21,"mvp":true}', 'Confirma un valor válido en las dos categorías.', 'sobre el máximo'),
    ('MED', '{"rojas":2,"mvp":true}', 'Confirma un valor válido en las dos categorías.', 'dos rojas'),
    ('MED', '{"goles":1.5,"mvp":true}', 'Confirma un valor válido en las dos categorías.', 'decimal'),
    ('MED', '{"goles":null,"mvp":true}', 'Confirma un valor válido en las dos categorías.', 'nulo no es 0'),
    ('MED', '{"goles":true,"mvp":true}', 'Confirma un valor válido en las dos categorías.', 'booleano en una numérica'),
    ('MED', '{"goles":1,"mvp":1}', 'Confirma un valor válido en las dos categorías.', 'número en un sí/no'),
    ('MED', '{"mvp":true,"nvp":true}', 'Esas dos categorías no se pueden combinar.', 'MVP sí + ÑVP sí'),
    ('MED', '{"dandy":true,"nvp":true}', 'Esas dos categorías no se pueden combinar.', 'Dandy sí + ÑVP sí')) t(pos, x, err, d);
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'MED', '{"mvp":false,"nvp":true}')$$, 'MVP no + ÑVP sí se puede');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), null, 'MED', '{"goles":1,"mvp":true}')$$, 'Confirma la nota.', 'sin nota');
reset role;
update public.players set positions = '{DEL,POR,MC}' where id = pg_temp.p(2);
set local role authenticated;
select pg_temp.as_user(2);
select is(public.my_expectation(pg_temp.m(10))->'positions', '["DEL","POR","MED"]'::jsonb, 'la favorita primero');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'POR', '{"encajados":0,"porteria_cero":true}')$$,
  'Esas dos categorías no se pueden combinar.', 'encajados + portería a cero');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'POR', '{"encajados":0,"goles":1}')$$,
  'Alguna categoría no está disponible para tu posición.', 'goles siendo POR');
select lives_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'POR', '{"encajados":0,"pen_parados":1}')$$, 'POR válido');
reset role;
delete from public.match_expectations where match_id = pg_temp.m(10) and player_id = pg_temp.p(2);
set local role authenticated;
select pg_temp.as_user(1);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 10.5, 'MED', '{"goles":0,"mvp":false}')$$, 'La nota debe estar entre -2 y 10 en pasos de 0,5.', 'nota 10,5');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), -2.5, 'MED', '{"goles":0,"mvp":false}')$$, 'La nota debe estar entre -2 y 10 en pasos de 0,5.', 'nota -2,5');
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7.3, 'MED', '{"goles":0,"mvp":false}')$$, 'La nota debe estar entre -2 y 10 en pasos de 0,5.', 'nota 7,3');
select throws_ok($$select public.set_my_expectation(pg_temp.m(11), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'El partido está cancelado.', 'cancelado');
select throws_ok($$select public.set_my_expectation(pg_temp.m(12), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'El partido aún no tiene hora de inicio.', 'sin kickoff');
select throws_ok($$select public.set_my_expectation(pg_temp.m(13), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'El Humómetro se cierra al empezar el partido.', 'kickoff pasado');
select throws_ok($$select public.set_my_expectation(pg_temp.m(1), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'El Humómetro se cierra al empezar el partido.', 'partido terminado');
reset role;
select set_config('t.pk', (select played_on::text || ' ' || kickoff::text from public.matches where id = pg_temp.m(10)), true);
update public.matches set played_on = ((now() + interval '1 millisecond') at time zone 'Europe/Madrid')::date,
       kickoff = ((now() + interval '1 millisecond') at time zone 'Europe/Madrid')::time where id = pg_temp.m(10);
select pg_sleep(0.01);
set local role authenticated;
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'El Humómetro se cierra al empezar el partido.', 'kickoff recién pasado (clock_timestamp)');
reset role;
update public.matches set played_on = current_setting('t.pk')::timestamp::date,
       kickoff = current_setting('t.pk')::timestamp::time where id = pg_temp.m(10);
set local role authenticated;
select pg_temp.as_user(4);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'DT solo');
select pg_temp.as_user(5);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'espectador');
select pg_temp.as_user(6);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'pendiente de aprobación');
select pg_temp.as_user(7);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.', 'banquillo lesionado');
select throws_ok($$select * from public.match_expectations$$, '42501', null, 'select directo denegado');

-- 3b kickoff movido al futuro tras votarse (0124): con un recibo no se reabre
reset role;
insert into public.ballots (match_id, voter_id) values (pg_temp.m(10), pg_temp.p(10));
set local role authenticated;
select pg_temp.as_user(1);
select throws_ok($$select public.set_my_expectation(pg_temp.m(10), 7, 'MED', '{"goles":0,"mvp":false}')$$, 'El Humómetro se cierra al empezar el partido.', 'con recibos: rechazado');
select is(public.my_expectation(pg_temp.m(10)) - 'mine' - 'calib' - 'positions' - 'eligible', '{"state":"locked","open":false,"result":null}'::jsonb, 'con recibos: ni abierto ni editable');
reset role;
delete from public.ballots where match_id = pg_temp.m(10);
set local role authenticated;

-- 4 privacidad antes del cierre (p2 no ve el de p1)
select pg_temp.as_user(2);
select is(public.match_expectations(pg_temp.m(10)), null, 'nadie ve pronósticos antes del cierre');
select is(public.my_expectation(pg_temp.m(10))->'mine', 'null'::jsonb, 'my_expectation solo devuelve lo propio');

-- 5 resolución (M1)
select is(public.my_expectation(pg_temp.m(1))->'result', '{"real_rating":3.20,"real_goals":0,"real_assists":1,"d_rating":-5.30,"d_goals":0,"d_assists":1,"label":"promesas","real_mvp":false,"extras":null,"delta":null}'::jsonb,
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
select is(public.contract_confidence(79, 72, 65, 80, null), 74.3158, 'sin objetivos: pesos renormalizados');
select is(public.contract_confidence(79, 72, 65, 80, 100), 75.60, 'con O = 100');
select pg_temp.as_user(9);
create temp table cs as select * from public.contract_series(911::smallint) where player_id = pg_temp.p(6);
select is((select confidence from cs where ord = 4), (select public.contract_confidence(n, f, m, a) from cs where ord = 4), '4 resueltos: sin Humómetro');
select is((select confidence from cs where ord = 5), (select public.contract_confidence(n, f, m, a) from cs where ord = 5), '5 resueltos: el Humómetro ya no pesa');

-- 8 prensa (como admin)
select lives_ok($$select public.press_generate()$$, 'press_generate');
select is((select count(*)::int from public.news where kind = 'humo' and match_id = pg_temp.m(1)), 1, 'una sola noticia humo por partido');
select is((select params->>'type' || ':' || (player_ids[1] = pg_temp.p(2))::text from public.news where event_key = 'humo:' || pg_temp.m(1)),
  'promesas:true', 'prioridad promesas sobre humilde');
select is((select params->>'type' from public.news where event_key = 'humo:' || pg_temp.m(2)), 'humilde', 'M2: humilde');
select ok(not exists (select 1 from public.news where kind = 'humo' and match_id = pg_temp.m(10)), 'sin noticia antes del cierre');

-- 9 reglas v2 (0123). M6 resuelto: p1 portero 6 vs 6 y clava las dos; p2 10 vs 6; p3 con 2 notas; p4 banquillo; p5 sin
-- ser portero; p8 v1 clavado. M7 cancelado. Todo lo anterior a esta sección es v1.
select is((select count(*)::int from public.market_extras(null) where source = 'humo'), 0, 'v1 no paga nunca');
select is((select (j->>'eur')::numeric from public.player_humometer(pg_temp.p(1)) j), 0::numeric, 'v1: balance 0');
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by) values
  (pg_temp.m(6), 6, current_date - 1, '00:00', 'V2', true, true, false, 2, 0, now() - interval '1 minute', pg_temp.p(9)),
  (pg_temp.m(7), 7, current_date - 1, '00:00', 'V2 cancelado', true, false, true, 0, 0, now() - interval '1 minute', pg_temp.p(9));
insert into public.attendance (match_id, player_id, role, goalkeeper)
select pg_temp.m(6), pg_temp.p(n), (case when n = 4 then 'injured_bench' else 'played' end)::public.attendance_role, n = 1 from unnest(array[1, 2, 3, 4, 5, 8]) n;
insert into public.ballots (match_id, voter_id) select pg_temp.m(6), pg_temp.p(v) from generate_series(10, 12) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(6), pg_temp.p(n), 'player'::public.rating_kind, 6, case when n = 5 then '{mago}' else '{}' end::text[] from unnest(array[1, 2, 4, 5, 8]) n, generate_series(1, 3)
union all select pg_temp.m(6), pg_temp.p(3), 'player', 7, '{}'::text[] from generate_series(1, 2);
insert into public.match_reports (match_id, player_id, goals, yellow_cards, goals_conceded, pen_saved) values
  (pg_temp.m(6), pg_temp.p(1), 0, 0, 0, 1), (pg_temp.m(6), pg_temp.p(2), 2, 1, 0, 0), (pg_temp.m(6), pg_temp.p(5), 0, 0, 0, 0);
insert into public.match_expectations (match_id, player_id, rating, goals, assists, position, extras, rules_version) values
  (pg_temp.m(6), pg_temp.p(1), 6, null, null, 'POR', '{"porteria_cero":true,"pen_parados":1}', 2),
  (pg_temp.m(6), pg_temp.p(2), 10, 2, null, 'DEL', '{"goles":2,"amarillas":0}', 2),
  (pg_temp.m(6), pg_temp.p(3), 7, null, 0, 'MED', '{"asistencias":0,"mvp":false}', 2),
  (pg_temp.m(6), pg_temp.p(4), 6, 0, null, 'MED', '{"goles":0,"rojas":0}', 2),
  (pg_temp.m(6), pg_temp.p(5), 5, null, null, 'POR', '{"encajados":0,"chapas_pos":3}', 2),
  (pg_temp.m(7), pg_temp.p(1), 6, 0, null, 'MED', '{"goles":0,"rojas":0}', 2);
insert into public.match_expectations (match_id, player_id, rating, goals, assists) values (pg_temp.m(6), pg_temp.p(8), 6, 0, 0);
select throws_ok($$insert into public.match_expectations (match_id, player_id, rating, rules_version) values (pg_temp.m(1), pg_temp.p(9), 6, 2)$$, '23514', null, 'v2 exige posición y categorías');
create function pg_temp.hum() returns jsonb language sql as $$
  select jsonb_object_agg(pl.display_name, e.delta) from public.market_extras(null) e join public.players pl on pl.id = e.player_id where e.source = 'humo' $$;
select is(pg_temp.hum(), '{"HU01":2,"HU02":-1,"HU05":0.5}'::jsonb, 'paga v2 con nota real; ni sin nota, ni banquillo, ni cancelado, ni v1');
select results_eq($$select player_id, match_id, delta from public.market_extras(null) where source = 'humo' order by 1, 2$$,
  $$select player_id, match_id, delta from public.humo_rows() where delta <> 0 order by 1, 2$$, 'el mercado paga lo mismo que muestra humo_rows');
select results_eq($$select m.player_id, m.delta - s.delta from public.market_moves(null) m join public.market_moves_sport(null) s using (player_id, match_id)
                     where m.delta <> s.delta order by 1$$,
  $$select pg_temp.p(n), d from (values (1, 2.0), (2, -1.0), (5, 0.5)) v(n, d) order by 1$$, 'entra una vez en market_moves y no en market_moves_sport');
select is((select count(*)::int from public.market_extras(extract(year from current_date - 1)::int - 1) where source = 'humo'), 0, 'filtra por año');
create function pg_temp.ex(n int) returns jsonb language sql as $$
  select x->'extras' from jsonb_array_elements(public.match_expectations(pg_temp.m(6))->'items') x where x->>'player_id' = pg_temp.p(n)::text $$;
select is(pg_temp.ex(1), '[{"key":"porteria_cero","exp":true,"real":true,"ok":true},{"key":"pen_parados","exp":1,"real":1,"ok":true}]'::jsonb, 'portero: 2 de 2');
select is(pg_temp.ex(2), '[{"key":"goles","exp":2,"real":2,"ok":true},{"key":"amarillas","exp":0,"real":1,"ok":false}]'::jsonb, 'delantero: 1 de 2');
select is(pg_temp.ex(3), '[{"key":"asistencias","exp":0,"real":null,"ok":null},{"key":"mvp","exp":false,"real":null,"ok":null}]'::jsonb, 'sin informe ni k: no evaluables');
select is(pg_temp.ex(5), '[{"key":"encajados","exp":0,"real":null,"ok":null},{"key":"chapas_pos","exp":3,"real":3,"ok":true}]'::jsonb, 'sin jugar de portero: no evaluable');
select is(pg_temp.ex(8), 'null'::jsonb, 'v1: sin categorías');
select is((select jsonb_build_object('r', x->'real_goals', 'a', x->'real_assists') from jsonb_array_elements(public.match_expectations(pg_temp.m(6))->'items') x
            where x->>'player_id' = pg_temp.p(1)::text), '{"r":null,"a":null}'::jsonb, 'reales solo de lo pronosticado');
select is((select jsonb_build_object('eur', j->'eur', 'extras', j->'extras', 'h100', j->'h100') from public.player_humometer(pg_temp.p(2)) j),
  '{"eur":-1,"extras":{"n":2,"ok":1},"h100":100}'::jsonb, 'p2: balance, categorías y medidor saturado');
select is((select j->'h100' from public.player_humometer(pg_temp.p(1)) j), '50'::jsonb, 'p1: sesgo 0 = 50');
select is((select jsonb_build_object('n', j->'n', 'p', j->'precision', 'h', j->'h100') from public.player_humometer(pg_temp.p(3)) j),
  '{"n":0,"p":null,"h":null}'::jsonb, 'p3: resueltos sin nota real = null, no 0');
select ok((select t.ok from public.trophy_status_humo(pg_temp.p(1)) t where t.key = 'humo_bola'), 'bola: nota y las 2 categorías');
select lives_ok($$select public.press_generate()$$, 'press_generate v2');
select is((select params->>'type' || ':' || (player_ids[1] = pg_temp.p(1))::text from public.news where event_key = 'humo:' || pg_temp.m(6)), 'plan:true', 'noticia plan en v2');
update public.match_reports set pen_saved = 0 where match_id = pg_temp.m(6) and player_id = pg_temp.p(1);
select is(pg_temp.hum()->'HU01', '2'::jsonb, 'fallar una categoría no cambia el importe');
select ok(not (select t.ok from public.trophy_status_humo(pg_temp.p(1)) t where t.key = 'humo_bola'), 'bola: 1 de 2 no vale');
update public.matches set voting_closes_at = now() + interval '1 day' where id = pg_temp.m(6);
select is(pg_temp.hum(), null, 'votación abierta: aún no paga');

select * from finish();
rollback;
