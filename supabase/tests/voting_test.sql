begin;
set local time zone 'UTC';
create extension if not exists pgtap with schema extensions;
select plan(244);

-- Fixtures (como postgres). uN = auth user, pN = jugador.
insert into auth.users (id, email)
select ('a0000000-0000-0000-0000-00000000000' || n)::uuid, 'user' || n || '@rajitapp.vercel.app'
  from generate_series(1, 8) n;

insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b0000000-0000-0000-0000-00000000000' || n)::uuid, ('a0000000-0000-0000-0000-00000000000' || n)::uuid,
       'user' || n, 'U' || n, case when n in (6, 8) then '{}' else '{MC}' end::public.player_position[],
       case when n in (6, 8) then null else 'a0000000-0000-0000-0000-00000000000' || n || '/a.png' end,
       n not in (6, 8)
  from generate_series(1, 8) n;

insert into public.matches (id, played_on, opponent, coach_player_id, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-000000000001', current_date, 'Rival', 'b0000000-0000-0000-0000-000000000005', true, now() + interval '1 day', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000002', current_date, 'Rival2', null, true, now() - interval '1 day', 'b0000000-0000-0000-0000-000000000001');
update public.matches set kickoff = '00:00' where id = 'c0000000-0000-0000-0000-000000000001';

-- M1: jugaron p1,p2,p3,p6 (p6 sin perfil completo); p4 lesionado en banquillo; DT p5; p7 no asistio.
insert into public.attendance (match_id, player_id, role) values
  ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'played'),
  ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000002', 'played'),
  ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000003', 'played'),
  ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000006', 'played'),
  ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000004', 'injured_bench');

-- u9/u10: cuentas sin jugador (canje de invitacion). Avatar de u1 en storage.
insert into auth.users (id, email) values
  ('a0000000-0000-0000-0000-000000000009', 'user9@rajitapp.vercel.app'),
  ('a0000000-0000-0000-0000-000000000010', 'user10@rajitapp.vercel.app');
insert into public.invites (code, player_id, expires_at) values
  ('VALIDCODE1', null, now() + interval '1 day'),
  ('EXPIREDCODE1', null, now() - interval '1 second');
insert into storage.objects (bucket_id, name) values
  ('avatars', 'a0000000-0000-0000-0000-000000000001/a.png');

-- M3: pasado, no publicado, con asistencia de p1 (0011: los proximos sin publicar si son visibles).
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-000000000003', current_date - 1, 'Secreto', false, now() + interval '1 day', 'b0000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001', 'played');

-- M2: cerrado con solo 2 recibos.
insert into public.ballots values
  ('c0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000002');
insert into public.ratings (match_id, target_id, kind, score) values
  ('c0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000003', 'player', 8);

set local role authenticated;

-- p7: no asistio
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7}]', '{}')$$,
  'P0001', 'no asististe al partido', 'no asistente no vota');

-- p1: voto valido y doble voto
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7,"pos_badge":"mago","comment":"crack"},
      {"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":5.5,"neg_badge":"coladero"},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":6},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":8}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'voto valido aceptado');
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":5},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":6},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":8}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  '23505', 'ya votaste', 'doble voto falla');

-- p4: lesionado vota
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":8},
      {"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":6},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000001","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'injured_bench puede votar');

-- p2: puntuar al lesionado / autopuntuarse
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'P0001', 'debes puntuar una vez a cada jugador que jugo, sin incluirte', 'lesionado no es puntuable');
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":10},
      {"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'P0001', 'debes puntuar una vez a cada jugador que jugo, sin incluirte', 'no autopuntuacion');

-- p3: nota 7.3, insignia de tipo erroneo, luego 7.5 valido
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7.3},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'P0001', 'nota invalida: -2 a 10 en pasos de 0.5', 'score 7.3 rechazado');
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":-2.5},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'P0001', 'nota invalida: -2 a 10 en pasos de 0.5', 'score -2.5 rechazado');
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":10.5},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'P0001', 'nota invalida: -2 a 10 en pasos de 0.5', 'score 10.5 rechazado');
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":11},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'P0001', 'nota invalida: -2 a 10 en pasos de 0.5', 'score 11 rechazado');
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7,"pos_badge":"escopeta"},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'P0001', 'pos_badge debe ser positiva', 'insignia de tipo erroneo rechazada');
select lives_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7.5,"comment":"bien"},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000006","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000006"}')$$,
  'score 7.5 aceptado');

-- p6: jugo pero sin perfil completo
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},
      {"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000003"}')$$,
  '42501', 'no eres miembro con perfil completo', 'sin profile_completed no vota');

-- Privilegios directos (p1)
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok('select * from public.ratings', '42501', null, 'authenticated sin select en ratings');
select throws_ok('select * from public.award_votes', '42501', null, 'authenticated sin select en award_votes');
select throws_ok($$update public.players set is_admin = true where username = 'user1'$$, '42501', null,
  'update de is_admin denegado');

-- Resultados: abierto con 3 recibos => vacio
select is((select count(*) from public.match_results('c0000000-0000-0000-0000-000000000001')), 0::bigint,
  'resultados vacios antes del cierre');
select is((select count(*) from public.match_comments('c0000000-0000-0000-0000-000000000001')), 0::bigint,
  'comentarios vacios antes del cierre');

reset role;
update public.matches set voting_closes_at = now() where id = 'c0000000-0000-0000-0000-000000000001';
set local role authenticated;
select ok((select count(*) from public.match_results('c0000000-0000-0000-0000-000000000001')) > 0,
  'resultados visibles tras cierre con 3 recibos');
select is((select count(*) from public.match_results('c0000000-0000-0000-0000-000000000002')), 0::bigint,
  'resultados vacios con < 3 recibos');

-- Umbral k=3 por objetivo en M1 (recibos p1,p4,p3): p2 y p6 tienen 3 ratings; p1 y p3 tienen 2.
select is((select count(*) from public.match_results('c0000000-0000-0000-0000-000000000001')
            where target_id = 'b0000000-0000-0000-0000-000000000003'), 0::bigint,
  'objetivo con < 3 ratings suprimido en resultados');
select is((select count(*) from public.match_results('c0000000-0000-0000-0000-000000000001')
            where target_id = 'b0000000-0000-0000-0000-000000000002'), 1::bigint,
  'objetivo con 3 ratings visible en resultados');
select is((select count(*) from public.match_comments('c0000000-0000-0000-0000-000000000001')
            where comment = 'bien'), 0::bigint,
  'comentario a objetivo con < 3 ratings suprimido');
select is((select count(*) from public.match_comments('c0000000-0000-0000-0000-000000000001')
            where comment = 'crack'), 1::bigint,
  'comentario a objetivo con 3 ratings visible');

-- 0016: player_feedback (p1 miembro). p2 tiene 3 ratings en M1; p1 solo 2.
select is((public.player_feedback('b0000000-0000-0000-0000-000000000002')->>'n_ratings')::int, 3,
  'feedback: agregados con >= 3 ratings');
select ok(public.player_feedback('b0000000-0000-0000-0000-000000000002')->'comments' ? 'crack',
  'feedback: comentario visible con >= 3 ratings');
