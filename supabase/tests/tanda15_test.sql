begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

-- 0072: el cierre solo exige votos. p1, p2 juegan; vota p1 y falta p2.
insert into auth.users (id, email)
select ('a7200000-0000-0000-0000-00000000000' || n)::uuid, 'tf' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b7200000-0000-0000-0000-00000000000' || n)::uuid, ('a7200000-0000-0000-0000-00000000000' || n)::uuid,
       'tf' || n, 'TF' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, now() - interval '30 days'
  from generate_series(1, 2) n;
insert into public.matches (id, played_on, kickoff, opponent, published, goals_for, voting_closes_at, created_by) values
  ('c7200000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'FaltaVoto', true, 0, now() + interval '1 day', 'b7200000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c7200000-0000-0000-0000-000000000001', 'b7200000-0000-0000-0000-000000000001', 'played'),
  ('c7200000-0000-0000-0000-000000000001', 'b7200000-0000-0000-0000-000000000002', 'played');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7200000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7200000-0000-0000-0000-000000000001',
  '[{"target_id":"b7200000-0000-0000-0000-000000000002","kind":"player","score":6}]'::jsonb,
  '{"mvp":"b7200000-0000-0000-0000-000000000002","dandy":"b7200000-0000-0000-0000-000000000002","vaya_dia":"b7200000-0000-0000-0000-000000000002"}'::jsonb)$$, 'vota p1');
reset role;
select ok(not (select finished from public.matches where id = 'c7200000-0000-0000-0000-000000000001'), 'falta un voto: sigue abierto');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7200000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7200000-0000-0000-0000-000000000001',
  '[{"target_id":"b7200000-0000-0000-0000-000000000001","kind":"player","score":6}]'::jsonb,
  '{"mvp":"b7200000-0000-0000-0000-000000000001","dandy":"b7200000-0000-0000-0000-000000000001","vaya_dia":"b7200000-0000-0000-0000-000000000001"}'::jsonb)$$, 'vota p2');
reset role;
select ok((select finished from public.matches where id = 'c7200000-0000-0000-0000-000000000001'), 'todos votaron sin informes: terminado');
select ok(not public.results_visible('c7200000-0000-0000-0000-000000000001'), 'el cierre no abre resultados antes del cierre de votación');

select * from finish();
rollback;
