begin;
create extension if not exists pgtap with schema extensions;
select plan(25);
delete from public.matches;  -- aísla el caso (rollback al final)

-- 0088: partido cancelado. p1 admin; p2 juega M1 (terminado); p3 no viene a M1 (-3).
-- M2 cancelado con alineación; M3 con un recibo; M4 normal por cancelar.
insert into auth.users (id, email)
select ('a8800000-0000-0000-0000-00000000000' || n)::uuid, 'pc' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b8800000-0000-0000-0000-00000000000' || n)::uuid, ('a8800000-0000-0000-0000-00000000000' || n)::uuid,
       'pc' || n, 'PC' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, now() - interval '60 days'
  from generate_series(1, 3) n;
insert into public.matches (id, played_on, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, kickoff) values
  ('c8800000-0000-0000-0000-000000000001', current_date - 3, 'M1', true, true,  false, 2, 1, now() - interval '1 day', '10:00'),
  ('c8800000-0000-0000-0000-000000000002', current_date - 2, 'M2', true, false, true,  0, 0, now() + interval '1 day', '10:00'),
  ('c8800000-0000-0000-0000-000000000003', current_date + 5, 'M3', true, false, false, 0, 0, now() + interval '9 day', null),
  ('c8800000-0000-0000-0000-000000000004', current_date + 6, 'M4', true, false, false, 0, 0, now() + interval '9 day', null);
insert into public.attendance (match_id, player_id, role) values
  ('c8800000-0000-0000-0000-000000000001', 'b8800000-0000-0000-0000-000000000002', 'played'),
  ('c8800000-0000-0000-0000-000000000002', 'b8800000-0000-0000-0000-000000000002', 'played');
insert into public.ballots (match_id, voter_id) values ('c8800000-0000-0000-0000-000000000003', 'b8800000-0000-0000-0000-000000000002');

select ok(not has_function_privilege('anon', 'public.set_match_cancelled(uuid, boolean)', 'execute')
          and has_function_privilege('authenticated', 'public.set_match_cancelled(uuid, boolean)', 'execute'),
  'permisos de set_match_cancelled');
select is((select delta from public.market_moves() where player_id = 'b8800000-0000-0000-0000-000000000003'
             and match_id = 'c8800000-0000-0000-0000-000000000001'), -3.00::numeric, 'no venir a un partido normal: -3');
select ok(not exists (select 1 from public.market_moves() where match_id = 'c8800000-0000-0000-0000-000000000002'),
  'cancelado: sin movimientos ni -3 en market_moves');
select ok(not exists (select 1 from public.stat_rows() where match_id = 'c8800000-0000-0000-0000-000000000002'),
  'cancelado: sin filas en stat_rows');
select throws_ok($$update public.matches set finished = true where id = 'c8800000-0000-0000-0000-000000000002'$$,
  '23514', null, 'un cancelado no puede estar terminado');
select throws_ok($$insert into public.ballots (match_id, voter_id) values ('c8800000-0000-0000-0000-000000000002', 'b8800000-0000-0000-0000-000000000003')$$,
  'El partido está cancelado.', 'no se vota en un cancelado');

-- Trofeos: 4 cancelados más con alineación + M2 + M1 serían 6 jugados; solo cuenta M1 (fijo_5 no se concede).
insert into public.matches (id, played_on, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at)
select ('c8800000-0000-0000-0000-00000000001' || n)::uuid, current_date - 3, 'X' || n, true, false, true, 0, 0, now() + interval '1 day'
  from generate_series(1, 4) n;
insert into public.attendance (match_id, player_id, role)
select ('c8800000-0000-0000-0000-00000000001' || n)::uuid, 'b8800000-0000-0000-0000-000000000002', 'played'
  from generate_series(1, 4) n;
select ok(not (select ok from public.trophy_status('b8800000-0000-0000-0000-000000000002',
                                                   extract(year from current_date - 3)::int) where key = 'fijo_5'),
  'cancelado con alineación no suma a fijo_5');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8800000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_cancelled('c8800000-0000-0000-0000-000000000004', true)$$,
  'Solo el administrador puede cancelar partidos.', 'un miembro no cancela');
select throws_ok($$select public.set_match_report('c8800000-0000-0000-0000-000000000002', 0, 0, false)$$,
  'El partido está cancelado: no admite informes.', 'set_match_report rechaza un cancelado');

