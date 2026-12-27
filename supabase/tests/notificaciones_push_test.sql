begin;
create extension if not exists pgtap with schema extensions;
select plan(91);

-- 0113 notificaciones push. p1 admin, p2-p4 jugadores, p5 inactivo.
-- M1 futuro publicado | M2 resuelto (3 recibos) | M3 cerrado sin recibos | M4 votación abierta | M5 cancelado hoy.
delete from public.matches;
insert into auth.users (id, email)
select ('a1130000-0000-0000-0000-00000000000' || n)::uuid, 'np' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, active, created_at)
select ('b1130000-0000-0000-0000-00000000000' || n)::uuid, ('a1130000-0000-0000-0000-00000000000' || n)::uuid,
       'np' || n, '@np' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, n <> 5, now() - interval '9999 days'
  from generate_series(1, 5) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1130000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1130000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1130000-0000-0000-0000-00000000000' || n, 'role', 'authenticated')::text, true) $$;
create function pg_temp.ep(s text) returns text language sql as $$ select 'https://fcm.googleapis.com/fcm/send/' || s $$;
create function pg_temp.k() returns text language sql as $$ select 'B' || repeat('A', 86) $$;
create function pg_temp.a() returns text language sql as $$ select repeat('a', 22) $$;
create function pg_temp.sub(n int) returns uuid language sql as $$
  select s.id from public.push_subscriptions s where s.player_id = pg_temp.p(n) order by s.created_at limit 1 $$;
create function pg_temp.has(n int, k text, mt int) returns boolean language sql as $$
  select exists (select 1 from public.notifications where player_id = pg_temp.p(n) and kind = k and match_id = pg_temp.m(mt)) $$;

insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at) values
  (pg_temp.m(1), 1, current_date + 2, '20:00', 'Futuro', true, false, false, 0, 0, now() + interval '5 days'),
  (pg_temp.m(2), 2, current_date - 3, '20:00', 'Resuelto', true, true, false, 1, 0, now() - interval '1 minute'),
  (pg_temp.m(3), 3, current_date - 3, '20:00', 'SinRecibos', true, true, false, 1, 0, now() - interval '1 minute'),
  (pg_temp.m(4), 4, current_date - 1, '00:00', 'Abierta', true, true, false, 1, 0, now() + interval '1 day'),
  (pg_temp.m(5), 5, current_date, '20:00', 'Cancelado', false, false, true, 0, 0, now() + interval '5 days');
insert into public.attendance (match_id, player_id, role) values
  (pg_temp.m(1), pg_temp.p(2), 'played'), (pg_temp.m(2), pg_temp.p(2), 'played'), (pg_temp.m(2), pg_temp.p(3), 'injured_bench'),
  (pg_temp.m(3), pg_temp.p(2), 'played'), (pg_temp.m(4), pg_temp.p(2), 'played');
insert into public.match_expectations (match_id, player_id, rating, goals, assists) values
  (pg_temp.m(2), pg_temp.p(2), 6, 0, 0), (pg_temp.m(2), pg_temp.p(3), 6, 0, 0), (pg_temp.m(3), pg_temp.p(2), 6, 0, 0);
insert into public.ballots (match_id, voter_id) select pg_temp.m(2), pg_temp.p(n) from generate_series(2, 4) n;

-- Permisos y fuentes
select ok(not exists (select 1 from unnest(array['push_subscriptions', 'push_deliveries', 'notification_prefs', 'push_daily',
                                                  'push_control', 'notification_announcements']) t, unnest(array['anon', 'authenticated']) r
                       where has_table_privilege(r, 'public.' || t, 'select,insert,update,delete')), 'tablas nuevas cerradas a anon/authenticated');
select ok((select bool_and(relrowsecurity) from pg_class where oid in ('public.push_subscriptions'::regclass, 'public.push_deliveries'::regclass,
            'public.notification_prefs'::regclass, 'public.push_daily'::regclass, 'public.push_control'::regclass,
            'public.notification_announcements'::regclass)), 'RLS activa en las tablas nuevas');
