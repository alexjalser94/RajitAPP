begin;
create extension if not exists pgtap with schema extensions;
select plan(142);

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
  'El importe debe ser 1, 3, 5, 10 o 20 €.', 'importe no válido');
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
select ok(not has_function_privilege('anon', 'public.challenge_send(uuid, uuid, text, numeric, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.challenge_respond(uuid, boolean)', 'execute')
          and not has_function_privilege('anon', 'public.match_challenges(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.challenge_ranking()', 'execute')
          and has_function_privilege('authenticated', 'public.challenge_send(uuid, uuid, text, numeric, uuid)', 'execute'), 'anon sin ejecución');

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
select ok(exists (select 1 from jsonb_array_elements(public.match_challenges('c9000000-0000-0000-0000-000000000005')->'rivals') x
                       where x->>'id' = 'b9000000-0000-0000-0000-000000000011'), 'con una solicitud gastada sigue disponible');
select lives_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'killers', 1)$$,
  'segunda solicitud a la misma pareja');
reset role;
update public.challenges set status = 'withdrawn' where match_id = 'c9000000-0000-0000-0000-000000000005' and status = 'pending';
set local role authenticated;
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000005', 'b9000000-0000-0000-0000-000000000011', 'killers', 1)$$,
  'Ya has enviado dos solicitudes a ese jugador en este partido.', 'máximo dos solicitudes por pareja y partido');
select ok((public.match_challenges('c9000000-0000-0000-0000-000000000005')->>'can_challenge')::boolean
          and not exists (select 1 from jsonb_array_elements(public.match_challenges('c9000000-0000-0000-0000-000000000005')->'rivals') x
                       where x->>'id' = 'b9000000-0000-0000-0000-000000000011'), 'con dos solicitudes ya no se ofrece como rival');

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

-- ===== 0122: retos v2 =====
-- q1, q2, q5, q6 medios; q3 defensa; q4 medio con lateral antiguo de secundaria.
-- Temporada actual desde hace 20 días; H0 es de la anterior y no entra en la media.
delete from public.seasons;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', current_date - 400, current_date - 21), (982, '2002/03', current_date - 20, current_date + 200);
create function pg_temp.q(n int) returns uuid language sql immutable as $$ select ('b9220000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.h(n int) returns uuid language sql immutable as $$ select ('c9220000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.d(n int) returns uuid language sql immutable as $$ select ('d9220000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.soy(n int) returns text language sql as
$$ select set_config('request.jwt.claims', '{"sub":"a9220000-0000-0000-0000-00000000000' || n || '","role":"authenticated"}', true) $$;
insert into auth.users (id, email)
select ('a9220000-0000-0000-0000-00000000000' || n)::uuid, 'rv' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select pg_temp.q(n), ('a9220000-0000-0000-0000-00000000000' || n)::uuid, 'rv' || n, '@rv' || n,
       (case n when 3 then '{DFC}' when 4 then '{MC,LD}' else '{MC}' end)::public.player_position[], 'x/a.png', true, now() - interval '30 days'
  from generate_series(1, 6) n;
-- H0..H6 jugados; 7 = próximo (retos por RPC); 8 = de la temporada anterior, con el plazo de informes vencido.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select pg_temp.h(n), case n when 0 then current_date - 25 when 8 then current_date - 26 else current_date - 16 + n end, '20:00', 'V2 ' || n,
       true, true, 0, 0, now() - interval '4 days'
  from unnest(array[0, 1, 2, 3, 4, 5, 6, 8]) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
values (pg_temp.h(7), current_date + 6, '20:00', 'V2 7', true, false, 0, 0, now() + interval '9 days');
insert into public.match_signups (match_id, player_id, status, signup_role)
select pg_temp.h(7), pg_temp.q(n), 'approved', 'player' from generate_series(1, 6) n;
create temp table notas (m int, p int, s numeric);
insert into notas values
  (0, 1, 10), (0, 2, 10), (4, 1, 6), (5, 1, 7), (6, 1, 8), (4, 2, 4), (5, 2, 4), (6, 2, 5), (5, 5, 6), (6, 5, 7),
  (1, 6, 1), (2, 6, 5), (3, 6, 5), (4, 6, 5), (5, 6, 5), (6, 6, 5), (8, 1, 7), (8, 2, 7), (8, 3, 7), (8, 5, 7);
insert into public.attendance (match_id, player_id, role) select pg_temp.h(m), pg_temp.q(p), 'played' from notas;
insert into public.ballots (match_id, voter_id) select pg_temp.h(m), pg_temp.q(p) from unnest(array[0, 1, 2, 3, 4, 5, 6, 8]) m, generate_series(1, 3) p;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.h(m), pg_temp.q(p), 'player', s,
       case when m = 8 and p = 1 and i <= 2 then '{mago}'::text[] when m = 8 and p = 2 and i = 1 then '{mago,escopeta}' else '{}' end
  from notas, generate_series(1, case when m = 8 then 5 else 3 end) i;

-- Catálogo.
select is((select array_agg(k[1] order by k[1]) from pg_constraint c, regexp_matches(pg_get_constraintdef(c.oid), '''([a-z_]+)''', 'g') k
            where c.conname = 'challenges_modality_check'),
          (select array_agg(mo.key order by mo.key) from public.challenge_modalities() mo), 'CHECK y challenge_modalities() coinciden');
select is((select count(*)::int from public.challenge_modalities()), 26, '26 modalidades (25 abiertas + protagonistas)');
select ok(not exists (select 1 from public.challenge_modalities() mo where mo.badge is not null
                       and not exists (select 1 from public.badges b where b.key = mo.badge
                                         and b.kind::text = case when mo.low_wins then 'negative' else 'positive' end)), 'chapas reales y con su signo');
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']
                           and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute'))
             from pg_proc p where p.pronamespace = 'public'::regnamespace
              and p.proname in ('challenge_modalities', 'challenge_has_pos', 'challenge_bases', 'challenge_check_modality')), 'internas v2 sin grant');
