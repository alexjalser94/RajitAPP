begin;
create extension if not exists pgtap with schema extensions;
select plan(45);

-- Fixtures (año 2002, aislado): p1 admin. M1..M10 terminados con votación cerrada.
insert into auth.users (id, email)
select ('a3000000-0000-0000-0000-00000000000' || n)::uuid, 't3' || n || '@rajitapp.vercel.app'
  from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b3000000-0000-0000-0000-00000000000' || n)::uuid, ('a3000000-0000-0000-0000-00000000000' || n)::uuid,
       't3' || n, 'T3' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 7) n;
-- M1..M9 y M10 ('...0a'); M2 y M3 con p1 de DT.
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against,
                            coach_player_id, voting_closes_at, created_by)
select ('c3000000-0000-0000-0000-0000000000' || lpad(to_hex(n), 2, '0'))::uuid, make_date(2002, 1, n), 'R' || n,
       true, true, 3, case when n = 1 then 2 else 5 end,
       case when n in (2, 3) then 'b3000000-0000-0000-0000-000000000001'::uuid end,
       now() - interval '1 day', 'b3000000-0000-0000-0000-000000000001'
  from generate_series(1, 10) n;
-- 0046: un partido sin terminar mantiene abierta la edición de informes de los jugadores.
insert into public.matches (id, played_on, opponent, voting_closes_at, created_by)
values ('c3000000-0000-0000-0000-0000000000ff', date '2002-12-31', 'Abierta', now(), 'b3000000-0000-0000-0000-000000000001');
-- p1, p2 (portero), p4 (titular) juegan todo; p3 banquillo en M1.
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select ('c3000000-0000-0000-0000-0000000000' || lpad(to_hex(n), 2, '0'))::uuid, ('b3000000-0000-0000-0000-00000000000' || p)::uuid,
       'played', p = 4, p = 2
  from generate_series(1, 10) n, unnest(array[1, 2, 4]) p;
insert into public.attendance (match_id, player_id, role)
values ('c3000000-0000-0000-0000-000000000001', 'b3000000-0000-0000-0000-000000000003', 'injured_bench');
-- Recibos: M1..M3 de p1, p2, p4.
insert into public.ballots
select ('c3000000-0000-0000-0000-00000000000' || n)::uuid, ('b3000000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 3) n, unnest(array[1, 2, 4]) p;

-- Permisos.
select ok(not has_function_privilege('anon', 'public.apply_whatsapp_roster(uuid, jsonb, jsonb)', 'execute'), 'anon no ejecuta apply_whatsapp_roster');
select ok(has_function_privilege('authenticated', 'public.apply_whatsapp_roster(uuid, jsonb, jsonb)', 'execute'), 'authenticated ejecuta apply_whatsapp_roster');
select ok(not has_function_privilege('anon', 'public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int)', 'execute'), 'anon no ejecuta set_match_report');
select ok(not has_function_privilege('authenticated', 'public.trophy_status(uuid, int)', 'execute'), 'trophy_status sin grant');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('apply_whatsapp_roster', 'set_match_report', 'trophy_status', 'attendance_frozen')
            and p.prosecdef and p.proconfig @> array['search_path=""']), 4, 'security definer y search_path vacío');
select cmp_ok((select count(*)::int from public.trophies), '>=', 339, 'catálogo de trofeos');

-- 0025: con recibos solo cambian titular/portero.
select lives_ok($$update public.attendance set starter = true, goalkeeper = true
  where match_id = 'c3000000-0000-0000-0000-000000000001' and player_id = 'b3000000-0000-0000-0000-000000000001'$$, 'con votos se cambia titular/portero');
select throws_ok($$update public.attendance set role = 'injured_bench'
  where match_id = 'c3000000-0000-0000-0000-000000000001' and player_id = 'b3000000-0000-0000-0000-000000000001'$$,
  'P0001', 'alineación cerrada: ya hay votos', 'con votos no cambia el rol');
select throws_ok($$insert into public.attendance (match_id, player_id, role)
  values ('c3000000-0000-0000-0000-000000000001', 'b3000000-0000-0000-0000-000000000005', 'played')$$,
  'P0001', 'alineación cerrada: ya hay votos', 'con votos no se inserta');
select throws_ok($$delete from public.attendance
  where match_id = 'c3000000-0000-0000-0000-000000000001' and player_id = 'b3000000-0000-0000-0000-000000000004'$$,
  'P0001', 'alineación cerrada: ya hay votos', 'con votos no se borra');
update public.attendance set starter = true
  where match_id = 'c3000000-0000-0000-0000-000000000001' and player_id = 'b3000000-0000-0000-0000-000000000003';
select is((select starter from public.attendance
  where match_id = 'c3000000-0000-0000-0000-000000000001' and player_id = 'b3000000-0000-0000-0000-000000000003'),
  false, 'titular en banquillo se limpia solo');