select ok((select bool_and(has_function_privilege('service_role', f, 'execute') and not has_function_privilege('authenticated', f, 'execute')
                           and not has_function_privilege('anon', f, 'execute'))
             from unnest(array['public.notif_sweep(boolean)', 'public.push_claim(integer)', 'public.push_report(jsonb)',
                               'public.push_test_claim(uuid, text)']) f), 'RPC de despacho solo para service_role');
select ok((select bool_and(not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'))
             from unnest(array['public.notif_params()', 'public.notif_expires(text, uuid, timestamp with time zone)',
                               'public.notif_valid(text, uuid, uuid, uuid)', 'public.notif_derive(uuid)', 'public.notif_derive_global()', 'public.notif_derive_records()',
                               'public.notif_enqueue()', 'public.matches_notify_change()']) f), 'internas sin grant');
select ok((select bool_and(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'))
             from unnest(array['public.push_subscribe(text, text, text, text)', 'public.push_unsubscribe(text)', 'public.my_push_devices(text)',
                               'public.push_device_remove(uuid)', 'public.my_notification_prefs()', 'public.set_notification_prefs(text[], boolean)',
                               'public.my_inbox(timestamp with time zone, text, boolean, uuid)', 'public.my_inbox_count()',
                               'public.mark_all_notifications_read()', 'public.admin_announce(text, text, uuid[], boolean)',
                               'public.admin_push_stats()', 'public.admin_push_control(boolean, boolean)', 'public.my_notifications_v2()']) f),
  'RPC de miembros: authenticated sí, anon no');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public'
                         and p.proname ~ '^(notif_|push_|my_inbox|mark_all_notif|admin_announce|admin_push|my_notification_prefs|set_notification_prefs|matches_notify_change)'
                         and p.prosrc ~* '\m(ratings|ballots|award_votes|month_votes)\M|private\.'), 'ninguna función de push lee votos ni private');
select is((select array_agg(k order by k) from jsonb_object_keys(public.notif_params()->'kinds') k),
  (select array_agg(x order by x) from unnest(array['adn_cambio', 'trofeo_grado', 'xp_rango', 'alineacion', 'asistencia_pendiente', 'cartas_campana', 'comunicado', 'humometro', 'humometro_pendiente', 'mes_cerrado', 'mision_asignada', 'mision_resultado', 'partido_cambio',
        'partido_cancelado', 'partido_nuevo', 'prensa_edicion', 'prensa_entrevista', 'rajada', 'record_batido', 'record_perdido', 'reto_cancelado', 'reto_recibido', 'reto_respondido', 'reto_resultado', 'resultados',
        'votacion_abierta']) x), 'catálogo de kinds (igual que KINDS en lib/notifications.ts)');
select ok(not exists (select 1 from pg_proc where proname = 'my_push_devices'
                       and proargnames && array['endpoint', 'p256dh', 'auth']), 'my_push_devices no expone endpoint ni claves');
select ok(not exists (select 1 from pg_proc where proname = 'my_inbox'
                       and proargnames && array['endpoint', 'p256dh', 'auth']), 'my_inbox no expone endpoint ni claves');

-- Derivación global (claims de admin durante el barrido)
select ok(public.notif_derive_global() > 0, 'el barrido deriva');
select ok(pg_temp.has(2, 'partido_nuevo', 1) and not pg_temp.has(5, 'partido_nuevo', 1), 'partido_nuevo a activos, no a inactivos');
select ok(pg_temp.has(2, 'partido_cancelado', 5) and not pg_temp.has(2, 'partido_nuevo', 5), 'partido cancelado');
select ok(pg_temp.has(2, 'alineacion', 1) and not pg_temp.has(3, 'alineacion', 1), 'alineación solo a la convocatoria');
select ok(pg_temp.has(2, 'votacion_abierta', 4) and not pg_temp.has(2, 'votacion_abierta', 1)
          and not pg_temp.has(2, 'votacion_abierta', 2), 'votación abierta solo dentro de la ventana');
select ok(pg_temp.has(2, 'resultados', 2) and not pg_temp.has(2, 'resultados', 3), 'resultados solo con results_visible');
select ok(pg_temp.has(2, 'humometro', 2) and not pg_temp.has(3, 'humometro', 2) and not pg_temp.has(2, 'humometro', 3),
  'humometro: results_visible y attendance played');
