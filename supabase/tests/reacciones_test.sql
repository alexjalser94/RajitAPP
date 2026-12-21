begin;
create extension if not exists pgtap with schema extensions;
select plan(41);

-- 0083: reacciones con emoji a comentarios. p1..p5 juegan M1 (abierta) y M2 (abierta).
-- M1: votan p1, p2, p3 (p3 no comenta a p5 -> p5: 3 notas, 2 comentarios; p1: 2 notas). M2: votan p1, p2.
-- a7: usuario sin jugador (no miembro).
insert into auth.users (id, email)
select ('a8300000-0000-0000-0000-00000000000' || n)::uuid, 'rx' || n || '@rajitapp.vercel.app' from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8300000-0000-0000-0000-00000000000' || n)::uuid, ('a8300000-0000-0000-0000-00000000000' || n)::uuid,
       'rx' || n, 'RX' || n, '{MC}'::public.player_position[], 'x/a.png', true from generate_series(1, 5) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c8300000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Reac1', true, now() + interval '1 day',
   'b8300000-0000-0000-0000-000000000001'),
  ('c8300000-0000-0000-0000-000000000002', current_date - 2, '00:00', 'Reac2', true, now() + interval '1 day',
   'b8300000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select m, ('b8300000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 5) n,
       unnest(array['c8300000-0000-0000-0000-000000000001', 'c8300000-0000-0000-0000-000000000002']::uuid[]) m;

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v, (select jsonb_agg(jsonb_build_object('target_id', 'b8300000-0000-0000-0000-00000000000' || t, 'kind', 'player',
                                               'score', 7, 'comment', case when v = 3 and t = 5 then null else 'dice' || v || '_' || t end))
             from generate_series(1, 5) t where t <> v),
       jsonb_build_object('mvp', 'b8300000-0000-0000-0000-000000000004', 'dandy', 'b8300000-0000-0000-0000-000000000005',
                          'vaya_dia', 'b8300000-0000-0000-0000-00000000000' || case when v = 1 then 2 else 1 end)
  from generate_series(1, 3) v;
grant select on papeletas to authenticated;
create temp table res (k text primary key, j jsonb);
grant select, insert, update on res to authenticated;

-- 1. tabla privada
select ok((select relrowsecurity from pg_class where oid = 'public.comment_reactions'::regclass), 'RLS activo');
select ok(not exists (select 1 from unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete']) p
                       where has_table_privilege(r, 'public.comment_reactions', p)), 'sin permisos directos');
select is((select count(*)::int from information_schema.columns
            where table_schema = 'public' and table_name = 'comment_reactions'
              and (data_type like 'timestamp%' or data_type in ('date', 'time without time zone', 'time with time zone'))),
          0, 'sin columnas de fecha');
select ok(not has_function_privilege('anon', 'public.set_comment_reaction(uuid, text)', 'execute'), 'anon no ejecuta');
select ok(not has_function_privilege('authenticated', 'public.comment_visible(uuid, uuid, public.rating_kind)', 'execute')
          and not has_function_privilege('authenticated', 'public.comment_reaction_json(uuid, uuid)', 'execute'),
          'internas sin grant');

