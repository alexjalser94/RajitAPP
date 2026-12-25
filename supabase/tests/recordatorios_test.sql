begin;
create extension if not exists pgtap with schema extensions;
select plan(39);

-- 0120 recordatorios. p1 admin, p2-p4 jugadores, p5 inactivo.
-- M1 a 20 h | M2 a 60 h | M3 jugado con entrevistas en plazo.
delete from public.matches;
delete from public.press_issues;
delete from public.card_campaigns;
insert into auth.users (id, email)
select ('a1200000-0000-0000-0000-00000000000' || n)::uuid, 'rc' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, active, created_at)
select ('b1200000-0000-0000-0000-00000000000' || n)::uuid, ('a1200000-0000-0000-0000-00000000000' || n)::uuid,
       'rc' || n, '@rc' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, n <> 5, now() - interval '9999 days'
  from generate_series(1, 5) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1200000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1200000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.n(k text, n int, r uuid default null) returns int language sql as $$
  select count(*)::int from public.notifications where kind = k and player_id = pg_temp.p(n)
     and (r is null or r in (match_id, ref_id)) $$;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select pg_temp.m(x.i), x.i, x.t::date, x.t::time, 'Rival' || x.i, true, x.i = 3, 0, 0, now() + x.c
  from (values (1, (now() + interval '20 hours') at time zone 'Europe/Madrid', interval '5 days'),
               (2, (now() + interval '60 hours') at time zone 'Europe/Madrid', interval '5 days'),
               (3, (now() - interval '2 days') at time zone 'Europe/Madrid', interval '-1 hour')) x(i, t, c);
insert into public.attendance (match_id, player_id, role) values
  (pg_temp.m(1), pg_temp.p(2), 'played'), (pg_temp.m(1), pg_temp.p(3), 'played'), (pg_temp.m(2), pg_temp.p(2), 'played');
insert into public.match_expectations (match_id, player_id, rating, goals, assists) values (pg_temp.m(1), pg_temp.p(3), 6, 0, 0);
insert into public.push_subscriptions (player_id, endpoint, p256dh, auth)
values (pg_temp.p(2), 'https://fcm.googleapis.com/fcm/send/rc2', repeat('A', 87), repeat('a', 22)),
       (pg_temp.p(3), 'https://fcm.googleapis.com/fcm/send/rc3', repeat('A', 87), repeat('a', 22));
insert into public.notification_prefs (player_id, push_off) values (pg_temp.p(3), '{prensa}');

-- Permisos y anonimato
select ok(has_function_privilege('service_role', 'public.press_cron()', 'execute')
          and not has_function_privilege('authenticated', 'public.press_cron()', 'execute')
          and not has_function_privilege('anon', 'public.press_cron()', 'execute'), 'press_cron solo service_role');
select ok(not exists (select 1 from unnest(array['public.notif_derive_extra()', 'public.notif_derive_cards()', 'public.notif_cards_ref(uuid, timestamptz, text)',
            'public.card_campaigns_notify_open()', 'public.notif_params()', 'public.notif_derive_global()',
            'public.notif_expires(text, uuid, timestamptz)', 'public.notif_valid(text, uuid, uuid, uuid)']) f, unnest(array['anon', 'authenticated']) r
           where has_function_privilege(r, f, 'execute')), 'internas sin grant');
select ok(not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(notif_|press_cron|card_campaigns_notify)'
           and p.prosrc ~* '\m(ratings|ballots|award_votes|month_votes|card_votes|card_vote_receipts)\M|private\.'), 'sin votos ni recibos');

-- Humómetro
select public.notif_derive_global();
select is(pg_temp.n('humometro_pendiente', 2, pg_temp.m(1)), 1, 'a 20 h y sin pronóstico: aviso');
select is(pg_temp.n('humometro_pendiente', 2, pg_temp.m(2)), 0, 'a 60 h: todavía no');
select is(pg_temp.n('humometro_pendiente', 3), 0, 'con pronóstico: sin aviso');
select is(pg_temp.n('humometro_pendiente', 4), 0, 'no convocado: sin aviso');
select is(public.notif_derive_global(), 0, 'segunda pasada: 0 filas');
select ok(public.notif_valid('humometro_pendiente', pg_temp.m(1), null, pg_temp.p(2)), 'válido mientras no pronostica');
insert into public.match_expectations (match_id, player_id, rating, goals, assists) values (pg_temp.m(1), pg_temp.p(2), 6, 0, 0);
select ok(not public.notif_valid('humometro_pendiente', pg_temp.m(1), null, pg_temp.p(2)), 'tras pronosticar ya no se envía');

