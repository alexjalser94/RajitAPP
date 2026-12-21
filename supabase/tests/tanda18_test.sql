begin;
create extension if not exists pgtap with schema extensions;
select plan(4);

-- 0075: el espectador marcado como falta (absent) paga -3; el que vino a ver (approved/attended) no.
-- p1 juega; p2 espectador absent (viaje); p3 espectador approved; p4 espectador attended.
insert into auth.users (id, email)
select ('a7500000-0000-0000-0000-00000000000' || n)::uuid, 'ti' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b7500000-0000-0000-0000-00000000000' || n)::uuid, ('a7500000-0000-0000-0000-00000000000' || n)::uuid,
       'ti' || n, 'TI' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, now() - interval '30 days'
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by) values
  ('c7500000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Espectadores', true, true, 0, 0, now() + interval '1 day', 'b7500000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c7500000-0000-0000-0000-000000000001', 'b7500000-0000-0000-0000-000000000001', 'played');
insert into public.match_signups (match_id, player_id, status, signup_role, absence_reason) values
  ('c7500000-0000-0000-0000-000000000001', 'b7500000-0000-0000-0000-000000000002', 'absent', 'spectator', 'viaje'),
  ('c7500000-0000-0000-0000-000000000001', 'b7500000-0000-0000-0000-000000000003', 'approved', 'spectator', null),
  ('c7500000-0000-0000-0000-000000000001', 'b7500000-0000-0000-0000-000000000004', 'attended', 'spectator', null);

select is((select delta from public.market_moves() where player_id = 'b7500000-0000-0000-0000-000000000002'), -3.00::numeric, 'espectador con falta: -3');
select is((select value_after from public.market_ledger(null) where player_id = 'b7500000-0000-0000-0000-000000000002' and match_id = 'c7500000-0000-0000-0000-000000000001'), 97.00::numeric, 'espectador con falta: 100 → 97');
select ok(not exists (select 1 from public.market_moves() where player_id = 'b7500000-0000-0000-0000-000000000003'), 'espectador aprobado: sin -3');
select ok(not exists (select 1 from public.market_moves() where player_id = 'b7500000-0000-0000-0000-000000000004'), 'espectador que asistió: sin -3');

select * from finish();
rollback;
