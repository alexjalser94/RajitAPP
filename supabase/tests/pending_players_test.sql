begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

-- 0060: perfiles pendientes. a1 admin completo, a2 completo, a3/a4 recién registrados (incompletos), a5 incompleto con actividad.
insert into auth.users (id, email)
select ('a6000000-0000-0000-0000-00000000000' || n)::uuid, 'pp' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b6000000-0000-0000-0000-00000000000' || n)::uuid, ('a6000000-0000-0000-0000-00000000000' || n)::uuid,
       'pp' || n, 'PP' || n, case when n <= 2 then '{MC}' else '{}' end::public.player_position[],
       case when n <= 2 then 'x/a.png' end, n <= 2, n in (1, 4)
  from generate_series(1, 5) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('c6000000-0000-0000-0000-000000000001', '2009-01-01', 'R', true, true, 1, 0, now() - interval '1 day', 'b6000000-0000-0000-0000-000000000001');
insert into public.match_signups (match_id, player_id, signup_role, status)
values ('c6000000-0000-0000-0000-000000000001', 'b6000000-0000-0000-0000-000000000005', 'player', 'approved');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.apply_whatsapp_roster('c6000000-0000-0000-0000-000000000001', '[{"create_name":"Pepón","status":"approved"}]')$$,
  '42501', 'sin permiso', 'no admin no importa');

select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.apply_whatsapp_roster('c6000000-0000-0000-0000-000000000001',
  '[{"create_name":" Pepón ","status":"approved"},{"create_name":"Rulo","status":"absent","reason":"viaje"}]',
  '[{"alias":"pepon whatsapp","create_name":"pepon"}]'), 2, 'importa dos motes nuevos');
select throws_ok($$select public.apply_whatsapp_roster('c6000000-0000-0000-0000-000000000001', '[{"create_name":"","status":"approved"}]')$$,
  'P0001', 'mote no válido (1-40 caracteres)', 'mote vacío falla');
select is(public.apply_whatsapp_roster('c6000000-0000-0000-0000-000000000001', '[{"create_name":"PEPON","status":"approved"}]'), 0, 'reimportar no cambia nada');
reset role;
select is((select count(*)::int from public.players where pending), 2, 'reutiliza el pendiente por mote normalizado');
select is((select display_name || (username ~ '^pend_[0-9a-f]{10}$')::text from public.players where pending and display_name = 'Pepón'), 'Pepóntrue', 'mote recortado y username sintético');
select is((select p.display_name from public.player_aliases a join public.players p on p.id = a.player_id where a.alias = 'pepon whatsapp'), 'Pepón', 'alias ligado al pendiente');
select is((select absence_reason from public.match_signups s join public.players p on p.id = s.player_id where p.display_name = 'Rulo'), 'viaje', 'ausencia del pendiente');
insert into public.attendance (match_id, player_id, role)
select 'c6000000-0000-0000-0000-000000000001', id, 'played' from public.players where display_name = 'Pepón';

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select array_agg(display_name order by display_name) from public.pending_players()), '{Pepón,Rulo}', 'perfil incompleto ve pendientes');
select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.pending_players()), 0, 'perfil completado no ve pendientes');
select throws_ok($$select public.claim_pending_player((select id from public.players where display_name = 'Rulo'))$$,
  '42501', 'sin permiso', 'perfil completado no reclama');
reset role;
select ok(not has_function_privilege('anon', 'public.pending_players()', 'execute'), 'anon no ve pendientes');
select ok(not has_function_privilege('anon', 'public.claim_pending_player(uuid)', 'execute'), 'anon no reclama');

-- Claim feliz: a4 (admin por invitación) reclama Pepón.
create temp table pep as select id from public.players where display_name = 'Pepón';
grant select on pep to authenticated;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.claim_pending_player((select id from pep)), (select id from pep), 'claim devuelve el pendiente');
select is(public.me(), (select id from pep), 'me() pasa a ser el pendiente');
reset role;
select is((select username || display_name || is_admin::text || pending::text || profile_completed::text from public.players where id = (select id from pep)),
  'pp4Pepóntruefalsefalse', 'usuario y admin transferidos, se conserva el mote de la convocatoria');
select ok(not exists (select 1 from public.players where id = 'b6000000-0000-0000-0000-000000000004'), 'fila nueva borrada');
select ok(exists (select 1 from public.attendance a join pep on pep.id = a.player_id), 'historial conservado');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.claim_pending_player((select id from pep))$$, 'P0001', 'Ese perfil ya no está disponible.', 'pendiente ya reclamado falla');
select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$select public.claim_pending_player((select id from public.pending_players() limit 1))$$, 'P0001', 'Tu perfil ya tiene actividad.', 'perfil con actividad falla');
reset role;
-- Pendiente no es miembro: sin cuenta, me()/is_member() no lo devuelven; y dos cuentas no pueden ser el mismo jugador.
select ok((select user_id is null and not public.is_member() from public.players where display_name = 'Rulo'), 'pendiente sin cuenta no es miembro');
select throws_ok($$update public.players set user_id = 'a6000000-0000-0000-0000-000000000003' where id = (select id from pep)$$, '23505', null, 'unique(user_id) impide doble claim');

select * from finish();
rollback;
