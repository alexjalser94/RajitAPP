begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

-- 0074: el -3 € por no venir también se aplica a los perfiles pendientes (sin cuenta).
-- p1 juega; p2 cuenta que no viene; pendientes: q1 no viene, q2 espectador, q3 creado después.
insert into auth.users (id, email)
select ('a7400000-0000-0000-0000-00000000000' || n)::uuid, 'th' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b7400000-0000-0000-0000-00000000000' || n)::uuid, ('a7400000-0000-0000-0000-00000000000' || n)::uuid,
       'th' || n, 'TH' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, now() - interval '30 days'
  from generate_series(1, 2) n;
insert into public.players (id, username, display_name, pending, created_at) values
  ('d7400000-0000-0000-0000-000000000001', 'pend_00000000a1', 'Q1', true, now() - interval '30 days'),
  ('d7400000-0000-0000-0000-000000000002', 'pend_00000000a2', 'Q2', true, now() - interval '30 days'),
  ('d7400000-0000-0000-0000-000000000003', 'pend_00000000a3', 'Q3', true, now());
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by) values
  ('c7400000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Pendientes', true, true, 0, 0, now() + interval '1 day', 'b7400000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c7400000-0000-0000-0000-000000000001', 'b7400000-0000-0000-0000-000000000001', 'played');
insert into public.match_signups (match_id, player_id, status, signup_role) values
  ('c7400000-0000-0000-0000-000000000001', 'd7400000-0000-0000-0000-000000000002', 'approved', 'spectator');

select is((select delta from public.market_moves() where player_id = 'd7400000-0000-0000-0000-000000000001'), -3.00::numeric, 'pendiente que no vino: -3');
select is((select value_after from public.market_ledger(null) where player_id = 'd7400000-0000-0000-0000-000000000001' and match_id = 'c7400000-0000-0000-0000-000000000001'), 97.00::numeric, 'pendiente: 100 → 97 en el histórico');
select ok(not exists (select 1 from public.market_moves() where player_id = 'd7400000-0000-0000-0000-000000000002'), 'pendiente espectador: sin -3');
select ok(not exists (select 1 from public.market_moves() where player_id = 'd7400000-0000-0000-0000-000000000003'), 'pendiente creado después: sin -3');
select is((select delta from public.market_moves() where player_id = 'b7400000-0000-0000-0000-000000000002'), -3.00::numeric, 'cuenta que no vino: -3 como antes');
select is((select count(*)::int from public.market_moves() where delta = -3 and match_id = 'c7400000-0000-0000-0000-000000000001'), 2, 'solo dos ausentes cobrados');

select * from finish();
rollback;
