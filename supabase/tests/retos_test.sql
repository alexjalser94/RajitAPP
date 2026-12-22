begin;
create extension if not exists pgtap with schema extensions;
select plan(76);

-- 0090: retos entre jugadores. p1..p5 convocados (player), p6 DT, p8 espectador, p9 sin inscripción.
insert into auth.users (id, email)
select ('a9000000-0000-0000-0000-00000000000' || n)::uuid, 'rt' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b9000000-0000-0000-0000-00000000000' || n)::uuid, ('a9000000-0000-0000-0000-00000000000' || n)::uuid,
       'rt' || n, '@rt' || n, '{MC}'::public.player_position[], 'x/a.png', true, now() - interval '60 days'
  from generate_series(1, 9) n;
-- M1 futuro (abierto); M2 y M3 terminados, votación cerrada, >= 3 recibos.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c9000000-0000-0000-0000-000000000001', current_date + 2, '20:00', 'Futuro', true, false, 0, 0, now() + interval '5 days'),
  ('c9000000-0000-0000-0000-000000000002', current_date - 3, '20:00', 'Hecho', true, true, 4, 1, now() - interval '4 days'),
  ('c9000000-0000-0000-0000-000000000003', current_date - 2, '20:00', 'Sin informe', true, true, 1, 0, now() - interval '1 day'),
  ('c9000000-0000-0000-0000-000000000004', current_date - 1, '20:00', 'Sin k', true, true, 2, 0, now() - interval '1 day');
insert into public.match_signups (match_id, player_id, status, signup_role)
select 'c9000000-0000-0000-0000-000000000001', ('b9000000-0000-0000-0000-00000000000' || n)::uuid, 'approved',
       case n when 6 then 'coach' when 8 then 'spectator' else 'player' end
  from unnest(array[1, 2, 3, 4, 5, 6, 8]) n;

-- Flujo como p1.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000001', 'paquetes', 5)$$,
  'No puedes retarte a ti mismo.', 'no retarse a sí mismo');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000006', 'paquetes', 5)$$,
  'Ese jugador no está convocado para jugar este partido.', 'DT no elegible');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000008', 'paquetes', 5)$$,
  'Ese jugador no está convocado para jugar este partido.', 'espectador no elegible');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000009', 'paquetes', 5)$$,
  'Ese jugador no está convocado para jugar este partido.', 'sin inscripción no elegible');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000002', 'paquetes', 2)$$,
  'El importe debe ser 1, 3, 5 o 10 €.', 'importe no válido');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000002', 'fantasy', 5)$$,
  'Modalidad de reto no válida.', 'modalidad no válida');
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000002', 'paquetes', 5)$$,
  'p1 reta a p2');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000003', 'killers', 1)$$,
  'Ya tienes una solicitud de reto pendiente en este partido.', 'una sola solicitud pendiente enviada');
select is((public.match_challenges('c9000000-0000-0000-0000-000000000001')->'pending'->0->>'status'), 'pending', 'p1 ve su pendiente');

-- p6 (DT) no puede retar; p3 y p4 retan a p2 y p1.
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000001', 'paquetes', 5)$$,
  'Solo pueden retar los jugadores convocados para jugar este partido.', 'DT no puede retar');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000002', 'killers', 3)$$,
  'p3 reta a p2 (varias entrantes)');
select throws_ok($$select * from public.challenges$$, '42501', null, 'select directo denegado');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000001', 'egos', 1)$$,
  'p4 reta a p1 (p1 con saliente pendiente)');

-- p2 acepta el de p1: se cancelan los pendientes de ambos.
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.challenge_respond((select (x->>'id')::uuid from jsonb_array_elements(
    public.match_challenges('c9000000-0000-0000-0000-000000000001')->'pending') x
   where x->>'sender_id' = 'b9000000-0000-0000-0000-000000000001'), true)$$, 'p2 acepta a p1');
select is(jsonb_array_length(public.match_challenges('c9000000-0000-0000-0000-000000000001')->'pending'), 0,
  'aceptar cancela el resto de pendientes de p2');
select is(public.match_challenges('c9000000-0000-0000-0000-000000000001')->'accepted'->0->>'state', 'pending_result', 'aceptado pendiente de resultado');
select is((public.match_challenges('c9000000-0000-0000-0000-000000000001')->>'can_challenge')::boolean, false, 'p2 ya no puede retar');

