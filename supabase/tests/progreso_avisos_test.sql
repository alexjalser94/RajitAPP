begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0166: avisos y prensa de XP, ADN, trofeos y rajadas. Libro, obtenciones, cortes y congelados escritos a mano:
-- se prueba qué avisa, qué se publica y qué no sale nunca. p1 admin, p2-p5 jugadores.
select ok(not has_function_privilege('anon', f, 'execute') and not has_function_privilege('authenticated', f, 'execute'), f || ' interna')
  from unnest(array['public.xp_rank_no(bigint)', 'public.progress_events_sync(boolean)', 'public.adn_changes()',
                    'public.notif_derive_progress()', 'public.press_progress()']) f;
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.proconfig @> array['search_path=""']
             and p.proname in ('xp_rank_no', 'progress_events_sync', 'adn_changes', 'notif_derive_progress', 'press_progress')), 5, 'definer y search_path vacío');
select ok((select relrowsecurity from pg_class where oid = 'public.progress_events'::regclass)
          and not exists (select 1 from pg_policy where polrelid = 'public.progress_events'::regclass)
          and not exists (select 1 from unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete']) p
                           where has_table_privilege(r, 'public.progress_events', p)), 'RLS sin políticas ni grants');
select ok(not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('progress_events_sync', 'adn_changes', 'notif_derive_progress', 'press_progress')
             and p.prosrc ~* '\m(ratings|ballots|award_votes|month_votes|comment_reactions|xp_vote)\M|private\.'), 'no lee votos, recibos ni reacciones');
select is((select array_agg(public.xp_rank_no(x) order by x) from unnest(array[0, 423, 424, 4524, 29303, 29304, 293040 + 29304]::bigint[]) x),
  array[1, 1, 5, 30, 90, 1001, 10100], 'orden de rango: el prestigio nunca baja');

