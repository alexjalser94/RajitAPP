begin;
create extension if not exists pgtap with schema extensions;
-- tests: partidos de prueba anteriores al corte y reglas v1, sea cual sea la antigüedad de la BD (0115)
update private.mission_seed set since = '-infinity', v2_since = 'infinity' where true;
select plan(54);

-- 0095: misiones secretas. p1..p4 jugadores confirmados, p5 DT, p6 sin inscripción, p7 espectador.
insert into auth.users (id, email)
select ('a9500000-0000-0000-0000-00000000000' || n)::uuid, 'ms' || n || '@rajitapp.vercel.app' from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b9500000-0000-0000-0000-00000000000' || n)::uuid, ('a9500000-0000-0000-0000-00000000000' || n)::uuid,
       'ms' || n, '@ms' || n, '{MC}'::public.player_position[], 'x/a.png', true, now() - interval '60 days'
  from generate_series(1, 7) n;
-- M1: empieza en 12 h (ventana abierta); M2: en 5 días (demasiado pronto); M3: terminado y con votación cerrada.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c9500000-0000-0000-0000-000000000001', (now() at time zone 'Europe/Madrid' + interval '12 hours')::date,
   (now() at time zone 'Europe/Madrid' + interval '12 hours')::time, 'Ventana', true, false, 0, 0, now() + interval '5 days'),
  ('c9500000-0000-0000-0000-000000000002', current_date + 5, '20:00', 'Pronto', true, false, 0, 0, now() + interval '9 days'),
  ('c9500000-0000-0000-0000-000000000003', current_date - 3, '20:00', 'Hecho', true, true, 3, 1, now() - interval '1 day');
insert into public.match_signups (match_id, player_id, status, signup_role)
select m, ('b9500000-0000-0000-0000-00000000000' || n)::uuid, 'approved',
       case n when 5 then 'coach' when 7 then 'spectator' else 'player' end
  from unnest(array['c9500000-0000-0000-0000-000000000001', 'c9500000-0000-0000-0000-000000000002']::uuid[]) m,
       unnest(array[1, 2, 3, 4, 5, 7]) n;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select ok(public.my_mission('c9500000-0000-0000-0000-000000000001') ? 'key', 'p1 recibe su misión en la ventana');
select is(public.my_mission('c9500000-0000-0000-0000-000000000001')->>'state', 'pending', 'pendiente antes del cierre');
select is(public.my_mission('c9500000-0000-0000-0000-000000000001')->>'role', 'player', 'rol jugador');
select ok(not (public.my_mission('c9500000-0000-0000-0000-000000000001') ? 'player_id'), 'sin id de jugador en la respuesta');
select is(public.my_mission('c9500000-0000-0000-0000-000000000002'), null, 'demasiado pronto: null');
select throws_ok($$select * from public.mission_assignments$$, '42501', null, 'select directo denegado');
select throws_ok($$select * from public.mission_results(null)$$, '42501', null, 'mission_results interna');
select throws_ok($$select * from public.market_extras(null)$$, '42501', null, 'market_extras interna');
select is(public.match_missions('c9500000-0000-0000-0000-000000000001'), null, 'sin expedientes antes del cierre');
select is(jsonb_array_length(public.mission_profile('b9500000-0000-0000-0000-000000000001')->'history'), 0,
  'el perfil no muestra la misión sin desclasificar');
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is(public.my_mission('c9500000-0000-0000-0000-000000000001'), null, 'sin inscripción: null');
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select is(public.my_mission('c9500000-0000-0000-0000-000000000001'), null, 'espectador: null');
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is(public.my_mission('c9500000-0000-0000-0000-000000000001'), null, 'DT inscrito sin coach_player_id: sin misión de DT');
reset role;
update public.matches set coach_player_id = 'b9500000-0000-0000-0000-000000000005' where id = 'c9500000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is(public.my_mission('c9500000-0000-0000-0000-000000000001')->>'role', 'coach', 'DT recibe misión de DT');
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select ok(public.my_mission('c9500000-0000-0000-0000-000000000002') is null
          and public.my_mission('c9500000-0000-0000-0000-000000000001') is not null, 'p2 recibe la suya');
select is(jsonb_array_length(public.mission_profile('b9500000-0000-0000-0000-000000000001')->'history'), 0,
  'otro jugador no ve la misión de p1');

reset role;
select is((select count(*) from public.mission_assignments where match_id = 'c9500000-0000-0000-0000-000000000001'), 3::bigint,
  'una fila por jugador que la pidió');
select ok((select bool_and(c.role = a.role) from public.mission_assignments a join public.mission_catalog() c on c.key = a.mission_key),
  'misión compatible con el rol');