select ok(jsonb_set(public.player_feedback('b0000000-0000-0000-0000-000000000002'), '{comment_items}',
            (select coalesce(jsonb_agg(i - 'key'), '[]') from jsonb_array_elements(
               public.player_feedback('b0000000-0000-0000-0000-000000000002')->'comment_items') i))::text
          !~ '[0-9a-f]{8}-[0-9a-f]{4}-',
  'feedback: sin ids (salvo comment_items[].key)');
create temp table fb_keys as
select (i->>'key')::uuid k from jsonb_array_elements(public.player_feedback('b0000000-0000-0000-0000-000000000002')->'comment_items') i;
select is(public.player_feedback('b0000000-0000-0000-0000-000000000001'),
  '{"n_matches":0,"n_ratings":0,"avg_score":null,"n_comments":0,"top_positive":[],"top_negative":[],"badges":[],"comments":[],"comment_items":[]}'::jsonb,
  'feedback: vacio con < 3 ratings');
reset role;
select ok((select count(*) from fb_keys) > 0 and not exists (select 1 from fb_keys join public.ratings r on r.id = fb_keys.k),
  'feedback: las keys no son ratings.id');
insert into public.ratings (match_id, target_id, kind, score, comment)
select 'c0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000002', 'player', 5, 'oculto'
  from generate_series(1, 3);
set local role authenticated;
select ok(not (public.player_feedback('b0000000-0000-0000-0000-000000000002')->'comments' ? 'oculto'),
  'feedback: partido no visible no aparece');
reset role;
delete from public.ratings where comment = 'oculto';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok($$select public.player_feedback('b0000000-0000-0000-0000-000000000002')$$,
  '42501', 'sin permiso', 'feedback: no miembro no la ejecuta');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Funciones internas: authenticated no las ejecuta.
select throws_ok($$select public.results_visible('c0000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'authenticated no ejecuta results_visible');
select throws_ok($$select public.check_avatar('x/a.png')$$, '42501', null,
  'authenticated no ejecuta check_avatar');
select throws_ok($$select public.anon_threshold()$$, '42501', null,
  'authenticated no ejecuta anon_threshold');

-- Invitaciones: u9 canjea; u10 reutiliza (falla) y usa una caducada (falla).
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select lives_ok($$select public.redeem_invite('VALIDCODE1', 'U9')$$, 'invitacion valida canjeada');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select throws_ok($$select public.redeem_invite('VALIDCODE1', 'U10')$$,
  'P0001', 'invitacion invalida o caducada', 'invitacion reutilizada rechazada');
select throws_ok($$select public.redeem_invite('EXPIREDCODE1', 'U10')$$,
  'P0001', 'invitacion invalida o caducada', 'invitacion caducada rechazada');

-- Storage avatars: u10 sin jugador no sube; u9 (jugador, perfil incompleto) sube y ve solo lo suyo.
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('avatars', 'a0000000-0000-0000-0000-000000000010/a.png')$$,
  '42501', null, 'sin fila en players no sube avatar');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select lives_ok(
  $$insert into storage.objects (bucket_id, name) values ('avatars', 'a0000000-0000-0000-0000-000000000009/a.png')$$,
  'jugador sube avatar a su carpeta');
select is((select count(*) from storage.objects where bucket_id = 'avatars'
            and name = 'a0000000-0000-0000-0000-000000000009/a.png'), 1::bigint,
  'perfil incompleto ve su propio avatar');
select is((select count(*) from storage.objects where bucket_id = 'avatars'
            and name = 'a0000000-0000-0000-0000-000000000001/a.png'), 0::bigint,
  'no miembro no ve avatares ajenos');

-- Partido no publicado invisible para miembros no admin (p2); nombre fuera de 1..40.
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*) from public.matches where id = 'c0000000-0000-0000-0000-000000000003'), 0::bigint,
  'miembro no ve partido no publicado');
select is((select count(*) from public.attendance where match_id = 'c0000000-0000-0000-0000-000000000003'), 0::bigint,
  'miembro no ve asistentes de partido no publicado');
select throws_ok(
  $$select public.update_profile(repeat('x', 41), '{MC}', 'a0000000-0000-0000-0000-000000000002/a.png')$$,
  'P0001', 'nombre invalido: 1 a 40 caracteres', 'nombre de 41 caracteres rechazado');

-- Perfil (u8, sin completar)
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000008","role":"authenticated"}', true);
select throws_ok(
  $$select public.complete_profile('user8', '{}', 'a0000000-0000-0000-0000-000000000008/a.png')$$,
  'P0001', 'Elige entre 1 y 3 posiciones; la primera es tu favorita.', 'perfil sin posiciones rechazado');
select throws_ok(
  $$select public.complete_profile('user8', '{MC}', 'a0000000-0000-0000-0000-000000000001/a.png')$$,
  'P0001', 'avatar_path debe estar en tu carpeta', 'avatar de otra carpeta rechazado');
select throws_ok(
  $$select public.complete_profile('user1', '{MC}', 'a0000000-0000-0000-0000-000000000008/a.png')$$,
  'P0001', 'usuario en uso', 'username duplicado rechazado');
select lives_ok(
  $$select public.complete_profile('user8', '{MC}', 'a0000000-0000-0000-0000-000000000008/a.png')$$,
  'perfil valido completado');

-- 0004 estadisticas. M1 visible (recibos p1,p4,p3): p2 avg 7.33 y MVP; p6 vaya_dia; p1/p3 suprimidos.
-- M4: cerrado este mes con 3 recibos; p2 6, p6 5, p3 solo 2 ratings (suprimido).
reset role;
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-000000000004', current_date, 'Rival4', true, now() - interval '1 hour', 'b0000000-0000-0000-0000-000000000001');
insert into public.ballots values
  ('c0000000-0000-0000-0000-000000000004', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000004', 'b0000000-0000-0000-0000-000000000003'),
  ('c0000000-0000-0000-0000-000000000004', 'b0000000-0000-0000-0000-000000000004');
insert into public.ratings (match_id, target_id, kind, score)
select 'c0000000-0000-0000-0000-000000000004', t::uuid, 'player', s
  from (values ('b0000000-0000-0000-0000-000000000002', 6), ('b0000000-0000-0000-0000-000000000002', 6),
               ('b0000000-0000-0000-0000-000000000002', 6), ('b0000000-0000-0000-0000-000000000006', 5),
               ('b0000000-0000-0000-0000-000000000006', 5), ('b0000000-0000-0000-0000-000000000006', 5),
               ('b0000000-0000-0000-0000-000000000003', 9), ('b0000000-0000-0000-0000-000000000003', 9)) v(t, s);
insert into public.month_polls (month, closes_at) values (date_trunc('month', current_date)::date, now() + interval '1 day');
set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select avg_score from public.season_rankings(extract(year from current_date)::int)
            where player_id = 'b0000000-0000-0000-0000-000000000002'), 6.67::numeric,
  'ranking: media de p2 sobre partidos visibles');
select is((select mvp from public.season_rankings(extract(year from current_date)::int)
            where player_id = 'b0000000-0000-0000-0000-000000000002'), 1::bigint, 'ranking: MVP de p2');
