-- Datos de desarrollo local (supabase db reset). Jugadores sin cuenta: se vinculan con invites.
insert into public.players (id, username, display_name, positions, avatar_path, profile_completed, is_admin) values
  ('11111111-0000-0000-0000-000000000001', 'rajit',  'Rajit',  '{DEL,MCO}', 'seed/rajit.png',  true, true),
  ('11111111-0000-0000-0000-000000000002', 'paco',   'Paco',   '{POR}',     'seed/paco.png',   true, false),
  ('11111111-0000-0000-0000-000000000003', 'luis',   'Luis',   '{DFC}',     'seed/luis.png',   true, false),
  ('11111111-0000-0000-0000-000000000004', 'javi',   'Javi',   '{LD,ED}',   'seed/javi.png',   true, false),
  ('11111111-0000-0000-0000-000000000005', 'sergio', 'Sergio', '{LI}',      'seed/sergio.png', true, false),
  ('11111111-0000-0000-0000-000000000006', 'dani',   'Dani',   '{MCD,MC}',  'seed/dani.png',   true, false),
  ('11111111-0000-0000-0000-000000000007', 'alex',   'Álex',   '{MC}',      'seed/alex.png',   true, false),
  ('11111111-0000-0000-0000-000000000008', 'marcos', 'Marcos', '{EI}',      'seed/marcos.png', true, false),
  ('11111111-0000-0000-0000-000000000009', 'ruben',  'Rubén',  '{MP,DEL}',  'seed/ruben.png',  true, false),
  ('11111111-0000-0000-0000-000000000010', 'toni',   'Toni',   '{DEL}',     'seed/toni.png',   true, false);

insert into public.invites (code, player_id, expires_at) values
  ('RAJIT-ADMIN-0001', '11111111-0000-0000-0000-000000000001', now() + interval '30 days');

insert into public.matches (id, played_on, opponent, goals_for, goals_against, coach_player_id, published, voting_closes_at, created_by) values
  ('22222222-0000-0000-0000-000000000001', current_date - 7, 'Los Galácticos', 3, 2,
   '11111111-0000-0000-0000-000000000010', true, now() - interval '1 day', '11111111-0000-0000-0000-000000000001'),
  ('22222222-0000-0000-0000-000000000002', current_date, 'Atlético Bar Manolo', 1, 1,
   '11111111-0000-0000-0000-000000000010', true, now() + interval '2 days', '11111111-0000-0000-0000-000000000001');

insert into public.attendance (match_id, player_id, role)
select m, p, case when p = '11111111-0000-0000-0000-000000000009' then 'injured_bench' else 'played' end::public.attendance_role
  from unnest(array['22222222-0000-0000-0000-000000000001', '22222222-0000-0000-0000-000000000002']::uuid[]) m,
       unnest(array['11111111-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000002',
                     '11111111-0000-0000-0000-000000000003', '11111111-0000-0000-0000-000000000004',
                     '11111111-0000-0000-0000-000000000005', '11111111-0000-0000-0000-000000000006',
                     '11111111-0000-0000-0000-000000000007', '11111111-0000-0000-0000-000000000008',
                     '11111111-0000-0000-0000-000000000009']::uuid[]) p;