reset role;
select results_eq($$select sender_id, status from public.challenges where match_id = 'c9000000-0000-0000-0000-000000000001' order by created_at, sender_id$$,
  $$values ('b9000000-0000-0000-0000-000000000001'::uuid, 'accepted'), ('b9000000-0000-0000-0000-000000000003'::uuid, 'cancelled'),
           ('b9000000-0000-0000-0000-000000000004'::uuid, 'cancelled')$$, 'estados tras aceptar');
-- Pendiente colado (sin RPC) hacia p5 desde p1: p5 no puede aceptarlo porque p1 ya tiene aceptado.
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake) values
  ('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000005', 'paquetes', 1);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$select public.challenge_respond((select (x->>'id')::uuid from jsonb_array_elements(
    public.match_challenges('c9000000-0000-0000-0000-000000000001')->'pending') x), true)$$,
  'Alguno de los dos ya tiene un reto aceptado en este partido.', 'no aceptar si alguno ya tiene aceptado');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000001', 'paquetes', 1)$$,
  'Ese jugador ya tiene un reto aceptado en este partido.', 'no retar a quien tiene aceptado');
select ok(not exists (select 1 from jsonb_array_elements(public.match_challenges('c9000000-0000-0000-0000-000000000001')->'rivals') x
                       where x->>'id' in ('b9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000002',
                                          'b9000000-0000-0000-0000-000000000006', 'b9000000-0000-0000-0000-000000000008')),
  'rivales sin aceptados, DT ni espectador');
-- p5 reta a p3; p3 rechaza; p5 no puede repetir ni p3 le aparece. p5 reta a p4 y retira.
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000003', 'conos', 10)$$, 'p5 reta a p3');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.challenge_respond((select (x->>'id')::uuid from jsonb_array_elements(
    public.match_challenges('c9000000-0000-0000-0000-000000000001')->'pending') x where (x->>'incoming')::boolean), false)$$, 'p3 rechaza');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000003', 'conos', 10)$$,
  'Ese jugador ya rechazó tu reto en este partido.', 'no repetir tras rechazo');
select ok(not exists (select 1 from jsonb_array_elements(public.match_challenges('c9000000-0000-0000-0000-000000000001')->'rivals') x
                       where x->>'id' = 'b9000000-0000-0000-0000-000000000003'), 'quien rechazó no se ofrece');
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000004', 'lenadores', 3)$$, 'p5 reta a p4');
select lives_ok($$select public.challenge_withdraw((select (x->>'id')::uuid from jsonb_array_elements(
    public.match_challenges('c9000000-0000-0000-0000-000000000001')->'pending') x where not (x->>'incoming')::boolean))$$, 'p5 retira');
select throws_ok($$select public.challenge_withdraw((select id from public.challenges limit 1))$$, '42501', null, 'retirar sin RPC: sin permiso');

-- Permisos.
select ok(not has_function_privilege('authenticated', 'public.challenge_results(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.challenge_eligible(uuid, uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.challenge_free_value(uuid, uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.challenge_value(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.challenge_open(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.challenge_player_rows()', 'execute')
          and not has_function_privilege('authenticated', 'public.market_extras(int)', 'execute'), 'internas sin grant');
select ok(not has_function_privilege('anon', 'public.challenge_send(uuid, uuid, text, numeric)', 'execute')
          and not has_function_privilege('anon', 'public.challenge_respond(uuid, boolean)', 'execute')
          and not has_function_privilege('anon', 'public.match_challenges(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.challenge_ranking()', 'execute')
          and has_function_privilege('authenticated', 'public.challenge_send(uuid, uuid, text, numeric)', 'execute'), 'anon sin ejecución');

-- Tras el inicio: nada nuevo y el pendiente se ve caducado.
reset role;
update public.challenges set status = 'pending' where sender_id = 'b9000000-0000-0000-0000-000000000005' and status = 'withdrawn';
update public.matches set played_on = current_date - 1 where id = 'c9000000-0000-0000-0000-000000000001';
set local role authenticated;
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000003', 'paquetes', 1)$$,
  'Los retos se cierran al empezar el partido.', 'nada tras el inicio');