select is((select params from public.notifications where player_id = pg_temp.p(2) and kind = 'humometro'), '{}'::jsonb, 'humometro sin datos');
select is(public.notif_derive_global(), 0, 'segundo barrido no duplica');
select is((select current_setting('request.jwt.claims', true)), '', 'el barrido restaura los claims');

insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp, settled_status) values
  (pg_temp.m(1), pg_temp.p(2), 'player', 'clave_secreta', 'media', '{"t": 2}', 1, 10, null);
select set_config('rajit.notif_backfill', 'on', true);
insert into public.matches (id, jornada, played_on, kickoff, opponent, goals_for, goals_against, voting_closes_at)
values (pg_temp.m(6), 6, current_date + 4, '20:00', 'Backfill', 0, 0, now() + interval '9 days');
select public.notif_derive_global();
select set_config('rajit.notif_backfill', 'off', true);
select ok((select bool_and(read_at is not null) from public.notifications where match_id = pg_temp.m(6)), 'backfill deja todo leído');
select is((select params from public.notifications where player_id = pg_temp.p(2) and kind = 'mision_asignada'), '{}'::jsonb,
  'misión sin clave ni params');

-- Suscripción
set local role authenticated;
select pg_temp.as_user(2);
select throws_ok($$select public.push_subscribe(pg_temp.ep('e2'), pg_temp.k(), pg_temp.a())$$, 'P0001',
  'Las notificaciones push están en pruebas.', 'admin_only: el jugador no puede');
select throws_ok($$select public.admin_push_control(true, null)$$, '42501', null, 'control solo admin');
select pg_temp.as_user(1);
select throws_ok($$select public.push_subscribe('http://fcm.googleapis.com/x', pg_temp.k(), pg_temp.a())$$, '22023', null, 'rechaza http');
select throws_ok($$select public.push_subscribe('https://evil.example.com/x', pg_temp.k(), pg_temp.a())$$, '22023', null, 'rechaza otro host');
select throws_ok($$select public.push_subscribe('https://127.0.0.1/x', pg_temp.k(), pg_temp.a())$$, '22023', null, 'rechaza IP');
select throws_ok($$select public.push_subscribe(pg_temp.ep(repeat('x', 1000)), pg_temp.k(), pg_temp.a())$$, '22023', null, 'rechaza > 1000');
select throws_ok($$select public.push_subscribe(pg_temp.ep('e1'), 'corta', pg_temp.a())$$, '22023', null, 'rechaza p256dh');
select throws_ok($$select public.push_subscribe(pg_temp.ep('e1'), pg_temp.k(), 'a/b')$$, '22023', null, 'rechaza auth');
select lives_ok($$select public.push_subscribe(pg_temp.ep('e1'), pg_temp.k(), pg_temp.a(), 'Android · Chrome')$$, 'admin se suscribe');
select lives_ok($$select public.admin_push_control(null, false)$$, 'admin abre el push a todos');
select pg_temp.as_user(3);
select public.push_subscribe(pg_temp.ep('e2'), pg_temp.k(), pg_temp.a());
select public.push_subscribe(pg_temp.ep('e3'), pg_temp.k(), pg_temp.a());
select pg_temp.as_user(2);
select public.push_subscribe(pg_temp.ep('e2'), pg_temp.k(), pg_temp.a());
reset role;
select is((select array_agg(player_id) from public.push_subscriptions where endpoint = pg_temp.ep('e2')), array[pg_temp.p(2)],
  'el endpoint cambia de dueño sin duplicarse');
set local role authenticated;
select is((select array_agg(current) from public.my_push_devices(pg_temp.ep('e2'))), array[true], 'p2 ve solo su dispositivo, marcado como este');
select pg_temp.as_user(3);
select is(public.push_device_remove(null), 1, 'p3 quita todos los suyos');
reset role;
select is((select count(*)::int from public.push_subscriptions where player_id in (pg_temp.p(1), pg_temp.p(2))), 2, 'los de otros siguen');
set local role authenticated;
select public.push_subscribe(pg_temp.ep('e3'), pg_temp.k(), pg_temp.a());
select throws_ok($$select public.set_notification_prefs(array['inventada'], true)$$, '22023', null, 'categoría desconocida');
select public.set_notification_prefs(array['comunicados'], true);

