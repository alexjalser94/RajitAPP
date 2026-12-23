begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- 0104: notificaciones de retos y misiones (my_notifications_v2). p1..p4 jugadores.
insert into auth.users (id, email)
select ('a9100000-0000-0000-0000-00000000000' || n)::uuid, 'nt' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b9100000-0000-0000-0000-00000000000' || n)::uuid, ('a9100000-0000-0000-0000-00000000000' || n)::uuid,
       'nt' || n, '@nt' || n, '{MC}'::public.player_position[], 'x/a.png', true, now() - interval '60 days'
  from generate_series(1, 4) n;
-- M1 futuro; M2 terminado (misión fijada); M3 cancelado (reto nulo).
insert into public.matches (id, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against,
                            voting_closes_at) values
  ('c9100000-0000-0000-0000-000000000001', current_date + 3, '20:00', 'Futuro', true, false, false, 0, 0, now() + interval '5 days'),
  ('c9100000-0000-0000-0000-000000000002', current_date + 3, '20:00', 'Hecho', true, true, false, 1, 0, now() + interval '5 days'),
  ('c9100000-0000-0000-0000-000000000003', current_date + 3, '20:00', 'Suspendido', true, false, true, 0, 0, now() + interval '5 days');
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status) values
  ('d9100000-0000-0000-0000-000000000001', 'c9100000-0000-0000-0000-000000000001', 'b9100000-0000-0000-0000-000000000001', 'b9100000-0000-0000-0000-000000000002', 'paquetes', 5, 'pending'),
  ('d9100000-0000-0000-0000-000000000002', 'c9100000-0000-0000-0000-000000000001', 'b9100000-0000-0000-0000-000000000003', 'b9100000-0000-0000-0000-000000000004', 'killers', 1, 'pending'),
  ('d9100000-0000-0000-0000-000000000003', 'c9100000-0000-0000-0000-000000000003', 'b9100000-0000-0000-0000-000000000001', 'b9100000-0000-0000-0000-000000000002', 'egos', 3, 'accepted');
insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp, settled_status) values
  ('c9100000-0000-0000-0000-000000000001', 'b9100000-0000-0000-0000-000000000001', 'player', 'clave_secreta', 'media', '{"t": 2}', 1, 10, null),
  ('c9100000-0000-0000-0000-000000000002', 'b9100000-0000-0000-0000-000000000001', 'player', 'clave_secreta', 'media', '{"t": 2}', 1, 10, 'completed');

set local role authenticated;
-- p2: reto recibido (pendiente) y resultado del reto nulo.
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select results_eq($$select kind, ref_id, info->>'rival' from public.my_notifications_v2() order by kind$$,
  $$values ('reto_recibido', 'd9100000-0000-0000-0000-000000000001'::uuid, '@nt1'), ('reto_resultado', 'd9100000-0000-0000-0000-000000000003'::uuid, '@nt1')$$,
  'p2 ve el reto recibido y el resultado');
select is((select info->>'status' from public.my_notifications_v2() where kind = 'reto_resultado'), 'void', 'reto de partido cancelado: anulado');
select is((select count(*)::int from public.my_notifications_v2()), 2, 'segunda llamada no duplica');

-- p1: respondido aún no (pendiente); resultado, misión asignada (sin clave ni params) y resultado de misión.
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select results_eq($$select kind from public.my_notifications_v2() order by kind$$,
  $$values ('mision_asignada'), ('mision_resultado'), ('reto_respondido'), ('reto_resultado')$$, 'p1: respondido solo del aceptado (el pendiente no)');
select is((select info from public.my_notifications_v2() where kind = 'mision_asignada'), '{}'::jsonb, 'mision_asignada sin datos de la misión');
select ok((select bool_and(r::text not like '%clave_secreta%' and r::text not like '%"t"%') from public.my_notifications_v2() r),
  'ninguna fila revela mission_key/params');
select is((select info->>'status' from public.my_notifications_v2() where kind = 'mision_resultado'), 'completed', 'resultado de misión');

-- p3: su reto enviado sigue pendiente => nada. p4 recibe el de p3.
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.my_notifications_v2()), 0, 'p3 (emisor pendiente) no ve nada');
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select kind from public.my_notifications_v2()), 'reto_recibido', 'p4 ve el reto de p3');

-- p2 rechaza el de p1; p3 retira el suyo.
reset role;
update public.challenges set status = 'rejected', decided_at = now() where id = 'd9100000-0000-0000-0000-000000000001';
update public.challenges set status = 'withdrawn', decided_at = now() where id = 'd9100000-0000-0000-0000-000000000002';
set local role authenticated;
select is((select count(*)::int from public.my_notifications_v2()), 0, 'p4: reto retirado ya no se muestra');
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.my_notifications_v2() where kind = 'reto_recibido'), 0, 'p2: rechazado ya no es recibido');
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select info->>'status' from public.my_notifications_v2() where kind = 'reto_respondido' and ref_id = 'd9100000-0000-0000-0000-000000000001'), 'rejected', 'p1 ve el rechazo');

-- Aceptado (otro reto colado) y marcado como leído.
reset role;
update public.challenges set status = 'accepted' where id = 'd9100000-0000-0000-0000-000000000002';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select info->>'status' from public.my_notifications_v2() where kind = 'reto_respondido'), 'accepted', 'p3 ve la aceptación');
select lives_ok($$select public.mark_notification_read((select id from public.my_notifications_v2() where kind = 'reto_respondido'))$$, 'marca leída');
select is((select count(*)::int from public.my_notifications_v2()), 0, 'leída no vuelve');

-- Tercero sin relación, rajada intacta y tabla cerrada.
reset role;
insert into auth.users (id, email) values ('a9100000-0000-0000-0000-000000000009', 'nt9@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at) values
  ('b9100000-0000-0000-0000-000000000009', 'a9100000-0000-0000-0000-000000000009', 'nt9', '@nt9', '{MC}', 'x/a.png', true, now() - interval '60 days');
select is((select count(*)::int from public.notifications where player_id = 'b9100000-0000-0000-0000-000000000001'),
  5, 'p1: sin duplicados tras varias lecturas');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is((select count(*)::int from public.my_notifications_v2()), 0, 'un tercero no ve nada');
select throws_ok($$select * from public.notifications$$, '42501', null, 'select directo denegado');
reset role;
select ok((select prosrc !~* '(ratings|ballots|award_votes|month_votes)' from pg_proc where proname = 'my_notifications_v2'),
  'no lee votos');
select ok(exists (select 1 from pg_proc where proname = 'my_notifications'), 'my_notifications original intacta');

select * from finish();
rollback;