-- Cartas: único objetivo p2
insert into public.card_campaigns (id, kind, status, closes_at, opened_at)
values (pg_temp.m(8), 'initial', 'open', now() + interval '30 hours', now());
insert into public.card_campaign_targets (campaign_id, player_id, family, position) values (pg_temp.m(8), pg_temp.p(2), 'field', 'MED');
select public.notif_derive_global();
select is(pg_temp.n('cartas_campana', 3), 1, 'apertura: un aviso');
select is(pg_temp.n('cartas_campana', 2), 0, 'el único objetivo no tiene a quién valorar');
select is(pg_temp.n('cartas_campana', 5), 0, 'inactivo: nada');
update public.notifications set created_at = now() - interval '21 hours' where kind = 'cartas_campana';
insert into public.card_vote_receipts (campaign_id, voter_id, target_id) values (pg_temp.m(8), pg_temp.p(4), pg_temp.p(2));
select public.notif_derive_global();
select is((select array_agg(params->>'fase' order by params->>'fase') from public.notifications
            where kind = 'cartas_campana' and player_id = pg_temp.p(3)), array['abierta', 'ultimas'], 'última llamada');
select is(pg_temp.n('cartas_campana', 4), 2, 'última llamada también a quien ya valoró (genérica)');
select is(public.notif_derive_global(), 0, 'última llamada una sola vez');
select is(public.notif_expires('cartas_campana', null, now()), now() + interval '30 hours', 'caduca al cerrar la campaña');
create function pg_temp.valid(fase text, h int) returns boolean language sql as $$
  select public.notif_valid('cartas_campana', null, public.notif_cards_ref(pg_temp.m(8), now() + make_interval(hours => h), fase), pg_temp.p(3)) $$;
select ok(pg_temp.valid('abierta', 30) and pg_temp.valid('ultimas', 30), 'referencias vigentes: válidas');
update public.card_campaigns set status = 'closed' where id = pg_temp.m(8);
select ok(not pg_temp.valid('ultimas', 30), 'campaña cerrada: no se envía');

-- Reabrir (mismo UPDATE que la RPC) con el barrido en TTL (last_sweep_at reciente): el aviso nace en la misma transacción
update public.card_campaign_targets set reopened = true where campaign_id = pg_temp.m(8);
update public.push_control set last_sweep_at = now() where id = true;
update public.card_campaigns set status = 'open', complementary = true, closes_at = now() + interval '120 hours' where id = pg_temp.m(8);
select is(pg_temp.n('cartas_campana', 3), 3, 'reapertura con otro cierre: aviso nuevo sin barrido');
select ok(not pg_temp.valid('abierta', 30) and not pg_temp.valid('ultimas', 30), 'los avisos del plazo anterior dejan de ser válidos');
select ok(pg_temp.valid('abierta', 120), 'el del plazo nuevo es válido');
select is(public.notif_derive_global(), 0, 'el barrido no duplica la reapertura');

-- Apertura real por RPC como admin, también dentro del TTL
update public.card_campaigns set status = 'cancelled' where id = pg_temp.m(8);
insert into public.card_campaigns (id, kind, status) values (pg_temp.m(9), 'initial', 'draft');
insert into public.card_campaign_targets (campaign_id, player_id, family, position) values (pg_temp.m(9), pg_temp.p(2), 'field', 'MED');
select set_config('request.jwt.claims', '{"sub": "a1200000-0000-0000-0000-000000000001", "role": "authenticated"}', true);
set local role authenticated;
select public.card_campaign_session(pg_temp.m(9), 'open', now() + interval '10 hours');
reset role;
select set_config('request.jwt.claims', '', true);
select is(pg_temp.n('cartas_campana', 3, public.notif_cards_ref(pg_temp.m(9), now() + interval '10 hours', 'abierta')), 1,
  'abrir por RPC avisa en la misma transacción');
select is((select derived from public.notif_sweep(false)), 0, 'el barrido en TTL no deriva nada más');
update public.card_campaigns set status = 'cancelled' where id = pg_temp.m(9);