-- Encolado
reset role;
select set_config('request.jwt.claims', '', true);
insert into public.notifications (player_id, kind, ref_id, params) values (pg_temp.p(2), 'comunicado', gen_random_uuid(), '{}');
select is((select count(*)::int from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.player_id = pg_temp.p(2) and n.kind = 'comunicado'), 1, 'encola para el jugador con dispositivo');
insert into public.notifications (player_id, kind, ref_id, read_at) values (pg_temp.p(2), 'comunicado', gen_random_uuid(), now());
insert into public.notifications (player_id, kind, match_id) values (pg_temp.p(2), 'rajada', pg_temp.m(2));
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(3), 'comunicado', gen_random_uuid());
select is((select count(*)::int from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.read_at is not null or n.kind = 'rajada' or n.player_id = pg_temp.p(3)), 0,
  'no encola leída, rajada ni categoría silenciada');
set local role authenticated;
select pg_temp.as_user(2);
select throws_ok($$select public.admin_announce('Hola', 'Cuerpo')$$, '42501', null, 'comunicado solo admin');
select pg_temp.as_user(1);
select throws_ok($$select public.admin_announce('', 'Cuerpo')$$, '22023', null, 'título vacío');
select ok(public.admin_announce('Hola', 'Cuerpo', null, true) >= 4
          and not exists (select 1 from public.my_inbox() where kind = 'comunicado'), 'vista previa: solo recuento');
select is(public.admin_announce('Hola', 'Cuerpo', array[pg_temp.p(1), pg_temp.p(2), pg_temp.p(5)]), 2, 'comunicado a activos seleccionados');
reset role;
select ok(exists (select 1 from public.push_deliveries where subscription_id = pg_temp.sub(2)
                     and notification_id in (select id from public.notifications where kind = 'comunicado' and params->>'title' = 'Hola'))
          and not exists (select 1 from public.push_deliveries where subscription_id = pg_temp.sub(1)), 'no encola para me() (el admin)');

-- Cambios de partido
update public.matches set kickoff = '21:00' where id = pg_temp.m(1);
select ok(pg_temp.has(2, 'partido_cambio', 1) and exists (select 1 from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.kind = 'partido_cambio' and d.subscription_id = pg_temp.sub(2)), 'cambio de hora: partido_cambio encolado');
alter table public.push_deliveries add constraint t_falla check (false) not valid;
select lives_ok($$update public.matches set venue = 'Otro campo' where id = pg_temp.m(1)$$, 'un fallo del encolado no revierte el UPDATE');
alter table public.push_deliveries drop constraint t_falla;
select ok((select venue from public.matches where id = pg_temp.m(1)) = 'Otro campo'
          and (select count(distinct ref_id)::int from public.notifications where kind = 'partido_cambio' and player_id = pg_temp.p(2)) = 2,
  'el cambio y la notificación quedan');

-- push_claim
update public.push_control set paused = true;
select is((select count(*)::int from public.push_claim()), 0, 'pausado: nada');
update public.push_control set paused = false;
delete from public.push_deliveries;
insert into public.notification_prefs (player_id, quiet) values (pg_temp.p(2), false)
on conflict (player_id) do update set quiet = false;
select set_config('request.jwt.claims', '', true);
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(2), 'comunicado', 'e1130000-0000-0000-0000-000000000001');
select is((select jsonb_array_length(items) from public.push_claim() where subscription_id = pg_temp.sub(2)), 1, 'reclama una entrega');
select is((select count(*)::int from public.push_claim()), 0, 'dos claims seguidos no repiten');
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(2), 'comunicado', 'e1130000-0000-0000-0000-000000000002');
update public.notifications set read_at = now() where ref_id = 'e1130000-0000-0000-0000-000000000002';
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(2), 'comunicado', 'e1130000-0000-0000-0000-000000000003');
update public.push_deliveries set expires_at = now() - interval '1 second'
 where notification_id = (select id from public.notifications where ref_id = 'e1130000-0000-0000-0000-000000000003');
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status) values
  ('d1130000-0000-0000-0000-000000000001', pg_temp.m(1), pg_temp.p(3), pg_temp.p(2), 'paquetes', 5, 'pending');
