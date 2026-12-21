begin;
create extension if not exists pgtap with schema extensions;
select plan(61);

-- 5 jugadores; P5 es portero. 4 partidos: M1-M2 y M4 visibles, M3 por debajo de k (2 recibos).
insert into auth.users (id, email)
select ('ae400000-0000-0000-0000-00000000000' || n)::uuid, 'mercado' || n || '@rajitapp.vercel.app'
  from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('be400000-0000-0000-0000-00000000000' || n)::uuid, ('ae400000-0000-0000-0000-00000000000' || n)::uuid,
       'mercado' || n, 'Mercado ' || n, '{MC}', 'mercado' || n || '/avatar.png', true
  from generate_series(1, 5) n;

insert into public.matches (id, jornada, played_on, opponent, goals_for, goals_against, published, finished, voting_closes_at, created_by)
values
  ('ce400000-0000-0000-0000-000000000001', 91, current_date - 4, 'M1', 3, 0, true, true, now() - interval '1 day', 'be400000-0000-0000-0000-000000000001'),
  ('ce400000-0000-0000-0000-000000000002', 92, current_date - 3, 'M2', 5, 4, true, true, now() - interval '1 day', 'be400000-0000-0000-0000-000000000001'),
  ('ce400000-0000-0000-0000-000000000003', 93, current_date - 2, 'M3', 2, 0, true, true, now() - interval '1 day', 'be400000-0000-0000-0000-000000000001'),
  ('ce400000-0000-0000-0000-000000000004', 94, current_date - 1, 'M4', 0, 1, true, true, now() - interval '1 day', 'be400000-0000-0000-0000-000000000001');

-- Alineaciones antes de los recibos (se congelan con el primero).
insert into public.attendance (match_id, player_id, role, goalkeeper) values
  ('ce400000-0000-0000-0000-000000000001', 'be400000-0000-0000-0000-000000000001', 'played', false),
  ('ce400000-0000-0000-0000-000000000001', 'be400000-0000-0000-0000-000000000002', 'played', false),
  ('ce400000-0000-0000-0000-000000000001', 'be400000-0000-0000-0000-000000000003', 'played', false),
  ('ce400000-0000-0000-0000-000000000001', 'be400000-0000-0000-0000-000000000004', 'played', false),
  ('ce400000-0000-0000-0000-000000000001', 'be400000-0000-0000-0000-000000000005', 'played', true),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000001', 'played', false),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000002', 'injured_bench', false),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000003', 'played', false),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000004', 'played', false),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000005', 'played', true),
  ('ce400000-0000-0000-0000-000000000003', 'be400000-0000-0000-0000-000000000001', 'played', false),
  ('ce400000-0000-0000-0000-000000000004', 'be400000-0000-0000-0000-000000000003', 'played', false);

insert into public.ballots (match_id, voter_id)
select ('ce400000-0000-0000-0000-00000000000' || m)::uuid, ('be400000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 4) m cross join generate_series(1, 3) p
 where not (m = 3 and p = 3);

-- Notas (3 por objetivo; P4 en M1 solo 2 → sin media visible).
insert into public.ratings (match_id, target_id, kind, score)
select ('ce400000-0000-0000-0000-00000000000' || s.m)::uuid, ('be400000-0000-0000-0000-00000000000' || s.p)::uuid, 'player', s.score
  from (values (1,1,8,3), (1,2,10,3), (1,3,0,3), (1,4,9,2), (1,5,5,3),
               (2,1,6,3), (2,3,1,3), (2,4,7,3), (2,5,9,3),
               (3,1,10,3), (4,3,9.5,3)) s(m, p, score, n)
 cross join lateral generate_series(1, s.n);
insert into public.award_votes (match_id, award, target_id)
select 'ce400000-0000-0000-0000-000000000001', s.award::public.award, ('be400000-0000-0000-0000-00000000000' || s.p)::uuid
  from (values ('mvp', 2), ('dandy', 1), ('vaya_dia', 3)) s(award, p)
 cross join generate_series(1, 3);

insert into public.match_reports (match_id, player_id, goals, pen_scored, bicycle_goals, assists, yellow_cards, red_card, red_reason) values
  ('ce400000-0000-0000-0000-000000000001', 'be400000-0000-0000-0000-000000000001', 2, 0, 0, 1, 0, false, null),
  ('ce400000-0000-0000-0000-000000000001', 'be400000-0000-0000-0000-000000000002', 1, 1, 0, 0, 0, false, null),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000001', 4, 0, 1, 0, 0, false, null),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000003', 0, 0, 0, 0, 1, true, 'hablar'),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000004', 0, 0, 0, 0, 2, false, null),
  ('ce400000-0000-0000-0000-000000000002', 'be400000-0000-0000-0000-000000000005', 1, 0, 0, 0, 0, false, null),
  ('ce400000-0000-0000-0000-000000000003', 'be400000-0000-0000-0000-000000000001', 2, 0, 0, 0, 0, false, null);