select is(public.match_challenges('c9000000-0000-0000-0000-000000000001')->'pending'->0->>'status', 'expired', 'pendiente caducado al leer');
-- Cancelado: el aceptado queda anulado.
reset role;
update public.matches set played_on = current_date + 2, cancelled = true where id = 'c9000000-0000-0000-0000-000000000001';
set local role authenticated;
select is(public.match_challenges('c9000000-0000-0000-0000-000000000001')->'accepted'->0->>'state', 'void', 'cancelado: aceptado void');
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000003', 'paquetes', 1)$$,
  'El partido está cancelado.', 'no se puede retar en cancelado');

-- Resultados (M2): p1..p7 jugaron, p8 no. 3 recibos; p1 8,8,8, p2 6,6,6 y p3, p4, p6, p7 7,7,7 (k).
-- M4: 3 recibos pero p4 y p7 con solo 2 valoraciones (< k): sus retos son void en cualquier modalidad.
reset role;
insert into public.attendance (match_id, player_id, role, goalkeeper)
select 'c9000000-0000-0000-0000-000000000002', ('b9000000-0000-0000-0000-00000000000' || n)::uuid, 'played', false from generate_series(1, 7) n;
insert into public.attendance (match_id, player_id, role, goalkeeper)
select 'c9000000-0000-0000-0000-000000000003', ('b9000000-0000-0000-0000-00000000000' || n)::uuid, 'played', false from generate_series(1, 2) n;
insert into public.attendance (match_id, player_id, role, goalkeeper)
select 'c9000000-0000-0000-0000-000000000004', ('b9000000-0000-0000-0000-00000000000' || n)::uuid, 'played', false from unnest(array[3, 4, 6, 7]) n;
insert into public.ballots (match_id, voter_id)
select m, ('b9000000-0000-0000-0000-00000000000' || n)::uuid
  from unnest(array['c9000000-0000-0000-0000-000000000002', 'c9000000-0000-0000-0000-000000000003',
                    'c9000000-0000-0000-0000-000000000004']::uuid[]) m, generate_series(1, 3) n;
insert into public.ratings (match_id, target_id, kind, score)
select m::uuid, ('b9000000-0000-0000-0000-00000000000' || t)::uuid, 'player', s
  from (values ('c9000000-0000-0000-0000-000000000002', 1, 8, 3), ('c9000000-0000-0000-0000-000000000002', 2, 6, 3),
               ('c9000000-0000-0000-0000-000000000002', 3, 7, 3), ('c9000000-0000-0000-0000-000000000002', 4, 7, 3),
               ('c9000000-0000-0000-0000-000000000002', 6, 7, 3), ('c9000000-0000-0000-0000-000000000002', 7, 7, 3),
               ('c9000000-0000-0000-0000-000000000003', 1, 7, 3), ('c9000000-0000-0000-0000-000000000003', 2, 7, 3),
               ('c9000000-0000-0000-0000-000000000004', 3, 7, 3), ('c9000000-0000-0000-0000-000000000004', 4, 7, 2),
               ('c9000000-0000-0000-0000-000000000004', 6, 7, 3), ('c9000000-0000-0000-0000-000000000004', 7, 7, 2)) v(m, t, s, n),
       lateral generate_series(1, v.n);