select public.notif_derive_global();
update public.challenges set status = 'withdrawn', decided_at = now() where id = 'd1130000-0000-0000-0000-000000000001';
select is((select count(*)::int from public.push_claim()), 0, 'leída, caducada y reto retirado no salen');
select results_eq($$select n.kind || ':' || d.state from public.push_deliveries d join public.notifications n on n.id = d.notification_id
                     where d.state not in ('sent', 'sending') and n.player_id = pg_temp.p(2) and n.kind in ('comunicado', 'reto_recibido')
                     order by d.id$$,
  $$values ('comunicado:skipped'), ('comunicado:expired'), ('reto_recibido:skipped')$$, 'estados skipped/expired');
update public.push_deliveries set state = 'skipped' where state = 'queued';

insert into public.push_daily (day, player_id, n) values ((now() at time zone 'Europe/Madrid')::date, pg_temp.p(2), 5)
on conflict (day, player_id) do update set n = 5;
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(2), 'comunicado', 'e1130000-0000-0000-0000-000000000004');
update public.matches set kickoff = '22:00' where id = pg_temp.m(1);
select results_eq($$select items->0->>'kind' from public.push_claim() where subscription_id = pg_temp.sub(2)$$,
  $$values ('partido_cambio')$$, 'tope de usuario: solo la urgente');
select is((select last_error from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.ref_id = 'e1130000-0000-0000-0000-000000000004'), 'user_cap', 'la no urgente queda solo en la bandeja');

update public.push_deliveries set state = 'skipped' where state = 'queued';
update public.push_daily set n = 0 where player_id = pg_temp.p(2);
update public.push_daily set n = 200 where player_id = '00000000-0000-0000-0000-000000000000';
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(2), 'comunicado', 'e1130000-0000-0000-0000-000000000005');
select is((select count(*)::int from public.push_claim()), 0, 'tope global: nada');
select is((select d.state from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.ref_id = 'e1130000-0000-0000-0000-000000000005'), 'queued', 'tope global: sigue en cola');

update public.push_daily set n = 0 where player_id = '00000000-0000-0000-0000-000000000000';
update public.notification_prefs set quiet = true where player_id = pg_temp.p(2);
select is((select count(*)::int from public.push_claim()),
  case when extract(hour from now() at time zone 'Europe/Madrid') >= 23 or extract(hour from now() at time zone 'Europe/Madrid') < 9 then 0 else 1 end,
  'horario tranquilo según la hora de Madrid');
update public.notification_prefs set quiet = false where player_id = pg_temp.p(2);

-- push_report
update public.push_deliveries set state = 'skipped' where state in ('queued', 'sending');
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(2), 'comunicado', 'e1130000-0000-0000-0000-000000000006');
select public.push_report(jsonb_build_array(jsonb_build_object('subscription_id', c.subscription_id,
         'ids', (select jsonb_agg(i->'id') from jsonb_array_elements(c.items) i), 'status', 'ok')))
  from public.push_claim() c;
select ok((select d.state = 'sent' from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.ref_id = 'e1130000-0000-0000-0000-000000000006')
          and (select last_ok_at is not null from public.push_subscriptions where id = pg_temp.sub(2)), 'ok: enviada');
insert into public.notifications (player_id, kind, ref_id) values (pg_temp.p(2), 'comunicado', 'e1130000-0000-0000-0000-000000000007');
select public.push_report(jsonb_build_array(jsonb_build_object('subscription_id', c.subscription_id,
         'ids', (select jsonb_agg(i->'id') from jsonb_array_elements(c.items) i), 'status', 'retry', 'code', '503')))
  from public.push_claim() c;
select ok((select d.state = 'queued' and d.next_at >= now() + interval '19 minutes' and d.last_error = '503'
             from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.ref_id = 'e1130000-0000-0000-0000-000000000007'), 'retry: vuelve a la cola con backoff');