select set_config('request.jwt.claims', '{"sub":"a8800000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_cancelled('c8800000-0000-0000-0000-000000000004', true)$$, 'el admin cancela');
select ok((select cancelled from public.matches where id = 'c8800000-0000-0000-0000-000000000004'), 'M4 cancelado');
select throws_ok($$select public.signup_match('c8800000-0000-0000-0000-000000000004', 'player')$$,
  'El partido no admite inscripciones (cancelado, terminado o pasado).', 'no se inscribe a un cancelado');
select throws_ok($$select public.set_my_attendance('c8800000-0000-0000-0000-000000000004', true)$$,
  'El partido no admite asistencia (cancelado, terminado o pasado).', 'no se confirma asistencia a un cancelado');
select throws_ok($$select public.set_match_lineup('c8800000-0000-0000-0000-000000000002', '[]'::jsonb)$$,
  'El partido está cancelado.', 'no se edita la alineación de un cancelado');
select throws_ok($$select public.set_match_cancelled('c8800000-0000-0000-0000-000000000003', true)$$,
  'No se puede cancelar un partido terminado o con votos emitidos.', 'con recibos no se cancela');
select throws_ok($$update public.matches set cancelled = true where id = 'c8800000-0000-0000-0000-000000000003'$$,
  'No se puede cancelar un partido terminado o con votos emitidos.', 'UPDATE directo con recibos no cancela');
-- Agregados por asistencia: p2 tiene alineación en M1 (terminado) y en M2 + X1-X4 (cancelados): solo cuenta M1.
select is((select played from public.season_rankings(extract(year from current_date)::int)
            where player_id = 'b8800000-0000-0000-0000-000000000002'), 1::bigint, 'season_rankings: un cancelado no suma PJ');
select is((select played from public.season_rankings_live(extract(year from current_date)::int)
            where player_id = 'b8800000-0000-0000-0000-000000000002'), 1::bigint, 'season_rankings_live: un cancelado no suma PJ');
select is((public.season_wrapped(extract(year from current_date)::int, 'b8800000-0000-0000-0000-000000000002')->>'played')::int,
          1, 'season_wrapped.played: un cancelado no suma PJ');
select lives_ok($$update public.matches set cancelled = false where id = 'c8800000-0000-0000-0000-000000000004'$$, 'UPDATE directo sin recibos funciona');
select lives_ok($$update public.matches set cancelled = true where id = 'c8800000-0000-0000-0000-000000000004'$$, 'UPDATE directo sin recibos cancela');
select lives_ok($$select public.set_match_cancelled('c8800000-0000-0000-0000-000000000002', false)$$, 'el admin reactiva');
select ok(not (select cancelled from public.matches where id = 'c8800000-0000-0000-0000-000000000002'), 'M2 reactivado');

-- Un año posterior solo con partidos cancelados no impide los trofeos de temporada del año anterior.
reset role;
delete from public.ballots where match_id in ('c8800000-0000-0000-0000-000000000003', 'c8800000-0000-0000-0000-000000000004');
delete from public.matches where id in ('c8800000-0000-0000-0000-000000000003', 'c8800000-0000-0000-0000-000000000004');
update public.matches set cancelled = true where id = 'c8800000-0000-0000-0000-000000000002'; -- M2 reactivado dejaría la temporada abierta
insert into public.matches (id, played_on, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at)
values ('c8800000-0000-0000-0000-000000000020', current_date + 400, 'Z', true, false, true, 0, 0, now() + interval '1 day');
select ok((select ok from public.trophy_status('b8800000-0000-0000-0000-000000000002',
                                               extract(year from current_date - 3)::int) where key = 'omnipresente'),
  'año posterior solo cancelado no bloquea los trofeos de temporada');

-- Mes: la asistencia a un cancelado no da derecho a votar (p3 solo figura en X1, cancelado).
insert into public.month_polls (month, closes_at) values (date_trunc('month', current_date - 3)::date, now() + interval '1 day');
insert into public.attendance (match_id, player_id, role)
values ('c8800000-0000-0000-0000-000000000011', 'b8800000-0000-0000-0000-000000000003', 'played');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8800000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.submit_month_vote(date_trunc('month', current_date - 3)::date, 'b8800000-0000-0000-0000-000000000002')$$,
  'no asististe a ningun partido del mes', 'submit_month_vote: un cancelado no da derecho a votar el mes');

select * from finish();
rollback;