insert into public.match_reports (match_id, player_id, goals) values
  ('c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000003', 2),
  ('c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000004', 2),
  ('c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000006', 1),
  ('c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000007', 0),
  ('c9000000-0000-0000-0000-000000000003', 'b9000000-0000-0000-0000-000000000001', 1),
  ('c9000000-0000-0000-0000-000000000004', 'b9000000-0000-0000-0000-000000000003', 2),
  ('c9000000-0000-0000-0000-000000000004', 'b9000000-0000-0000-0000-000000000004', 0),
  ('c9000000-0000-0000-0000-000000000004', 'b9000000-0000-0000-0000-000000000006', 0),
  ('c9000000-0000-0000-0000-000000000004', 'b9000000-0000-0000-0000-000000000007', 0);
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status) values
  ('d9000000-0000-0000-0000-000000000001', 'c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000001', 'paquetes', 5, 'accepted'),
  ('d9000000-0000-0000-0000-000000000002', 'c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000003', 'b9000000-0000-0000-0000-000000000004', 'killers', 3, 'accepted'),
  ('d9000000-0000-0000-0000-000000000003', 'c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000008', 'camareros', 10, 'accepted'),
  ('d9000000-0000-0000-0000-000000000004', 'c9000000-0000-0000-0000-000000000002', 'b9000000-0000-0000-0000-000000000006', 'b9000000-0000-0000-0000-000000000007', 'millonarios', 1, 'accepted'),
  ('d9000000-0000-0000-0000-000000000005', 'c9000000-0000-0000-0000-000000000003', 'b9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000002', 'killers', 3, 'accepted'),
  ('d9000000-0000-0000-0000-000000000006', 'c9000000-0000-0000-0000-000000000004', 'b9000000-0000-0000-0000-000000000003', 'b9000000-0000-0000-0000-000000000004', 'killers', 10, 'accepted'),
  ('d9000000-0000-0000-0000-000000000007', 'c9000000-0000-0000-0000-000000000004', 'b9000000-0000-0000-0000-000000000006', 'b9000000-0000-0000-0000-000000000007', 'millonarios', 10, 'accepted');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

select results_eq($$select challenge_id, state, winner_id from public.challenge_results(null)
                    where match_id in ('c9000000-0000-0000-0000-000000000002', 'c9000000-0000-0000-0000-000000000003') order by challenge_id$$,
  $$values ('d9000000-0000-0000-0000-000000000001'::uuid, 'win', 'b9000000-0000-0000-0000-000000000001'::uuid),
           ('d9000000-0000-0000-0000-000000000002'::uuid, 'draw', null::uuid),
           ('d9000000-0000-0000-0000-000000000003'::uuid, 'void', null::uuid),
           ('d9000000-0000-0000-0000-000000000004'::uuid, 'win', 'b9000000-0000-0000-0000-000000000006'::uuid),
           ('d9000000-0000-0000-0000-000000000005'::uuid, 'pending_result', null::uuid)$$,
  'resultados: gana nota, empate 2-2, ausente void, millonarios, informe pendiente');
select results_eq($$select challenge_id, state, winner_id from public.challenge_results('c9000000-0000-0000-0000-000000000004') order by 1$$,
  $$values ('d9000000-0000-0000-0000-000000000006'::uuid, 'void', null::uuid), ('d9000000-0000-0000-0000-000000000007'::uuid, 'void', null::uuid)$$,
  '3 recibos pero un retador con < k valoraciones: killers y millonarios void');
select is((select count(*) from public.market_extras(null) where match_id = 'c9000000-0000-0000-0000-000000000004'), 0::bigint,
  'sin k de un retador: market_extras sin movimiento');
select results_eq($$select metric_a, metric_b from public.challenge_results('c9000000-0000-0000-0000-000000000002') where challenge_id = 'd9000000-0000-0000-0000-000000000001'$$,
  $$values (6.00::numeric, 8.00::numeric)$$, 'métricas desde stat_rows');
select is((select metric_a from public.challenge_results(null) where challenge_id = 'd9000000-0000-0000-0000-000000000004'),
  (select delta from public.market_moves_sport(null) where match_id = 'c9000000-0000-0000-0000-000000000002' and player_id = 'b9000000-0000-0000-0000-000000000006'),
  'millonarios usa market_moves_sport');
select results_eq($$select * from public.challenge_results(null) order by 1$$, $$select * from public.challenge_results(null) order by 1$$, 'recalcular es idéntico');
select results_eq($$select player_id, delta from public.market_extras(null) order by delta$$,
  $$values ('b9000000-0000-0000-0000-000000000002'::uuid, -5::numeric), ('b9000000-0000-0000-0000-000000000007'::uuid, -1::numeric),
           ('b9000000-0000-0000-0000-000000000006'::uuid, 1::numeric), ('b9000000-0000-0000-0000-000000000001'::uuid, 5::numeric)$$,
  'extras: ganador suma, perdedor resta, empate y void sin movimiento');
select is((select sum(delta) from public.market_extras(null)), 0::numeric, 'suma de valores conservada');
select is((select m.delta - s.delta from public.market_moves() m join public.market_moves_sport(null) s using (player_id, match_id)
            where player_id = 'b9000000-0000-0000-0000-000000000001' and match_id = 'c9000000-0000-0000-0000-000000000002'), 5::numeric,
  'market_moves = deportivo + reto');