select is((select rated from public.season_rankings(extract(year from current_date)::int)
            where player_id = 'b0000000-0000-0000-0000-000000000003'), 0::bigint,
  'ranking: p3 con < 3 ratings no computa');
select is((select string_agg(display_name, ',' order by avg_top3 desc) from public.month_candidates(current_date)),
  'U2,U6', 'candidatos del mes: media de mejores partidos, min 2');
select is((public.match_summary('c0000000-0000-0000-0000-000000000001')->'mvp'), '["U2"]'::jsonb,
  'resumen: MVP del partido');
select is(public.match_summary('c0000000-0000-0000-0000-000000000002'), null::jsonb,
  'resumen nulo con < 3 recibos');
select is((public.season_wrapped(extract(year from current_date)::int)->>'rated'), '2', 'wrapped: partidos puntuados');
select is((public.season_wrapped(extract(year from current_date)::int)->'best'->>'opponent'), 'Rival', 'wrapped: mejor partido');
select throws_ok($$select public.open_month_poll(date_trunc('month', current_date)::date, now() + interval '2 days')$$,
  '42501', 'solo administradores', 'no admin no abre votacion del mes');
select throws_ok($$select * from public.stat_rows()$$, '42501', null, 'authenticated no ejecuta stat_rows');

select throws_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000002')$$,
  'P0001', 'no puedes votarte', 'mes: no votarse a si mismo');
select throws_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000003')$$,
  'P0001', 'candidato no valido', 'mes: solo candidatos');
select lives_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000006')$$,
  'mes: voto valido');
select throws_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000006')$$,
  '23505', 'ya votaste', 'mes: doble voto falla');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select throws_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000002')$$,
  'P0001', 'no asististe a ningun partido del mes', 'mes: no asistente no vota');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000002')$$,
  'mes: p1 vota');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000002')$$,
  'mes: lesionado del mes vota');
select is((select count(*) from public.month_results(date_trunc('month', current_date)::date)), 0::bigint,
  'mes: resultados vacios con votacion abierta');
reset role;
update public.month_polls set closes_at = now() where month = date_trunc('month', current_date)::date;
set local role authenticated;
select is((select votes from public.month_results(date_trunc('month', current_date)::date)
            where player_id = 'b0000000-0000-0000-0000-000000000002'), 2::bigint,
  'mes: resultados tras cierre con 3 recibos');
select throws_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b0000000-0000-0000-0000-000000000002')$$,
  'P0001', 'votacion cerrada', 'mes: votar tras cierre falla');

-- No miembro (p6, perfil incompleto) no ve estadisticas.
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is((select count(*) from public.season_rankings(extract(year from current_date)::int)), 0::bigint,
  'no miembro: ranking vacio');
select is(public.season_wrapped(extract(year from current_date)::int, 'b0000000-0000-0000-0000-000000000002'), null::jsonb,
  'no miembro: wrapped nulo');

-- Admin abre votacion del mes.
reset role;
update public.players set is_admin = true where id = 'b0000000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.open_month_poll((date_trunc('month', current_date) + interval '1 month')::date, now() + interval '2 days')$$,
  'admin abre votacion del mes');
select throws_ok($$select public.open_month_poll('2026-01-15', now() + interval '2 days')$$,
  'P0001', 'mes invalido', 'mes que no empieza en dia 1 rechazado');
select lives_ok($$select * from public.my_notifications()$$, 'my_notifications ejecuta');
select is((select count(*) from public.my_trophies(extract(year from current_date)::int)), 286::bigint,
  'my_trophies devuelve el catalogo');
reset role;
-- Nota -2 y 10 aceptadas por la tabla; -2.5 rechazada.
select lives_ok($$insert into public.ratings (match_id, target_id, kind, score)
  values ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000002', 'player', -2)$$, 'tabla acepta -2');
select lives_ok($$insert into public.ratings (match_id, target_id, kind, score)
  values ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000002', 'player', 10)$$, 'tabla acepta 10');
select throws_ok($$insert into public.ratings (match_id, target_id, kind, score)
  values ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000002', 'player', -2.5)$$,
  '23514', null, 'tabla rechaza -2.5');

-- Nota del rival (M4: jugaron p1..p4, abierto; sin DT).
reset role;
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-000000000009', current_date, 'RivalM4', true, now() + interval '1 day', 'b0000000-0000-0000-0000-000000000001');
update public.matches set kickoff = '00:00' where id = 'c0000000-0000-0000-0000-000000000009';
insert into public.attendance (match_id, player_id, role)
select 'c0000000-0000-0000-0000-000000000009', ('b0000000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 4) n;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000009',
    '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}',
    -0.5)$$,
  'P0001', 'nota de rival invalida: 0 a 10 en pasos de 0.5', 'rival -0.5 rechazada');
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000009',
    '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}',
    10.5)$$,
  'P0001', 'nota de rival invalida: 0 a 10 en pasos de 0.5', 'rival 10.5 rechazada');
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000009',
    '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}',
    3.3)$$,
  'P0001', 'nota de rival invalida: 0 a 10 en pasos de 0.5', 'rival 3.3 rechazada');
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000009',
    '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}',
    0)$$, 'rival 0 aceptado');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000009',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}',
    10)$$, 'rival 10 aceptado');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000009',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'voto sin rival sigue funcionando');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000009',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000003"}',
    5.5)$$, 'rival 5.5 aceptado');
select is((select count(*) from public.match_rival('c0000000-0000-0000-0000-000000000009')), 0::bigint, 'match_rival vacio antes del cierre');
select throws_ok('select * from public.rival_ratings', '42501', null, 'authenticated sin select en rival_ratings');
reset role;
update public.matches set voting_closes_at = now() where id = 'c0000000-0000-0000-0000-000000000009';
set local role authenticated;
select results_eq($$select avg_score, tier from public.match_rival('c0000000-0000-0000-0000-000000000009')$$,
  $$values (5.17::numeric, 'Nuestra Liga'::text)$$, 'match_rival: media y tramo con 3 notas');
reset role;
delete from public.rival_ratings where match_id = 'c0000000-0000-0000-0000-000000000009' and score = 10;
set local role authenticated;
select is((select count(*) from public.match_rival('c0000000-0000-0000-0000-000000000009')), 0::bigint, 'match_rival vacio bajo umbral (2 notas)');

reset role;

-- Rajada: la notificacion guardada se revalida (partido reabierto/despublicado => no se devuelve).
reset role;
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-00000000000a', current_date, 'RivalM5', true, now() - interval '1 hour', 'b0000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c0000000-0000-0000-0000-00000000000a', ('b0000000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 3) n;
insert into public.ballots (match_id, voter_id)
select 'c0000000-0000-0000-0000-00000000000a', ('b0000000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 3) n;
insert into public.ratings (match_id, target_id, kind, score)
select 'c0000000-0000-0000-0000-00000000000a', 'b0000000-0000-0000-0000-000000000001', 'player', -2 from generate_series(1, 3);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*) from public.my_notifications() where match_id = 'c0000000-0000-0000-0000-00000000000a'), 1::bigint,
  'rajada: notificacion con resultados visibles');