select results_eq($$select player_id, modality, base from public.challenge_bases(pg_temp.h(7)) where player_id in (pg_temp.q(1), pg_temp.q(2), pg_temp.q(5), pg_temp.q(6)) order by 2, 1$$,
  $$values (pg_temp.q(1), 'ave_fenix', 8::numeric), (pg_temp.q(2), 'ave_fenix', 5::numeric), (pg_temp.q(5), 'ave_fenix', 7::numeric), (pg_temp.q(6), 'ave_fenix', 5::numeric),
           (pg_temp.q(1), 'callando', 7::numeric), (pg_temp.q(2), 'callando', 4.33::numeric), (pg_temp.q(6), 'callando', 5::numeric)$$,
  'bases: temporada actual, 5 últimos, mínimo 3');

-- Enviar.
set local role authenticated;
select pg_temp.soy(1);
select ok((select x->'modalities' ? 'callando' and x->'modalities' ? 'pulpo' and not x->'modalities' ? 'muro' and not x->'modalities' ? 'protagonistas'
             from jsonb_array_elements(public.match_challenges(pg_temp.h(7))->'rivals') x where x->>'id' = pg_temp.q(2)::text), 'modalidades con q2: medio e histórico');
select ok((select x->'modalities' ? 'ave_fenix' and not x->'modalities' ? 'callando'
             from jsonb_array_elements(public.match_challenges(pg_temp.h(7))->'rivals') x where x->>'id' = pg_temp.q(5)::text), 'modalidades con q5: sin callando');
select throws_ok($$select public.challenge_send(pg_temp.h(7), pg_temp.q(2), 'protagonistas', 5)$$, 'Modalidad de reto no válida.', 'protagonistas cerrado');
select throws_ok($$select public.challenge_send(pg_temp.h(7), pg_temp.q(2), 'muro', 5)$$,
  'Los dos necesitáis tener registrada la posición de esa modalidad.', 'dos medios no juegan a murallas');
select throws_ok($$select public.challenge_send(pg_temp.h(7), pg_temp.q(5), 'callando', 5)$$,
  'Alguno de los dos no tiene suficientes partidos con nota para esa modalidad.', 'callando exige 3 partidos');