update public.push_deliveries d set attempts = 2, next_at = now() from public.notifications n
 where n.id = d.notification_id and n.ref_id = 'e1130000-0000-0000-0000-000000000007';
select public.push_report(jsonb_build_array(jsonb_build_object('subscription_id', c.subscription_id,
         'ids', (select jsonb_agg(i->'id') from jsonb_array_elements(c.items) i), 'status', 'retry', 'code', '503')))
  from public.push_claim() c;
select is((select d.state from public.push_deliveries d join public.notifications n on n.id = d.notification_id
            where n.ref_id = 'e1130000-0000-0000-0000-000000000007'), 'failed', 'retry al llegar a max_attempts: failed');
select throws_ok($$select public.push_report('[{"subscription_id": "00000000-0000-0000-0000-000000000000", "ids": [], "status": "x"}]')$$,
  '22023', null, 'estado desconocido');
select is((select count(*)::int from public.push_test_claim(pg_temp.p(2), pg_temp.ep('e2'))), 1, 'prueba: primera sí');
select is((select count(*)::int from public.push_test_claim(pg_temp.p(2), pg_temp.ep('e2'))), 0, 'prueba: límite de 5 min');
update public.push_control set admin_only = true;
update public.push_subscriptions set test_at = null where player_id = pg_temp.p(2);
update public.push_deliveries d set state = 'queued', next_at = now() - interval '1 minute', expires_at = now() + interval '1 day'
  from public.notifications n where n.id = d.notification_id and n.player_id = pg_temp.p(2);
select is((select count(*)::int from public.push_test_claim(pg_temp.p(2), pg_temp.ep('e2'))), 0, 'admin_only: sin prueba a no admin');
select is((select count(*)::int from public.push_claim() c where c.subscription_id = pg_temp.sub(2)), 0, 'admin_only: push_claim no entrega a no admin');
select ok(not exists (select 1 from public.push_deliveries d where d.subscription_id = pg_temp.sub(2) and d.state in ('queued', 'sending')),
  'admin_only: las del no admin pasan a skipped');
update public.push_control set admin_only = false;
select public.push_report(jsonb_build_array(jsonb_build_object('subscription_id', pg_temp.sub(2), 'ids', '[]'::jsonb, 'status', 'gone')));
select ok(not exists (select 1 from public.push_subscriptions where player_id = pg_temp.p(2))
          and not exists (select 1 from public.push_deliveries d join public.notifications n on n.id = d.notification_id
                           where n.player_id = pg_temp.p(2)), 'gone: borra la suscripción y sus entregas');

-- Control y barrido (0116). safeupdate no se puede cargar aquí: se comprueba el WHERE en el cuerpo; la API real la cubre el E2E.
select ok((select bool_and(prosrc ~ 'update public\.push_control set [^;]*where id = true;') from pg_proc
            where oid in ('public.admin_push_control(boolean, boolean)'::regprocedure, 'public.notif_sweep(boolean)'::regprocedure)),
  'los UPDATE de push_control llevan WHERE');
set local role authenticated;
select pg_temp.as_user(1);
select public.admin_push_control(true, true);
reset role;
select results_eq($$select paused, admin_only, updated_by from public.push_control$$,
  $$values (true, true, pg_temp.p(1))$$, 'admin_push_control cambia ambos y guarda quién');
set local role authenticated;
select public.admin_push_control(false, null);
reset role;
select results_eq($$select paused, admin_only from public.push_control$$, $$values (false, true)$$, 'null conserva el valor');
update public.push_control set admin_only = false, last_sweep_at = null;
select set_config('request.jwt.claims', '', true);
set local role service_role;
select lives_ok($$select * from public.notif_sweep()$$, 'service_role ejecuta el barrido');
reset role;
select is((select last_sweep_at from public.push_control), now(), 'notif_sweep actualiza last_sweep_at');

