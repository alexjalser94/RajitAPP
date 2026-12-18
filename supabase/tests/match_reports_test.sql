begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- Fixtures: u1 admin, u2/u3 jugaron, u4 banquillo. Partido 2-1 terminado.
insert into auth.users (id, email)
select ('a1000000-0000-0000-0000-00000000000' || n)::uuid, 'mr' || n || '@rajitapp.vercel.app'
  from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1000000-0000-0000-0000-00000000000' || n)::uuid, ('a1000000-0000-0000-0000-00000000000' || n)::uuid,
       'mr' || n, 'MR' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against,
                            voting_closes_at, created_by) values
  ('c1000000-0000-0000-0000-000000000001', current_date, 'Rival', true, true, 2, 1,
   now() + interval '1 day', 'b1000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'played'),
  ('c1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', 'played'),
  ('c1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000003', 'played'),
  ('c1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000004', 'injured_bench');

select ok(not has_function_privilege('anon', 'public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int)', 'execute'),
  'anon sin ejecución');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 1, 1, false, null, 1)$$,
  'informe propio ok');
select lives_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 2, 2, true, null, 0)$$,
  'upsert ok');
select is((select goals::int + yellow_cards + own_goals from public.match_reports
            where player_id = 'b1000000-0000-0000-0000-000000000002'), 4, 'upsert sobrescribe');
select throws_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 0, 0, false,
  'b1000000-0000-0000-0000-000000000003')$$, '42501', 'sin permiso', 'no admin no informa de otro');

select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 1, 0, false)$$,
  'P0001', 'Los goles de los jugadores superan el marcador (2).', 'suma de goles > marcador falla');
select lives_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 0, 0, false, null, 1)$$,
  'propia dentro del tope');

select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 0, 0, false, null, 1)$$,
  'P0001', 'solo quien jugó anota goles', 'banquillo no anota propia');
select throws_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 1, 0, false)$$,
  'P0001', 'solo quien jugó anota goles', 'banquillo no anota goles');

select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 0, 0, false, null, 1)$$,
  'P0001', 'Los goles en propia superan los goles en contra (1).', 'propia > goles en contra falla');
select lives_ok($$select public.set_match_report('c1000000-0000-0000-0000-000000000001', 1, 0, false,
  'b1000000-0000-0000-0000-000000000002', 0)$$, 'admin corrige a otro');
select is((select goals::int from public.match_reports where player_id = 'b1000000-0000-0000-0000-000000000002'),
  1, 'corrección del admin guardada');

select * from finish();
rollback;
