begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

-- 0085. p1 admin; p1..p4 juegan M (terminado). p1 recibe 4 notas, p2 3, p3 2. p5 no miembro jugador.
insert into auth.users (id, email)
select ('a8500000-0000-0000-0000-00000000000' || n)::uuid, 'nt' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b8500000-0000-0000-0000-00000000000' || n)::uuid, ('a8500000-0000-0000-0000-00000000000' || n)::uuid,
       'nt' || n, 'NT' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
values ('c8500000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Todos', true, true, 1, 0, now() + interval '1 day');
insert into public.attendance (match_id, player_id, role)
select 'c8500000-0000-0000-0000-000000000001', ('b8500000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 4) n;
insert into public.ballots (match_id, voter_id)
select 'c8500000-0000-0000-0000-000000000001', ('b8500000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 4) n;
-- Orden de inserción distinto del de valor.
insert into public.ratings (match_id, target_id, kind, score, comment)
values ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000001', 'player', 5, 'x'),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000001', 'player', 8.5, null),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000001', 'player', 3, null),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000001', 'player', 7, null),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000002', 'player', 4, null),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000002', 'player', 9, null),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000002', 'player', 6, null),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000003', 'player', 10, null),
       ('c8500000-0000-0000-0000-000000000001', 'b8500000-0000-0000-0000-000000000003', 'player', 1, null);

-- A) match_all_ratings, como p4 (no admin).
select set_config('request.jwt.claims', '{"sub":"a8500000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.match_all_ratings('c8500000-0000-0000-0000-000000000001'), '{}'::jsonb, 'votación abierta: vacío');

update public.matches set voting_closes_at = now() - interval '1 minute' where id = 'c8500000-0000-0000-0000-000000000001';
select is(public.match_all_ratings('c8500000-0000-0000-0000-000000000001'),
  '{"b8500000-0000-0000-0000-000000000001":[8.5,7,5,3],"b8500000-0000-0000-0000-000000000002":[9,6,4]}'::jsonb,
  'final: notas de cada objetivo con >= 3, de mayor a menor, sin el de 2');
select ok(not (public.match_all_ratings('c8500000-0000-0000-0000-000000000001') ? 'b8500000-0000-0000-0000-000000000003'),
  'objetivo con < 3 valoraciones ausente');
select is((select count(*)::int from information_schema.parameters
            where specific_name like 'match_all_ratings%' and parameter_mode = 'IN'), 1, 'solo el partido como parámetro');
select is((select data_type from information_schema.routines where routine_name = 'match_all_ratings'), 'jsonb',
  'solo jsonb {objetivo: [notas]}, sin columnas extra');
select is((select count(*)::int from jsonb_each(public.match_all_ratings('c8500000-0000-0000-0000-000000000001')) e
            where jsonb_typeof(e.value) <> 'array'
               or exists (select 1 from jsonb_array_elements(e.value) v where jsonb_typeof(v) <> 'number')), 0,
  'solo números (sin ids de votante, fecha ni comentarios)');
select ok(not has_function_privilege('anon', 'public.match_all_ratings(uuid)', 'execute'), 'anon sin permiso');
select ok(has_function_privilege('authenticated', 'public.match_all_ratings(uuid)', 'execute'), 'authenticated con permiso');

-- B) set_match_lineup con el partido terminado y con recibos.
select throws_ok($$select public.set_match_lineup('c8500000-0000-0000-0000-000000000001', '[]')$$,
  'P0001', 'Solo el admin puede editar la alineación.', 'no admin: rechazado');
select set_config('request.jwt.claims', '{"sub":"a8500000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_lineup('c8500000-0000-0000-0000-000000000001',
  '[{"player_id":"b8500000-0000-0000-0000-000000000002","x":50,"y":90},{"player_id":"b8500000-0000-0000-0000-000000000003","x":30,"y":40}]')$$,
  'admin: edita con el partido terminado');
select is((select array_agg(player_id order by player_id) from public.attendance
            where match_id = 'c8500000-0000-0000-0000-000000000001' and starter),
  array['b8500000-0000-0000-0000-000000000002', 'b8500000-0000-0000-0000-000000000003']::uuid[], 'titulares en attendance.starter');
select is((select count(*)::int from public.match_lineup_positions where match_id = 'c8500000-0000-0000-0000-000000000001'), 2,
  'posiciones guardadas');
select throws_ok($$select public.set_match_lineup('c8500000-0000-0000-0000-000000000001',
  (select jsonb_agg(jsonb_build_object('player_id', gen_random_uuid(), 'x', 1, 'y', 1)) from generate_series(1, 8)))$$,
  'P0001', 'La alineación admite como máximo 7 titulares.', 'máximo 7');
select throws_ok($$select public.set_match_lineup('c8500000-0000-0000-0000-000000000001',
  '[{"player_id":"b8500000-0000-0000-0000-000000000002","x":101,"y":5}]')$$,
  'P0001', 'Posición fuera del campo.', 'posición inválida');
select lives_ok($$select public.set_match_lineup('c8500000-0000-0000-0000-000000000001',
  '[{"player_id":"b8500000-0000-0000-0000-000000000004","x":50,"y":50}]')$$, 'admin: cambia de titular');
select is((select array_agg(player_id) from public.attendance
            where match_id = 'c8500000-0000-0000-0000-000000000001' and starter),
  array['b8500000-0000-0000-0000-000000000004']::uuid[], 'el antiguo titular pasa al banquillo');

select * from finish();
rollback;