-- Sweep y bandeja
select ok((select derived >= 0 and cap = 200 from public.notif_sweep(true)), 'notif_sweep con recordatorios');
set local role authenticated;
select pg_temp.as_user(2);
reset role;
update public.notifications set created_at = '2026-01-01 12:00+00' where player_id = pg_temp.p(2);
select set_config('t.maxid', (select max(id::text) from public.notifications where player_id = pg_temp.p(2)), true);
select set_config('t.lt', (select least(count(*), 20)::text from public.notifications
                            where player_id = pg_temp.p(2) and id < current_setting('t.maxid')::uuid), true);
set local role authenticated;
select pg_temp.as_user(2);
select ok(current_setting('t.lt')::int > 0 and (select count(*)::int from public.my_inbox('2026-01-01 12:00+00', null, false,
            current_setting('t.maxid')::uuid)) = current_setting('t.lt')::int, 'cursor compuesto con created_at empatado');
select ok(public.my_inbox_count() > 0 and (select count(*) from public.my_inbox()) between 1 and 20, 'bandeja paginada');
select is((select params->>'title' from public.my_inbox(null, 'comunicados') where params ? 'title' limit 1), 'Hola', 'filtro por categoría');
select ok(public.mark_all_notifications_read() > 0, 'marcar todas leídas');
select is(public.my_inbox_count(), 0, 'contador a cero');
set local role anon;
select throws_ok($$select * from public.my_inbox()$$, '42501', null, 'anon no lee la bandeja');

-- 0117: privilegios directos de service_role. Se simula producción (sin DML) y se ejecuta el SQL registrado de la
-- migración; el rollback final lo deshace.
reset role;
revoke all on public.matches, public.players, public.push_subscriptions from service_role;
select ok((select cardinality(statements) > 0 from supabase_migrations.schema_migrations where version = '0117'), '0117 registrada');
do $$ declare s text; begin
  foreach s in array (select statements from supabase_migrations.schema_migrations where version = '0117') loop execute s; end loop;
end $$;
update public.players set is_admin = true where id = pg_temp.p(1);
insert into public.push_subscriptions (player_id, endpoint, p256dh, auth)
values (pg_temp.p(1), pg_temp.ep('gone'), pg_temp.k(), pg_temp.a());
set local role anon;
select throws_ok($$delete from public.push_subscriptions where endpoint = pg_temp.ep('gone')$$, '42501', null, 'anon no borra suscripciones');
set local role authenticated;
select throws_ok($$delete from public.push_subscriptions where endpoint = pg_temp.ep('gone')$$, '42501', null, 'authenticated no borra suscripciones');
set local role service_role;
select lives_ok($$delete from public.push_subscriptions where endpoint = pg_temp.ep('gone') and player_id = pg_temp.p(1)$$,
  'service_role borra por endpoint y jugador');
reset role;
select ok(not exists (select 1 from public.push_subscriptions where endpoint = pg_temp.ep('gone')), 'la caducada ya no está');

-- lo que hace lib/sync-calendar.ts
set local role service_role;
select lives_ok($$select * from public.matches where jornada is not null$$, 'service_role lee matches');
select isnt((select id from public.players where is_admin limit 1), null, 'service_role busca un admin');
select lives_ok($$insert into public.matches (jornada, played_on, kickoff, is_home, opponent, goals_for, goals_against, finished, venue,
  published, voting_closes_at, created_by) values (99, current_date + 7, '20:00', true, 'Liga', 0, 0, false, null,
  false, now() + interval '9 days', (select id from public.players where is_admin limit 1))$$, 'service_role inserta una jornada');
select lives_ok($$update public.matches set played_on = current_date + 8, kickoff = '21:00', venue = 'Campo',
  goals_for = 1, finished = true where jornada = 99$$, 'service_role actualiza calendario y resultado');
select results_eq($$select venue, goals_for, finished from public.matches where jornada = 99$$,
  $$values ('Campo', 1::smallint, true)$$, 'el cambio queda guardado');
select throws_ok($$delete from public.matches where jornada = 99$$, '42501', null, 'service_role no borra partidos');
select throws_ok($$select positions from public.players$$, '42501', null, 'service_role solo lee id e is_admin');
select throws_ok($$select p256dh, auth from public.push_subscriptions$$, '42501', null, 'service_role no lee las claves push');
reset role;

select * from finish();
rollback;