-- votos
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.submit_ballot('c8300000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1));
select public.submit_ballot('c8300000-0000-0000-0000-000000000002', (select r from papeletas where n = 1), (select a from papeletas where n = 1));
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select public.submit_ballot('c8300000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), (select a from papeletas where n = 2));
select public.submit_ballot('c8300000-0000-0000-0000-000000000002', (select r from papeletas where n = 2), (select a from papeletas where n = 2));
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select public.submit_ballot('c8300000-0000-0000-0000-000000000001', (select r from papeletas where n = 3), (select a from papeletas where n = 3));
reset role;

-- claves (lectura como superusuario solo para el test)
create temp table keys as
select r.match_id m, coalesce(r.comment, 'sin_' || (select username from public.players where id = r.target_id)) c,
       r.comment_key k, r.id
  from public.ratings r where r.match_id in ('c8300000-0000-0000-0000-000000000001', 'c8300000-0000-0000-0000-000000000002');
grant select on keys to authenticated;

-- 2. comment_key
select ok((select bool_and(k is not null and k <> id and substr(k::text, 15, 1) = '4') from keys), 'comment_key v4 y distinta de id');
select is((select count(distinct k)::int from keys), (select count(*)::int from keys), 'comment_key única');
select ok((select attnotnull from pg_attribute where attrelid = 'public.ratings'::regclass and attname = 'comment_key'), 'comment_key not null');

set local role authenticated;
-- 3. fallos
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select throws_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_4' and m = 'c8300000-0000-0000-0000-000000000001'), 'like')$$,
  '42501', null, 'no miembro');
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_4' and m = 'c8300000-0000-0000-0000-000000000001'), 'poop')$$,
  'P0001', 'Reacción no válida.', 'emoji fuera del set');
select throws_ok($$select public.set_comment_reaction(gen_random_uuid(), 'like')$$,
  'P0001', 'Comentario no disponible.', 'clave inventada');
select throws_ok($$select public.set_comment_reaction((select k from keys where c = 'sin_rx5'), 'like')$$,
  'P0001', 'Comentario no disponible.', 'valoración sin comentario');
select throws_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_1' and m = 'c8300000-0000-0000-0000-000000000001'), 'like')$$,
  'P0001', 'Comentario no disponible.', 'objetivo con < k valoraciones');
select throws_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_4' and m = 'c8300000-0000-0000-0000-000000000002'), 'like')$$,
  'P0001', 'Comentario no disponible.', 'en vivo con < k recibos');
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_4' and m = 'c8300000-0000-0000-0000-000000000001'), 'like')$$,
  'P0001', 'Comentario no disponible.', 'en vivo sin recibo propio');

-- 4/5/6. en vivo con recibo propio; una por persona; autoreacción (p1 escribió dice1_4)
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_4' and m = 'c8300000-0000-0000-0000-000000000001'), 'like')$$,
  'en vivo con recibo propio');
select public.set_comment_reaction((select k from keys where c = 'dice2_4' and m = 'c8300000-0000-0000-0000-000000000001'), 'fire');
select public.set_comment_reaction((select k from keys where c = 'dice2_4' and m = 'c8300000-0000-0000-0000-000000000001'), 'fire');
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice2_4'),
  '{"counts":null,"mine":"fire"}'::jsonb, 'una por persona, la última; en vivo counts null');
select lives_ok($$select public.set_comment_reaction((select k from keys where c = 'dice1_4' and m = 'c8300000-0000-0000-0000-000000000001'), 'fire')$$,
  'autoreacción permitida');
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice1_4'),
          (select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice2_4'),
  'autoreacción indistinguible');
select ok((select bool_and(x->'reactions' = '{"counts":null,"mine":"fire"}'::jsonb)
             from jsonb_array_elements(public.player_feedback('b8300000-0000-0000-0000-000000000004')->'comment_items') x
            where x->>'text' in ('dice1_4', 'dice2_4')), 'player_feedback: reacciones propias en vivo');
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice2_4'),
  '{"counts":null,"mine":null}'::jsonb, 'otro en vivo: ni recuento ni mine');
select public.set_comment_reaction((select k from keys where c = 'dice3_4'), 'wow');
select public.set_comment_reaction((select k from keys where c = 'dice3_4'), null);
select is((select reactions->'mine' from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice3_4'),
  'null'::jsonb, 'null borra');

-- 9. orden estable
select is((select array_agg(comment) from public.match_comments('c8300000-0000-0000-0000-000000000001')),
          (select array_agg(comment) from public.match_comments('c8300000-0000-0000-0000-000000000001')), 'orden estable');

-- 8. cierre: recuentos visibles, cualquier miembro reacciona
reset role;
update public.matches set voting_closes_at = now() - interval '1 second', finished = true
 where id = 'c8300000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_5' and m = 'c8300000-0000-0000-0000-000000000001'), 'clap')$$,
  'cerrada: miembro sin recibo reacciona');