select lives_ok($$select public.challenge_send(pg_temp.h(7), pg_temp.q(2), 'callando', 20)$$, 'callando por 20 €');
select pg_temp.soy(3);
select lives_ok($$select public.challenge_send(pg_temp.h(7), pg_temp.q(4), 'muro', 1)$$, 'defensa contra medio con LD de secundaria');
reset role;
select results_eq($$select modality, stake, rules_version::int, base_a from public.challenges where match_id = pg_temp.h(7) order by 1$$,
  $$values ('callando', 20::numeric, 2, null::numeric), ('muro', 1::numeric, 2, null::numeric)$$, 'nacen con reglas v2 y sin base');
-- q4 deja de ser defensa: no puede aceptar.
update public.players set positions = '{MC}' where id = pg_temp.q(4);
select set_config('t.muro', (select id::text from public.challenges where match_id = pg_temp.h(7) and modality = 'muro'), true),
       set_config('t.call', (select id::text from public.challenges where match_id = pg_temp.h(7) and modality = 'callando'), true);
set local role authenticated;
select pg_temp.soy(4);
select throws_ok($$select public.challenge_respond(current_setting('t.muro')::uuid, true)$$,
  'Los dos necesitáis tener registrada la posición de esa modalidad.', 'la posición se revalida al aceptar');
select pg_temp.soy(2);
select lives_ok($$select public.challenge_respond(current_setting('t.call')::uuid, true)$$, 'q2 acepta callando');
reset role;
select results_eq($$select base_a, base_b from public.challenges where id = current_setting('t.call')::uuid$$,
  $$values (7.00::numeric, 4.33::numeric)$$, 'bases congeladas al aceptar');
-- Cambia el histórico y se juega: q1 8 (+1), q2 6 (+1,67).
update public.ratings set score = 1 where match_id = pg_temp.h(6);
update public.matches set played_on = current_date - 3, finished = true, voting_closes_at = now() - interval '1 day' where id = pg_temp.h(7);
insert into public.attendance (match_id, player_id, role) select pg_temp.h(7), pg_temp.q(n), 'played' from generate_series(1, 2) n
on conflict (match_id, player_id) do update set role = 'played';
insert into public.ballots (match_id, voter_id) select pg_temp.h(7), pg_temp.q(n) from generate_series(3, 5) n;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.h(7), pg_temp.q(p), 'player', case p when 1 then 8 else 6 end from generate_series(1, 2) p, generate_series(1, 5);
select results_eq($$select state, winner_id, metric_a, metric_b from public.challenge_results(pg_temp.h(7))$$,
  $$values ('win', pg_temp.q(2), 1.00::numeric, 1.67::numeric)$$, 'callando: gana la mejora sobre la base congelada, no la nota');
select results_eq($$select player_id, delta from public.market_extras(null) where match_id = pg_temp.h(7) order by delta$$,
  $$values (pg_temp.q(1), -20::numeric), (pg_temp.q(2), 20::numeric)$$, 'mueve 20 €');

-- Con estadísticas de tablas vacías (autoanalyze entre tests) badge_rows tarda 25 s; con las reales, 5 ms.
analyze public.ratings, public.matches, public.attendance, public.ballots, public.players;
-- Resultados v1 y v2 sobre los mismos datos. q1 doble amarilla; q2 roja directa; q3 doble amarilla con roja; q5 doble amarilla.
insert into public.match_reports (match_id, player_id, yellow_cards, red_card)
values (pg_temp.h(8), pg_temp.q(1), 2, false), (pg_temp.h(8), pg_temp.q(2), 0, true),
       (pg_temp.h(8), pg_temp.q(3), 2, true), (pg_temp.h(8), pg_temp.q(5), 2, false);
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status) values
  (pg_temp.d(1), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), 'lenadores', 1, 'accepted');
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status, rules_version, base_a, base_b) values
  (pg_temp.d(2), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), 'lenadores', 1, 'accepted', 2, null, null),
  (pg_temp.d(3), pg_temp.h(8), pg_temp.q(3), pg_temp.q(5), 'lenadores', 1, 'accepted', 2, null, null),
  (pg_temp.d(4), pg_temp.h(8), pg_temp.q(2), pg_temp.q(1), 'mago', 1, 'accepted', 2, null, null),
  (pg_temp.d(5), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), 'escopeta', 1, 'accepted', 2, null, null),
  (pg_temp.d(6), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), 'pulpo', 1, 'accepted', 2, null, null),
  (pg_temp.d(7), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), 'ave_fenix', 1, 'accepted', 2, 8, 5),
  (pg_temp.d(8), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), 'ave_fenix', 1, 'accepted', 2, 6, 6),
  (pg_temp.d(9), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), 'ave_fenix', 1, 'accepted', 2, null, 6);
