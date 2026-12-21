begin;
create extension if not exists pgtap with schema extensions;
select plan(48);

-- Fixtures (año 2003, aislado): p1 admin; p1-p3 juegan M1 (3-0), p4 banquillo. M2 (10-0) y M3 (2004).
insert into auth.users (id, email)
select ('a4000000-0000-0000-0000-00000000000' || n)::uuid, 't4' || n || '@rajitapp.vercel.app'
  from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b4000000-0000-0000-0000-00000000000' || n)::uuid, ('a4000000-0000-0000-0000-00000000000' || n)::uuid,
       't4' || n, 'T4' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c4000000-0000-0000-0000-00000000000' || n)::uuid, case when n = 3 then date '2004-01-01' else make_date(2003, 1, n) end,
       'R' || n, true, true, (array[3, 10, 10])[n], 0, now() - interval '1 day', 'b4000000-0000-0000-0000-000000000001'
  from generate_series(1, 3) n;
-- 0046: un partido sin terminar mantiene abierta la edición de informes de los jugadores.
insert into public.matches (id, played_on, opponent, voting_closes_at, created_by)
values ('c4000000-0000-0000-0000-0000000000ff', date '2003-12-31', 'Abierta', now(), 'b4000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select ('c4000000-0000-0000-0000-00000000000' || m)::uuid, ('b4000000-0000-0000-0000-00000000000' || p)::uuid,
       case when p = 4 and m = 1 then 'injured_bench' else 'played' end::public.attendance_role
  from generate_series(1, 3) m, generate_series(1, 4) p;

-- Esquema private: sin acceso para ningún rol de la API.
select ok(not has_schema_privilege('anon', 'private', 'usage'), 'anon sin usage en private');
select ok(not has_schema_privilege('authenticated', 'private', 'usage'), 'authenticated sin usage en private');
select ok(not has_schema_privilege('service_role', 'private', 'usage'), 'service_role sin usage en private');
select ok(not has_table_privilege('anon', 'private.ten_counts', 'select,insert,update,delete'), 'anon sin permisos en ten_counts');
select ok(not has_table_privilege('authenticated', 'private.ten_counts', 'select,insert,update,delete'), 'authenticated sin permisos en ten_counts');
select ok(not has_table_privilege('service_role', 'private.ten_counts', 'select,insert,update,delete'), 'service_role sin permisos en ten_counts');
select is((select array_agg(distinct proname::text order by proname::text) from pg_proc where prosrc ilike '%ten_counts%'),
          array['submit_ballot', 'trophy_status'], 'solo submit_ballot y trophy_status usan ten_counts');
select is((select count(*)::int from pg_views where definition ilike '%ten_counts%')
        + (select count(*)::int from pg_matviews where definition ilike '%ten_counts%'), 0, 'ninguna vista usa ten_counts');
select ok(not has_function_privilege('anon', 'public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int)', 'execute'),
  'anon no ejecuta set_match_report');
select ok(not has_function_privilege('anon', 'public.grant_honorary(uuid, text, int, text)', 'execute'), 'anon no ejecuta grant_honorary');

-- Asistencias (como p2).
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a4000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 1, 0, false, 'b4000000-0000-0000-0000-000000000003')$$,
  'admin: p3 marca 1');
select throws_ok($$select * from private.ten_counts$$, '42501', null, 'admin no lee ten_counts');
select set_config('request.jwt.claims', '{"sub":"a4000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select * from private.ten_counts$$, '42501', null, 'miembro no lee ten_counts');
select throws_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b4000000-0000-0000-0000-000000000002","n":1}]')$$,
  'P0001', 'no puedes asistirte a ti mismo', 'asistente = goleador falla');
select throws_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b4000000-0000-0000-0000-000000000004","n":1}]')$$,
  'P0001', 'el goleador no jugó el partido', 'goleador que no jugó falla');
select lives_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b4000000-0000-0000-0000-000000000003","n":2}]')$$,
  '0055: más asistencias que goles del goleador se guarda (exceso pendiente)');
select lives_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b4000000-0000-0000-0000-000000000003","n":1}]')$$,
  'vuelve a 1 asistencia');
select lives_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b4000000-0000-0000-0000-000000000003","n":1}]')$$,
  'asistencia a p3');
select is((select assists from public.match_reports where match_id = 'c4000000-0000-0000-0000-000000000001' and player_id = 'b4000000-0000-0000-0000-000000000002'),
  1::smallint, 'assists = suma de n');
select throws_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, p_assists => 0)$$,
  'P0001', 'Indica a quién diste cada asistencia', 'p_assists antiguo distinto falla');
select set_config('request.jwt.claims', '{"sub":"a4000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, 'b4000000-0000-0000-0000-000000000003')$$,
  '0055: goleador que baja goles deja las asistencias pendientes');
