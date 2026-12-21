begin;
create extension if not exists pgtap with schema extensions;
select plan(35);

-- Fixtures (año 2001, aislado): p1 admin. Liga L1..L6 terminada y con votación cerrada.
-- 0076: la temporada es el calendario entero; se quitan los partidos de la semilla (rollback).
delete from public.matches;
insert into auth.users (id, email)
select ('a2000000-0000-0000-0000-00000000000' || n)::uuid, 'tr' || n || '@rajitapp.vercel.app'
  from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b2000000-0000-0000-0000-00000000000' || n)::uuid, ('a2000000-0000-0000-0000-00000000000' || n)::uuid,
       'tr' || n, 'TR' || n, case when n = 2 then '{POR}'::public.player_position[] else '{MC}'::public.player_position[] end, 'x/a.png', true, n = 1
  from generate_series(1, 5) n;
-- L1-L3: 1-0 con p5 de DT (3 victorias). L4 0-7, L5 0-1, L6 1-1 con p4 de DT.
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against,
                            coach_player_id, voting_closes_at, created_by)
select ('c2000000-0000-0000-0000-00000000000' || n)::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       (array[1, 1, 1, 0, 0, 1])[n], (array[0, 0, 0, 7, 1, 1])[n],
       case when n <= 3 then 'b2000000-0000-0000-0000-000000000005' else 'b2000000-0000-0000-0000-000000000004' end::uuid,
       now() - interval '1 day', 'b2000000-0000-0000-0000-000000000001'
  from generate_series(1, 6) n;
-- p1 juega todo; p2 juega L1-L5; p3 banquillo en L3 (racha cortada).
insert into public.attendance (match_id, player_id, role)
select ('c2000000-0000-0000-0000-00000000000' || n)::uuid, ('b2000000-0000-0000-0000-00000000000' || p)::uuid,
       case when p = 3 and n = 3 then 'injured_bench' else 'played' end::public.attendance_role
  from generate_series(1, 6) n, generate_series(1, 3) p
 where not (p = 2 and n = 6);
update public.attendance set goalkeeper = true
 where player_id = 'b2000000-0000-0000-0000-000000000001'
   and match_id in ('c2000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-000000000002',
                    'c2000000-0000-0000-0000-000000000003', 'c2000000-0000-0000-0000-000000000004');
insert into public.ballots
select ('c2000000-0000-0000-0000-00000000000' || n)::uuid, ('b2000000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 5) n, generate_series(1, 3) p;
-- p1: 3 notas de 9 por partido (L1-L5), 2 con mecha_corta (10 en total). p2: 3 notas de 8.
-- p3: solo 2 notas por partido (k < 3) con mecha_corta (10 en total, no visibles).
insert into public.ratings (match_id, target_id, kind, score, badges)
select ('c2000000-0000-0000-0000-00000000000' || n)::uuid, ('b2000000-0000-0000-0000-00000000000' || p)::uuid,
       'player', case p when 1 then 9 when 2 then 8 else 5 end,
       case when p <> 2 and i <= 2 then '{mecha_corta}'::text[] else '{}' end
  from generate_series(1, 5) n, generate_series(1, 3) p, generate_series(1, 3) i
 where not (p = 3 and i = 3);
-- MVP: L1 p1, L2 p2 (empate a 1, desempata la media: p1).
insert into public.award_votes (match_id, award, target_id)
select ('c2000000-0000-0000-0000-00000000000' || n)::uuid, 'mvp', ('b2000000-0000-0000-0000-00000000000' || n)::uuid
  from generate_series(1, 2) n, generate_series(1, 3);

-- Permisos y definición.
select ok(not has_function_privilege('anon', 'public.trophy_status(uuid, int)', 'execute'), 'anon no ejecuta trophy_status');
select ok(not has_function_privilege('authenticated', 'public.trophy_status(uuid, int)', 'execute'), 'authenticated no ejecuta trophy_status');
select ok(has_function_privilege('authenticated', 'public.my_trophies(int)', 'execute'), 'authenticated ejecuta my_trophies');
select ok(has_function_privilege('authenticated', 'public.season_closed(int)', 'execute'), 'authenticated ejecuta season_closed');
select ok(not has_function_privilege('anon', 'public.season_closed(int)', 'execute'), 'anon no ejecuta season_closed');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('trophy_status', 'season_closed', 'my_trophies', 'set_match_report')
            and p.prosecdef and p.proconfig @> array['search_path=""']), 4, 'security definer y search_path vacío');

-- Estado de trofeos (como postgres, con la sesión de p1 para is_member()).
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok
  from generate_series(1, 5) p(n),
       lateral public.trophy_status(('b2000000-0000-0000-0000-00000000000' || p.n)::uuid, 2001) t;