select is((select (public.player_challenges('b9000000-0000-0000-0000-000000000001')->>'net')::numeric), 5::numeric, 'balance del jugador');
select results_eq($$select player_id, played, wins, draws, losses, net from public.challenge_ranking()
                    where player_id::text like 'b9000000-%' and player_id in ('b9000000-0000-0000-0000-000000000001', 'b9000000-0000-0000-0000-000000000003')$$,
  $$values ('b9000000-0000-0000-0000-000000000001'::uuid, 1, 1, 0, 0, 5::numeric), ('b9000000-0000-0000-0000-000000000003'::uuid, 1, 0, 1, 0, 0::numeric)$$,
  'clasificación de retos');

-- Plazo corto de duelos con informe (voting_closes_at + 3 días). M3: p1 1 gol con informe; p2 sin informe.
reset role;
insert into public.match_reports (match_id, player_id, goals) values ('c9000000-0000-0000-0000-000000000003', 'b9000000-0000-0000-0000-000000000002', 0);
select is((select state from public.challenge_results(null) where challenge_id = 'd9000000-0000-0000-0000-000000000005'), 'pending_result',
  'con informes pero antes del plazo: pendiente');
update public.matches set voting_closes_at = now() - interval '4 days' where id = 'c9000000-0000-0000-0000-000000000003';
select results_eq($$select state, winner_id from public.challenge_results(null) where challenge_id = 'd9000000-0000-0000-0000-000000000005'$$,
  $$values ('win', 'b9000000-0000-0000-0000-000000000001'::uuid)$$, 'pasado el plazo: se resuelve con los informes');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000003', 1, 0, false)$$,
  'El plazo de los retos de este partido ha terminado: los informes ya no se pueden cambiar. Pide a un administrador que lo corrija.',
  'tras el plazo un jugador no cambia su informe');
reset role;
update public.players set is_admin = true where id = 'b9000000-0000-0000-0000-000000000009';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000003', 0, 0, false, 'b9000000-0000-0000-0000-000000000001')$$,
  'el admin edita tras el plazo');
reset role;
select is((select state from public.challenge_results(null) where challenge_id = 'd9000000-0000-0000-0000-000000000005'), 'draw',
  'la edición del admin recalcula el reto');
delete from public.match_reports where match_id = 'c9000000-0000-0000-0000-000000000003' and player_id = 'b9000000-0000-0000-0000-000000000002';
select results_eq($$select state, winner_id, metric_a, metric_b from public.challenge_results(null) where challenge_id = 'd9000000-0000-0000-0000-000000000005'$$,
  $$values ('win', 'b9000000-0000-0000-0000-000000000001'::uuid, 0::numeric, null::numeric)$$,
  'falta un solo informe pasado el plazo: gana quien lo entregó');
select results_eq($$select player_id, delta from public.market_extras(null) where match_id = 'c9000000-0000-0000-0000-000000000003' order by delta$$,
  $$values ('b9000000-0000-0000-0000-000000000002'::uuid, -3::numeric), ('b9000000-0000-0000-0000-000000000001'::uuid, 3::numeric)$$,
  'un solo informe: market_extras mueve el importe');
delete from public.match_reports where match_id = 'c9000000-0000-0000-0000-000000000003' and player_id = 'b9000000-0000-0000-0000-000000000001';
select is((select state from public.challenge_results(null) where challenge_id = 'd9000000-0000-0000-0000-000000000005'), 'void',
  'faltan los dos informes pasado el plazo: void');
update public.players set is_admin = false where id = 'b9000000-0000-0000-0000-000000000009';

-- Bloqueo acotado (M2, plazo vencido): sin el millonarios (d4), el killers d2 (p3-p4) solo bloquea a sus retadores.
update public.challenges set status = 'cancelled' where id = 'd9000000-0000-0000-0000-000000000004';
update public.matches set goals_for = 10 where id = 'c9000000-0000-0000-0000-000000000002';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000002', 0, 0, false)$$,
  'killers: un tercero ajeno entrega su informe tras el plazo');