select is((select counted::int from public.match_assists where match_id = 'c4000000-0000-0000-0000-000000000001'
            and scorer_id = 'b4000000-0000-0000-0000-000000000003'), 0, 'sin goles la asistencia queda pendiente');
select lives_ok($$select public.set_match_report('c4000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b4000000-0000-0000-0000-000000000002","n":3}]')$$,
  '0055: lo declarado puede superar el marcador; el tope se aplica a lo efectivo');
select throws_ok($$select public.grant_honorary('b4000000-0000-0000-0000-000000000002', 'goat', 2003, 'x')$$,
  'P0001', 'trofeo no honorífico', 'clave no honorífica falla');
select lives_ok($$select public.grant_honorary('b4000000-0000-0000-0000-000000000002', 'francesco', 2003, 'Pelearse')$$, 'admin concede Francesco');
select set_config('request.jwt.claims', '{"sub":"a4000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.grant_honorary('b4000000-0000-0000-0000-000000000002', 'francesco', 2003, 'x')$$,
  '42501', null, 'no admin no concede');
select is((select count(*)::int from public.honorary_trophies), 0, 'miembro ve 0 honoríficos');
select isnt((select unlocked_at from public.my_trophies(2003) where key = 'francesco'), null, 'Francesco aparece al jugador');
reset role;
delete from public.matches where id = 'c4000000-0000-0000-0000-0000000000ff'; -- 0046: la temporada vuelve a quedar cerrada.

select throws_ok($$delete from public.attendance where match_id = 'c4000000-0000-0000-0000-000000000001' and player_id = 'b4000000-0000-0000-0000-000000000003'$$,
  '23503', null, 'no se quita de la alineación a un goleador con asistencias recibidas');

-- Reglas de trofeos (trophy_status interna, como postgres). p1 da 5 a p2 en 2003 y 5 más en 2004.
insert into public.match_reports (match_id, player_id, goals) values
  ('c4000000-0000-0000-0000-000000000002', 'b4000000-0000-0000-0000-000000000002', 5),
  ('c4000000-0000-0000-0000-000000000002', 'b4000000-0000-0000-0000-000000000003', 5),
  ('c4000000-0000-0000-0000-000000000003', 'b4000000-0000-0000-0000-000000000002', 5);
insert into public.match_assists values
  ('c4000000-0000-0000-0000-000000000002', 'b4000000-0000-0000-0000-000000000001', 'b4000000-0000-0000-0000-000000000002', 5),
  ('c4000000-0000-0000-0000-000000000003', 'b4000000-0000-0000-0000-000000000001', 'b4000000-0000-0000-0000-000000000002', 5);
-- 0055: counted se deriva; los inserts directos lo recalculan.
update public.match_assists ma set counted = (select e.counted from public.effective_assists(ma.match_id) e
  where e.assister_id = ma.assister_id and e.scorer_id = ma.scorer_id);
update public.match_reports r set assists = (select sum(ma.counted) from public.match_assists ma
  where ma.match_id = r.match_id and ma.assister_id = r.player_id)
 where exists (select 1 from public.match_assists ma where ma.match_id = r.match_id and ma.assister_id = r.player_id);

insert into private.ten_counts values ('b4000000-0000-0000-0000-000000000001', 'b4000000-0000-0000-0000-000000000002', 3);
create temp table ts4 as
select p, t.key, t.ok from generate_series(1, 4) p,
  lateral public.trophy_status(('b4000000-0000-0000-0000-00000000000' || p)::uuid, 2003) t;
select ok((select ok from ts4 where p = 1 and key = 'mejor_amigo'), 'mejor amigo (5 al mismo en el año)');
select ok((select ok from ts4 where p = 1 and key = 'hermanos_otra_madre'), 'hermanos (10 al mismo, histórico)');
select ok((select ok from ts4 where p = 3 and key = 'juan_palomo') and not (select ok from ts4 where p = 2 and key = 'juan_palomo'),
  'juan palomo: 5 sin asistencia sí, 5 asistidos no');
select ok((select ok from ts4 where p = 1 and key = 'chupapollas') and not (select ok from ts4 where p = 2 and key = 'chupapollas'),
  'chupapollas para quien vota, no para quien recibe');
select ok(not (select ok from ts4 where p = 2 and key = 'impecable'), 'impecable no sin filas visibles (k<3)');

-- Impecable positivo: M2 (2003, cerrado) con 3 recibos y 3 notas a p3, una de 10 (k = 3).
insert into public.ballots (match_id, voter_id)
select 'c4000000-0000-0000-0000-000000000002', ('b4000000-0000-0000-0000-00000000000' || p)::uuid from unnest(array[1, 2, 4]) p;
insert into public.ratings (match_id, target_id, kind, score)
select 'c4000000-0000-0000-0000-000000000002', 'b4000000-0000-0000-0000-000000000003', 'player', s from unnest(array[10, 8, 7]) s;
select ok((select ok from public.trophy_status('b4000000-0000-0000-0000-000000000003', 2003) where key = 'impecable'),
  'impecable con un 10 en fila visible (k>=3)');