select results_eq($$select state, winner_id, metric_a, metric_b from public.challenge_results(pg_temp.h(8)) order by challenge_id$$,
  $$values ('win', pg_temp.q(2), 2::numeric, 1::numeric), ('win', pg_temp.q(1), 3::numeric, 4::numeric), ('draw', null::uuid, 3::numeric, 3::numeric),
           ('win', pg_temp.q(1), 1::numeric, 2::numeric), ('win', pg_temp.q(1), 0::numeric, 1::numeric), ('draw', null::uuid, 0::numeric, 0::numeric),
           ('win', pg_temp.q(2), -1::numeric, 2::numeric), ('draw', null::uuid, 1::numeric, 1::numeric), ('void', null::uuid, null::numeric, null::numeric)$$,
  'leñadores v1/v2, chapas (sin chapa = 0), empates y ave fénix sin base');

-- Mínimo de 5 valoraciones por retador: solo v2 y solo lo que depende de votos. q2 pasa de 5 a 4 y luego a 3.
delete from public.challenges where match_id = pg_temp.h(8);
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status, rules_version, base_a, base_b)
select pg_temp.d(20 + o::int), pg_temp.h(8), pg_temp.q(1), pg_temp.q(2), k, 1, 'accepted', v, 6, 5
  from unnest(array['egos', 'egos', 'mago', 'ave_fenix', 'desgraciados', 'lenadores', 'millonarios', 'millonarios'], array[1, 2, 2, 2, 2, 2, 1, 2]) with ordinality u(k, v, o);
create function pg_temp.estados() returns text[] language sql as
$$ select array_agg(state order by challenge_id) from public.challenge_results(pg_temp.h(8)) $$;
select is((select count(*)::int from unnest(pg_temp.estados()) e where e in ('win', 'draw')), 8, '5 valoraciones: todo resuelto');
create function pg_temp.quita() returns void language sql as
$$ delete from public.ratings where id = (select r.id from public.ratings r where r.match_id = pg_temp.h(8) and r.target_id = pg_temp.q(2)
                                             and r.badges = '{}' limit 1) $$;
select pg_temp.quita();
select is(pg_temp.estados(), array['win', 'void', 'void', 'void', 'void', 'win', 'win', 'void'], '4 valoraciones: v2 de votos y millonarios void; v1 y leñadores v2 resueltos');
select is((select count(*)::int from public.market_extras(null) where match_id = pg_temp.h(8)), 6, 'los void no mueven valor');
select pg_temp.quita();
select is(pg_temp.estados(), array['win', 'void', 'void', 'void', 'void', 'win', 'win', 'void'], '3 valoraciones: v1 sigue resuelto con k = 3');
select is(public.challenge_report_locked(pg_temp.h(8), pg_temp.q(5)), true, 'millonarios v1 vivo: bloquea los informes de todos');
delete from public.challenges where match_id = pg_temp.h(8) and modality = 'millonarios' and rules_version = 1;
select is(public.challenge_report_locked(pg_temp.h(8), pg_temp.q(5)), false, 'millonarios v2 anulado: no bloquea');