update public.attendance set starter = false, goalkeeper = false
 where match_id = 'c3000000-0000-0000-0000-000000000001' and player_id = 'b3000000-0000-0000-0000-000000000001';

-- 0026: set_match_report en M1 (3-2).
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c3000000-0000-0000-0000-000000000001', 1, 0, false, null, 0, 0, null,
  0, 0, 1, 0, 1, 0, 0)$$, 'P0001', 'Los goles de penalti, falta y chilena superan tus goles.', 'goles < penalti+falta+chilena falla');
select throws_ok($$select public.set_match_report('c3000000-0000-0000-0000-000000000001', 0, 0, false, null, 0, 0, null,
  0, 0, 0, 0, 0, 0, 1)$$, 'P0001', 'solo el portero anota goles encajados', 'encajados sin ser portero falla');
select lives_ok($$select public.set_match_report(p_match => 'c3000000-0000-0000-0000-000000000001', p_goals => 1, p_yellow => 0,
  p_red => false, p_player => null, p_own_goals => 0, p_assists => 0, p_red_reason => null)$$, 'llamada antigua de 8 args con nombre');
select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c3000000-0000-0000-0000-000000000001', 0, 0, false, null, 0, 0, null,
  0, 0, 0, 0, 0, 0, 3)$$, 'P0001', 'Los goles encajados superan los goles en contra (2).', 'encajados > goles en contra falla');
select lives_ok($$select public.set_match_report('c3000000-0000-0000-0000-000000000001', 0, 0, false, null, 0, 0, null,
  1, 0, 0, 0, 0, 0, 2)$$, 'portero con encajados dentro del tope');
select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c3000000-0000-0000-0000-000000000001', 0, 0, false, null, 0, 0, null,
  1, 0, 0, 0, 0, 0, 0)$$, 'P0001', 'solo quien jugó anota penaltis, faltas, chilenas o encajados', 'extras sin haber jugado fallan');

-- 0027: apply_whatsapp_roster y alias.
select throws_ok($$select public.apply_whatsapp_roster('c3000000-0000-0000-0000-000000000001', '[]')$$,
  '42501', 'sin permiso', 'no admin no aplica');
select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.apply_whatsapp_roster('c3000000-0000-0000-0000-000000000001',
  '[{"player_id":"b3000000-0000-0000-0000-000000000005","status":"absent","reason":"playa"}]')$$,
  'P0001', 'motivo de ausencia no válido', 'motivo inválido falla');
select throws_ok($$select public.apply_whatsapp_roster('c3000000-0000-0000-0000-000000000001',
  '[{"player_id":"b3000000-0000-0000-0000-000000000005","status":"absent"},{"player_id":"b3000000-0000-0000-0000-000000000005","status":"approved"}]')$$,
  'P0001', 'jugador repetido', 'jugador repetido falla');
select is(public.apply_whatsapp_roster('c3000000-0000-0000-0000-000000000001',
  '[{"player_id":"b3000000-0000-0000-0000-000000000004","status":"absent","reason":"viaje"},
    {"player_id":"b3000000-0000-0000-0000-000000000005","status":"absent","reason":"viaje"},
    {"player_id":"b3000000-0000-0000-0000-000000000006","status":"approved"}]',
  '[{"alias":"chipi","player":"b3000000-0000-0000-0000-000000000005"}]'), 2, 'quien está en la alineación se omite');
select is((select count(*)::int from public.match_signups where match_id = 'c3000000-0000-0000-0000-000000000001'
            and player_id = 'b3000000-0000-0000-0000-000000000004'), 0, 'sin inscripción para el que jugó');
select lives_ok($$select public.apply_whatsapp_roster('c3000000-0000-0000-0000-000000000001', '[]',
  '[{"alias":"chipi","player":"b3000000-0000-0000-0000-000000000006"}]')$$, 'reasignar alias');
select is((select player_id from public.player_aliases where alias = 'chipi'), 'b3000000-0000-0000-0000-000000000006'::uuid, 'alias reasignado');
select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select count(*)::int from public.player_aliases), 0, 'un miembro no ve player_aliases');
select is((select absence_reason from public.match_signups where match_id = 'c3000000-0000-0000-0000-000000000001'),
  'viaje', 'el propio jugador ve su motivo');
select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is((select count(*)::int from public.match_signups where player_id = 'b3000000-0000-0000-0000-000000000005'), 0,
  'otro miembro no ve el motivo ajeno');
reset role;
delete from public.matches where id = 'c3000000-0000-0000-0000-0000000000ff'; -- 0046: la temporada vuelve a quedar cerrada.

-- 0028: datos de trofeos (como postgres).
-- p4: 3 penaltis marcados (M2-M4), 2 provocados, 1 cometido. p2 (portero): 15 encajados, 1 gol.
insert into public.match_reports (match_id, player_id, goals, pen_scored, pen_won, pen_committed)
select ('c3000000-0000-0000-0000-00000000000' || n)::uuid, 'b3000000-0000-0000-0000-000000000004', 1,
       1, case when n <= 3 then 1 else 0 end, case when n = 2 then 1 else 0 end
  from generate_series(2, 4) n;
