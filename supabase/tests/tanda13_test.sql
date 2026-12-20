begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

-- 0070: usuarios con punto, espectador que va, premios en vivo con k, contador de invitaciones,
-- tope de asistencias; y Trozo del mes (0067).
insert into auth.users (id, email)
select ('a7000000-0000-0000-0000-00000000000' || n)::uuid, 'tq' || n || '@rajitapp.vercel.app' from generate_series(1, 8) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b7000000-0000-0000-0000-00000000000' || n)::uuid, ('a7000000-0000-0000-0000-00000000000' || n)::uuid,
       'tq' || n, 'TQ' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 6) n;

-- 1) Usuarios con punto.
select lives_ok($$update public.players set username = 'tal.isman_3.0' where username = 'tq6'$$, 'usuario con puntos');
select throws_ok($$update public.players set username = '.tq6' where username = 'tal.isman_3.0'$$, '23514', null, 'no empieza en punto');
select throws_ok($$update public.players set username = 'tq6.' where username = 'tal.isman_3.0'$$, '23514', null, 'no acaba en punto');
select throws_ok($$update public.players set username = 'tq..6' where username = 'tal.isman_3.0'$$, '23514', null, 'sin dos puntos seguidos');
select throws_ok($$update public.players set username = 'a.' where username = 'tal.isman_3.0'$$, '23514', null, 'mínimo 3');

-- 2) Espectador que pulsa 'Voy' pasa a jugador.
insert into public.matches (id, played_on, opponent, published, voting_closes_at)
values ('c7000000-0000-0000-0000-000000000009', current_date + 3, 'Futuro', true, now() + interval '5 days');
insert into public.match_signups (match_id, player_id, signup_role, status)
values ('c7000000-0000-0000-0000-000000000009', 'b7000000-0000-0000-0000-000000000002', 'spectator', 'pending');
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_my_attendance('c7000000-0000-0000-0000-000000000009', true)$$, 'espectador dice voy');
select is((select signup_role || '/' || status from public.match_signups
            where match_id = 'c7000000-0000-0000-0000-000000000009' and player_id = 'b7000000-0000-0000-0000-000000000002'),
          'player/approved', 'el espectador pasa a jugador');

-- 3) Premios en vivo: tq2 tiene más votos MVP/Dandy pero solo 2 notas; tq3 tiene 3 notas.
insert into public.matches (id, played_on, opponent, published, voting_closes_at)
values ('c7000000-0000-0000-0000-000000000008', current_date - 1, 'Vivo', true, now() + interval '1 day');
insert into public.ratings (match_id, target_id, kind, score)
select 'c7000000-0000-0000-0000-000000000008', t, 'player', 7
  from (values ('b7000000-0000-0000-0000-000000000002'::uuid), ('b7000000-0000-0000-0000-000000000002'),
               ('b7000000-0000-0000-0000-000000000003'), ('b7000000-0000-0000-0000-000000000003'),
               ('b7000000-0000-0000-0000-000000000003')) v(t);
insert into public.award_votes (match_id, award, target_id) values
  ('c7000000-0000-0000-0000-000000000008', 'mvp', 'b7000000-0000-0000-0000-000000000002'),
  ('c7000000-0000-0000-0000-000000000008', 'mvp', 'b7000000-0000-0000-0000-000000000002'),
  ('c7000000-0000-0000-0000-000000000008', 'mvp', 'b7000000-0000-0000-0000-000000000003'),
  ('c7000000-0000-0000-0000-000000000008', 'dandy', 'b7000000-0000-0000-0000-000000000002'),
  ('c7000000-0000-0000-0000-000000000008', 'dandy', 'b7000000-0000-0000-0000-000000000002'),
  ('c7000000-0000-0000-0000-000000000008', 'dandy', 'b7000000-0000-0000-0000-000000000003');
select is((select target_id from public.match_award_winners('c7000000-0000-0000-0000-000000000008', true) where award = 'mvp'),
          'b7000000-0000-0000-0000-000000000003'::uuid, 'MVP en vivo entre los de 3 o más notas');
select is((select target_id from public.match_award_winners('c7000000-0000-0000-0000-000000000008', true) where award = 'dandy'),
          'b7000000-0000-0000-0000-000000000003'::uuid, 'Dandy en vivo entre los de 3 o más notas');

-- 4) Contador de altas de una invitación reutilizable.
insert into public.invites (code, expires_at, reusable) values ('TQ-REUSE-0001', now() + interval '1 day', true);
create function pg_temp.redeem(p_n int) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    '{"sub":"a7000000-0000-0000-0000-00000000000' || p_n || '","role":"authenticated"}', true);
  perform public.redeem_invite('TQ-REUSE-0001', 'TQ' || p_n);