reset role;
update public.matches set voting_closes_at = now() + interval '1 day' where id = 'c0000000-0000-0000-0000-00000000000a';
set local role authenticated;
select is((select count(*) from public.my_notifications() where match_id = 'c0000000-0000-0000-0000-00000000000a'), 0::bigint,
  'rajada: oculta si el partido se reabre');
reset role;
update public.matches set voting_closes_at = now() - interval '1 hour' where id = 'c0000000-0000-0000-0000-00000000000a';
set local role authenticated;
select is((select count(*) from public.my_notifications() where match_id = 'c0000000-0000-0000-0000-00000000000a'), 1::bigint,
  'rajada: vuelve al cerrarse de nuevo');
reset role;
update public.matches set published = false where id = 'c0000000-0000-0000-0000-00000000000a';
set local role authenticated;
select is((select count(*) from public.my_notifications() where match_id = 'c0000000-0000-0000-0000-00000000000a'), 0::bigint,
  'rajada: oculta si el partido se despublica');
reset role;

-- 0011: invitaciones con rol, inscripciones, confirmacion y alineacion congelada.
-- M6 proximo sin publicar (p3 ya en alineacion); M7 jugado ayer, publicado y abierto (jugaron p1,p2,p4);
-- p7 y p3 con inscripcion pendiente en M7.
insert into auth.users (id, email) values
  ('a0000000-0000-0000-0000-000000000011', 'user11@rajitapp.vercel.app'),
  ('a0000000-0000-0000-0000-000000000012', 'user12@rajitapp.vercel.app');
insert into public.invites (code, player_id, expires_at, is_admin) values
  ('ADMINCODE01', null, now() + interval '1 day', true),
  ('PLAYERCODE1', null, now() + interval '1 day', false);
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-00000000000b', current_date + 7, 'RivalM6', false, now() + interval '8 days', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-00000000000c', current_date - 1, 'RivalM7', true, now() + interval '1 day', 'b0000000-0000-0000-0000-000000000001');
update public.matches set kickoff = '00:00' where id = 'c0000000-0000-0000-0000-00000000000c';
insert into public.attendance (match_id, player_id, role) values
  ('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000003', 'played'),
  ('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000001', 'played'), ('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000002', 'played'), ('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000004', 'played');
insert into public.match_signups (match_id, player_id) values ('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000007'), ('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000003');
set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select lives_ok($$select public.redeem_invite('ADMINCODE01', 'U11')$$, 'canje de invitacion admin');
select is((select is_admin from public.players where user_id = 'a0000000-0000-0000-0000-000000000011'), true,
  'invitacion admin crea admin');
select throws_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b')$$, '42501', 'sin permiso', 'perfil incompleto no se apunta');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select lives_ok($$select public.redeem_invite('PLAYERCODE1', 'U12')$$, 'canje de invitacion jugador');
select is((select is_admin from public.players where user_id = 'a0000000-0000-0000-0000-000000000012'), false,
  'invitacion jugador no crea admin');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$insert into public.invites (code, expires_at, is_admin) values ('HACKCODE01', now() + interval '1 day', true)$$,
  '42501', null, 'no admin no crea invitaciones admin');
select throws_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b', 'admin')$$, 'P0001', 'Elige Jugador, DT o Espectador.',
  'inscripcion rechaza roles ajenos al partido');
select lives_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b', 'coach')$$, 'miembro se apunta como DT a partido proximo');
select is((select status from public.match_signups where match_id = 'c0000000-0000-0000-0000-00000000000b' and player_id = 'b0000000-0000-0000-0000-000000000002'), 'pending',
  'inscripcion queda pendiente');
select lives_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b')$$, 'apuntarse dos veces no falla');
select is((select signup_role from public.match_signups where match_id = 'c0000000-0000-0000-0000-00000000000b'), 'coach',
  'reintento con firma anterior conserva el rol elegido');
select is((select count(*) from public.match_signups where match_id = 'c0000000-0000-0000-0000-00000000000b'), 1::bigint, 'inscripcion idempotente');
select throws_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000c')$$, 'P0001', 'El partido no admite inscripciones (cancelado, terminado o pasado).',
  'no se apunta a partido jugado');
select throws_ok($$insert into public.match_signups (match_id, player_id) values ('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000002')$$,
  '42501', null, 'insert directo en match_signups denegado');
select throws_ok($$update public.match_signups set status = 'approved'$$, '42501', null,
  'update directo en match_signups denegado');
select is((select count(*) from public.match_signups where player_id <> 'b0000000-0000-0000-0000-000000000002'), 0::bigint,
  'miembro solo ve sus inscripciones');
select throws_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000007', true)$$, '42501', 'sin permiso', 'no admin no revisa');
select throws_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000007', 'played')$$, '42501', 'sin permiso',
  'no admin no confirma');
select is((select count(*) from public.matches where id = 'c0000000-0000-0000-0000-00000000000b'), 1::bigint, 'miembro ve partido proximo sin publicar');
select is((select count(*) from public.attendance where match_id = 'c0000000-0000-0000-0000-00000000000b'), 0::bigint,
  'miembro no ve alineacion de partido sin publicar');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b')$$, 'P0001', 'ya estás en la alineación',
  'quien ya esta en la alineacion no se apunta');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000007', 'played')$$, 'P0001', 'inscripción no aprobada',
  'confirmar no aprobada falla');
select lives_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000007', true)$$, 'admin aprueba');
select lives_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000003', true)$$, 'admin aprueba a p3');
select throws_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000007', false)$$, 'P0001', 'inscripción no pendiente',
  'solo se revisan pendientes');
select lives_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000007', 'played')$$, 'admin confirma que jugo');
select is((select role::text from public.attendance where match_id = 'c0000000-0000-0000-0000-00000000000c' and player_id = 'b0000000-0000-0000-0000-000000000007'), 'played',
  'confirmar crea fila en attendance');
select is((select status from public.match_signups where match_id = 'c0000000-0000-0000-0000-00000000000c' and player_id = 'b0000000-0000-0000-0000-000000000007'), 'attended',
  'inscripcion pasa a attended');
select lives_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000003', null)$$, 'admin marca que no vino');
select is((select status from public.match_signups where match_id = 'c0000000-0000-0000-0000-00000000000c' and player_id = 'b0000000-0000-0000-0000-000000000003'), 'absent',
  'inscripcion pasa a absent');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000c',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7}]', '{}')$$,
  'P0001', 'no asististe al partido', 'ausente confirmado no vota');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000c',
    '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$,
  'jugador confirmado vota');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$insert into public.attendance (match_id, player_id, role) values ('c0000000-0000-0000-0000-00000000000c', 'b0000000-0000-0000-0000-000000000005', 'played')$$,
  'P0001', 'alineación cerrada: ya hay votos', 'alineacion congelada tras el primer voto');
select lives_ok($$delete from public.matches where id = 'c0000000-0000-0000-0000-00000000000c'$$, 'borrar partido con recibos funciona');
select is((select count(*) from public.matches where id = 'c0000000-0000-0000-0000-00000000000c'), 0::bigint, 'partido con recibos borrado');
reset role;
select columns_are('public', 'ballots', array['match_id', 'voter_id'], 'ballots sigue sin vinculos con votos');