-- El Rajitas
insert into public.press_issues (id, issue_type, week_start, serial, state, backfill, published_at) values
  (pg_temp.m(4), 'ordinaria', '2020-01-06', 9001, 'published', false, now()),
  (pg_temp.m(5), 'ordinaria', '2020-01-13', null, 'published', true, now()),
  (pg_temp.m(6), 'ordinaria', '2020-01-20', null, 'omitted', false, null),
  (pg_temp.m(7), 'ordinaria', '2020-01-27', 9002, 'published', false, now() - interval '5 days');
select public.notif_derive_global();
select is((select array_agg(distinct ref_id) from public.notifications where kind = 'prensa_edicion' and player_id = pg_temp.p(2)),
  array[pg_temp.m(4)], 'solo el número reciente; ni archivo, ni omitido, ni antiguo');
select is((select count(*)::int from public.notifications where kind = 'prensa_edicion' and player_id in (select pg_temp.p(g) from generate_series(1, 5) g)),
  4, 'a toda la plantilla activa');
select is((select count(*)::int from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.kind = 'prensa_edicion' and n.player_id = pg_temp.p(2)), 1, 'push encolado');
select is((select count(*)::int from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.kind = 'prensa_edicion' and n.player_id = pg_temp.p(3)), 0, 'prensa silenciada: solo bandeja');
update public.press_issues set state = 'hidden' where id = pg_temp.m(4);
select ok(not public.notif_valid('prensa_edicion', null, pg_temp.m(4), pg_temp.p(2)), 'número oculto: no se envía');

-- Entrevistas: p2 protagonista y DT; p3 solo DT; p4 caducada
insert into public.press_interviews (match_id, player_id, question_key, deadline) values
  (pg_temp.m(3), pg_temp.p(2), 'mvp', now() + interval '2 days'), (pg_temp.m(3), pg_temp.p(4), 'dandy', now() - interval '1 minute');
insert into public.press_coach_questions (match_id, player_id, slot, tone, deadline) values
  (pg_temp.m(3), pg_temp.p(2), 1, 'win', now() + interval '2 days'), (pg_temp.m(3), pg_temp.p(2), 2, 'win', now() + interval '2 days'),
  (pg_temp.m(3), pg_temp.p(3), 3, 'win', now() + interval '2 days');
select public.notif_derive_global();
select is((select jsonb_agg(params) from public.notifications where kind = 'prensa_entrevista' and player_id = pg_temp.p(2)),
  '[{"dt": false}]'::jsonb, 'protagonista y DT: un solo aviso');
select is((select jsonb_agg(params) from public.notifications where kind = 'prensa_entrevista' and player_id = pg_temp.p(3)),
  '[{"dt": true}]'::jsonb, 'solo DT');
select is(pg_temp.n('prensa_entrevista', 4), 0, 'fuera de plazo: nada');
update public.press_coach_questions set status = 'answered' where player_id = pg_temp.p(3);
select ok(not public.notif_valid('prensa_entrevista', pg_temp.m(3), null, pg_temp.p(3)), 'respondida: no se envía');

-- Sin retroactividad: en modo backfill todo queda leído, incluida la última llamada en curso
delete from public.match_expectations;
update public.press_issues set state = 'published' where id = pg_temp.m(4);
update public.card_campaigns set status = 'open', closes_at = now() + interval '30 hours' where id = pg_temp.m(8);
delete from public.notifications;
select set_config('rajit.notif_backfill', 'on', true);
select public.notif_derive_extra();
select set_config('rajit.notif_backfill', 'off', true);
select is((select count(distinct (kind, params->>'fase'))::int from public.notifications where read_at is not null), 5, 'backfill cubre los 4 kinds');
select is((select count(*)::int from public.push_deliveries) + (select count(*)::int from public.notifications where read_at is null), 0,
  'backfill: ni push ni pendientes');
select is(public.notif_derive_extra(), 0, 'tras el backfill no se dispara nada');

-- press_cron
set local role service_role;
select is(public.press_cron(), true, 'press_cron se ejecuta como service_role');
reset role;
update public.players set is_admin = false;
select is(public.press_cron(), false, 'sin admin activo: no hace nada');

select * from finish();
rollback;