select ok(not has_function_privilege('anon', 'public.market_values(int)', 'execute'), 'anon no ejecuta market_values');
select ok(not has_function_privilege('anon', 'public.market_value_history(uuid)', 'execute'), 'anon no ejecuta market_value_history');
select ok(not has_function_privilege('authenticated', 'public.market_moves(int)', 'execute'), 'market_moves es interna');
-- 0082: escala nueva (fronteras y cada tramo).
select is(public.market_status(-0.01), 'Deuda para el club', 'estatus -0.01');
select is(public.market_status(0), 'Exfutbolista', 'estatus 0');
select is(public.market_status(9.99), 'Exfutbolista', 'estatus 9.99');
select is(public.market_status(10), 'Estorbo municipal', 'estatus 10');
select is(public.market_status(20), 'Cono con ficha federativa', 'estatus 20');
select is(public.market_status(30), 'Paquete certificado', 'estatus 30');
select is(public.market_status(40), 'Fichaje de Temu', 'estatus 40');
select is(public.market_status(50), 'Transferible', 'estatus 50');
select is(public.market_status(60), 'Amigo del entrenador', 'estatus 60');
select is(public.market_status(70), 'Calientabanquillos', 'estatus 70');
select is(public.market_status(80), 'Promesa estrellada', 'estatus 80');
select is(public.market_status(90), 'Futbolista de dudosa calidad', 'estatus 90');
select is(public.market_status(99.99), 'Futbolista de dudosa calidad', 'estatus 99.99');
select is(public.market_status(100), 'Futbolista de barrio', 'estatus 100');
select is(public.market_status(110), 'Cumplidor municipal', 'estatus 110');
select is(public.market_status(120), 'Jugador aprovechable', 'estatus 120');
select is(public.market_status(130), 'Titular por méritos propios', 'estatus 130');
select is(public.market_status(140), 'Titular indiscutible', 'estatus 140');
select is(public.market_status(149.99), 'Titular indiscutible', 'estatus 149.99');
select is(public.market_status(150), 'Revelación de la temporada', 'estatus 150');
select is(public.market_status(165), 'Jugón de barrio', 'estatus 165');
select is(public.market_status(180), 'Jugador franquicia', 'estatus 180');
select is(public.market_status(200), 'Estrella municipal', 'estatus 200');
select is(public.market_status(225), 'Galáctico de Las Rozas', 'estatus 225');
select is(public.market_status(250), 'Ídolo de masas', 'estatus 250');
select is(public.market_status(275), 'Candidato al Balón de Oro', 'estatus 275');
select is(public.market_status(299.99), 'Candidato al Balón de Oro', 'estatus 299.99');
select is(public.market_status(300), 'Balón de Oro municipal', 'estatus 300');
select is(public.market_status(350), 'Leyenda de los Zarrapas', 'estatus 350');
select is(public.market_status(400), 'Patrimonio de Las Rozas', 'estatus 400');
select is(public.market_status(450), 'Patrimonio de la humanidad', 'estatus 450');
select is(public.market_status(500), 'Dios del fútbol municipal', 'estatus 500');
select is(public.market_status(600), 'El elegido', 'estatus 600');
select is(public.market_status(750), 'El fútbol le debe una Champions', 'estatus 750');
select is(public.market_status(999.99), 'El fútbol le debe una Champions', 'estatus 999.99');
select is(public.market_status(1000), 'Jeque de los Zarrapas', 'estatus 1000');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ae400000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce400000-0000-0000-0000-000000000001', 0, 0, false, p_pen_saved => 1)$$,
  'el portero anota un penalti parado');
select set_config('request.jwt.claims', '{"sub":"ae400000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('ce400000-0000-0000-0000-000000000001', 0, 0, false, p_pen_saved => 1)$$,
  'solo el portero que jugó anota penaltis parados', 'un jugador de campo no anota penaltis parados');

