begin;
create extension if not exists pgtap with schema extensions;
select plan(54);

-- 0114: El Rajitas semanal. Fechas relativas al lunes actual (Europe/Madrid): W1 = L-21, W2 = L-14, W3 = L-7.
update public.matches set published = false; -- aísla de la semilla
update public.records_cache set j = '[]'::jsonb where id = 1;
create temp table d as
select l - 21 w1, l - 14 w2, l - 7 w3, l
  from (select t - (extract(isodow from t)::int - 1) l from (select (now() at time zone 'Europe/Madrid')::date t) x) y;
grant select on d to authenticated;
create temp table res (k text primary key, j jsonb);
grant select, insert, update on res to authenticated;

insert into auth.users (id, email)
select ('a9614000-0000-0000-0000-00000000000' || n)::uuid, 'ps' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b9614000-0000-0000-0000-00000000000' || n)::uuid, ('a9614000-0000-0000-0000-00000000000' || n)::uuid,
       'ps' || n, 'PS' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 5 from generate_series(1, 5) n;
insert into public.players (id, username, display_name, positions, avatar_path, profile_completed)
values ('b9614000-0000-0000-0000-000000000007', 'ps7', 'PS7', '{MC}', 'x/a.png', true);

-- MA/MB en W1 (cerrados; DT de MA con cuenta, de MB sin cuenta), MC en W3 terminado con votación abierta y sin votos.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at, goals_for, goals_against,
                            coach_player_id, created_by)
select 'c9614000-0000-0000-0000-000000000001'::uuid, w1 + 1, '00:00'::time, 'SemA', true, true, now() - interval '1 hour', 1, 9,
       'b9614000-0000-0000-0000-000000000002'::uuid, 'b9614000-0000-0000-0000-000000000005'::uuid from d
union all
select 'c9614000-0000-0000-0000-000000000002', w1 + 3, '00:00', 'SemB', true, true, now() - interval '1 hour', 2, 1,
       'b9614000-0000-0000-0000-000000000007', 'b9614000-0000-0000-0000-000000000005' from d
union all
select 'c9614000-0000-0000-0000-000000000003', w3 + 2, '00:00', 'SemC', true, true, now() + interval '1 day', 0, 0,
       null, 'b9614000-0000-0000-0000-000000000005' from d;

-- admin_locked: press_generate no toca estas noticias de prueba.
insert into public.news (event_key, kind, match_id, player_ids, params, admin_locked) values
  ('t:portada:A', 'portada', 'c9614000-0000-0000-0000-000000000001', '{}', '{"gf":1,"ga":9}', true),
  ('t:portada:B', 'portada', 'c9614000-0000-0000-0000-000000000002', '{}', '{"gf":2,"ga":1}', true);

-- 1. seguridad
select ok((select bool_and(relrowsecurity) from pg_class where oid in ('public.press_issues'::regclass,
           'public.press_issue_items'::regclass, 'public.press_coach_questions'::regclass)), 'RLS activo');
select is((select count(*)::int from pg_policies where tablename in ('press_issues', 'press_issue_items', 'press_coach_questions')),
          0, 'sin políticas');
select ok(not exists (select 1 from unnest(array['anon', 'authenticated']) r,
                       unnest(array['public.press_issues', 'public.press_issue_items', 'public.press_coach_questions']) t,
                       unnest(array['select', 'insert', 'update', 'delete']) p
                       where has_table_privilege(r, t, p)), 'sin permisos directos');
select ok(not exists (select 1 from unnest(array['public.press_week_of(uuid)', 'public.press_priority(text,jsonb)',
                         'public.press_magnitude(text,jsonb)', 'public.press_week_pending(date)', 'public.press_week_season(date)',
                         'public.press_next_week()', 'public.press_issue_build(uuid,date)',
                         'public.press_week_decide(date,boolean,text)', 'public.press_weekly()', 'public.press_generate_full()', 'public.press_issue_json(uuid)',
                         'public.press_coach_lock(uuid)', 'public.press_item(uuid)']) f
                       where has_function_privilege('authenticated', f, 'execute')), 'internas sin grant');