-- ===== 0124: suelo de 0 € en retos v2 =====
-- Historial: s1, s3 = 20 €; s5 = 10 €; s7 = 9 €; el resto 100 €. Partido A: s1, s5 y s7 pierden 10 € deportivos y s3 (v1) también.
-- Partido B: s7 pierde con lo que cobró en A. Notas de 5 y 6: 0 € deportivos.
create function pg_temp.s(n int) returns uuid language sql immutable as $$ select ('b9240000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.k(n int) returns uuid language sql immutable as $$ select ('c9240000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a9240000-0000-0000-0000-00000000000' || n)::uuid, 'rs' || n || '@rajitapp.vercel.app' from generate_series(1, 8) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.s(n), ('a9240000-0000-0000-0000-00000000000' || n)::uuid, 'rs' || n, '@rs' || n, '{MC}', 'x/a.png', true from generate_series(1, 8) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select pg_temp.k(n), case n when 11 then current_date - 2 when 12 then current_date - 1 else current_date - 19 end, '00:00', 'Suelo ' || n,
       true, true, 0, 0, now() - interval '1 minute' from generate_series(1, 12) n;
insert into public.attendance (match_id, player_id, role)
select pg_temp.k(i), pg_temp.s(n), 'played'::public.attendance_role from generate_series(1, 11) i, generate_series(1, 8) n
union all select pg_temp.k(12), pg_temp.s(n), 'played' from unnest(array[2, 7]) n;
insert into public.match_reports (match_id, player_id, red_card, red_reason)
select pg_temp.k(i), pg_temp.s(n), true, 'hablar' from (values (1, 8), (3, 8), (5, 9), (7, 9)) v(n, veces), generate_series(1, 11) i where i <= v.veces or i = 11;
insert into public.match_reports (match_id, player_id, yellow_cards) values (pg_temp.k(10), pg_temp.s(7), 1);
insert into public.ballots (match_id, voter_id) select pg_temp.k(i), pg_temp.q(n) from generate_series(11, 12) i, generate_series(1, 5) n;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.k(11), pg_temp.s(n), 'player'::public.rating_kind, case when n in (2, 4, 6, 7) then 6 else 5 end from generate_series(1, 8) n, generate_series(1, 5)
union all select pg_temp.k(12), pg_temp.s(n), 'player', case n when 2 then 6 else 5 end from unnest(array[2, 7]) n, generate_series(1, 5);
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status, rules_version) values
  (pg_temp.d(41), pg_temp.k(11), pg_temp.s(1), pg_temp.s(2), 'paquetes', 20, 'accepted', 2),
  (pg_temp.d(42), pg_temp.k(11), pg_temp.s(3), pg_temp.s(4), 'paquetes', 20, 'accepted', 1),
  (pg_temp.d(43), pg_temp.k(11), pg_temp.s(6), pg_temp.s(5), 'paquetes', 20, 'accepted', 2),
  (pg_temp.d(44), pg_temp.k(11), pg_temp.s(8), pg_temp.s(7), 'paquetes', 10, 'accepted', 2),
  (pg_temp.d(45), pg_temp.k(12), pg_temp.s(2), pg_temp.s(7), 'paquetes', 20, 'accepted', 2);
create function pg_temp.vale(n int, m int) returns numeric language sql as
$$ select value_after from public.market_ledger(null) where player_id = pg_temp.s(n) and match_id = pg_temp.k(m) $$;
select results_eq($$select pg_temp.vale(n, 10) from unnest(array[1, 3, 5, 7, 2]) with ordinality u(n, o) order by o$$,
  $$values (20::numeric), (20), (10), (9), (100)$$, 'valores antes del partido');
select results_eq($$select challenge_id, state, winner_id, stake from public.challenge_results(null) where challenge_id in (select pg_temp.d(n) from generate_series(41, 45) n) order by 1$$,
  $$values (pg_temp.d(41), 'win', pg_temp.s(2), 10::numeric), (pg_temp.d(42), 'win', pg_temp.s(4), 20), (pg_temp.d(43), 'win', pg_temp.s(6), 0),
           (pg_temp.d(44), 'win', pg_temp.s(7), 10), (pg_temp.d(45), 'win', pg_temp.s(2), 10)$$,
  'efectivo: 20 - 10 paga 10; v1 la apuesta; sin saldo 0; con saldo todo; y lo cobrado en A paga en B');
select results_eq($$select pg_temp.vale(n, 11) from generate_series(1, 8) n$$,
  $$values (0::numeric), (110), (0), (120), (0), (100), (10), (90)$$,
  'el ganador cobra lo que paga el perdedor, también si el deporte le dejó en 0; v1 igual que antes');