select is(public.report_edit_open('c9000000-0000-0000-0000-000000000002'), true, 'report_edit_open: tercero ajeno abierto');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000002', 2, 0, false)$$,
  'El plazo de los retos de este partido ha terminado: los informes ya no se pueden cambiar. Pide a un administrador que lo corrija.',
  'killers: el retador no cambia su informe tras el plazo');
select is(public.report_edit_open('c9000000-0000-0000-0000-000000000002'), false, 'report_edit_open: retador bloqueado');
reset role;
update public.challenges set modality = 'camareros' where id = 'd9000000-0000-0000-0000-000000000002';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000002', 0, 0, false)$$,
  'El plazo de los retos de este partido ha terminado: los informes ya no se pueden cambiar. Pide a un administrador que lo corrija.',
  'camareros: bloquea los informes de todo el partido');
reset role;
update public.challenges set modality = 'killers' where id = 'd9000000-0000-0000-0000-000000000002';
update public.challenges set status = 'accepted' where id = 'd9000000-0000-0000-0000-000000000004';
update public.matches set goals_for = 4 where id = 'c9000000-0000-0000-0000-000000000002';
-- Duelo void (M4, p4 < k) pasado el plazo: no bloquea.
update public.matches set voting_closes_at = now() - interval '4 days' where id = 'c9000000-0000-0000-0000-000000000004';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000004', 2, 0, false)$$,
  'duelo void: el retador edita tras el plazo');
select is(public.report_edit_open('c9000000-0000-0000-0000-000000000004'), true, 'report_edit_open: duelo void abierto');
reset role;

-- Cierre de informes (temporada acabada + 14 días): el duelo sin informe pasa a void.
reset role;
update public.matches set cancelled = true where not finished and not cancelled
   and not exists (select 1 from public.ballots b where b.match_id = matches.id);
update public.matches set played_on = played_on - 30 where id in ('c9000000-0000-0000-0000-000000000002', 'c9000000-0000-0000-0000-000000000003',
                                                                  'c9000000-0000-0000-0000-000000000004');
select is((select state from public.challenge_results(null) where challenge_id = 'd9000000-0000-0000-0000-000000000005'), 'void',
  'informe que falta al cerrar: void');

-- Importe mayor que el valor: p10 pierde 3 € por cada partido sin venir (31 partidos terminados: 100 -> 7 €); p11 vale 100.
insert into auth.users (id, email)
select ('a9000000-0000-0000-0000-0000000000' || n)::uuid, 'rt' || n || '@rajitapp.vercel.app' from generate_series(10, 11) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b9000000-0000-0000-0000-0000000000' || n)::uuid, ('a9000000-0000-0000-0000-0000000000' || n)::uuid,
       'rt' || n, '@rt' || n, '{MC}'::public.player_position[], 'x/a.png', true, now() - interval '400 days'
  from generate_series(10, 11) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select ('c9100000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, current_date - 100 - n, '20:00', 'Lastre ' || n, true, true, 0, 0, now() - interval '50 days'
  from generate_series(1, 28) n;
insert into public.attendance (match_id, player_id, role)
select m.id, 'b9000000-0000-0000-0000-000000000009', 'played' from public.matches m where m.opponent like 'Lastre %';
insert into public.attendance (match_id, player_id, role)
select m.id, 'b9000000-0000-0000-0000-000000000011', 'played' from public.matches m where m.opponent like 'Lastre %';
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
values ('c9000000-0000-0000-0000-000000000005', current_date + 3, '20:00', 'Importe', true, false, 0, 0, now() + interval '5 days');
insert into public.match_signups (match_id, player_id, status, signup_role)
select 'c9000000-0000-0000-0000-000000000005', ('b9000000-0000-0000-0000-0000000000' || n)::uuid, 'approved', 'player' from generate_series(10, 11) n;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000010', 'killers', 10)$$,
  'Alguno de los dos no tiene valor de mercado suficiente para ese importe.', 'enviar: importe mayor que el valor del rival');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'killers', 10)$$,
  'Alguno de los dos no tiene valor de mercado suficiente para ese importe.', 'enviar: importe mayor que el valor propio');