select ok((select bool_and(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'))
             from unnest(array['public.press_issue(uuid)', 'public.press_issues(smallint,text,uuid,uuid,int,int)',
                   'public.my_coach_questions()', 'public.answer_coach_question(uuid,text)', 'public.decline_coach_question(uuid)',
                   'public.press_issues_admin()', 'public.press_week_resolve(date,text)', 'public.set_press_issue_state(uuid,text)',
                   'public.set_press_issue_cover(uuid,uuid)', 'public.set_coach_question_hidden(uuid,boolean)']) f), 'RPC con grant');
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']) from pg_proc p
            where p.pronamespace = 'public'::regnamespace
              and p.proname in ('press_week_of', 'press_priority', 'press_magnitude', 'press_week_pending', 'press_week_season',
                                'press_next_week', 'press_issue_build', 'press_week_decide', 'press_weekly', 'press_generate_full', 'press_issue_json',
                                'press_issue', 'press_issues', 'my_coach_questions', 'press_coach_lock', 'answer_coach_question',
                                'decline_coach_question', 'press_issues_admin', 'press_week_resolve', 'set_press_issue_state',
                                'set_press_issue_cover', 'set_coach_question_hidden')), 'security definer + search_path vacío');

-- 2. dos partidos en la semana: un ordinario, portada la de mayor prioridad (goleada).
select ok(public.press_week_decide((select w1 from d), false) is not null, 'W1 publicada');
select is((select count(*)::int from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
            where i.week_start = (select w1 from d) and it.ord is not null), 2, 'W1 con las dos portadas');
select is((select n.event_key from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
             join public.news n on n.id = it.news_id where i.week_start = (select w1 from d) and it.ord = 1), 't:portada:A', 'portada = goleada');
select is((select serial from public.press_issues where week_start = (select w1 from d)), 1, 'N.º 1');

-- 7. idempotente
select is(public.press_week_decide((select w1 from d), false), (select id from public.press_issues where week_start = (select w1 from d)),
          'decidir de nuevo devuelve el mismo');
select is((select count(*)::int from public.press_issues), 1, 'un solo ejemplar');

-- 5. semana vacía -> omitida sin número
select ok(public.press_week_decide((select w2 from d), false) is not null, 'W2 decidida');
select ok((select state = 'omitted' and serial is null from public.press_issues where week_start = (select w2 from d)), 'W2 omitida');

-- 4. W3 con votación abierta -> pendiente
insert into public.news (event_key, kind, match_id, player_ids, params, admin_locked)
select 't:mision:' || n, 'mision', 'c9614000-0000-0000-0000-000000000003'::uuid, array['b9614000-0000-0000-0000-000000000001'::uuid],
       '{}'::jsonb, true from generate_series(1, 3) n
union all
select 't:reto:' || lpad(n::text, 2, '0'), 'reto', 'c9614000-0000-0000-0000-000000000003', '{}', '{}', true from generate_series(1, 10) n
union all -- 9. tardía anclada a W1 (ya publicada)
select 't:mercado:A', 'mercado', 'c9614000-0000-0000-0000-000000000001', '{}', '{}', true;
select ok(public.press_week_pending((select w3 from d)), 'W3 pendiente');
select is(public.press_week_decide((select w3 from d), false), null, 'pendiente: no publica');

-- 6. cerrada sin votantes: no bloquea
update public.matches set voting_closes_at = now() - interval '1 minute' where id = 'c9614000-0000-0000-0000-000000000003';
select ok(public.press_week_decide((select w3 from d), false) is not null, 'cerrada sin k votantes no bloquea');
select is((select serial from public.press_issues where week_start = (select w3 from d)), 2, 'número siguiente sin hueco');

-- 8. topes y 9. tardía
select is((select count(*)::int from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
            where i.week_start = (select w3 from d) and it.ord is not null), 10, 'máximo 10');
select is((select count(*)::int from public.press_issue_items where reason = 'max_10'), 3, 'descartadas por tope');
select is((select count(*)::int from public.press_issue_items where reason = 'cap_persona'), 1, 'máx. 2 por persona');
select is((select i.week_start from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
             join public.news n on n.id = it.news_id where n.event_key = 't:mercado:A'), (select w3 from d), 'tardía al siguiente número');

-- 3. la semana en curso no se publica antes del lunes
insert into public.news (event_key, kind, match_id, params, admin_locked) values ('t:hoy', 'reto', null, '{}', true);
update public.press_state set weekly_run = '-infinity' where id;
select public.press_weekly();
select is((select count(*)::int from public.press_issues where week_start = (select l from d)), 0, 'semana en curso sin ejemplar');

-- 13. no miembro
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select throws_ok($$ select public.press_issue() $$, '42501', null, 'no miembro -> 42501');