select throws_ok($$select public.set_comment_reaction((select k from keys where c = 'dice2_1' and m = 'c8300000-0000-0000-0000-000000000001'), 'like')$$,
  'P0001', 'Comentario no disponible.', 'cerrada: objetivo con < k valoraciones');
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice2_4'),
  '{"counts":{"fire":1},"mine":null}'::jsonb, 'cerrada: recuento visible, mine null para otro');
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice1_4'),
  '{"counts":{"fire":1},"mine":null}'::jsonb, 'cerrada: autoreacción igual que cualquier otra');
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice3_4'),
  '{"counts":{},"mine":null}'::jsonb, 'cerrada: sin reacciones, recuento vacío');
select is((select x->'reactions' from jsonb_array_elements(public.player_feedback('b8300000-0000-0000-0000-000000000005')->'comment_items') x
            where x->>'text' = 'dice2_5'), '{"counts":{"clap":1},"mine":null}'::jsonb, 'player_feedback: recuento cerrado');
select ok(public.player_feedback('b8300000-0000-0000-0000-000000000004')->'comments' ? 'dice1_4', 'player_feedback conserva comments');
select is(jsonb_array_length(public.player_feedback('b8300000-0000-0000-0000-000000000004')->'comment_items'),
          jsonb_array_length(public.player_feedback('b8300000-0000-0000-0000-000000000004')->'comments'), 'mismo conjunto');
insert into res values ('mc', (select jsonb_agg(to_jsonb(x)) from public.match_comments('c8300000-0000-0000-0000-000000000001') x)),
                       ('pf', public.player_feedback('b8300000-0000-0000-0000-000000000004'));
select is((select array_agg(comment) from public.match_comments('c8300000-0000-0000-0000-000000000001')),
          (select array_agg(comment) from public.match_comments('c8300000-0000-0000-0000-000000000001')), 'orden estable cerrada');

-- 8b. cerrada: cambiar y quitar una reacción actualiza los recuentos (sin contar dos veces la propia)
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select public.set_comment_reaction((select k from keys where c = 'dice2_5' and m = 'c8300000-0000-0000-0000-000000000001'), 'like');
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice2_5'), '{"counts":{"like":1},"mine":"like"}'::jsonb, 'cerrada: cambiar reacción, recuento sin duplicar y mine propio');
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice2_5'), '{"counts":{"like":1},"mine":null}'::jsonb, 'cerrada: otro jugador ve el recuento cambiado');
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select public.set_comment_reaction((select k from keys where c = 'dice2_5' and m = 'c8300000-0000-0000-0000-000000000001'), null);
select set_config('request.jwt.claims', '{"sub":"a8300000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select reactions from public.match_comments('c8300000-0000-0000-0000-000000000001') where comment = 'dice2_5'), '{"counts":{},"mine":null}'::jsonb, 'cerrada: quitar la reacción vacía el recuento');

-- 7. sin autores ni ids
reset role;
select ok(not exists (select 1 from res, public.players p where res.j::text like '%' || p.id || '%'), 'sin player_id');
select ok(not exists (select 1 from res, keys where res.j::text like '%' || keys.id || '%'), 'sin ratings.id');
select ok(not exists (select 1 from public.ratings r join keys on r.id = keys.k), 'keys no son ratings.id');
select ok(exists (select 1 from res, keys where res.j::text like '%' || keys.k || '%'), 'las keys sí salen');

-- 10. cascade
select ok((select count(*) from public.comment_reactions cr join keys on keys.k = cr.comment_key
            where keys.m = 'c8300000-0000-0000-0000-000000000001') > 0, 'hay reacciones antes de borrar');
delete from public.matches where id = 'c8300000-0000-0000-0000-000000000001';
select is((select count(*)::int from public.comment_reactions cr join keys on keys.k = cr.comment_key), 0, 'borrar partido borra reacciones');

select * from finish();
rollback;