select ok((select ok from ts where n = 2 and key = 'constante'), 'constante: 5 de liga seguidos');
select ok(not (select ok from ts where n = 3 and key = 'constante'), 'constante: banquillo corta la racha');
select ok((select ok from ts where n = 5 and key = 'pep_guardiola'), 'Pep: 3 victorias como DT');
select ok(not (select ok from ts where n = 4 and key = 'juanma_miranda'), 'Juanma: el empate no cuenta');
select ok((select ok from ts where n = 1 and key = 'jirafa'), 'jirafa: 3 porterías a cero');
select ok((select ok from ts where n = 1 and key = 'nirafa'), 'ñirafa: encajar 6 o más');
select ok(not (select ok from ts where n = 2 and key = 'jirafa'), 'jirafa: no cuenta la posición POR del perfil sin marca de portero en el partido');
select ok(not (select ok from ts where n = 2 and key = 'nirafa'), 'ñirafa: no cuenta la posición POR del perfil sin marca de portero en el partido');
select ok((select ok from ts where n = 1 and key = 'rey_tangana'), 'rey de la tangana con 10 mecha corta visibles');
select ok(not (select ok from ts where n = 3 and key = 'rey_tangana'), 'rey de la tangana: k < 3 no cuenta');
select ok((select ok from ts where n = 1 and key = 'goat'), 'GOAT: mejor media');
select ok(not (select ok from ts where n = 2 and key = 'goat'), 'GOAT: solo el mejor');
select ok((select ok from ts where n = 1 and key = 'el_elegido') and not (select ok from ts where n = 2 and key = 'el_elegido'),
  'el elegido: empate de MVP resuelto por media');
select ok((select ok from ts where n = 1 and key = 'omnipresente'), 'omnipresente: más partidos jugados');
select ok((select ok from ts where n = 2 and key = 'tu_quien_eres'), '¿tú quién eres?: menos partidos jugados');
drop table ts;

update public.matches set goals_against = 2 where id = 'c2000000-0000-0000-0000-000000000006';
select ok((select ok from public.trophy_status('b2000000-0000-0000-0000-000000000004', 2001) where key = 'juanma_miranda'),
  'Juanma: 3 derrotas como DT');

-- Temporada abierta: un partido sin terminar en 2001.
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by) values
  ('c2000000-0000-0000-0000-000000000009', '2001-12-30', 'Pendiente', true, now() - interval '1 day',
   'b2000000-0000-0000-0000-000000000001');
select ok(not public.season_closed(2001), 'season_closed falso con partido sin terminar');
select ok(not (select ok from public.trophy_status('b2000000-0000-0000-0000-000000000001', 2001) where key = 'goat'),
  'GOAT no se concede con la temporada abierta');
delete from public.matches where id = 'c2000000-0000-0000-0000-000000000009';
select ok(public.season_closed(2001), 'season_closed verdadero');

-- 2002: todos juegan lo mismo => nadie es "¿Tú quién eres?".
insert into public.matches (id, played_on, opponent, published, finished, voting_closes_at, created_by) values
  ('c2000000-0000-0000-0000-00000000000a', '2002-01-01', 'Igual', true, true, now() - interval '1 day',
   'b2000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c2000000-0000-0000-0000-00000000000a', 'b2000000-0000-0000-0000-000000000001', 'played'),
  ('c2000000-0000-0000-0000-00000000000a', 'b2000000-0000-0000-0000-000000000002', 'played');
select ok(not (select ok from public.trophy_status('b2000000-0000-0000-0000-000000000001', 2002) where key = 'tu_quien_eres'),
  '¿tú quién eres? no se da si todos juegan lo mismo');

-- Votación reabierta en L1: p1 baja a 8 mecha corta visibles.
update public.matches set voting_closes_at = now() + interval '1 day' where id = 'c2000000-0000-0000-0000-000000000001';
select ok(not (select ok from public.trophy_status('b2000000-0000-0000-0000-000000000001', 2001) where key = 'rey_tangana'),
  'rey de la tangana no cuenta votación abierta');

-- Informes: asistencias y motivo de roja.
select throws_ok($$
  insert into public.match_reports (match_id, player_id, red_card, red_reason) values
  ('c2000000-0000-0000-0000-000000000004', 'b2000000-0000-0000-0000-000000000001', false, 'hablar')$$,
  '23514', null, 'motivo de roja sin roja falla');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c2000000-0000-0000-0000-000000000001', 0, 0, false, null, 0, 2)$$,
  'P0001', 'Indica a quién diste cada asistencia', 'asistencias antiguas sin destinatario fallan (0029)');
select lives_ok($$select public.set_match_report(p_match => 'c2000000-0000-0000-0000-000000000001', p_goals => 1,
  p_yellow => 0, p_red => false, p_own_goals => 0)$$, 'llamada con argumentos con nombre antiguos');
select lives_ok($$select public.set_match_report('c2000000-0000-0000-0000-000000000002', 0, 0, true, null, 0, 0, 'hablar')$$,
  'roja por hablar');
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'bocas'), null, 'bocas concedido');
select lives_ok($$select public.set_match_report('c2000000-0000-0000-0000-000000000002', 0, 0, false, null, 0, 0, 'hablar')$$,
  'corrige la roja');
select is((select unlocked_at from public.my_trophies(2001) where key = 'bocas'), null, 'bocas se revoca al corregir');

select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c2000000-0000-0000-0000-000000000003', 0, 0, false, null, 0, 1)$$,
  'P0001', 'Indica a quién diste cada asistencia', 'asistencias antiguas sin destinatario fallan (no jugado)');

select * from finish();
rollback;