end $$;
select pg_temp.redeem(7);
select pg_temp.redeem(8);
select is((select redeemed_count from public.invites where code = 'TQ-REUSE-0001'), 2, 'dos altas contadas');
select is((select used_at from public.invites where code = 'TQ-REUSE-0001'), null, 'sigue sin usarse');

-- 5) Tope de 7 goleadores en p_assists_to.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at, goals_for)
values ('c7000000-0000-0000-0000-000000000007', current_date - 2, '10:00', 'Informe', true, true, now() - interval '1 hour', 20);
insert into public.attendance (match_id, player_id, role)
select 'c7000000-0000-0000-0000-000000000007', ('b7000000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 6) n;
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000007', 0, 0, false,
    p_assists := 8, p_assists_to := (select jsonb_agg(jsonb_build_object('scorer', gen_random_uuid(), 'n', 1)) from generate_series(1, 8)))$$,
  'Máximo 7 goleadores en las asistencias.', 'más de 7 goleadores');
select lives_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000007', 0, 0, false,
    p_assists := 1, p_assists_to := '[{"scorer":"b7000000-0000-0000-0000-000000000002","n":1}]')$$, 'una asistencia válida');

-- 6) Trozo del mes (marzo de 2020): 3 partidos cerrados con 3 recibos; notas directas.
insert into public.matches (id, played_on, opponent, published, voting_closes_at)
select ('c7000000-0000-0000-0000-00000000000' || n)::uuid, ('2020-03-0' || n)::date, 'Mes', true, '2020-04-01'
  from generate_series(1, 3) n;
insert into public.ballots (match_id, voter_id)
select ('c7000000-0000-0000-0000-00000000000' || m)::uuid, ('b7000000-0000-0000-0000-00000000000' || v)::uuid
  from generate_series(1, 3) m, generate_series(4, 6) v;
-- tq1: 4,5,6 (5); tq2: 2,3,9 (4,67); tq3: 7,8,9 (8); tq4 solo un partido (fuera).
insert into public.ratings (match_id, target_id, kind, score)
select ('c7000000-0000-0000-0000-00000000000' || x.m)::uuid, ('b7000000-0000-0000-0000-00000000000' || x.t)::uuid, 'player', x.s
  from (values (1, 1, 4), (2, 1, 5), (3, 1, 6), (1, 2, 2), (2, 2, 3), (3, 2, 9),
               (1, 3, 7), (2, 3, 8), (3, 3, 9), (1, 4, 1)) x(m, t, s), generate_series(1, 3);
select is((select array_agg(display_name) from public.month_candidates('2020-03-01', 'trozo')),
          array['TQ2', 'TQ1', 'TQ3'], 'trozo: de menor a mayor media de sus 3 peores');
select is((select avg_top3 from public.month_candidates('2020-03-01', 'trozo') where display_name = 'TQ2'), 4.67, 'media de los 3 peores');
select is((select display_name from public.month_candidates('2020-03-01', 'mejor') limit 1), 'TQ3', 'mejor: mayor media primero');

-- month_results: 3 recibos 'mejor' y 2 'trozo'.
insert into public.month_polls (month, closes_at) values ('2020-03-01', now() + interval '1 day');
insert into public.month_ballots (month, voter_id, category)
select '2020-03-01', ('b7000000-0000-0000-0000-00000000000' || v)::uuid, c
  from (values (4, 'mejor'), (5, 'mejor'), (6, 'mejor'), (4, 'trozo'), (5, 'trozo')) x(v, c);
insert into public.month_votes (month, target_id, category)
select '2020-03-01', ('b7000000-0000-0000-0000-00000000000' || t)::uuid, c
  from (values (3, 'mejor'), (3, 'mejor'), (1, 'mejor'), (2, 'trozo'), (2, 'trozo')) x(t, c);
select is((select count(*)::int from public.month_results('2020-03-01', 'mejor')), 0, 'votación abierta: sin resultados');
update public.month_polls set closes_at = now() - interval '1 minute' where month = '2020-03-01';
select is((select votes::int from public.month_results('2020-03-01', 'mejor') where display_name = 'TQ3'), 2, 'mejor con 3 recibos: visible');
select is((select count(*)::int from public.month_results('2020-03-01', 'trozo')), 0, 'trozo con 2 recibos: oculto');

select * from finish();
rollback;