select ok((select bool_and(a.reward = (public.mission_params()->'reward'->>a.difficulty)::numeric
                           and a.xp = (public.mission_params()->'xp'->>a.difficulty)::int) from public.mission_assignments a),
  'recompensa y XP según dificultad');
select results_eq($$select * from public.mission_pick('c9500000-0000-0000-0000-000000000001', 'b9500000-0000-0000-0000-000000000003', 'player')$$,
  $$select * from public.mission_pick('c9500000-0000-0000-0000-000000000001', 'b9500000-0000-0000-0000-000000000003', 'player')$$,
  'sorteo estable');
select ok((select mission_key from public.mission_assignments where player_id = 'b9500000-0000-0000-0000-000000000001') =
          (select mission_key from public.mission_pick('c9500000-0000-0000-0000-000000000001', 'b9500000-0000-0000-0000-000000000001', 'player')),
  'la asignación coincide con el sorteo');

-- Cancelar y reconfirmar: sin reroll.
create temp table k1 as select mission_key, assigned_at from public.mission_assignments where player_id = 'b9500000-0000-0000-0000-000000000001';
grant select on k1 to authenticated;
update public.match_signups set status = 'absent' where player_id = 'b9500000-0000-0000-0000-000000000001'
   and match_id = 'c9500000-0000-0000-0000-000000000001';
update public.match_signups set status = 'approved' where player_id = 'b9500000-0000-0000-0000-000000000001'
   and match_id = 'c9500000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.my_mission('c9500000-0000-0000-0000-000000000001')->>'key', (select mission_key from k1), 'sin reroll al reconfirmar');
reset role;
select is((select assigned_at from public.mission_assignments where player_id = 'b9500000-0000-0000-0000-000000000001'),
  (select assigned_at from k1), 'misma fila');

-- Partido iniciado sin asignación previa: p3 ya no recibe misión.
update public.matches set played_on = current_date - 1 where id = 'c9500000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.my_mission('c9500000-0000-0000-0000-000000000001'), null, 'tras el inicio, sin asignación previa: null');
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.my_mission('c9500000-0000-0000-0000-000000000001')->>'key', (select mission_key from k1), 'con asignación previa se conserva');
reset role;

-- M3: p1 8 (Exhibición, cumplida), p2 4 (No estorbes, fallida), p3 6 sin informe (Abre la lata, pendiente),
-- p4 no jugó (Futbolista por un día, anulada), p5 DT con 3 notas (Tres puntitos 3-1, cumplida). Reto p2-p1 (paquetes 1 €).
insert into public.attendance (match_id, player_id, role)
select 'c9500000-0000-0000-0000-000000000003', ('b9500000-0000-0000-0000-00000000000' || n)::uuid, 'played' from unnest(array[1, 2, 3, 6]) n;
insert into public.attendance (match_id, player_id, role) values
  ('c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000005', 'injured_bench');
update public.matches set coach_player_id = 'b9500000-0000-0000-0000-000000000005' where id = 'c9500000-0000-0000-0000-000000000003';
insert into public.ballots (match_id, voter_id)
select 'c9500000-0000-0000-0000-000000000003', ('b9500000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 3) n;
insert into public.ratings (match_id, target_id, kind, score)
select 'c9500000-0000-0000-0000-000000000003', ('b9500000-0000-0000-0000-00000000000' || t)::uuid, k::public.rating_kind, s
  from (values (1, 'player', 8), (2, 'player', 4), (3, 'player', 6), (5, 'coach', 7)) v(t, k, s), generate_series(1, 3);
insert into public.match_reports (match_id, player_id, goals) values
  ('c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000001', 1),
  ('c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000002', 0);
insert into public.mission_assignments (id, match_id, player_id, role, mission_key, difficulty, reward, xp) values
  ('d9500000-0000-0000-0000-000000000001', 'c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000001', 'player', 'exhibicion', 'dificil', 5, 50),
  ('d9500000-0000-0000-0000-000000000002', 'c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000002', 'player', 'no_estorbes', 'facil', 1, 10),
  ('d9500000-0000-0000-0000-000000000003', 'c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000003', 'player', 'abre_lata', 'media', 3, 30),
  ('d9500000-0000-0000-0000-000000000004', 'c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000004', 'player', 'futbolista_dia', 'media', 3, 30),
  ('d9500000-0000-0000-0000-000000000005', 'c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000005', 'coach', 'tres_puntitos', 'media', 3, 30);
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status) values
  ('c9500000-0000-0000-0000-000000000003', 'b9500000-0000-0000-0000-000000000002', 'b9500000-0000-0000-0000-000000000001', 'paquetes', 1, 'accepted');
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000006","role":"authenticated"}', true);

