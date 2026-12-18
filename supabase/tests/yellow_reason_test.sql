begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- 4 jugadores en un partido visible (3 recibos, votación cerrada), sin notas: solo cuentan tarjetas.
insert into auth.users (id, email)
select ('a5100000-0000-0000-0000-00000000000' || n)::uuid, 'amarilla' || n || '@rajitapp.vercel.app'
  from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b5100000-0000-0000-0000-00000000000' || n)::uuid, ('a5100000-0000-0000-0000-00000000000' || n)::uuid,
       'amarilla' || n, 'Amarilla ' || n, '{MC}', 'amarilla' || n || '/avatar.png', true
  from generate_series(1, 4) n;
insert into public.matches (id, jornada, played_on, opponent, goals_for, goals_against, published, finished, voting_closes_at, created_by)
values ('c5100000-0000-0000-0000-000000000001', 151, current_date - 1, 'Y1', 0, 0, true, true,
        now() - interval '1 day', 'b5100000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role, goalkeeper)
select 'c5100000-0000-0000-0000-000000000001', ('b5100000-0000-0000-0000-00000000000' || n)::uuid, 'played', false
  from generate_series(1, 4) n;
insert into public.ballots (match_id, voter_id)
select 'c5100000-0000-0000-0000-000000000001', ('b5100000-0000-0000-0000-00000000000' || n)::uuid
  from generate_series(1, 3) n;

-- Informes: P1 amarilla por hablar, P2 por patada, P3 doble amarilla (una por hablar).
insert into public.match_reports (match_id, player_id, yellow_cards, yellow_talk) values
  ('c5100000-0000-0000-0000-000000000001', 'b5100000-0000-0000-0000-000000000001', 1, 1),
  ('c5100000-0000-0000-0000-000000000001', 'b5100000-0000-0000-0000-000000000002', 1, 0),
  ('c5100000-0000-0000-0000-000000000001', 'b5100000-0000-0000-0000-000000000003', 2, 1);

select set_config('request.jwt.claims', '{"sub":"a5100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select delta from public.market_moves() where player_id = 'b5100000-0000-0000-0000-000000000001'),
          -2.00::numeric, 'amarilla por hablar -2');
select is((select delta from public.market_moves() where player_id = 'b5100000-0000-0000-0000-000000000002'),
          -1.00::numeric, 'amarilla por patada -1');
select is((select delta from public.market_moves() where player_id = 'b5100000-0000-0000-0000-000000000003'),
          -5.00::numeric, 'doble amarilla -5 sin importar el motivo');
select throws_ok($$update public.match_reports set yellow_talk = 2
                    where player_id = 'b5100000-0000-0000-0000-000000000002'$$,
                 '23514', null, 'yellow_talk no supera yellow_cards');

select ok(not has_function_privilege('anon', 'public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int)', 'execute'),
          'anon no ejecuta set_match_report');
select ok(has_function_privilege('authenticated', 'public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int)', 'execute'),
          'authenticated ejecuta set_match_report');
select ok(not has_function_privilege('authenticated', 'public.market_moves(int)', 'execute'), 'market_moves sigue interna');

-- P4 guarda su informe por RPC.
select set_config('request.jwt.claims', '{"sub":"a5100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.set_match_report('c5100000-0000-0000-0000-000000000001', 0, 2, false,
                  p_yellow_talk => 2)$$, 'guarda dos amarillas por hablar');
select lives_ok($$select public.set_match_report('c5100000-0000-0000-0000-000000000001', 0, 2, false)$$,
                'sin p_yellow_talk conserva lo guardado');
select throws_ok($$select public.set_match_report('c5100000-0000-0000-0000-000000000001', 0, 1, false,
                   p_yellow_talk => 2)$$, 'P0001', 'Las amarillas por hablar no pueden superar tus amarillas.',
                 'no más amarillas por hablar que amarillas');
select lives_ok($$select public.set_match_report('c5100000-0000-0000-0000-000000000001', 0, 1, false)$$,
                'bajar amarillas recorta las de hablar');
reset role;
select is((select yellow_talk::int from public.match_reports where player_id = 'b5100000-0000-0000-0000-000000000004'),
          1, 'yellow_talk recortado a 1');

select * from finish();
rollback;
