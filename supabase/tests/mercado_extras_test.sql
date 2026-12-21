begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

-- 0089: sin extras, market_moves = market_moves_sport fila a fila. p1 juega M1 (con gol), p2 no viene.
insert into auth.users (id, email)
select ('a8900000-0000-0000-0000-00000000000' || n)::uuid, 'me' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b8900000-0000-0000-0000-00000000000' || n)::uuid, ('a8900000-0000-0000-0000-00000000000' || n)::uuid,
       'me' || n, 'ME' || n, '{MC}'::public.player_position[], 'x/a.png', true, now() - interval '60 days'
  from generate_series(1, 2) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c8900000-0000-0000-0000-000000000001', current_date - 3, 'M1', true, true, 2, 0, now() - interval '1 day');
insert into public.attendance (match_id, player_id, role, goalkeeper) values
  ('c8900000-0000-0000-0000-000000000001', 'b8900000-0000-0000-0000-000000000001', 'played', false);
insert into public.match_reports (match_id, player_id, goals) values
  ('c8900000-0000-0000-0000-000000000001', 'b8900000-0000-0000-0000-000000000001', 1);

select ok((select count(*) from public.market_moves_sport(null)) >= 2, 'hay movimientos deportivos');
select is_empty($$(select * from public.market_moves() except select * from public.market_moves_sport(null))
                  union all (select * from public.market_moves_sport(null) except select * from public.market_moves())$$,
  'sin extras: market_moves = market_moves_sport');
select is((select count(*) from public.market_moves()), (select count(*) from public.market_moves_sport(null)), 'mismo número de filas');
select is_empty($$select * from public.market_extras(null)$$, 'market_extras vacía');
select ok(not has_function_privilege('anon', 'public.market_extras(int)', 'execute')
          and not has_function_privilege('authenticated', 'public.market_extras(int)', 'execute')
          and not has_function_privilege('anon', 'public.market_moves_sport(int)', 'execute')
          and not has_function_privilege('authenticated', 'public.market_moves_sport(int)', 'execute'),
  'extras y sport sin grant');
select ok(not has_function_privilege('anon', 'public.market_moves(int)', 'execute')
          and not has_function_privilege('authenticated', 'public.market_moves(int)', 'execute'),
  'market_moves sin grant');

select * from finish();
rollback;