select results_eq($$select assignment_id, state from public.mission_results('c9500000-0000-0000-0000-000000000003') order by 1$$,
  $$values ('d9500000-0000-0000-0000-000000000001'::uuid, 'completed'), ('d9500000-0000-0000-0000-000000000002'::uuid, 'failed'),
           ('d9500000-0000-0000-0000-000000000003'::uuid, 'pending'), ('d9500000-0000-0000-0000-000000000004'::uuid, 'void'),
           ('d9500000-0000-0000-0000-000000000005'::uuid, 'completed')$$,
  'cumplida, fallida, informe pendiente, anulada y DT');
select results_eq($$select source, player_id, delta from public.market_extras(null) where match_id = 'c9500000-0000-0000-0000-000000000003' order by source, player_id$$,
  $$values ('challenge', 'b9500000-0000-0000-0000-000000000001'::uuid, 1::numeric), ('challenge', 'b9500000-0000-0000-0000-000000000002'::uuid, -1::numeric),
           ('mission', 'b9500000-0000-0000-0000-000000000001'::uuid, 5::numeric), ('mission', 'b9500000-0000-0000-0000-000000000005'::uuid, 3::numeric)$$,
  'extras: reto + misiones cumplidas; fallida, pendiente y anulada no pagan');
select is((select count(*) from public.market_extras(null) where source = 'mission' and ref_id = 'd9500000-0000-0000-0000-000000000001'), 1::bigint,
  'una sola línea por asignación');
select results_eq($$select * from public.market_extras(null) order by 1, 2, 3, 4$$, $$select * from public.market_extras(null) order by 1, 2, 3, 4$$,
  'liquidación idempotente');
select is((select delta from public.market_moves() where match_id = 'c9500000-0000-0000-0000-000000000003' and player_id = 'b9500000-0000-0000-0000-000000000001'),
  (select delta from public.market_moves_sport(null) where match_id = 'c9500000-0000-0000-0000-000000000003' and player_id = 'b9500000-0000-0000-0000-000000000001') + 6,
  'market_moves suma reto y misión una vez');
-- Pasado el plazo de informes, la pendiente sin informe queda anulada (nunca falla por métrica que falta).
update public.matches set voting_closes_at = now() - interval '4 days' where id = 'c9500000-0000-0000-0000-000000000003';
select is((select state from public.mission_results('c9500000-0000-0000-0000-000000000003') where assignment_id = 'd9500000-0000-0000-0000-000000000003'),
  'void', 'sin informe tras el plazo: anulada');
-- «No hacer» sin informe tras el plazo: fallida (decisión del dueño).
update public.mission_assignments set mission_key = 'buen_ciudadano' where id = 'd9500000-0000-0000-0000-000000000003';
select is((select state from public.mission_results('c9500000-0000-0000-0000-000000000003') where assignment_id = 'd9500000-0000-0000-0000-000000000003'),
  'failed', '«no hacer» sin informe tras el plazo: fallida');
update public.mission_assignments set mission_key = 'abre_lata' where id = 'd9500000-0000-0000-0000-000000000003';
-- Votación abierta: nada desclasificado ni pagado.
update public.matches set voting_closes_at = now() + interval '1 day' where id = 'c9500000-0000-0000-0000-000000000003';
select is((select count(*) from public.market_extras(null) where source = 'mission'), 0::bigint, 'sin results_visible no paga');
select ok((select bool_and(state = 'pending' and not revealed) from public.mission_results('c9500000-0000-0000-0000-000000000003')),
  'sin results_visible todo pendiente');
set local role authenticated;
select is(public.match_missions('c9500000-0000-0000-0000-000000000003'), null, 'expedientes ocultos con la votación abierta');
reset role;
update public.matches set voting_closes_at = now() - interval '1 day' where id = 'c9500000-0000-0000-0000-000000000003';

-- Desclasificación: p6 jugó sin abrir el sobre → se materializa; p7 (no participó) no recibe nada.
set local role authenticated;
select is(jsonb_array_length(public.match_missions('c9500000-0000-0000-0000-000000000003')), 6, 'expedientes: 5 + el materializado');
select is((select count(*)::int from jsonb_array_elements(public.match_missions('c9500000-0000-0000-0000-000000000003'))), 6, 'materializar es idempotente');
select is((public.mission_profile('b9500000-0000-0000-0000-000000000001')->>'xp')::int, 50, 'perfil: XP de la cumplida');
select is((public.mission_profile('b9500000-0000-0000-0000-000000000004')->>'valid')::int, 0, 'la anulada no cuenta');
select is((public.mission_profile('b9500000-0000-0000-0000-000000000002')->>'completed')::int, 0, 'la fallida da 0');
select is((select player_id from public.mission_ranking() where pos = 1), 'b9500000-0000-0000-0000-000000000001'::uuid, 'ranking por XP');
reset role;
select ok(exists (select 1 from public.mission_assignments where player_id = 'b9500000-0000-0000-0000-000000000006')
          and not exists (select 1 from public.mission_assignments where player_id = 'b9500000-0000-0000-0000-000000000007'),
  'solo se materializa a quien participó');

