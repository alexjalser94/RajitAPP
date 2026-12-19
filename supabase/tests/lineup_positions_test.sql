begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

-- 0059: posiciones de titulares. p1 admin; p2..p9 juegan M1 y M4; p10 lesionado en M1.
-- M1 publicado sin terminar, M2 terminado, M3 sin publicar, M4 publicado con un recibo.
insert into auth.users (id, email)
select ('a5900000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'lp' || n || '@rajitapp.vercel.app'
  from generate_series(1, 10) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b5900000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       ('a5900000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'lp' || n, 'LP' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 10) n;
insert into public.matches (id, played_on, opponent, published, finished, voting_closes_at)
values ('c5900000-0000-0000-0000-000000000001', '2030-01-01', 'R1', true, false, now() + interval '9 day'),
       ('c5900000-0000-0000-0000-000000000002', '2030-01-02', 'R2', true, true, now() + interval '9 day'),
       ('c5900000-0000-0000-0000-000000000003', '2030-01-03', 'R3', false, false, now() + interval '9 day'),
       ('c5900000-0000-0000-0000-000000000004', '2030-01-04', 'R4', true, false, now() + interval '9 day');
insert into public.attendance (match_id, player_id, role)
select m::uuid, ('b5900000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'played'
  from generate_series(2, 9) n,
       unnest(array['c5900000-0000-0000-0000-000000000001', 'c5900000-0000-0000-0000-000000000002',
                    'c5900000-0000-0000-0000-000000000003', 'c5900000-0000-0000-0000-000000000004']) m;
insert into public.attendance (match_id, player_id, role)
values ('c5900000-0000-0000-0000-000000000001', 'b5900000-0000-0000-0000-000000000010', 'injured_bench');
insert into public.ballots (match_id, voter_id)
values ('c5900000-0000-0000-0000-000000000004', 'b5900000-0000-0000-0000-000000000002');

create function pg_temp.slot(n int, x int, y int) returns jsonb language sql as $$
  select jsonb_build_object('player_id', 'b5900000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'x', x, 'y', y)
$$;
grant execute on all functions in schema pg_temp to authenticated;

select ok(not has_function_privilege('anon', 'public.set_match_lineup(uuid, jsonb)', 'execute')
          and has_function_privilege('authenticated', 'public.set_match_lineup(uuid, jsonb)', 'execute'),
  'permisos de set_match_lineup');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a5900000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001', '[]')$$,
  'P0001', 'Solo el admin puede editar la alineación.', 'no admin no edita');
select throws_ok($$insert into public.match_lineup_positions values
  ('c5900000-0000-0000-0000-000000000001', 'b5900000-0000-0000-0000-000000000002', 1, 1)$$,
  '42501', null, 'sin escritura directa');

select set_config('request.jwt.claims', '{"sub":"a5900000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001',
  (select jsonb_agg(pg_temp.slot(n, 50, 50)) from generate_series(2, 9) n))$$,
  'P0001', 'La alineación admite como máximo 7 titulares.', '8 titulares');
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001',
  jsonb_build_array(pg_temp.slot(10, 50, 50)))$$,
  'P0001', 'Solo pueden ser titulares los jugadores de la alineación.', 'lesionado no puede ser titular');
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001',
  jsonb_build_array(pg_temp.slot(2, 50, 50), pg_temp.slot(2, 10, 10)))$$,
  'P0001', 'Jugador repetido en la alineación.', 'repetido');
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001',
  jsonb_build_array(pg_temp.slot(2, 101, 50)))$$, 'P0001', 'Posición fuera del campo.', 'x fuera');
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001',
  jsonb_build_array(pg_temp.slot(2, 5, -1)))$$, 'P0001', 'Posición fuera del campo.', 'y fuera');
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000002', '[]')$$,
  'P0001', 'El partido ya está terminado.', 'terminado');
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000003', '[]')$$,
  'P0001', 'Partido no encontrado o sin publicar.', 'sin publicar');
select throws_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001', '{"a":1}')$$,
  'P0001', 'Alineación no válida.', 'no es array');

select lives_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001',
  (select jsonb_agg(pg_temp.slot(n, n * 10, 100 - n)) from generate_series(2, 8) n))$$, '7 titulares sin recibos');
select lives_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001',
  (select jsonb_agg(pg_temp.slot(n, n * 10, 100 - n)) from generate_series(3, 9) n))$$, 'reemplazo');
select is((select string_agg(right(player_id::text, 2), ',' order by player_id) from public.attendance
            where match_id = 'c5900000-0000-0000-0000-000000000001' and starter),
  '03,04,05,06,07,08,09', 'starter actualizado');
select is((select count(*)::int from public.match_lineup_positions
            where match_id = 'c5900000-0000-0000-0000-000000000001' and x = 90 and y = 91), 1, 'posición guardada');
select lives_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000004',
  jsonb_build_array(pg_temp.slot(2, 50, 10)))$$, 'con recibos también');
select is((select count(*)::int from public.attendance
            where match_id = 'c5900000-0000-0000-0000-000000000004' and starter), 1, 'starter con recibos');

select set_config('request.jwt.claims', '{"sub":"a5900000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select count(*)::int from public.match_lineup_positions), 8, 'miembro lee las posiciones publicadas');

reset role;
delete from public.attendance where match_id = 'c5900000-0000-0000-0000-000000000001'
  and player_id = 'b5900000-0000-0000-0000-000000000009';
update public.attendance set role = 'injured_bench' where match_id = 'c5900000-0000-0000-0000-000000000001'
  and player_id = 'b5900000-0000-0000-0000-000000000008';
select is((select count(*)::int from public.match_lineup_positions
            where match_id = 'c5900000-0000-0000-0000-000000000001'), 5, 'huérfanas borradas');
update public.matches set published = false where id = 'c5900000-0000-0000-0000-000000000004';

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a5900000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select count(*)::int from public.match_lineup_positions), 5, 'sin publicar no se ve');

select set_config('request.jwt.claims', '{"sub":"a5900000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_lineup('c5900000-0000-0000-0000-000000000001', '[]')$$, 'vaciar');
reset role;
select is((select count(*)::int from public.match_lineup_positions where match_id = 'c5900000-0000-0000-0000-000000000001')
          + (select count(*)::int from public.attendance where match_id = 'c5900000-0000-0000-0000-000000000001' and starter),
  0, 'vacío: sin posiciones ni titulares');

select * from finish();
rollback;