-- Columnas de ratings sin autor ni fecha.
select columns_are('public', 'ratings', array['id', 'match_id', 'target_id', 'kind', 'score', 'comment', 'pos_badge', 'neg_badge', 'badges', 'comment_key'],
  'ratings sin autor ni fecha');

-- anon tampoco lee ten_counts.
set local role anon;
select throws_ok($$select * from private.ten_counts$$, '42501', null, 'anon no lee ten_counts');
reset role;

-- Funcional: papeletas reales de p4 en M4..M7 (votación abierta, p1 juega y es DT).
insert into public.matches (id, played_on, opponent, published, kickoff, coach_player_id, voting_closes_at, created_by)
select ('c4000000-0000-0000-0000-00000000001' || n)::uuid, current_date - 2, 'V' || n, true, '10:00',
       'b4000000-0000-0000-0000-000000000001', now() + interval '1 day', 'b4000000-0000-0000-0000-000000000001'
  from generate_series(4, 7) n;
insert into public.attendance (match_id, player_id, role)
select ('c4000000-0000-0000-0000-00000000001' || n)::uuid, ('b4000000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(4, 7) n, generate_series(1, 4) p;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a4000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
-- M4: a p1 un 10 como jugador y otro como DT (cuenta 2); a p3 un 9 (no cuenta); a p2 un 10.
select lives_ok($$select public.submit_ballot('c4000000-0000-0000-0000-000000000014',
  '[{"target_id":"b4000000-0000-0000-0000-000000000001","kind":"player","score":10},
    {"target_id":"b4000000-0000-0000-0000-000000000001","kind":"coach","score":10},
    {"target_id":"b4000000-0000-0000-0000-000000000002","kind":"player","score":10},
    {"target_id":"b4000000-0000-0000-0000-000000000003","kind":"player","score":9}]',
  '{"mvp":"b4000000-0000-0000-0000-000000000001","dandy":"b4000000-0000-0000-0000-000000000002","vaya_dia":"b4000000-0000-0000-0000-000000000003"}')$$,
  'papeleta M4');
reset role;
select is((select n from private.ten_counts where voter_id = 'b4000000-0000-0000-0000-000000000004' and target_id = 'b4000000-0000-0000-0000-000000000001'),
  2::smallint, 'DT que juega: dos dieces en una papeleta suman 2');
select is((select count(*)::int from private.ten_counts where voter_id = 'b4000000-0000-0000-0000-000000000004'
             and target_id = 'b4000000-0000-0000-0000-000000000003'), 0, 'un 9 no cuenta');
select ok(not (select ok from public.trophy_status('b4000000-0000-0000-0000-000000000004', 2003) where key = 'chupapollas'),
  'chupapollas no con n = 2');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a4000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok(format($$select public.submit_ballot(%L,
  '[{"target_id":"b4000000-0000-0000-0000-000000000001","kind":"player","score":10},
    {"target_id":"b4000000-0000-0000-0000-000000000001","kind":"coach","score":5},
    {"target_id":"b4000000-0000-0000-0000-000000000002","kind":"player","score":6},
    {"target_id":"b4000000-0000-0000-0000-000000000003","kind":"player","score":6}]',
  '{"mvp":"b4000000-0000-0000-0000-000000000001","dandy":"b4000000-0000-0000-0000-000000000002","vaya_dia":"b4000000-0000-0000-0000-000000000003"}')$$,
  'c4000000-0000-0000-0000-00000000001' || n), 'papeleta M' || n) from generate_series(5, 7) n;
reset role;
select is((select n from private.ten_counts where voter_id = 'b4000000-0000-0000-0000-000000000004' and target_id = 'b4000000-0000-0000-0000-000000000001'),
  3::smallint, 'tras 4 papeletas n queda en 3');
select is((select n from private.ten_counts where voter_id = 'b4000000-0000-0000-0000-000000000004' and target_id = 'b4000000-0000-0000-0000-000000000002'),
  1::smallint, 'un solo 10 a p2');
select ok((select ok from public.trophy_status('b4000000-0000-0000-0000-000000000004', 2003) where key = 'chupapollas'),
  'chupapollas para quien vota (papeletas reales)');
select ok(not (select ok from public.trophy_status('b4000000-0000-0000-0000-000000000001', 2003) where key = 'chupapollas')
          or exists (select 1 from private.ten_counts where voter_id = 'b4000000-0000-0000-0000-000000000001' and n = 3),
  'chupapollas no para quien recibe');

select * from finish();
rollback;