create function pg_temp.p(i int) returns uuid language sql immutable as $$ select ('b1660000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.c(i int) returns uuid language sql immutable as $$ select ('c1660000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
delete from public.matches where id is not null;
delete from public.press_issues where id is not null;
delete from public.seasons where id is not null;
update public.players set is_admin = false where is_admin;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (986, '2001/02', current_date - 200, current_date + 100);
insert into auth.users (id, email)
select ('a1660000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x166_' || i || '@rajitapp.vercel.app' from generate_series(1, 5) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select pg_temp.p(i), ('a1660000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x166_' || i, 'X166_' || i, '{MC}'::public.player_position[], 'x/a.png', true, i = 1
  from generate_series(1, 5) i;
create function pg_temp.xp(i int, k text, a int) returns void language sql as $$
  insert into public.xp_entries (player_id, key, rule, family, amount) values (pg_temp.p(i), k, 'test', 'test', a) $$;
create function pg_temp.occ(i int, t text, a int, b int) returns void language sql as $$
  insert into public.player_trophies (player_id, trophy_key) values (pg_temp.p(i), t) on conflict do nothing;
  insert into public.trophy_occurrences (player_id, trophy_key, occ_key) select pg_temp.p(i), t, 'b' || n from generate_series(a, b) n $$;
create function pg_temp.n(k text, i int) returns int language sql as $$
  select count(*)::int from public.notifications where kind = k and player_id = pg_temp.p(i) $$;
create function pg_temp.news(k text) returns text language sql as $$
  select coalesce(string_agg(event_key, ' ' order by event_key), '') from public.news where kind = k and status = 'published' $$;

-- Lo ya cierto al migrar: ni aviso ni noticia. p2 en Prestigio 1, p3 con un diamante.
select pg_temp.xp(2, 'a', 29304), pg_temp.occ(3, 'raj_risa', 1, 40);
select public.progress_events_sync(true);
select public.notif_derive_global();
select is((select count(*)::int from public.notifications where kind in ('xp_rango', 'trofeo_grado', 'adn_cambio')), 0, 'histórico: sin avisos');
select is(public.press_cron(), true, 'press_cron');
select is((select count(*)::int from public.news where kind in ('adn', 'xp', 'trofeo', 'rajada')), 0, 'histórico: sin noticias');

-- XP: varios rangos de golpe = un aviso con el final. Por debajo del nivel 30, sin noticia.
select pg_temp.xp(3, 'a', 4524), pg_temp.xp(4, 'a', 500), pg_temp.xp(5, 'a', 29304);
insert into public.push_subscriptions (player_id, endpoint, p256dh, auth)
values (pg_temp.p(3), 'https://fcm.googleapis.com/fcm/send/x166', repeat('A', 87), repeat('a', 22));
select ok(public.notif_derive_global() > 0, 'el barrido deriva');
select is((select params from public.notifications where kind = 'xp_rango' and player_id = pg_temp.p(3)), '{"no": 30, "level": 30, "prestige": 0}', 'solo el rango final');
select is((select count(*)::int from public.push_deliveries d join public.notifications n on n.id = d.notification_id where n.kind = 'xp_rango'), 1, 'con push');
select public.press_cron();
select is(pg_temp.news('xp'), 'xp:' || pg_temp.p(3) || ':30 xp:' || pg_temp.p(5) || ':1001', 'noticia desde el nivel 30 y por prestigio');
select is((select params->>'up' from public.news where event_key = 'xp:' || pg_temp.p(5) || ':1001'), 'true', 'prestigio');
select is(public.notif_derive_global(), 0, 'repetir no duplica avisos');
select public.press_cron();
select is((select count(*)::int from public.news where kind = 'xp' and revision = 1), 2, 'repetir no duplica ni rectifica noticias');

-- Rectificación: baja y vuelve. Ni aviso ni noticia nuevos; mientras no se cumple, ni se envía ni se publica.
update public.xp_entries set amount = 100 where player_id = pg_temp.p(3);
select ok(not (select public.notif_valid(kind, match_id, ref_id, player_id) from public.notifications where kind = 'xp_rango' and player_id = pg_temp.p(3)), 'rango deshecho: no se envía');
select public.notif_derive_global();
select public.press_cron();
select is((select status from public.news where event_key = 'xp:' || pg_temp.p(3) || ':30'), 'void', 'rango deshecho: noticia anulada');
update public.xp_entries set amount = 4600 where player_id = pg_temp.p(3);
select public.notif_derive_global();
select public.press_cron();
select is(pg_temp.n('xp_rango', 3), 1, 'restituido: ningún aviso nuevo');
select ok((select public.notif_valid(kind, match_id, ref_id, player_id) from public.notifications where kind = 'xp_rango' and player_id = pg_temp.p(3)), 'vigente: se envía');
select is((select count(*)::int from public.news where kind = 'xp'), 2, 'restituido: vuelve la misma noticia');
update public.news set status = 'hidden', admin_locked = true where event_key = 'xp:' || pg_temp.p(3) || ':30';
select public.press_cron();
select is((select status from public.news where event_key = 'xp:' || pg_temp.p(3) || ':30'), 'hidden', 'lo que oculta el admin se respeta');

-- Votar no cambia nada: con la temporada abierta el libro no abona el voto y aquí no se mira ningún recibo.
create temp table foto as select (select count(*) from public.notifications) n, (select md5(string_agg(w::text, '|' order by w.id)) from public.news w) h;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values (pg_temp.c(1), current_date - 1, 'R166', true, true, 1, 0, now() + interval '1 day', pg_temp.p(1));
insert into public.ballots (match_id, voter_id) values (pg_temp.c(1), pg_temp.p(4));
select public.notif_derive_progress();
select set_config('request.jwt.claims', '{"sub":"a1660000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.press_progress();
select ok((select f.n = (select count(*) from public.notifications)
              and f.h = (select md5(string_agg(w::text, '|' order by w.id)) from public.news w) from foto f), 'un recibo nuevo no mueve avisos ni noticias');

-- Trofeos: agrupados por día; la primera obtención no avisa; un privado solo a su dueño y nunca en prensa.
select pg_temp.occ(4, 'raj_risa', 1, 2);
select public.notif_derive_global();
select is(pg_temp.n('trofeo_grado', 4), 0, 'Madera no avisa');
select pg_temp.occ(4, 'raj_risa', 3, 10);
select public.notif_derive_global();
select is((select params->'items' from public.notifications where kind = 'trofeo_grado' and player_id = pg_temp.p(4)),
  '[{"key": "raj_risa", "label": "Tiene su gracia", "grade": 4}]', 'ascenso múltiple: el último grado');
update public.notifications set read_at = now() where player_id = pg_temp.p(4);
select is((select count(*)::int from public.trophies where key = 'el_pupas' and private and scale is not null), 1, 'el_pupas: privado con grados');
select pg_temp.occ(4, 'el_pupas', 1, 100), pg_temp.occ(5, 'raj_risa', 1, 40);
select public.notif_derive_global();
select is((select concat(count(*), ' ', max(jsonb_array_length(params->'items')), ' ', bool_and(read_at is null)) from public.notifications
            where kind = 'trofeo_grado' and player_id = pg_temp.p(4)), '1 2 t', 'mismo día: el aviso se amplía y vuelve a sin leer');
select is((select count(*)::int from public.notifications where params::text like '%pupas%' and player_id <> pg_temp.p(4)), 0, 'el privado, solo a su dueño');
select public.press_cron();
select is(pg_temp.news('trofeo'), 'diamante:' || pg_temp.p(5) || ':raj_risa', 'Diamante público sí; privado e histórico no');
select ok(not exists (select 1 from public.news where (event_key || params::text) ~* 'pupas'), 'ninguna noticia nombra el privado');
select is((select params from public.news where kind = 'trofeo'), '{"emoji": "😂", "label": "Tiene su gracia"}', 'sin la condición');
update public.trophies set private = true where key = 'raj_risa';
select public.press_cron();
select is(pg_temp.news('trofeo'), '', 'si pasa a privado, se retira');
update public.trophies set private = false where key = 'raj_risa';

-- ADN: lo silencioso no avisa; primer ADN avisa sin noticia; el cambio, las dos cosas.
update public.press_state set progress_since = now() - interval '1 hour' where id;
create function pg_temp.corte(i int, s boolean) returns void language sql as $$
  insert into public.adn_publications (id, season_id, seq, upto, version, silent, published_at) values (pg_temp.c(100 + i), 986, i, 3 * i, 1, s, now() - interval '1 minute') $$;
create function pg_temp.st(i int, p int, st text, a text default null) returns void language sql as $$
  insert into public.adn_states (publication_id, player_id, state, primary_id) values (pg_temp.c(100 + i), pg_temp.p(p), st, a) $$;
select pg_temp.corte(1, true), pg_temp.corte(2, false);
select pg_temp.st(1, 2, 'consolidado', 'adn_wall'), pg_temp.st(2, 2, 'sin_dominante');
select pg_temp.st(1, 3, 'consolidado', 'adn_wall'), pg_temp.st(2, 3, 'desactualizado', 'adn_wall');
select pg_temp.st(1, 4, 'evaluacion'), pg_temp.st(2, 4, 'consolidado', 'adn_wall');
select public.notif_derive_global();
select public.press_cron();
select is((select string_agg(player_id::text || (params->>'first'), ' ') from public.notifications where kind = 'adn_cambio'), pg_temp.p(4) || 'true', 'solo el primer ADN');
select is(pg_temp.news('adn'), '', 'estrenar ADN no es mutación');
select pg_temp.corte(3, false);
select pg_temp.st(3, 2, 'consolidado', 'adn_wall'), pg_temp.st(3, 3, 'consolidado', 'adn_killer');
select public.press_cron();
select pg_temp.st(3, 4, 'consolidado', 'adn_killer');
select public.notif_derive_global();
select public.press_cron();
select is((select concat(count(*), ' ', max(jsonb_array_length(params->'changes')), ' ', max(cardinality(player_ids)), ' ', max(revision)) from public.news where kind = 'adn'),
  '1 2 2 1', 'una noticia por semana con todos los cambios');
select is(pg_temp.n('adn_cambio', 2) + pg_temp.n('adn_cambio', 3), 1, 'volver al mismo tras un hueco no es cambio');
select ok(public.notif_valid('adn_cambio', null, pg_temp.c(103), pg_temp.p(3)), 'corte vigente');
delete from public.adn_publications where id = pg_temp.c(103);
select ok(not public.notif_valid('adn_cambio', null, pg_temp.c(103), pg_temp.p(3)), 'corte rehecho: no se envía');
select public.press_cron();
select is(pg_temp.news('adn'), '', 'corte rehecho: noticia anulada');

-- La rajada: protagonista y recuento; ni texto ni clave.
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values (pg_temp.c(2), current_date - 3, 'R166', true, true, 1, 0, now() - interval '25 hours', pg_temp.p(1)),
       (pg_temp.c(3), current_date - 4, 'R166', true, true, 1, 0, now() - interval '25 hours', pg_temp.p(1));
insert into public.attendance (match_id, player_id, role) select pg_temp.c(m), pg_temp.p(i), 'played' from generate_series(2, 3) m, generate_series(1, 5) i;
insert into public.ballots (match_id, voter_id) select pg_temp.c(m), pg_temp.p(i) from generate_series(2, 3) m, generate_series(1, 3) i;
insert into public.ratings (match_id, target_id, kind, score, comment)
select pg_temp.c(m), pg_temp.p(4), 'player', 7, 'ZZTEXTO' || j from generate_series(2, 3) m, generate_series(1, 4) j;
insert into public.comment_awards (comment_key, match_id, target_id, n, by_emoji, audience, backfill)
select r.comment_key, r.match_id, r.target_id, 5, '{"haha": 5}', 5, r.match_id = pg_temp.c(3) from public.ratings r where r.comment = 'ZZTEXTO1';
select public.press_cron();
select is(pg_temp.news('rajada'), 'rajada:' || pg_temp.c(2), 'solo lo congelado después de migrar');
select is((select params from public.news where kind = 'rajada'), '{"n": 5}', 'solo el recuento');
select is((select player_ids from public.news where kind = 'rajada'), array[pg_temp.p(4)], 'protagonista');
select ok(not exists (select 1 from public.news n join public.ratings r on (n::text || public.press_item(n.id)::text) ~ (r.comment_key::text || '|' || coalesce(nullif(r.comment, ''), r.comment_key::text))),
  'ni texto ni comment_key en la noticia');

-- press_generate no anula los kinds nuevos y el número semanal los admite; ADN no choca con el tope por persona.
update public.press_state set last_run = '-infinity' where id;
select public.press_generate();
select ok(pg_temp.news('rajada') <> '' and pg_temp.news('xp') <> '', 'press_generate no los anula');
select pg_temp.corte(3, false);
select pg_temp.st(3, 3, 'consolidado', 'adn_killer'), pg_temp.st(3, 5, 'consolidado', 'adn_wall');
select public.press_progress();
select is(pg_temp.news('adn') <> '', true, 'corte publicado de nuevo: vuelve la noticia');
delete from public.press_issues where id is not null;
create temp table num as select public.press_week_decide((date_trunc('week', now() at time zone 'Europe/Madrid'))::date, true, 'publish') id;
select is((select count(*)::int from public.news n join public.press_issue_items i on i.news_id = n.id and i.ord is not null
            where n.kind in ('adn', 'xp', 'trofeo', 'rajada')), (select count(*)::int from public.news where kind in ('adn', 'xp', 'trofeo', 'rajada') and status = 'published'),
  'el número lleva todas');
select ok((select bool_and(public.press_item(i.news_id)->>'kind' is not null and public.press_item(i.news_id)->'players' <> '{}') from num join public.press_issue_items i on i.issue_id = num.id join public.news n on n.id = i.news_id
             where n.kind in ('adn', 'xp', 'trofeo', 'rajada')), 'press_item las pinta');

-- Sin sesión de miembro no se anula nada.
select set_config('request.jwt.claims', '{}', true), set_config('request.jwt.claim.sub', '', true);
select throws_ok('select public.press_progress()', '42501', null, 'exige sesión');

select * from finish();
rollback;