select results_eq($$select pg_temp.vale(n, 12) from unnest(array[2, 7]) n$$, $$values (120::numeric), (0)$$, 'partido siguiente');
select is((select sum(delta) from public.market_extras(null) where source = 'challenge' and match_id in (pg_temp.k(11), pg_temp.k(12))), 0::numeric, 'suma cero');
select results_eq($$select player_id, match_id, delta from public.market_moves(null) order by 1, 2$$,
  $$select coalesce(s.player_id, x.player_id), coalesce(s.match_id, x.match_id), coalesce(s.delta, 0) + coalesce(x.d, 0)
      from public.market_moves_sport(null) s
      full join (select e.player_id, e.match_id, sum(e.delta) d from public.market_extras(null) e group by 1, 2) x using (player_id, match_id) order by 1, 2$$,
  'market_moves = deportivo + extras en todos los movimientos');
-- El Humómetro va después: s1 acierta su nota (+2) y no paga más por ello.
insert into public.match_expectations (match_id, player_id, rating, position, extras, rules_version)
values (pg_temp.k(11), pg_temp.s(1), 5, 'MED', '{"rojas":0,"nvp":false}', 2);
select is((select stake from public.challenge_results(pg_temp.k(11)) where challenge_id = pg_temp.d(41)), 10::numeric, 'el Humómetro no aumenta lo que se paga');
select is(pg_temp.vale(1, 11), 2::numeric, 'y suma después del reto');
set local role authenticated;
select pg_temp.soy(1);
select results_eq($$select (h->>'stake')::numeric, (h->>'delta')::numeric, (j->>'net')::numeric from public.player_challenges(pg_temp.s(1)) j, jsonb_array_elements(j->'history') h$$,
  $$values (10::numeric, -10::numeric, -10::numeric)$$, 'player_challenges muestra el efectivo');
select is((select (x->>'stake')::numeric from jsonb_array_elements(public.match_challenges(pg_temp.k(11))->'accepted') x where x->>'id' = pg_temp.d(41)::text),
  10::numeric, 'match_challenges muestra el efectivo');
select results_eq($$select player_id, net from public.challenge_ranking() where player_id in (pg_temp.s(1), pg_temp.s(2), pg_temp.s(5)) order by 1$$,
  $$values (pg_temp.s(1), -10::numeric), (pg_temp.s(2), 20), (pg_temp.s(5), 0)$$, 'challenge_ranking suma el efectivo');
reset role;
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']
                           and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute'))
             from pg_proc p where p.pronamespace = 'public'::regnamespace
              and p.proname in ('challenge_results', 'challenge_results_core', 'market_run', 'market_extras', 'market_extras_other', 'market_ledger',
                                'market_moves', 'challenge_free_value', 'challenge_report_locked', 'challenge_open')), 'internas de 0124 sin grant');
-- Inicio movido al futuro con algún recibo: no se reabre.
select is(public.challenge_open('c9000000-0000-0000-0000-000000000006'), true, 'abierto antes del inicio');
insert into public.ballots (match_id, voter_id) values ('c9000000-0000-0000-0000-000000000006', pg_temp.q(1));
select is(public.challenge_open('c9000000-0000-0000-0000-000000000006'), false, 'con un recibo, cerrado aunque el inicio sea futuro');
set local role authenticated;
select pg_temp.soy(1);
select throws_ok($$select public.challenge_send('c9000000-0000-0000-0000-000000000006', pg_temp.q(2), 'paquetes', 1)$$,
  'Los retos se cierran al empezar el partido.', 'con un recibo no se puede retar');
reset role;

-- ===== 0125: revancha, comparativa, estadísticas y aviso de cancelada =====
-- s4 ganó a s3 en A (k11); ahora pierde dos con s2 y dos con s3 (k21, k22). k20 = próximo.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  (pg_temp.k(21), current_date - 1, '00:00', 'Exp 21', true, true, 0, 0, now() - interval '1 minute'),
  (pg_temp.k(22), current_date - 1, '00:00', 'Exp 22', true, true, 0, 0, now() - interval '1 minute'),
  (pg_temp.k(20), current_date + 7, '20:00', 'Exp 20', true, false, 0, 0, now() + interval '10 days');
