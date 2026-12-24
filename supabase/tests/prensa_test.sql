begin;
create extension if not exists pgtap with schema extensions;
update private.mission_seed set since = '-infinity'; -- tests: partidos de prueba anteriores al corte
select plan(39);

-- 0096: sala de prensa. p1..p4 juegan M1 (se cierra) y M2 (abierta). a6: usuario sin jugador.
insert into auth.users (id, email)
select ('a9600000-0000-0000-0000-00000000000' || n)::uuid, 'pr' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b9600000-0000-0000-0000-00000000000' || n)::uuid, ('a9600000-0000-0000-0000-00000000000' || n)::uuid,
       'pr' || n, 'PR' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 5 from generate_series(1, 5) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, goals_for, goals_against, created_by) values
  ('c9600000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Prensa1', true, now() + interval '1 day', 1, 9,
   'b9600000-0000-0000-0000-000000000005'),
  ('c9600000-0000-0000-0000-000000000002', current_date - 2, '00:00', 'Prensa2', true, now() + interval '1 day', 2, 0,
   'b9600000-0000-0000-0000-000000000005');
insert into public.attendance (match_id, player_id, role)
select m, ('b9600000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 4) n,
       unnest(array['c9600000-0000-0000-0000-000000000001', 'c9600000-0000-0000-0000-000000000002']::uuid[]) m;

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v, (select jsonb_agg(jsonb_build_object('target_id', 'b9600000-0000-0000-0000-00000000000' || t, 'kind', 'player',
                                               'score', case t when 1 then 9 when 3 then 3 else 6 end))
             from generate_series(1, 4) t where t <> v),
       jsonb_build_object('mvp', 'b9600000-0000-0000-0000-00000000000' || case when v = 1 then 2 else 1 end,
                          'dandy', 'b9600000-0000-0000-0000-00000000000' || case when v = 2 then 4 else 2 end,
                          'vaya_dia', 'b9600000-0000-0000-0000-00000000000' || case when v = 3 then 4 else 3 end)
  from generate_series(1, 4) v;
grant select on papeletas to authenticated;
create temp table res (k text primary key, j jsonb);
grant select, insert, update on res to authenticated;

-- 1. tablas privadas
select ok((select bool_and(relrowsecurity) from pg_class
            where oid in ('public.news'::regclass, 'public.press_interviews'::regclass, 'public.news_reactions'::regclass)), 'RLS activo');
select ok(not exists (select 1 from unnest(array['anon', 'authenticated']) r,
                       unnest(array['public.news', 'public.press_interviews', 'public.news_reactions']) t,
                       unnest(array['select', 'insert', 'update', 'delete']) p
                       where has_table_privilege(r, t, p)), 'sin permisos directos');
select is((select count(*)::int from information_schema.columns
            where table_schema = 'public' and table_name = 'news_reactions'
              and (data_type like 'timestamp%' or data_type in ('date', 'time without time zone', 'time with time zone'))),
          0, 'news_reactions sin fecha');
select ok(not has_function_privilege('authenticated', 'public.press_generate()', 'execute')
          and not has_function_privilege('authenticated', 'public.press_item(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.press_interview_lock(uuid)', 'execute'), 'internas sin grant');
select ok(not has_function_privilege('anon', 'public.press_feed(int, int)', 'execute')
          and not has_function_privilege('anon', 'public.set_news_reaction(uuid, text)', 'execute'), 'anon no ejecuta');

-- votos en M1 y M2 (abiertas)
set local role authenticated;
do $$ begin
  for v in 1..4 loop
    perform set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-00000000000' || v || '","role":"authenticated"}', true);
    perform public.submit_ballot('c9600000-0000-0000-0000-000000000001', (select r from papeletas where n = v), (select a from papeletas where n = v));
    perform public.submit_ballot('c9600000-0000-0000-0000-000000000002', (select r from papeletas where n = v), (select a from papeletas where n = v));
  end loop;
end $$;

-- 2. nada antes del cierre
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(jsonb_array_length(public.press_feed()), 0, 'sin noticias con la votación abierta');
select is((select count(*)::int from public.my_press_interviews()), 0, 'sin entrevistas con la votación abierta');
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok('select public.press_feed()', '42501', null, 'no miembro');
reset role;

-- se cierra M1; reto pendiente en M1 (nunca debe salir)
update public.matches set voting_closes_at = now() - interval '1 minute', finished = true
 where id = 'c9600000-0000-0000-0000-000000000001';
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status)
values ('c9600000-0000-0000-0000-000000000001', 'b9600000-0000-0000-0000-000000000001',
        'b9600000-0000-0000-0000-000000000002', 'paquetes', 1, 'pending');
update public.press_state set last_run = '-infinity'; -- TTL: forzar nueva generación

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into res values ('f1', public.press_feed());
select is((select count(*)::int from res, jsonb_array_elements(j) e where e->>'kind' = 'portada'), 1, 'una portada por jornada cerrada');
select ok((select bool_and(e->>'match_id' = 'c9600000-0000-0000-0000-000000000001') from res, jsonb_array_elements(j) e),
          'solo el partido cerrado');
select is((select count(*)::int from res, jsonb_array_elements(j) e where e->>'kind' = 'reto'), 0, 'reto pendiente no sale');
select is((select count(*)::int from res, jsonb_array_elements(j) e where e->>'kind' = 'mision'), 0, 'sin misiones sin revelar');
select is((select e->'params'->'awards'->'mvp'->>'id' from res, jsonb_array_elements(j) e where e->>'kind' = 'portada'),
          'b9600000-0000-0000-0000-000000000001', 'MVP en la portada');