-- lectura como jugador (dispara press_weekly: DT de MA)
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into res select 'i', public.press_issue();
select is((select (j->>'serial')::int from res where k = 'i'), 2, 'press_issue = último ordinario');
reset role;
-- 12. DT: 3 preguntas en MA (DT con cuenta), ninguna en MB (sin cuenta), entrevistas intactas
select is((select count(*)::int from public.press_coach_questions where match_id = 'c9614000-0000-0000-0000-000000000001'), 3, 'DT: 3 preguntas');
select is((select count(*)::int from public.press_coach_questions where match_id <> 'c9614000-0000-0000-0000-000000000001'), 0, 'DT sin cuenta: ninguna');
select is((select count(*)::int from public.press_interviews where match_id::text like 'c9614000%'), 0, 'press_interviews intacta');

-- 10. portada anulada -> sube la siguiente, mismo número
update public.news set status = 'void'
 where id = (select it.news_id from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
              where i.week_start = (select w3 from d) and it.ord = 1);
insert into public.news_reactions (news_id, player_id, emoji)
select it.news_id, 'b9614000-0000-0000-0000-000000000003', 'haha'
  from public.press_issue_items it join public.press_issues i on i.id = it.issue_id where i.week_start = (select w3 from d) and it.ord = 2;
insert into public.press_interviews (match_id, player_id, question_key, deadline) values
  ('c9614000-0000-0000-0000-000000000001', 'b9614000-0000-0000-0000-000000000001', 'mvp', now() + interval '1 day'),
  ('c9614000-0000-0000-0000-000000000002', 'b9614000-0000-0000-0000-000000000001', 'mvp', now() - interval '1 minute');
create temp table ids as select (select id from public.press_issues where week_start = (select w3 from d)) w3i,
  (select id from public.press_interviews where match_id = 'c9614000-0000-0000-0000-000000000001') iv1,
  (select id from public.press_interviews where match_id = 'c9614000-0000-0000-0000-000000000002') iv2,
  (select it.news_id from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
    where i.week_start = (select w3 from d) and it.ord = 2) n2;
grant select on ids to authenticated;
set local role authenticated;
update res set j = public.press_issue() where k = 'i';
select is((select j->'items'->0->>'id' from res where k = 'i'),
          (select n2::text from ids), 'portada anulada: sube la siguiente');
-- 14. anonimato de reacciones
select ok((select j::text not like '%b9614000-0000-0000-0000-000000000003%' from res where k = 'i')
          and public.press_issues()::text not like '%b9614000-0000-0000-0000-000000000003%', 'sin autor de reacciones');

-- 11. entrevista: responder, re-responder, declinar en plazo; caducada y ajena fallan
select lives_ok($$ select public.answer_interview((select iv1 from ids), 'Uno');
                   select public.answer_interview((select iv1 from ids), 'Dos');
                   select public.decline_interview((select iv1 from ids)) $$,
                'responder, re-responder y declinar en plazo');
select throws_ok($$ select public.answer_interview((select iv2 from ids), 'Tarde') $$,
                 'La entrevista ha caducado.', 'tras el plazo no');
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select public.answer_interview((select iv1 from ids), 'X') $$,
                 'Entrevista no disponible.', 'ajena no');
select lives_ok($$ select public.answer_coach_question((select id from public.my_coach_questions() limit 1), 'Míster') $$, 'DT responde');

-- 13. oculto: null para jugador, visible para admin
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select public.set_press_issue_state((select w3i from ids), 'hidden');
select ok(public.press_issue((select w3i from ids)) is not null
          and public.press_issues_admin()::text not like '%b9614000-0000-0000-0000-000000000003%', 'admin ve el oculto');
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.press_issue((select w3i from ids)), null, 'jugador no ve el oculto');

-- 15. DT: responder y declinar retira el texto de todas las salidas
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select ok(public.press_issues_admin()::text like '%Míster%', 'admin ve la respuesta del DT');
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ select public.decline_coach_question((select id from public.my_coach_questions() where answer = 'Míster')) $$, 'DT declina');
select ok(not exists (select 1 from public.my_coach_questions() where answer is not null), 'retirada para el propio DT');
reset role;
create temp table w1i as select id from public.press_issues where week_start = (select w1 from d);
grant select on w1i to authenticated;
select is((select count(*)::int from public.press_coach_questions where answer is not null), 0, 'declinar borra el texto');
set local role authenticated;
select ok(public.press_issue((select id from w1i))::text like '%"declined"%', 'el ejemplar de W1 incluye la pregunta declinada');
select ok(public.press_issue((select id from w1i))::text not like '%Míster%' and public.press_issues()::text not like '%Míster%',
          'retirada para los miembros');
