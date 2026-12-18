begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

-- 0044: 🤷 «Sin respuesta» de WhatsApp = falta sin motivo. Año 2008, p1 admin, p7 DT de todos.
insert into auth.users (id, email)
select ('a8000000-0000-0000-0000-00000000000' || n)::uuid, 't8' || n || '@rajitapp.vercel.app' from generate_series(1, 8) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b8000000-0000-0000-0000-00000000000' || n)::uuid, ('a8000000-0000-0000-0000-00000000000' || n)::uuid,
       't8' || n, 'T8' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 8) n;
-- M1..M9 terminados; M10 ('...0a') sin terminar.
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against,
                            coach_player_id, voting_closes_at, created_by)
select ('c8000000-0000-0000-0000-0000000000' || lpad(to_hex(n), 2, '0'))::uuid, make_date(2008, 1, n), 'R' || n,
       true, n < 10, 1, 1, 'b8000000-0000-0000-0000-000000000007', now() - interval '1 day', 'b8000000-0000-0000-0000-000000000001'
  from generate_series(1, 10) n;
insert into public.attendance (match_id, player_id, role)
values ('c8000000-0000-0000-0000-000000000001', 'b8000000-0000-0000-0000-000000000002', 'played');
-- p3 aprobado, p4 asistió, p5 rechazado, p8 pendiente en M1; p6 sin fila.
insert into public.match_signups (match_id, player_id, signup_role, status)
values ('c8000000-0000-0000-0000-000000000001', 'b8000000-0000-0000-0000-000000000003', 'player', 'approved'),
       ('c8000000-0000-0000-0000-000000000001', 'b8000000-0000-0000-0000-000000000004', 'player', 'attended'),
       ('c8000000-0000-0000-0000-000000000001', 'b8000000-0000-0000-0000-000000000005', 'player', 'rejected'),
       ('c8000000-0000-0000-0000-000000000001', 'b8000000-0000-0000-0000-000000000008', 'player', 'pending');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.apply_whatsapp_roster('c8000000-0000-0000-0000-000000000001',
  '[{"player_id":"b8000000-0000-0000-0000-000000000006","status":"noreply"}]')$$, '42501', 'sin permiso', 'no admin no aplica sin respuesta');
select set_config('request.jwt.claims', '{"sub":"a8000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.apply_whatsapp_roster('c8000000-0000-0000-0000-000000000001',
  '[{"player_id":"b8000000-0000-0000-0000-000000000006","status":"noreply"},{"player_id":"b8000000-0000-0000-0000-000000000006","status":"absent"}]')$$,
  'P0001', 'jugador repetido', 'repetido falla también con sin respuesta');
select is(public.apply_whatsapp_roster('c8000000-0000-0000-0000-000000000001',
  ('[' || (select string_agg('{"player_id":"b8000000-0000-0000-0000-00000000000' || n || '","status":"noreply"}', ',')
             from generate_series(2, 8) n) || ']')::jsonb), 2, 'solo se aplican sin fila y rechazado');
select is((select status::text || coalesce(absence_reason::text, '-') from public.match_signups
            where match_id = 'c8000000-0000-0000-0000-000000000001' and player_id = 'b8000000-0000-0000-0000-000000000006'), 'absent-', 'sin fila → falta sin motivo');
select is((select status::text from public.match_signups where match_id = 'c8000000-0000-0000-0000-000000000001'
            and player_id = 'b8000000-0000-0000-0000-000000000005'), 'absent', 'rechazado → falta');
select is((select status::text from public.match_signups where match_id = 'c8000000-0000-0000-0000-000000000001'
            and player_id = 'b8000000-0000-0000-0000-000000000003'), 'approved', 'aprobado no cambia');
select is((select status::text from public.match_signups where match_id = 'c8000000-0000-0000-0000-000000000001'
            and player_id = 'b8000000-0000-0000-0000-000000000004'), 'attended', 'asistió no cambia');
select is((select status::text from public.match_signups where match_id = 'c8000000-0000-0000-0000-000000000001'
            and player_id = 'b8000000-0000-0000-0000-000000000008'), 'pending', 'pendiente no cambia');
select is((select count(*)::int from public.match_signups where match_id = 'c8000000-0000-0000-0000-000000000001'
            and player_id in ('b8000000-0000-0000-0000-000000000002', 'b8000000-0000-0000-0000-000000000007')), 0, 'alineación y DT se omiten');
-- Una falta con motivo explícito no se pisa con sin respuesta.
select is(public.apply_whatsapp_roster('c8000000-0000-0000-0000-000000000002',
  '[{"player_id":"b8000000-0000-0000-0000-000000000006","status":"absent","reason":"viaje"}]')
  + public.apply_whatsapp_roster('c8000000-0000-0000-0000-000000000002',
  '[{"player_id":"b8000000-0000-0000-0000-000000000006","status":"noreply"}]'), 1, 'falta con motivo se conserva');
-- p6 sin respuesta en M1..M10 (M2 era viaje): 8 terminadas sin motivo + M2 viaje → aún no.
select ok(sum(public.apply_whatsapp_roster(id, '[{"player_id":"b8000000-0000-0000-0000-000000000006","status":"noreply"}]')) >= 0, 'sin respuesta en toda la temporada')
  from public.matches where extract(year from played_on) = 2008;
reset role;
update public.match_signups set absence_reason = null where match_id = 'c8000000-0000-0000-0000-000000000002';
select ok(not (select ok from public.trophy_status('b8000000-0000-0000-0000-000000000006', 2008) where key = 'sinverguenza'),
  'el partido sin terminar no cuenta para El Sinvergüenza');
update public.matches set finished = true where id = 'c8000000-0000-0000-0000-00000000000a';
select ok((select ok from public.trophy_status('b8000000-0000-0000-0000-000000000006', 2008) where key = 'sinverguenza'),
  '10 sin respuesta en partidos terminados = El Sinvergüenza');

select * from finish();
rollback;