-- 0012: una inscripcion visible solo para miembros con acceso al partido.
insert into public.match_signups (match_id, player_id) values
  ('c0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000007');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select results_eq(
  $$select display_name, signup_role, status from public.match_signup_roster('c0000000-0000-0000-0000-00000000000b')$$,
  $$values ('U2'::text, 'coach'::text, 'pending'::text)$$,
  'un miembro ve la primera inscripcion pendiente de otro en un partido proximo');
select is((select count(*) from public.match_signup_roster('c0000000-0000-0000-0000-000000000003')), 0::bigint,
  'convocatoria oculta para un partido pasado sin publicar');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select is((select count(*) from public.match_signup_roster('c0000000-0000-0000-0000-00000000000b')), 0::bigint,
  'convocatoria oculta con perfil incompleto');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select lives_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b', 'coach')$$, 'se pueden presentar dos solicitudes como DT');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*) from public.match_signups where match_id = 'c0000000-0000-0000-0000-00000000000b' and status = 'pending'), 2::bigint,
  'admin ve ambas solicitudes pendientes');
select lives_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000002', true)$$, 'admin aprueba una solicitud DT');
select throws_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000007', true)$$,
  '23505', null, 'no se pueden aprobar dos DT para un mismo partido');
select lives_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000007', false)$$, 'admin rechaza la otra solicitud DT');
select is((select count(*) from public.match_signups where match_id = 'c0000000-0000-0000-0000-00000000000b' and status = 'pending'), 0::bigint,
  'solicitudes revisadas desaparecen del contador');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select results_eq(
  $$select display_name, status from public.match_signup_roster('c0000000-0000-0000-0000-00000000000b')$$,
  $$values ('U2'::text, 'approved'::text)$$,
  'convocatoria muestra al DT aprobado y oculta la solicitud rechazada');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
update public.matches set played_on = current_date - 1, kickoff = '00:00', finished = true
  where id = 'c0000000-0000-0000-0000-00000000000b';
update public.matches set published = true where id = 'c0000000-0000-0000-0000-00000000000b';
select throws_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000002', 'played')$$,
  'P0001', 'Despublica la votación antes de asignar el DT.', 'no se asigna un DT con la votacion publicada');
update public.matches set published = false where id = 'c0000000-0000-0000-0000-00000000000b';
select lives_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000002', 'played')$$,
  'admin confirma la asistencia como DT antes de publicar');
select is((select coach_player_id from public.matches where id = 'c0000000-0000-0000-0000-00000000000b'),
  'b0000000-0000-0000-0000-000000000002'::uuid, 'DT confirmado queda asignado al partido');
select is((select role::text from public.attendance where match_id = 'c0000000-0000-0000-0000-00000000000b' and player_id = 'b0000000-0000-0000-0000-000000000002'), 'injured_bench',
  'confirmar DT registra asistencia sin añadirlo a los jugadores que jugaron');
insert into public.attendance (match_id, player_id, role) values
  ('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000004', 'played');
update public.matches set published = true where id = 'c0000000-0000-0000-0000-00000000000b';
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000b',
    '[{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000003","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$,
  'DT confirmado puede votar');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000b',
    '[{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7},{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"coach","score":7}]',
    '{"mvp":"b0000000-0000-0000-0000-000000000004","dandy":"b0000000-0000-0000-0000-000000000004","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$,
  'el jugador puntua al DT solo en su rol de DT');
reset role;
update public.match_signups set signup_role = 'coach', status = 'approved'
  where match_id = 'c0000000-0000-0000-0000-000000000003';
insert into public.ballots values
  ('c0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000007', 'played')$$,
  'P0001', 'alineación cerrada: ya hay votos', 'despublicar no permite asignar un DT despues del primer recibo');
reset role;

-- 0013: espectadores, apertura de la papeleta y zona horaria.
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-00000000000d', current_date + 7, null, 'RivalM8', false, now() + interval '8 days', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-00000000000e', '2026-03-29', '01:30', 'Cambio de hora', false, '2026-04-02', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-00000000000f', '2026-07-14', '23:30', 'Partido nocturno', false, '2026-07-18', 'b0000000-0000-0000-0000-000000000001');
select is((select voting_opens_at at time zone 'Europe/Madrid' from public.matches where id = 'c0000000-0000-0000-0000-00000000000e'),
  '2026-03-29 03:30'::timestamp, 'una hora real aunque cambie la hora de Madrid');
select is((select voting_opens_at at time zone 'Europe/Madrid' from public.matches where id = 'c0000000-0000-0000-0000-00000000000f'),
  '2026-07-15 00:30'::timestamp, 'la apertura puede ser al día siguiente');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select lives_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000d', 'spectator')$$, 'miembro se apunta como espectador');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select signup_role from public.match_signup_roster('c0000000-0000-0000-0000-00000000000d')),
  'spectator', 'la primera inscripción de espectador aparece en la convocatoria');
select lives_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000d', 'b0000000-0000-0000-0000-000000000007', true)$$,
  'admin aprueba al espectador');
update public.matches
   set played_on = current_date - 1, published = true
 where id = 'c0000000-0000-0000-0000-00000000000d';
select lives_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000d', 'b0000000-0000-0000-0000-000000000007', 'played')$$,
  'admin confirma que asistió como espectador');
select is((select status from public.match_signup_roster('c0000000-0000-0000-0000-00000000000d')),
  'attended', 'espectador figura como asistido');
select is((select count(*) from public.attendance where match_id = 'c0000000-0000-0000-0000-00000000000d'), 0::bigint,
  'asistir como espectador no crea una fila elegible ni valorable');
insert into public.attendance (match_id, player_id, role) values
  ('c0000000-0000-0000-0000-00000000000d', 'b0000000-0000-0000-0000-000000000001', 'played'),
  ('c0000000-0000-0000-0000-00000000000d', 'b0000000-0000-0000-0000-000000000004', 'played');
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000d', '[]', '{}')$$,
  'P0001', 'Un administrador debe indicar la hora de inicio del partido.', 'sin hora de inicio, ni admin puede votar');
update public.matches
   set played_on = ((now() - interval '59 minutes') at time zone 'Europe/Madrid')::date,
       kickoff = ((now() - interval '59 minutes') at time zone 'Europe/Madrid')::time
 where id = 'c0000000-0000-0000-0000-00000000000d';
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000d', '[]', '{}')$$,
  'P0001', 'La votación se abre una hora después del inicio del partido.', 'admin tampoco puede votar a los 59 minutos');
update public.matches
   set played_on = ((now() - interval '1 hour') at time zone 'Europe/Madrid')::date,
       kickoff = ((now() - interval '1 hour') at time zone 'Europe/Madrid')::time, published = false
 where id = 'c0000000-0000-0000-0000-00000000000d';
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000d', '[]', '{}')$$,
  'P0001', 'partido no disponible', 'una hora después el partido aún requiere publicación');