reset role;
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake) values
  ('d9000000-0000-0000-0000-000000000010', 'c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'b9000000-0000-0000-0000-000000000010', 'paquetes', 10);
set local role authenticated;
select throws_ok($$select public.challenge_respond('d9000000-0000-0000-0000-000000000010', true)$$,
  'Alguno de los dos no tiene valor de mercado suficiente para ese importe.', 'aceptar: importe mayor que el valor');
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'killers', 5)$$,
  'con importe <= valor sí se puede');
select ok(not (public.match_challenges('c9000000-0000-0000-0000-000000000005')->>'can_challenge')::boolean,
  'con una solicitud pendiente enviada no puede retar');
reset role;
select set_config('t.cid', (select id::text from public.challenges where match_id = 'c9000000-0000-0000-0000-000000000005'
                             and sender_id = 'b9000000-0000-0000-0000-000000000010' and status = 'pending'), true);
set local role authenticated;
select lives_ok($$select public.challenge_withdraw(current_setting('t.cid')::uuid)$$, 'retira la primera');
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'killers', 1)$$,
  'segunda solicitud a la misma pareja');
reset role;
update public.challenges set status = 'withdrawn' where match_id = 'c9000000-0000-0000-0000-000000000005' and status = 'pending';
set local role authenticated;
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'killers', 1)$$,
  'Ya has enviado dos solicitudes a ese jugador en este partido.', 'máximo dos solicitudes por pareja y partido');

-- Simetría: p12 vale 10 € (30 partidos sin venir). Un reto de 10 € aceptado sin resolver bloquea otro en otro partido.
reset role;
insert into auth.users (id, email) values ('a9000000-0000-0000-0000-000000000012', 'rt12@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
values ('b9000000-0000-0000-0000-000000000012', 'a9000000-0000-0000-0000-000000000012', 'rt12', '@rt12', '{MC}', 'x/a.png', true,
        (current_date - 127)::timestamptz);
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c9000000-0000-0000-0000-000000000006', current_date + 4, '20:00', 'Otro', true, false, 0, 0, now() + interval '6 days'),
  ('c9000000-0000-0000-0000-000000000007', current_date + 5, null, 'Sin hora', true, false, 0, 0, now() + interval '7 days');
insert into public.match_signups (match_id, player_id, status, signup_role)
select m::uuid, ('b9000000-0000-0000-0000-0000000000' || n)::uuid, 'approved', 'player'
  from unnest(array['c9000000-0000-0000-0000-000000000006', 'c9000000-0000-0000-0000-000000000007']) m, generate_series(11, 12) n;
insert into public.match_signups (match_id, player_id, status, signup_role)
values ('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000012', 'approved', 'player');
select is(public.challenge_value('b9000000-0000-0000-0000-000000000012'), 10::numeric, 'p12 vale 10 €');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000007', 'b9000000-0000-0000-0000-000000000011', 'paquetes', 1)$$,
  'El partido aún no tiene hora de inicio.', 'sin hora de inicio: mensaje propio');
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'paquetes', 10)$$,
  'primer reto de 10 €');
reset role;
select set_config('t.cid', (select id::text from public.challenges where match_id = 'c9000000-0000-0000-0000-000000000005'
                             and sender_id = 'b9000000-0000-0000-0000-000000000012'), true);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select lives_ok($$select public.challenge_respond(current_setting('t.cid')::uuid, true)$$, 'p11 acepta el primero');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000006', 'b9000000-0000-0000-0000-000000000011', 'paquetes', 10)$$,
  'Alguno de los dos no tiene valor de mercado suficiente para ese importe.', 'segundo reto de 10 € con el primero sin resolver: falla');
reset role;
update public.matches set cancelled = true where id = 'c9000000-0000-0000-0000-000000000005';
set local role authenticated;
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000006', 'b9000000-0000-0000-0000-000000000011', 'paquetes', 10)$$,
  'resuelto (void) el primero, vuelve a ser posible');
reset role;
-- 0088: la convocatoria de un cancelado no cambia (confirm_attendance, admin_add_signup, apply_whatsapp_roster, review_signup).
select throws_ok($$update public.match_signups set status = 'rejected' where match_id = 'c9000000-0000-0000-0000-000000000005'$$,
  'El partido está cancelado: no admite cambios en la convocatoria.', 'convocatoria de un cancelado congelada');

select * from finish();
rollback;