insert into public.match_reports (match_id, player_id, goals, goals_conceded)
select ('c3000000-0000-0000-0000-0000000000' || lpad(to_hex(n), 2, '0'))::uuid, 'b3000000-0000-0000-0000-000000000002',
       case when n = 2 then 1 else 0 end, case when n <= 7 then 2 else 0 end
  from generate_series(2, 10) n;
update public.match_reports set goals_conceded = 1
 where player_id = 'b3000000-0000-0000-0000-000000000002' and match_id = 'c3000000-0000-0000-0000-000000000008';
-- Ausencias: p5 10 sin motivo; p6 5 lesión + 4 viaje; p7 9 sin motivo.
insert into public.match_signups (match_id, player_id, status, absence_reason)
select ('c3000000-0000-0000-0000-0000000000' || lpad(to_hex(n), 2, '0'))::uuid, ('b3000000-0000-0000-0000-00000000000' || p)::uuid,
       'absent', case when p = 6 then (case when n <= 5 then 'lesion' when n <= 9 then 'viaje' end) end
  from generate_series(1, 10) n, generate_series(5, 7) p
 where not (p = 7 and n = 10) and not (p = 6 and n = 10)
on conflict (match_id, player_id) do update set status = 'absent', absence_reason = excluded.absence_reason;
update public.match_signups set absence_reason = null where player_id = 'b3000000-0000-0000-0000-000000000005';
-- Notas negativas: p1 3 por partido en M2-M3 (visibles, 6); p4 2 por partido en M1-M3 (k < 3, 6).
insert into public.ratings (match_id, target_id, kind, score)
select ('c3000000-0000-0000-0000-00000000000' || n)::uuid, 'b3000000-0000-0000-0000-000000000001', 'player', -1
  from generate_series(2, 3) n, generate_series(1, 3);
insert into public.ratings (match_id, target_id, kind, score)
select ('c3000000-0000-0000-0000-00000000000' || n)::uuid, 'b3000000-0000-0000-0000-000000000004', 'player', -1
  from generate_series(1, 3) n, generate_series(1, 2);

select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 7) p(n),
  lateral public.trophy_status(('b3000000-0000-0000-0000-00000000000' || p.n)::uuid, 2002) t;
select ok((select ok from ts where n = 4 and key = 'triple_20'), 'triple_20: 3 penaltis marcados');
select ok((select ok from ts where n = 4 and key = 'nueve_mm'), 'nueve_mm: 1 penalti marcado');
select ok((select ok from ts where n = 4 and key = 'salmonete') is false, 'salmonete: 2 provocados no bastan');
select ok((select ok from ts where n = 4 and key = 'torpe'), 'torpe: 1 penalti cometido');
select ok((select ok from ts where n = 4 and key = 'metepatas') is false, 'metepatas: 1 cometido no basta');
select ok((select ok from ts where n = 2 and key = 't_rex'), 't_rex: 15 encajados');
select ok((select ok from ts where n = 2 and key = 'estatua') is false, 'estatua: 15 encajados no bastan');
select ok((select ok from ts where n = 2 and key = 'rogerio_ceni'), 'rogerio_ceni: gol de portero');
select ok((select ok from ts where n = 4 and key = 'amigos_bronco'), 'amigos_bronco: titular 2 veces con el mismo DT');
select ok((select ok from ts where n = 2 and key = 'amigos_bronco') is false, 'amigos_bronco: sin ser titular no');
select ok((select ok from ts where n = 5 and key = 'sinverguenza'), 'sinverguenza: 10 ausencias sin motivo');
select ok((select ok from ts where n = 7 and key = 'sinverguenza') is false, 'sinverguenza: 9 no bastan');
select ok((select ok from ts where n = 6 and key = 'el_pupas'), 'el_pupas: 5 lesiones');
select ok((select ok from ts where n = 6 and key = 'willy_fog') is false, 'willy_fog: 4 viajes no bastan');
select ok((select ok from ts where n = 1 and key = 'puchimbol'), 'puchimbol: 6 notas negativas visibles');
select ok((select ok from ts where n = 4 and key = 'puchimbol') is false, 'puchimbol: con k < 3 no cuenta');

-- Revocación: p4 pierde triple_20 al corregir sus penaltis.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a3000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select ok((select unlocked_at is not null from public.my_trophies(2002) where key = 'triple_20'), 'triple_20 concedido');
reset role;
update public.match_reports set pen_scored = 0 where player_id = 'b3000000-0000-0000-0000-000000000004';
set local role authenticated;
select ok((select unlocked_at is null from public.my_trophies(2002) where key = 'triple_20'), 'triple_20 retirado al poner pen_scored = 0');
reset role;

select * from finish();
rollback;