update public.matches set published = true where id = 'c0000000-0000-0000-0000-00000000000d';
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000d',
  '[{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":7,"comment":"Buen partido"}]',
  '{"mvp":"b0000000-0000-0000-0000-000000000004","dandy":"b0000000-0000-0000-0000-000000000004","vaya_dia":"b0000000-0000-0000-0000-000000000004"}',
  7)$$, 'al cumplir una hora se admiten valoración, comentario, premios y nota del rival sin puntuar al espectador');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000d', '[]', '{}')$$,
  'P0001', 'no asististe al partido', 'el espectador confirmado no vota aunque ya haya abierto la votación');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
update public.matches set voting_closes_at = now() where id = 'c0000000-0000-0000-0000-00000000000d';
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-00000000000d', '[]', '{}')$$,
  'P0001', 'votacion cerrada', 'el límite de cierre se mantiene');
reset role;

-- 0014: informe propio de goles y tarjetas; admin añade a la convocatoria.
insert into public.matches (id, played_on, opponent, goals_for, published, finished, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-000000000010', current_date - 1, 'Informe', 2, true, true, now() - interval '1 day', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000011', current_date - 1, 'Oculto', 0, false, true, now() - interval '1 day', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000012', current_date - 1, 'Sin acabar', 0, true, false, now() + interval '1 day', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000013', current_date + 5, 'Futuro', 0, false, false, now() + interval '9 day', 'b0000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c0000000-0000-0000-0000-000000000010', 'b0000000-0000-0000-0000-000000000001', 'played'),
  ('c0000000-0000-0000-0000-000000000010', 'b0000000-0000-0000-0000-000000000002', 'played'),
  ('c0000000-0000-0000-0000-000000000010', 'b0000000-0000-0000-0000-000000000004', 'injured_bench'),
  ('c0000000-0000-0000-0000-000000000011', 'b0000000-0000-0000-0000-000000000002', 'played'),
  ('c0000000-0000-0000-0000-000000000012', 'b0000000-0000-0000-0000-000000000002', 'played');
select set_config('t.ballots', (select count(*) from public.ballots)::text, true);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select set_config('t.mr', (select coalesce(jsonb_agg(r order by r.target_id), '[]')::text
                             from public.match_results('c0000000-0000-0000-0000-000000000001') r), true);
select lives_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 1, 1, false)$$, 'informe propio aceptado');
select lives_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 2, 0, false)$$, 'informe propio se actualiza');
select is((select goals::int from public.match_reports where match_id = 'c0000000-0000-0000-0000-000000000010'
            and player_id = 'b0000000-0000-0000-0000-000000000002'), 2, 'upsert guarda el último informe');
select is((select count(*) from public.match_reports where player_id = 'b0000000-0000-0000-0000-000000000002'), 1::bigint,
  'upsert no duplica filas');
select throws_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 0, 0, false, 'b0000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'no admin no informa de otro');
select throws_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 0, 3, false)$$,
  '23514', null, 'más de 2 amarillas falla');
select throws_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000011', 0, 0, false)$$,
  'P0001', 'partido no disponible', 'partido no publicado no admite informe');
select throws_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000012', 0, 0, false)$$,
  'P0001', 'partido no disponible', 'partido no terminado no admite informe');
select throws_ok($$insert into public.match_reports (match_id, player_id) values ('c0000000-0000-0000-0000-000000000010', 'b0000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'insert directo en match_reports denegado');
select throws_ok($$update public.match_reports set goals = 9$$, '42501', null, 'update directo en match_reports denegado');
select throws_ok($$delete from public.match_reports$$, '42501', null, 'delete directo en match_reports denegado');
select throws_ok($$select public.admin_add_signup('c0000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000003', 'player')$$,
  '42501', null, 'no admin no añade a la convocatoria');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 1, 0, false)$$,
  'P0001', 'solo quien jugó anota goles', 'lesionado no anota goles');
select lives_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 0, 1, true)$$, 'lesionado informa solo tarjetas');
select is((select count(*) from public.match_reports where match_id = 'c0000000-0000-0000-0000-000000000010'), 2::bigint,
  'los miembros ven los informes del partido publicado');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 0, 0, false)$$,
  'P0001', 'no estás en la alineación', 'no alineado no informa');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is((select count(*) from public.match_reports), 0::bigint, 'no miembros no ven informes');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 0, 2, false, 'b0000000-0000-0000-0000-000000000002')$$,
  'admin corrige el informe de otro');
select is((select yellow_cards::int from public.match_reports where match_id = 'c0000000-0000-0000-0000-000000000010'
            and player_id = 'b0000000-0000-0000-0000-000000000002'), 2, 'la corrección del admin queda guardada');
select lives_ok($$select public.admin_add_signup('c0000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000003', 'player')$$,
  'admin añade un jugador');
select is((select status from public.match_signups where match_id = 'c0000000-0000-0000-0000-000000000013'
            and player_id = 'b0000000-0000-0000-0000-000000000003'), 'approved', 'el añadido queda aprobado');
select lives_ok($$select public.admin_add_signup('c0000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000005', 'coach')$$,
  'admin añade un DT');
select throws_ok($$select public.admin_add_signup('c0000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000007', 'coach')$$,
  'P0001', 'El partido ya tiene un DT asignado.', 'segundo DT falla');
select throws_ok($$select public.admin_add_signup('c0000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000007', 'rey')$$,
  'P0001', 'Elige Jugador, DT o Espectador.', 'rol inválido falla');

-- 0018: buzón de sugerencias (lleva autor; no es un voto). p2 y p3 miembros, p1 admin, p9 no miembro.
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_suggestion('  Más balones  ')$$, 'un miembro envía una sugerencia');
select is((select count(*) from public.suggestions), 1::bigint, 'el autor ve la suya');
select throws_ok($$select public.set_suggestion_done((select id from public.suggestions limit 1), true)$$,
  '42501', null, 'un no admin no marca sugerencias');
select throws_ok($$insert into public.suggestions (player_id, body) values ('b0000000-0000-0000-0000-000000000002', 'x')$$,
  '42501', null, 'sin escritura directa en suggestions');
select throws_ok($$select public.submit_suggestion('   ')$$, 'P0001', 'Escribe entre 1 y 1000 caracteres.', 'sugerencia vacía falla');
select throws_ok($$select public.submit_suggestion(repeat('x', 1001))$$, 'P0001', 'Escribe entre 1 y 1000 caracteres.', 'sugerencia de más de 1000 falla');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*) from public.suggestions), 0::bigint, 'un miembro no ve las sugerencias ajenas');
select public.submit_suggestion('s' || n) from generate_series(1, 5) n;
select throws_ok($$select public.submit_suggestion('una más')$$, 'P0001', 'Has enviado demasiadas sugerencias hoy. Inténtalo mañana.', 'tope de 5 al día');
select is((select count(*) from public.suggestions), 5::bigint, 'el tope no guarda la sexta');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select throws_ok($$select public.submit_suggestion('hola')$$, '42501', null, 'un no miembro no envía sugerencias');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*) from public.suggestions), 6::bigint, 'el admin ve todas');
select lives_ok($$select public.set_suggestion_done((select id from public.suggestions where body = 'Más balones'), true)$$, 'el admin marca como leída');
select is((select done from public.suggestions where body = 'Más balones'), true, 'queda marcada como leída y recortada');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select coalesce(jsonb_agg(r order by r.target_id), '[]')::text
             from public.match_results('c0000000-0000-0000-0000-000000000001') r), current_setting('t.mr'),
  'match_results no cambia tras los informes');
