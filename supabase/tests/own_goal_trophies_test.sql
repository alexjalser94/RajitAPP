begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

-- Fixtures (años 2050/2051). M1..M3 en 2050, M4 en 2051. p2: 1 propia; p3: 3 en 2050; p4: 2 en 2050 + 1 en 2051.
insert into auth.users (id, email)
select ('a5000000-0000-0000-0000-00000000000' || n)::uuid, 's50' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b5000000-0000-0000-0000-00000000000' || n)::uuid, ('a5000000-0000-0000-0000-00000000000' || n)::uuid,
       's50' || n, 'S50' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c5000000-0000-0000-0000-00000000000' || n)::uuid, make_date(case when n = 4 then 2051 else 2050 end, 1, n),
       'R' || n, true, true, 0, 5, now() - interval '1 day', 'b5000000-0000-0000-0000-000000000001'
  from generate_series(1, 4) n;
insert into public.attendance (match_id, player_id, role)
select ('c5000000-0000-0000-0000-00000000000' || m)::uuid, ('b5000000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 4) m, generate_series(2, 4) p;
insert into public.match_reports (match_id, player_id, own_goals) values
  ('c5000000-0000-0000-0000-000000000001', 'b5000000-0000-0000-0000-000000000002', 1),
  ('c5000000-0000-0000-0000-000000000001', 'b5000000-0000-0000-0000-000000000003', 2),
  ('c5000000-0000-0000-0000-000000000002', 'b5000000-0000-0000-0000-000000000003', 1),
  ('c5000000-0000-0000-0000-000000000001', 'b5000000-0000-0000-0000-000000000004', 1),
  ('c5000000-0000-0000-0000-000000000002', 'b5000000-0000-0000-0000-000000000004', 1),
  ('c5000000-0000-0000-0000-000000000004', 'b5000000-0000-0000-0000-000000000004', 1);

create temp table ts as
select p.n, y.y, t.key, t.ok from generate_series(2, 4) p(n), generate_series(2050, 2051) y(y),
  lateral public.trophy_status(('b5000000-0000-0000-0000-00000000000' || p.n)::uuid, y.y) t
 where t.key in ('mal_dia', 'enemigo_casa');
select ok((select ok from ts where n = 2 and y = 2050 and key = 'mal_dia'), '1 propia: mal_dia');
select ok((select ok from ts where n = 2 and y = 2050 and key = 'enemigo_casa') is false, '1 propia: no enemigo_casa');
select ok((select ok from ts where n = 3 and y = 2050 and key = 'mal_dia'), '3 en el año: mal_dia');
select ok((select ok from ts where n = 3 and y = 2050 and key = 'enemigo_casa'), '3 en el año: enemigo_casa');
select ok(not exists (select 1 from ts where n = 4 and key = 'enemigo_casa' and ok), '3 en dos años: no enemigo_casa');
select ok((select count(*) from public.trophies where key in ('mal_dia', 'enemigo_casa') and revocable) = 2, 'trofeos creados y revocables');

select * from finish();
rollback;