select set_config('request.jwt.claims', '{"sub":"ae400000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table v as select * from public.market_values(null);
create temp table h as select h.*, p.n from generate_series(1, 5) p(n)
  cross join lateral public.market_value_history(('be400000-0000-0000-0000-00000000000' || p.n)::uuid) h;

-- P1: M1 media 8 (+3) Dandy (+2) doblete (+3,50) asistencia (+0,20) = 18,70;
--     M2 media 6 (0) hat-trick 3 (+6) chilena (+15) >3 encajados (-1) = 38,70. M3 (<k, 0073): sin notas, doblete (+3,50) = 42,20.
-- 0077: todos parten de 100 € (+90 €), los movimientos no cambian.
select is((select value from v where player_id = 'be400000-0000-0000-0000-000000000001'), 132.20, 'P1 doblete, hat-trick, chilena, Dandy');
select is((select status from v where player_id = 'be400000-0000-0000-0000-000000000001'), 'Titular por méritos propios', 'estatus de P1 (132,20: 130-140, 0082)');
select is((select count(*) from h where n = 1), 3::bigint, 'partido por debajo de k cuenta sin notas');
-- P2: media 10 (+10) MVP (+4) penalti (+1) = 115; en M2 no jugó.
select is((select value from v where player_id = 'be400000-0000-0000-0000-000000000002'), 115.00, 'P2 media 10, MVP y penalti');
select is((select delta_last from v where player_id = 'be400000-0000-0000-0000-000000000002'), 15.00, 'quien no juega no cambia');
-- P3: M1 media 0 (-5) ÑVP (-4) = 91; M2 media 1 (-3) roja por hablar (-10) -1 = 77; M4 media 9,5 (+5) = 82.
select is((select value_after from h where n = 3 and match_id = 'ce400000-0000-0000-0000-000000000002'), 77.00, 'P3 baja desde 100');
select is((select value from v where player_id = 'be400000-0000-0000-0000-000000000003'), 82.00, 'P3 orden cronológico');
select is((select form_avg from v where player_id = 'be400000-0000-0000-0000-000000000003'), 9.50, 'forma = media del último partido');
-- P4: M1 sin media visible (0); M2 media 7 (+2) doble amarilla (-5) >3 encajados (-1) = 96.
select is((select value from v where player_id = 'be400000-0000-0000-0000-000000000004'), 96.00, 'P4 doble amarilla');
-- P5 portero: M1 media 5 (0) portería a cero (+2) penalti parado (+5) = 107;
--             M2 media 9 (+5) gol de portero (+3) >3 encajados (-2) = 113.
select is((select value from v where player_id = 'be400000-0000-0000-0000-000000000005'), 113.00, 'portero: cero, penalti parado, gol');
select is((select value_after from h where n = 5 and match_id = 'ce400000-0000-0000-0000-000000000001'), 107.00, 'portero en M1');
-- Tendencia. P1: +8,70, +20 y +3,50 → up, 3 partidos, slow; pct = 3,50/128,70.
select is((select row(trend, trend_matches, accel)::text from v where player_id = 'be400000-0000-0000-0000-000000000001'), '(up,3,slow)', 'tendencia P1');
select is((select pct_last from v where player_id = 'be400000-0000-0000-0000-000000000001'), 2.7, 'porcentaje P1');
select is((select prev_value from v where player_id = 'be400000-0000-0000-0000-000000000001'), 128.70, 'valor anterior P1');
-- P5: +7 y +6 → up, 2, slow (se frena).
select is((select row(trend, trend_matches, accel)::text from v where player_id = 'be400000-0000-0000-0000-000000000005'), '(up,2,slow)', 'tendencia P5 se frena');
-- P3: -9, -14, +5 → up, 1.
select is((select row(trend, trend_matches)::text from v where player_id = 'be400000-0000-0000-0000-000000000003'), '(up,1)', 'tendencia P3 cambia de signo');
reset role;
select is((select count(*) from public.market_moves(1900)), 0::bigint, 'filtro de año');

-- Suelo con base 100: P6 falta a 35 partidos (-3 × 35 = -105 → 0) y luego, de portero, deja la portería a cero (+2).
insert into auth.users (id, email) values ('ae400000-0000-0000-0000-000000000006', 'mercado6@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
values ('be400000-0000-0000-0000-000000000006', 'ae400000-0000-0000-0000-000000000006', 'mercado6', 'Mercado 6', '{POR}', 'x/a.png', true, '1990-01-01');
insert into public.matches (id, played_on, opponent, goals_for, goals_against, published, finished, voting_closes_at, created_by)
select ('ce410000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, date '2001-01-01' + n, 'S' || n, 0, 0, true, true,
       now() - interval '1 day', 'be400000-0000-0000-0000-000000000001'
  from generate_series(1, 36) n;
insert into public.attendance (match_id, player_id, role, goalkeeper)
select ('ce410000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       case when n = 36 then 'be400000-0000-0000-0000-000000000006' else 'be400000-0000-0000-0000-000000000001' end::uuid, 'played', n = 36
  from generate_series(1, 36) n;
select is((select value_after from public.market_ledger(2001) where player_id = 'be400000-0000-0000-0000-000000000006'
            and match_id = 'ce410000-0000-0000-0000-000000000035'), 0.00, 'suelo en 0');
select is((select value_after from public.market_ledger(2001) where player_id = 'be400000-0000-0000-0000-000000000006'
            and match_id = 'ce410000-0000-0000-0000-000000000036'), 2.00, 'orden cronológico tras el suelo');
select ok((select pct_last is null from public.market_values(2001) where player_id = 'be400000-0000-0000-0000-000000000006'),
  'sin porcentaje si el valor anterior es 0');

select * from finish();
rollback;