reset role;
select is((select count(*) from public.ballots)::text, current_setting('t.ballots'), 'los informes no crean recibos');

-- 0020: hasta 3 chapas por valoracion, cualquier tipo, sin repetir; DT sin chapas; compat pos/neg.
insert into public.matches (id, played_on, kickoff, opponent, coach_player_id, published, voting_closes_at, created_by) values
  ('c0000000-0000-0000-0000-000000000020', current_date - 1, '12:00', 'Chapas', 'b0000000-0000-0000-0000-000000000005', true, now() + interval '1 day', 'b0000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c0000000-0000-0000-0000-000000000020', ('b0000000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 4) n;
select throws_ok($$insert into public.ratings (match_id, target_id, kind, score, badges)
  values ('c0000000-0000-0000-0000-000000000020', 'b0000000-0000-0000-0000-000000000002', 'player', 5, '{mago,pulpo,coladero,turra}')$$, 'P0001', 'máximo 3 chapas', 'trigger: 4 chapas falla');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":6,"badges":["mago","pulpo","coladero","turra"]},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6}]', '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'P0001', 'máximo 3 chapas', '4 chapas falla');
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":6,"badges":["mago","mago"]},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6}]', '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'P0001', 'chapas repetidas', 'chapas duplicadas fallan');
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":6,"badges":["no_existe"]},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6}]', '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'P0001', 'chapa inexistente', 'chapa inexistente falla');
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6,"badges":["mago"]}]', '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'P0001', 'el DT no lleva insignias', 'DT con chapas falla');
select throws_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":6,"badges":"mago"},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6}]', '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'P0001', 'formato invalido', 'badges no array falla');
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":6,"badges":["mago","coladero","pulpo"]},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"badges":["mago"]},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6}]', '{"mvp":"b0000000-0000-0000-0000-000000000002","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, '3 chapas mixtas aceptadas');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":6,"pos_badge":"mago"},{"target_id":"b0000000-0000-0000-0000-000000000003","kind":"player","score":6,"neg_badge":"coladero"},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"pos_badge":"mago","neg_badge":"coladero"},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6}]', '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000003","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'compat pos_badge/neg_badge aceptado');
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c0000000-0000-0000-0000-000000000020', '[{"target_id":"b0000000-0000-0000-0000-000000000001","kind":"player","score":6,"badges":[]},{"target_id":"b0000000-0000-0000-0000-000000000002","kind":"player","score":6,"badges":["mago"]},{"target_id":"b0000000-0000-0000-0000-000000000004","kind":"player","score":6,"badges":["mago","pulpo","coladero"]},{"target_id":"b0000000-0000-0000-0000-000000000005","kind":"coach","score":6}]', '{"mvp":"b0000000-0000-0000-0000-000000000001","dandy":"b0000000-0000-0000-0000-000000000002","vaya_dia":"b0000000-0000-0000-0000-000000000004"}')$$, 'tercer voto con chapas');
reset role;
select is((select badges from public.ratings where match_id = 'c0000000-0000-0000-0000-000000000020' and target_id = 'b0000000-0000-0000-0000-000000000001' and 'mago' = any(badges)),
  '{mago}'::text[], 'compat: pos_badge pasa al array');
select is((select count(*) from public.ratings where (pos_badge is not null and not pos_badge = any(badges))
             or (neg_badge is not null and not neg_badge = any(badges))), 0::bigint, 'backfill: toda chapa antigua esta en badges');
update public.matches set voting_closes_at = now() - interval '1 second' where id = 'c0000000-0000-0000-0000-000000000020';
select is((select pos_badges::text || '/' || neg_badges from public.stat_rows() where match_id = 'c0000000-0000-0000-0000-000000000020' and target_id = 'b0000000-0000-0000-0000-000000000004'),
  '4/2', 'stat_rows: chapas positivas y negativas de p4');
select hasnt_column('public', 'ratings', 'voter_id', 'ratings sigue sin autor');
select hasnt_column('public', 'ratings', 'created_at', 'ratings sigue sin fecha');
select columns_are('private', 'rajador_counts', array['voter_id', 'negative_count', 'low_count'],
  'Rajador solo guarda dos acumulados sin objetivo, fecha, partido ni nota');
select ok(not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r
            where has_table_privilege(r, 'private.rajador_counts', 'select,insert,update,delete')),
  'ningún rol de la API tiene acceso a los acumulados de Rajador');
select is((select array_agg(distinct proname::text order by proname::text)
              from pg_proc where prosrc ilike '%rajador_counts%'),
  array['submit_ballot', 'trophy_status'], 'solo la papeleta y el cálculo interno usan los acumulados');
select ok(not exists (select 1 from pg_views where definition ilike '%rajador_counts%')
    and not exists (select 1 from pg_matviews where definition ilike '%rajador_counts%'),
  'ninguna vista expone los acumulados de Rajador');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v2(uuid)', 'execute')
    and not has_function_privilege('anon', 'public.trophy_status_v2(uuid)', 'execute'),
  'trophy_status_v2 es interna: sin ejecución para anon/authenticated');
select is((select proargnames::text from pg_proc where oid = 'public.trophy_status_v2(uuid)'::regprocedure),
  '{p_player,key,ok}', 'trophy_status_v2 solo devuelve key y ok (sin votante)');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select * from private.rajador_counts$$, '42501', null, 'el admin en la app no ve los acumulados');
select is((select badges from public.match_results('c0000000-0000-0000-0000-000000000020') where target_id = 'b0000000-0000-0000-0000-000000000004'),
  '{"mago":3,"coladero":2,"pulpo":1}'::jsonb, 'match_results: conteo de chapas de p4');
reset role;

-- 0033: trofeos históricos; cada partido cuenta solo al entrar en stat_rows (cierre + k).
insert into auth.users (id, email) values
  ('a0000000-0000-0000-0000-000000000099', 'trophies@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed) values
  ('b0000000-0000-0000-0000-000000000099', 'a0000000-0000-0000-0000-000000000099', 'trophies', 'Trophies', '{MC}', 'a0000000-0000-0000-0000-000000000099/a.png', true);

insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by, finished)
select ('c0000000-0000-0000-0000-' || lpad((100 + n)::text, 12, '0'))::uuid,
       current_date - n * 20, 'Rival trofeos ' || n, true, now() - interval '1 day',
       'b0000000-0000-0000-0000-000000000001', true
  from generate_series(1, 29) n;
insert into public.ballots (match_id, voter_id)
select ('c0000000-0000-0000-0000-' || lpad((100 + n)::text, 12, '0'))::uuid, v.player_id
  from generate_series(1, 29) n
 cross join (values
   ('b0000000-0000-0000-0000-000000000001'::uuid),
   ('b0000000-0000-0000-0000-000000000003'::uuid),
   ('b0000000-0000-0000-0000-000000000004'::uuid)
 ) v(player_id);