select ok((select not (e::text ~ '(ballot|recibo|n_ratings|comment)') from res, jsonb_array_elements(j) e where e->>'kind' = 'portada'),
          'sin recibos ni comentarios en la noticia');
select is(jsonb_array_length(public.press_feed()), (select jsonb_array_length(j) from res where k = 'f1'), 'sin duplicados al recalcular');
reset role;
select is((select count(*)::int from public.news where match_id = 'c9600000-0000-0000-0000-000000000001' and kind = 'portada'), 1,
          'una sola fila de portada');
create temp table nid as select id from public.news where kind = 'portada' and match_id = 'c9600000-0000-0000-0000-000000000001';
grant select on nid to authenticated;

-- 3. reacciones
set local role authenticated;
select throws_ok($$select public.set_news_reaction((select id from nid), 'poop')$$, 'P0001', 'Reacción no válida.', 'emoji inválido');
select throws_ok($$select public.set_news_reaction(gen_random_uuid(), 'like')$$, 'P0001', 'Noticia no disponible.', 'noticia inventada');
select lives_ok($$select public.set_news_reaction((select id from nid), 'haha')$$, 'p1 (protagonista) reacciona a su noticia');
select lives_ok($$select public.set_news_reaction((select id from nid), 'fire')$$, 'cambia de emoji');
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_news_reaction((select id from nid), 'fire')$$, 'p2 reacciona');
insert into res values ('n1', public.press_news((select id from nid)));
select is((select j->'reactions' from res where k = 'n1'), '{"counts": {"fire": 2}, "mine": "fire"}'::jsonb,
          'solo recuentos y la propia (un voto por persona)');
select ok(not ((select j from res where k = 'n1')->'reactions' ? 'players'), 'nadie ve quién reaccionó');

-- 4. revisión al corregir conserva reacciones
reset role;
update public.matches set goals_for = 2 where id = 'c9600000-0000-0000-0000-000000000001';
-- TTL: dentro de los 3 min un miembro no regenera (la revisión no sube); después, sí.
set local role authenticated;
select is((public.press_news((select id from nid))->>'revision')::int, 1, 'TTL: dos llamadas seguidas no regeneran');
reset role;
update public.press_state set last_run = now() - interval '4 minutes';
set local role authenticated;
insert into res values ('n2', public.press_news((select id from nid)));
select is(((select j from res where k = 'n2')->>'revision')::int, 2, 'rectificación sube revisión');
select is((select j->'reactions'->'counts' from res where k = 'n2'), '{"fire": 2}'::jsonb, 'reacciones conservadas');

-- 5. entrevistas
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into res values ('i1', (select to_jsonb(i) from public.my_press_interviews() i limit 1));
select is((select j->>'question_key' from res where k = 'i1'), 'mvp', 'entrevista al MVP');
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.answer_interview((select (j->>'id')::uuid from res where k = 'i1'), 'hola')$$,
  'P0001', 'Entrevista no disponible.', 'solo el entrevistado');
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.answer_interview((select (j->>'id')::uuid from res where k = 'i1'), repeat('x', 301))$$,
  'P0001', 'La respuesta debe tener entre 1 y 300 caracteres.', '<= 300');
select lives_ok($$select public.answer_interview((select (j->>'id')::uuid from res where k = 'i1'), '<b>gracias</b><script>x</script>')$$,
  'responde con HTML');
-- 0114: editable hasta el plazo.
select lives_ok($$select public.answer_interview((select (j->>'id')::uuid from res where k = 'i1'), '<b>gracias</b><script>x</script>')$$,
  'editable hasta el plazo');
select is((select i->>'answer' from jsonb_array_elements(public.press_news((select id from nid))->'interviews') i
            where i->>'question_key' = 'mvp'), '<b>gracias</b><script>x</script>', 'HTML guardado tal cual');
reset role;
update public.press_interviews set deadline = now() - interval '1 second'
 where match_id = 'c9600000-0000-0000-0000-000000000001' and question_key = 'dandy';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.my_press_interviews() where question_key = 'dandy'), 'expired', 'caduca al leer');
select throws_ok($$select public.decline_interview((select id from public.my_press_interviews() where question_key = 'dandy'))$$,
  'P0001', 'La entrevista ha caducado.', 'caducada no se declina');

-- 6. admin
select throws_ok($$select public.set_news_status((select id from nid), 'hidden')$$, '42501', null, 'solo admin modera');
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select public.set_news_status((select id from nid), 'hidden');
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from jsonb_array_elements(public.press_feed()) e where e->>'kind' = 'portada'), 0, 'oculta no sale');
select set_config('request.jwt.claims', '{"sub":"a9600000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$select public.set_news_status((select id from nid), 'void')$$, 'P0001', 'Estado no válido.', 'void solo para la generación');
reset role;
update public.matches set goals_for = 3 where id = 'c9600000-0000-0000-0000-000000000001';
set local role authenticated;
select public.press_admin(); -- el admin regenera sin TTL (rectifica parámetros)
select is((public.press_news((select id from nid)))->>'status',
          'hidden', 'la ocultada por el admin no reaparece al regenerar');
select ok(((public.press_news((select id from nid)))->>'revision')::int >= 3, 'se sigue rectificando aunque esté oculta');

select * from finish();
rollback;