insert into public.attendance (match_id, player_id, role) select pg_temp.k(i), pg_temp.s(n), 'played' from generate_series(21, 22) i, generate_series(2, 4) n;
insert into public.ballots (match_id, voter_id) select pg_temp.k(i), pg_temp.q(n) from generate_series(21, 22) i, generate_series(1, 5) n;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.k(i), pg_temp.s(n), 'player', case n when 4 then 4 else 6 end from generate_series(21, 22) i, generate_series(2, 4) n, generate_series(1, 5);
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status, rules_version) values
  (pg_temp.d(51), pg_temp.k(21), pg_temp.s(4), pg_temp.s(2), 'paquetes', 1, 'accepted', 2),
  (pg_temp.d(52), pg_temp.k(22), pg_temp.s(4), pg_temp.s(2), 'egos', 1, 'accepted', 2),
  (pg_temp.d(53), pg_temp.k(22), pg_temp.s(4), pg_temp.s(2), 'paquetes', 1, 'accepted', 2),
  (pg_temp.d(54), pg_temp.k(21), pg_temp.s(4), pg_temp.s(3), 'paquetes', 1, 'accepted', 2),
  (pg_temp.d(55), pg_temp.k(22), pg_temp.s(4), pg_temp.s(3), 'paquetes', 1, 'accepted', 2);
insert into public.match_signups (match_id, player_id, status, signup_role)
select pg_temp.k(20), pg_temp.s(n), 'approved', 'player' from unnest(array[2, 3, 4, 8]) n;
create function pg_temp.soys(n int) returns text language sql as
$$ select set_config('request.jwt.claims', '{"sub":"a9240000-0000-0000-0000-00000000000' || n || '","role":"authenticated"}', true) $$;

set local role authenticated;
select pg_temp.soys(4);
-- El empate de egos corta la racha según el orden dentro del partido: se comprueba sin ella en s3.
select results_eq($$select (j->>'gross_win')::numeric, (j->>'gross_loss')::numeric, (j->>'net')::numeric from public.player_challenges(pg_temp.s(4)) j$$,
  $$values (20::numeric, 4::numeric, 16::numeric)$$, 'brutos y neto');
select is((select jsonb_agg((x->>'rival_name') || ':' || (x->>'n')) from jsonb_array_elements(public.player_challenges(pg_temp.s(4))->'nemeses') x), '["@rs2:2", "@rs3:2"]'::jsonb,
  'bestia negra: empatados todos');
select is(public.player_challenges(pg_temp.s(4))->'victims', '[]'::jsonb, 'una victoria no hace víctima favorita');
select results_eq($$select (j->>'worst_loss_streak')::int, (j->>'best_win_streak')::int, j->'victims'->0->>'rival_name', j->'nemeses' from public.player_challenges(pg_temp.s(3)) j$$,
  $$values (1, 2, '@rs4', '[]'::jsonb)$$, 'rachas, víctima favorita y mínimo de 2');
select results_eq($$select gross_win, gross_loss, net from public.challenge_ranking() where player_id = pg_temp.s(4)$$,
  $$values (20::numeric, 4::numeric, 16::numeric)$$, 'ranking con brutos');

select results_eq($$select mine, n, media, trend, low_wins from public.challenge_compare(pg_temp.k(20), pg_temp.s(2)) where modality = 'paquetes' order by mine$$,
  $$values (false, 4, 6.00::numeric, 0, false), (true, 3, 4.67::numeric, -1, false)$$, 'comparativa: media, partidos y tendencia');
select is((select count(*)::int from public.challenge_compare(pg_temp.k(20), pg_temp.s(2)) where modality in ('killers', 'protagonistas')), 0, 'menos de 3 informes: sin fila');
select results_eq($$select distinct low_wins from public.challenge_compare(pg_temp.k(20), pg_temp.s(2)) where modality in ('callando', 'ave_fenix')$$,
  $$values (null::boolean)$$, 'mejora: la media no da ventaja');
select is((select count(*)::int from public.challenge_compare(pg_temp.k(20), pg_temp.s(8)) where not mine and modality = 'paquetes'), 0, 'rival con un partido: sin histórico');