insert into public.ratings (match_id, target_id, kind, score, badges)
select ('c0000000-0000-0000-0000-' || lpad((100 + n)::text, 12, '0'))::uuid,
       'b0000000-0000-0000-0000-000000000099', 'player',
       case when n <= 2 then 4 else 6 end,
       case r.rater when 1 then '{coladero,escopeta,desaparecido}'::text[]
                    when 2 then '{salvador,manos_hierro,mago}'::text[]
                    else '{fundido,mecha_corta,mantequilla}'::text[] end
  from generate_series(1, 29) n cross join generate_series(1, 3) r(rater);

-- Dos recibos no cuentan, aunque las dos valoraciones lleven la misma chapa.
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by, finished)
values ('c0000000-0000-0000-0000-000000000131', current_date - 700, 'Rival oculto', true,
        now() - interval '1 day', 'b0000000-0000-0000-0000-000000000001', true);
insert into public.ballots (match_id, voter_id) values
  ('c0000000-0000-0000-0000-000000000131', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000131', 'b0000000-0000-0000-0000-000000000003');
insert into public.ratings (match_id, target_id, kind, score, badges) values
  ('c0000000-0000-0000-0000-000000000131', 'b0000000-0000-0000-0000-000000000099', 'player', 4, '{coladero}'),
  ('c0000000-0000-0000-0000-000000000131', 'b0000000-0000-0000-0000-000000000099', 'player', 4, '{coladero}');

select ok((select count(distinct extract(year from played_on)) >= 2 from public.matches
            where id between 'c0000000-0000-0000-0000-000000000101'::uuid and 'c0000000-0000-0000-0000-000000000129'::uuid),
  'fixture de logros atraviesa más de un año');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-000000000099","role":"authenticated"}', true);
select is((select count(*) from public.my_trophies(extract(year from current_date)::int)
            where key = any(array['mala_epoca','queso_suizo','punteria_feria','sturridge','dali','terminator','oliver_y_benji','tieso','cerilla','flan'])
              and unlocked_at is not null), 0::bigint,
  '29 chapas y dos votos ocultos no alcanzan los umbrales');
reset role;

insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by, finished)
values ('c0000000-0000-0000-0000-000000000130', current_date - 600, 'Rival trofeos 30', true,
        now() - interval '1 day', 'b0000000-0000-0000-0000-000000000001', true);
insert into public.ballots (match_id, voter_id) values
  ('c0000000-0000-0000-0000-000000000130', 'b0000000-0000-0000-0000-000000000001'),
  ('c0000000-0000-0000-0000-000000000130', 'b0000000-0000-0000-0000-000000000003'),
  ('c0000000-0000-0000-0000-000000000130', 'b0000000-0000-0000-0000-000000000004');
insert into public.ratings (match_id, target_id, kind, score, badges) values
  ('c0000000-0000-0000-0000-000000000130', 'b0000000-0000-0000-0000-000000000099', 'player', 4, '{coladero,escopeta,desaparecido}'),
  ('c0000000-0000-0000-0000-000000000130', 'b0000000-0000-0000-0000-000000000099', 'player', 4, '{salvador,manos_hierro,mago}'),
  ('c0000000-0000-0000-0000-000000000130', 'b0000000-0000-0000-0000-000000000099', 'player', 4, '{fundido,mecha_corta,mantequilla}');
set local role authenticated;
select is((select count(*) from public.my_trophies(extract(year from current_date)::int)
            where key = any(array['mala_epoca','queso_suizo','punteria_feria','sturridge','dali','terminator','oliver_y_benji','tieso','cerilla','flan'])
              and unlocked_at is not null), 10::bigint,
  'al alcanzar 30 chapas y tres medias bajas se conceden los diez trofeos');
reset role;
update public.matches set published = false where id = 'c0000000-0000-0000-0000-000000000130';
set local role authenticated;
select is((select count(*) from public.my_trophies(extract(year from current_date)::int)
            where key = any(array['mala_epoca','queso_suizo','punteria_feria','sturridge','dali','terminator','oliver_y_benji','tieso','cerilla','flan'])
              and unlocked_at is not null), 10::bigint,
  'los trofeos históricos concedidos permanecen desbloqueados');
reset role;

-- anon
set local role anon;
select throws_ok($$select * from public.season_rankings(2026)$$, '42501', null, 'anon no ejecuta season_rankings');
select throws_ok($$select public.submit_month_vote('2026-01-01', null)$$, '42501', null, 'anon no ejecuta submit_month_vote');
select throws_ok(
  $$select public.submit_ballot('c0000000-0000-0000-0000-000000000001', '[]', '{}')$$,
  '42501', null, 'anon no ejecuta submit_ballot');
select throws_ok($$select * from public.match_results('c0000000-0000-0000-0000-000000000001')$$,
  '42501', null, 'anon no ejecuta match_results');
select throws_ok($$select public.redeem_invite('VALIDCODE1', 'x')$$,
  '42501', null, 'anon no ejecuta redeem_invite');
select throws_ok($$select * from public.match_rival('c0000000-0000-0000-0000-000000000001')$$, '42501', null, 'anon no ejecuta match_rival');
select throws_ok($$select * from public.my_trophies(2026)$$, '42501', null, 'anon no ejecuta my_trophies');
select throws_ok($$select public.player_feedback('b0000000-0000-0000-0000-000000000002')$$, '42501', null, 'anon no ejecuta player_feedback');

select throws_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b')$$, '42501', null, 'anon no ejecuta signup_match');
select throws_ok($$select public.signup_match('c0000000-0000-0000-0000-00000000000b', 'coach')$$, '42501', null, 'anon no se apunta como DT');
select throws_ok($$select * from public.match_signup_roster('c0000000-0000-0000-0000-00000000000b')$$, '42501', null, 'anon no ejecuta la convocatoria');
select throws_ok($$select public.review_signup('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000002', true)$$, '42501', null, 'anon no ejecuta review_signup');
select throws_ok($$select public.confirm_attendance('c0000000-0000-0000-0000-00000000000b', 'b0000000-0000-0000-0000-000000000002', 'played')$$, '42501', null, 'anon no ejecuta confirm_attendance');
select throws_ok($$select public.set_match_report('c0000000-0000-0000-0000-000000000010', 0, 0, false)$$, '42501', null, 'anon no ejecuta set_match_report');
select throws_ok($$select public.admin_add_signup('c0000000-0000-0000-0000-000000000013', 'b0000000-0000-0000-0000-000000000003')$$, '42501', null, 'anon no ejecuta admin_add_signup');
select throws_ok($$select public.submit_suggestion('hola')$$, '42501', null, 'anon no ejecuta submit_suggestion');
select throws_ok($$select public.set_suggestion_done('c0000000-0000-0000-0000-000000000001', true)$$, '42501', null, 'anon no ejecuta set_suggestion_done');
select throws_ok($$select * from public.suggestions$$, '42501', null, 'anon no lee suggestions');

select ok(not has_table_privilege('authenticated', 'public.match_expectations', 'select'), 'Humómetro: authenticated sin acceso a match_expectations');
select ok(not has_function_privilege('authenticated', 'public.humo_rows(uuid, uuid)', 'execute'), 'Humómetro: humo_rows interna');

select * from finish();
rollback;
