begin;
create extension if not exists pgtap schema extensions;
select plan(8);

-- 0081: my_match_ratings. p1..p4 juegan M; p1 recibe 4 notas (de p2..p4 y una más), p2 solo 2.
insert into auth.users (id, email)
select ('a8100000-0000-0000-0000-00000000000' || n)::uuid, 'mr' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8100000-0000-0000-0000-00000000000' || n)::uuid, ('a8100000-0000-0000-0000-00000000000' || n)::uuid,
       'mr' || n, 'MR' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('c8100000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Mias', true, true, 1, 0,
        now() + interval '1 day', 'b8100000-0000-0000-0000-000000000001');
insert into public.ballots (match_id, voter_id)
select 'c8100000-0000-0000-0000-000000000001', ('b8100000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 4) n;
insert into public.ratings (match_id, target_id, kind, score, comment)
values ('c8100000-0000-0000-0000-000000000001', 'b8100000-0000-0000-0000-000000000001', 'player', 5, 'x'),
       ('c8100000-0000-0000-0000-000000000001', 'b8100000-0000-0000-0000-000000000001', 'player', 8.5, null),
       ('c8100000-0000-0000-0000-000000000001', 'b8100000-0000-0000-0000-000000000001', 'player', 3, null),
       ('c8100000-0000-0000-0000-000000000001', 'b8100000-0000-0000-0000-000000000001', 'player', 7, null),
       ('c8100000-0000-0000-0000-000000000001', 'b8100000-0000-0000-0000-000000000002', 'player', 9, null),
       ('c8100000-0000-0000-0000-000000000001', 'b8100000-0000-0000-0000-000000000002', 'player', 4, null);

select set_config('request.jwt.claims', '{"sub":"a8100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.my_match_ratings('c8100000-0000-0000-0000-000000000001'), '{}'::numeric[], 'votación abierta: vacío');

update public.matches set voting_closes_at = now() - interval '1 minute' where id = 'c8100000-0000-0000-0000-000000000001';
select is(public.my_match_ratings('c8100000-0000-0000-0000-000000000001'), '{8.5,7,5,3}'::numeric[], 'propias, de mayor a menor');
select is((select count(*)::int from information_schema.parameters
            where specific_name like 'my_match_ratings%' and parameter_mode = 'IN'), 1, 'sin parámetro de objetivo');
select is((select data_type from information_schema.routines where routine_name = 'my_match_ratings'), 'ARRAY',
          'solo devuelve una lista de notas');

select set_config('request.jwt.claims', '{"sub":"a8100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.my_match_ratings('c8100000-0000-0000-0000-000000000001'), '{}'::numeric[], 'menos de 3 valoraciones: vacío');

select set_config('request.jwt.claims', '{"sub":"a8100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.my_match_ratings('c8100000-0000-0000-0000-000000000001'), '{}'::numeric[], 'nada de otros jugadores');

select ok(not has_function_privilege('anon', 'public.my_match_ratings(uuid)', 'execute'), 'anon sin permiso');
select ok(has_function_privilege('authenticated', 'public.my_match_ratings(uuid)', 'execute'), 'authenticated con permiso');

select * from finish();
rollback;