-- Permisos y aislamiento de los votos.
select ok(not has_function_privilege('authenticated', 'public.mission_pick(uuid, uuid, text, jsonb)', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_results(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_hash(uuid, uuid, text)', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_role(uuid, uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_catalog()', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_materialize(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_since()', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_ctx(uuid[])', 'execute')
          and not has_function_privilege('anon', 'public.my_mission(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.match_missions(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.mission_ranking()', 'execute')
          and has_function_privilege('authenticated', 'public.my_mission(uuid)', 'execute')
          and not has_table_privilege('authenticated', 'public.mission_assignments', 'select')
          and not has_table_privilege('service_role', 'private.mission_seed', 'select'), 'permisos');
select is_empty($$select 1 from pg_constraint where conrelid = 'public.mission_assignments'::regclass and contype = 'f'
                   and confrelid in ('public.ratings'::regclass, 'public.ballots'::regclass, 'public.award_votes'::regclass)$$,
  'sin vínculo con tablas de voto');

-- Materialización desde press_generate (sin abrir Expedientes).
reset role;
update public.matches set voting_closes_at = now() - interval '4 days' where id = 'c9500000-0000-0000-0000-000000000003';
delete from public.mission_assignments where match_id = 'c9500000-0000-0000-0000-000000000003' and player_id = 'b9500000-0000-0000-0000-000000000006';
update public.press_state set last_run = '-infinity';
create temp table mx0 as select * from public.market_extras(null);
create temp table mr0 as select assignment_id, state from public.mission_results(null);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9500000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.press_feed();
reset role;
select ok(exists (select 1 from public.mission_assignments where match_id = 'c9500000-0000-0000-0000-000000000003' and player_id = 'b9500000-0000-0000-0000-000000000006'),
  'press_generate materializa las misiones pendientes');
-- Fijado (mission_settle desde press_generate): mismo resultado, idempotente y no se recalcula.
select ok(not exists (select 1 from public.mission_assignments where match_id = 'c9500000-0000-0000-0000-000000000003' and settled_status is null),
  'press_generate fija las misiones fuera de plazo');
select is(public.mission_settle(null), 0, 'mission_settle idempotente');
select results_eq($$select * from public.market_extras(null) order by 1, 2, 3, 4$$, $$select * from mx0 order by 1, 2, 3, 4$$,
  'market_extras igual antes y después de fijar');
select results_eq($$select assignment_id, state from public.mission_results(null) where assignment_id <> 'd9500000-0000-0000-0000-000000000006' and assignment_id in (select assignment_id from mr0) order by 1$$,
  $$select assignment_id, state from mr0 where assignment_id <> 'd9500000-0000-0000-0000-000000000006' order by 1$$, 'estados fijados = derivados');
update public.mission_assignments set mission_key = 'dios_existe' where id = 'd9500000-0000-0000-0000-000000000001';
select is((select state from public.mission_results(null) where assignment_id = 'd9500000-0000-0000-0000-000000000001'), 'completed',
  'el resultado fijado no cambia');
update public.mission_assignments set settled_status = null where id = 'd9500000-0000-0000-0000-000000000001';
select is((select state from public.mission_results(null) where assignment_id = 'd9500000-0000-0000-0000-000000000001'), 'failed',
  'lo no fijado se sigue derivando');
update public.mission_assignments set mission_key = 'exhibicion' where id = 'd9500000-0000-0000-0000-000000000001';
-- Corte: partidos cuya ventana es anterior a mission_since() no tienen misiones.
update private.mission_seed set since = now() + interval '1 day';
delete from public.mission_assignments where match_id = 'c9500000-0000-0000-0000-000000000003' and player_id = 'b9500000-0000-0000-0000-000000000006';
set local role authenticated;
select is(public.match_missions('c9500000-0000-0000-0000-000000000003'), null, 'partido anterior al corte: match_missions null');
select is(jsonb_array_length(public.mission_profile('b9500000-0000-0000-0000-000000000001')->'history'), 0,
  'partido anterior al corte: fuera del perfil');
reset role;
select ok(not exists (select 1 from public.mission_assignments where match_id = 'c9500000-0000-0000-0000-000000000003' and player_id = 'b9500000-0000-0000-0000-000000000006'),
  'partido anterior al corte: no inserta');

select * from finish();
rollback;
