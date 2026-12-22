begin;
create extension if not exists pgtap with schema extensions;
select plan(25);

-- 0064: p1 admin; p2..p7 miembros; p8 sin perfil completo. M1 futuro publicado, M2 terminado.
insert into auth.users (id, email)
select ('a6400000-0000-0000-0000-00000000000' || n)::uuid, 'as' || n || '@rajitapp.vercel.app' from generate_series(1, 8) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b6400000-0000-0000-0000-00000000000' || n)::uuid, ('a6400000-0000-0000-0000-00000000000' || n)::uuid,
       'as' || n, 'AS' || n, '{MC}'::public.player_position[], 'x/a.png', n < 8, n = 1
  from generate_series(1, 8) n;
insert into public.matches (id, played_on, opponent, published, finished, voting_closes_at)
values ('c6400000-0000-0000-0000-000000000001', '2030-01-01', 'R1', true, false, now() + interval '9 day'),
       ('c6400000-0000-0000-0000-000000000002', '2009-01-01', 'R2', true, true, now() - interval '1 day');
insert into public.match_signups (match_id, player_id, signup_role, status, absence_reason) values
  ('c6400000-0000-0000-0000-000000000001', 'b6400000-0000-0000-0000-000000000002', 'player', 'approved', 'viaje'),
  ('c6400000-0000-0000-0000-000000000001', 'b6400000-0000-0000-0000-000000000003', 'player', 'pending', null),
  ('c6400000-0000-0000-0000-000000000001', 'b6400000-0000-0000-0000-000000000004', 'player', 'approved', null),
  ('c6400000-0000-0000-0000-000000000001', 'b6400000-0000-0000-0000-000000000005', 'player', 'attended', null),
  ('c6400000-0000-0000-0000-000000000001', 'b6400000-0000-0000-0000-000000000006', 'coach', 'pending', null);
insert into public.attendance (match_id, player_id, role)
values ('c6400000-0000-0000-0000-000000000001', 'b6400000-0000-0000-0000-000000000007', 'played');

create function pg_temp.st(n int) returns text language sql as $$
  select status || coalesce('/' || absence_reason, '') from public.match_signups
   where match_id = 'c6400000-0000-0000-0000-000000000001' and player_id = ('b6400000-0000-0000-0000-00000000000' || n)::uuid
$$;
create function pg_temp.pos(n int) returns bigint language sql as $$
  select count(*) from public.match_lineup_positions
   where match_id = 'c6400000-0000-0000-0000-000000000001' and player_id = ('b6400000-0000-0000-0000-00000000000' || n)::uuid
$$;
grant execute on all functions in schema pg_temp to authenticated;

select ok(not has_function_privilege('anon', 'public.set_my_attendance(uuid, boolean, text)', 'execute')
          and has_function_privilege('authenticated', 'public.set_my_attendance(uuid, boolean, text)', 'execute'),
  'permisos de set_my_attendance');

set local role authenticated;
-- WhatsApp (admin)
select set_config('request.jwt.claims', '{"sub":"a6400000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.apply_whatsapp_roster('c6400000-0000-0000-0000-000000000001',
  '[{"player_id":"b6400000-0000-0000-0000-000000000002","status":"approved"},
    {"player_id":"b6400000-0000-0000-0000-000000000003","status":"approved"},
    {"player_id":"b6400000-0000-0000-0000-000000000004","status":"noreply"},
    {"player_id":"b6400000-0000-0000-0000-000000000005","status":"absent"}]'), 2, 'WhatsApp: cuenta solo los cambios');
select is(pg_temp.st(2), 'approved', 'WhatsApp approved limpia el motivo de un approved existente');
select is(pg_temp.st(3), 'approved', 'WhatsApp approved pisa pending');
select is(pg_temp.st(4), 'approved', 'noreply no pisa approved');
select is(pg_temp.st(5), 'attended', 'attended intacto');

-- set_my_attendance
select set_config('request.jwt.claims', '{"sub":"a6400000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', false, 'lesion')$$, 'me borro con motivo');
select is(pg_temp.st(2), 'absent/lesion', 'queda ausente con motivo');
select lives_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', true)$$, 'vuelvo');
select is(pg_temp.st(2), 'approved', 'vuelve a approved sin motivo');
select lives_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', false)$$, 'me borro sin motivo');
select is(pg_temp.st(2), 'absent', 'ausente sin motivo');
select throws_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', false, 'siesta')$$,
  'P0001', 'motivo de ausencia no válido', 'motivo inválido');
select throws_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000002', true)$$,
  'P0001', 'El partido no admite asistencia (cancelado, terminado o pasado).', 'partido terminado');
select set_config('request.jwt.claims', '{"sub":"a6400000-0000-0000-0000-000000000008","role":"authenticated"}', true);
select throws_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', true)$$,
  '42501', 'sin permiso', 'no miembro');
select set_config('request.jwt.claims', '{"sub":"a6400000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select throws_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', true)$$,
  'P0001', 'ya estás en la alineación', 'ya en la alineación');
select set_config('request.jwt.claims', '{"sub":"a6400000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok($$select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', true)$$,
  'P0001', 'El DT lo confirma el admin.', 'DT no se auto-aprueba');

-- set_match_lineup: p3/p4 approved sin attendance, p7 played, p2 absent
select set_config('request.jwt.claims', '{"sub":"a6400000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_lineup('c6400000-0000-0000-0000-000000000001',
  '[{"player_id":"b6400000-0000-0000-0000-000000000003","x":10,"y":10},
    {"player_id":"b6400000-0000-0000-0000-000000000004","x":20,"y":20},
    {"player_id":"b6400000-0000-0000-0000-000000000007","x":30,"y":30}]')$$, 'inscritos confirmados sin attendance pueden ser titulares');
select is((select starter from public.attendance where match_id = 'c6400000-0000-0000-0000-000000000001'
            and player_id = 'b6400000-0000-0000-0000-000000000007'), true, 'starter en attendance');
select throws_ok($$select public.set_match_lineup('c6400000-0000-0000-0000-000000000001',
  '[{"player_id":"b6400000-0000-0000-0000-000000000002","x":10,"y":10}]')$$,
  'P0001', 'Solo pueden ser titulares los jugadores de la alineación.', 'inscrito ausente rechazado');
select throws_ok($$select public.set_match_lineup('c6400000-0000-0000-0000-000000000001',
  '[{"player_id":"b6400000-0000-0000-0000-000000000006","x":10,"y":10}]')$$,
  'P0001', 'Solo pueden ser titulares los jugadores de la alineación.', 'DT pendiente rechazado');

-- Limpieza de huérfanos
select set_config('request.jwt.claims', '{"sub":"a6400000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select public.set_my_attendance('c6400000-0000-0000-0000-000000000001', false);
select is(pg_temp.pos(3), 0::bigint, 'quien se borra pierde su posición');
select is(pg_temp.pos(4), 1::bigint, 'los demás la conservan');
reset role;
delete from public.match_signups where match_id = 'c6400000-0000-0000-0000-000000000001' and player_id = 'b6400000-0000-0000-0000-000000000004';
select is(pg_temp.pos(4), 0::bigint, 'borrar la inscripción borra su posición');
select is(pg_temp.pos(7), 1::bigint, 'jugador de attendance conserva su posición');

select * from finish();
rollback;