select is((select jsonb_agg(x->>'id' order by x->>'rival_id') from jsonb_array_elements(public.match_challenges(pg_temp.k(20))->'rematches') x),
  jsonb_build_array(pg_temp.d(53), pg_temp.d(55)), 'revanchas: el último perdido contra cada rival');
select throws_ok($$select public.challenge_send(pg_temp.k(20), pg_temp.s(3), 'paquetes', 1, pg_temp.d(53))$$,
  'La revancha solo la puede pedir quien perdió ese reto, y al mismo rival.', 'revancha a otro rival');
select throws_ok($$select public.challenge_send(pg_temp.k(20), pg_temp.s(2), 'paquetes', 1, pg_temp.d(52))$$,
  'La revancha solo la puede pedir quien perdió ese reto, y al mismo rival.', 'un empate no tiene revancha');
select throws_ok($$select public.challenge_send(pg_temp.k(20), pg_temp.s(2), 'paquetes', 1, pg_temp.d(51))$$,
  'La revancha solo la puede pedir quien perdió ese reto, y al mismo rival.', 'solo la última derrota contra ese rival');
select lives_ok($$select public.challenge_send(pg_temp.k(20), pg_temp.s(2), 'egos', 3, pg_temp.d(53))$$, 'revancha con otra modalidad e importe');
select pg_temp.soys(3);
select lives_ok($$select public.challenge_send(pg_temp.k(20), pg_temp.s(2), 'paquetes', 1)$$, 's3 también reta a s2');
select pg_temp.soys(2);
select throws_ok($$select public.challenge_send(pg_temp.k(20), pg_temp.s(4), 'paquetes', 1, pg_temp.d(53))$$,
  'La revancha solo la puede pedir quien perdió ese reto, y al mismo rival.', 'el ganador no pide revancha');
select lives_ok($$select public.challenge_send(pg_temp.k(20), pg_temp.s(8), 'paquetes', 1)$$, 's2 reta a s8');
select lives_ok($$select public.challenge_respond((select (x->>'id')::uuid from jsonb_array_elements(public.match_challenges(pg_temp.k(20))->'pending') x
  where (x->>'rematch')::boolean and (x->>'incoming')::boolean), true)$$, 's2 acepta la revancha');
select is(public.match_challenges(pg_temp.k(20))->'accepted'->0->>'rematch', 'true', 'aceptado marcado como revancha');
reset role;
select is((select parent_id from public.challenges where match_id = pg_temp.k(20) and status = 'accepted'), pg_temp.d(53), 'parent_id guardado');
-- Otra solicitud de revancha del mismo reto en otro partido (enviada antes de aceptar la primera).
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
values (pg_temp.k(23), current_date + 14, '20:00', 'Exp 23', true, false, 0, 0, now() + interval '20 days');
insert into public.match_signups (match_id, player_id, status, signup_role)
select pg_temp.k(23), pg_temp.s(n), 'approved', 'player' from unnest(array[2, 4]) n;
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status, rules_version, parent_id)
values (pg_temp.d(56), pg_temp.k(23), pg_temp.s(4), pg_temp.s(2), 'egos', 1, 'pending', 2, pg_temp.d(53));
select pg_temp.soys(2);
select throws_ok($$select public.challenge_respond(pg_temp.d(56), true)$$, 'Ese reto ya tiene una revancha aceptada.', 'una sola revancha aceptada por reto');
reset role;
select ok(public.notif_derive_cancelled(null) = 2 and public.notif_derive_cancelled(null) = 0, 'dos avisos de cancelada, sin duplicar');
select results_eq($$select player_id, params, public.notif_valid(kind, match_id, ref_id, player_id) from public.notifications where kind = 'reto_cancelado' and match_id = pg_temp.k(20) order by 1$$,
  $$values (pg_temp.s(3), '{"rival": "@rs2"}'::jsonb, true), (pg_temp.s(8), '{"rival": "@rs2"}', true)$$, 'avisa solo a quien se queda sin reto');
select ok(has_function_privilege('authenticated', 'public.challenge_compare(uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.challenge_compare(uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.challenge_ranking()', 'execute')
          and not has_function_privilege('authenticated', 'public.notif_derive_cancelled(uuid)', 'execute'), 'permisos de 0125');

select * from finish();
rollback;