select set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select ok(public.press_issues_admin()::text not like '%Míster%', 'retirada para el admin');
reset role;

-- 16. W3 solo se decide con una generación completa. MD (W3, 3 recibos) acaba de cerrar y aún no tiene noticias.
delete from public.press_issues where week_start = (select w3 from d);
delete from public.news where event_key like 't:%' and event_key not like 't:portada:%';
insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at, goals_for, goals_against, created_by)
select 'c9614000-0000-0000-0000-000000000004', w3 + 3, '00:00', 'SemD', true, true, now() - interval '1 second', 3, 0,
       'b9614000-0000-0000-0000-000000000005' from d;
insert into public.ballots (match_id, voter_id)
select 'c9614000-0000-0000-0000-000000000004', ('b9614000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 3) n;
create function pg_temp.leer(p_last timestamptz) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  update public.press_state set last_run = p_last, weekly_run = '-infinity', complete_run = '-infinity' where id;
  perform set_config('request.jwt.claims', '{"sub":"a9614000-0000-0000-0000-000000000001","role":"authenticated"}', true);
  v := public.press_issue();
  return v;
end $$;
create function pg_temp.w3n() returns int language sql as $$
  select count(*)::int from public.press_issues where week_start = (select w3 from d) $$;
create function pg_temp.portada_d() returns int language sql as $$
  select count(*)::int from public.news where event_key = 'portada:c9614000-0000-0000-0000-000000000004' $$;

-- a) dentro del TTL
select is((pg_temp.leer(now() - interval '1 minute')->>'pending')::boolean, true, 'TTL: la semana sigue pendiente');
select is(pg_temp.w3n(), 0, 'TTL: no se consolida');

-- b1) falla la sección de noticias
create function pg_temp.falla() returns trigger language plpgsql as $$ begin raise exception 'fallo simulado'; end $$;
create trigger falla before insert on public.news for each row execute function pg_temp.falla();
select pg_temp.leer('-infinity');
select is(pg_temp.w3n(), 0, 'fallo en noticias: no se consolida');
drop trigger falla on public.news;

-- b2) falla un paso previo: hay portada, pero la generación no es completa
create temp table orig as select pg_get_functiondef('public.contract_sync()'::regprocedure) f;
create or replace function public.contract_sync() returns void language plpgsql volatile security definer set search_path = ''
  as $$ begin raise exception 'fallo simulado'; end $$;
select pg_temp.leer('-infinity');
select is(pg_temp.portada_d(), 1, 'fallo parcial: la portada sí se generó');
select is(pg_temp.w3n(), 0, 'fallo parcial: no se consolida');
do $$ begin execute (select f from orig); end $$;

-- reintento con generación completa
select is((pg_temp.leer('-infinity')->>'pending')::boolean, false, 'reintento: nada pendiente');
select is((select state from public.press_issues where week_start = (select w3 from d)), 'published', 'reintento: W3 publicada');
select ok(pg_temp.portada_d() = 1 and not exists (select 1 from public.news n where n.status = 'published'
                     and public.press_week_of(n.id) <= (select w3 from d)
                     and not exists (select 1 from public.press_issue_items it where it.news_id = n.id)), 'con todas sus noticias');
select is((select count(*)::int from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
             join public.news n on n.id = it.news_id
            where i.week_start = (select w3 from d) and n.event_key = 'portada:c9614000-0000-0000-0000-000000000004'), 1,
          'incluye la portada del último partido');

-- 0178: la copia de récords cita un partido borrado. No rompe la generación ni sube la línea base.
update public.records_cache set j = '[{"key":"goles_favor","value":99,"dir":"max","times_broken":1,
  "holders":[{"match_id":"c9614000-0000-0000-0000-0000000000ff"}]}]'::jsonb where id = 1;
update public.press_state set record_base = '{"goles_favor":1}' where id;
select lives_ok($$ select public.press_records_forma() $$, 'récord de un partido borrado: no falla');
select is((select record_base->>'goles_favor' from public.press_state), '1', 'ni mueve la línea base');

select * from finish();
rollback;
