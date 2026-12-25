begin;
create extension if not exists pgtap with schema extensions;
update private.mission_seed set since = '-infinity', v2_since = '-infinity' where true;
update public.matches set published = false where published; -- solo cuentan los partidos de este test
select plan(18);

-- 0121: mission_cron. p1..p3 jugadores, p4 DT, p5 sin inscripción, p6 espectador, p7 con perfil incompleto.
insert into auth.users (id, email)
select ('ac210000-0000-0000-0000-00000000000' || n)::uuid, 'mc' || n || '@rajitapp.vercel.app' from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('bc210000-0000-0000-0000-00000000000' || n)::uuid, ('ac210000-0000-0000-0000-00000000000' || n)::uuid,
       'mc' || n, '@mc' || n, '{MC}'::public.player_position[], 'x/a.png', n <> 7, now() - interval '60 days'
  from generate_series(1, 7) n;

-- M1 en 12 h; M2 en 30 h (pronto); M3 empezó hace 10 min; M4 cancelado; M5 sin publicar; M6 en 20 h.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at, coach_player_id)
select ('cc210000-0000-0000-0000-00000000000' || n)::uuid, (now() at time zone 'Europe/Madrid' + h)::date,
       (now() at time zone 'Europe/Madrid' + h)::time, 'Cron' || n, n <> 5, false, now() + interval '9 days',
       'bc210000-0000-0000-0000-000000000004'
  from (values (1, interval '12 hours'), (2, interval '30 hours'), (3, interval '-10 minutes'), (4, interval '12 hours'),
               (5, interval '12 hours'), (6, interval '20 hours')) v(n, h);
insert into public.match_signups (match_id, player_id, status, signup_role)
select ('cc210000-0000-0000-0000-00000000000' || m)::uuid, ('bc210000-0000-0000-0000-00000000000' || n)::uuid, 'approved',
       case when n = 6 then 'spectator' else 'player' end
  from generate_series(1, 6) m cross join unnest(array[1, 2, 3, 6, 7]) n;
update public.matches set cancelled = true where id = 'cc210000-0000-0000-0000-000000000004';

create function pg_temp.asig(m int) returns text[] language sql as $$
  select coalesce(array_agg(right(player_id::text, 1) || role order by player_id), '{}') from public.mission_assignments
   where match_id = ('cc210000-0000-0000-0000-00000000000' || m)::uuid $$;

select ok(has_function_privilege('service_role', 'public.mission_cron()', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_cron()', 'execute')
          and not has_function_privilege('anon', 'public.mission_cron()', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_assign(uuid, uuid, jsonb)', 'execute')
          and not has_function_privilege('service_role', 'public.mission_assign(uuid, uuid, jsonb)', 'execute'), 'permisos: solo mission_cron y solo service_role');

-- Un jugador que falla en un partido no tumba al resto.
create function pg_temp.falla() returns trigger language plpgsql as $$ begin raise exception 'fallo simulado'; end $$;
create trigger falla before insert on public.mission_assignments for each row
  when (new.player_id = 'bc210000-0000-0000-0000-000000000002' and new.match_id = 'cc210000-0000-0000-0000-000000000001')
  execute function pg_temp.falla();

select set_config('request.jwt.claim.sub', 'ac210000-0000-0000-0000-000000000005', true);
set local role service_role;
select is(public.mission_cron(), 7, 'asigna 3 en M1 (uno falla) y 4 en M6');
reset role;
select is(current_setting('request.jwt.claim.sub'), 'ac210000-0000-0000-0000-000000000005', 'la identidad se restaura al salir');
select set_config('request.jwt.claim.sub', '', true);
select is(pg_temp.asig(1), array['1player', '3player', '4coach'], 'M1: el fallo de p2 no afecta a los demás; DT incluido');
select is(pg_temp.asig(6), array['1player', '2player', '3player', '4coach'], 'M6: jugadores y DT; ni espectador ni perfil incompleto');
select is(pg_temp.asig(2), '{}'::text[], 'fuera de la ventana: nada');
select is(pg_temp.asig(3), '{}'::text[], 'ya empezado: nada');
select is(pg_temp.asig(4), '{}'::text[], 'cancelado: nada');
select is(pg_temp.asig(5), '{}'::text[], 'sin publicar: nada');
select is((select count(*)::int from public.mission_match_context
            where match_id in ('cc210000-0000-0000-0000-000000000001', 'cc210000-0000-0000-0000-000000000006')), 2,
  'v2: rival congelado');

-- Segunda pasada: completa al que falló y no toca lo ya asignado.
drop trigger falla on public.mission_assignments;
create temp table antes as select * from public.mission_assignments;
select is(public.mission_cron(), 1, 'segunda pasada: solo el que faltaba');
select is(public.mission_cron(), 0, 'idempotente');
select is_empty($$select * from antes except select * from public.mission_assignments$$, 'lo asignado no cambia');
select ok((select bool_and(a.reward = (public.mission_params()->'reward'->>a.difficulty)::numeric)
             from public.mission_assignments a), 'recompensa según dificultad');

-- Misma misión que vería el jugador al abrir la app.
create temp table k as select mission_key from public.mission_assignments
 where match_id = 'cc210000-0000-0000-0000-000000000001' and player_id = 'bc210000-0000-0000-0000-000000000001';
delete from public.mission_assignments
 where match_id = 'cc210000-0000-0000-0000-000000000001' and player_id = 'bc210000-0000-0000-0000-000000000001';
select set_config('request.jwt.claims', '{"sub":"ac210000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.my_mission('cc210000-0000-0000-0000-000000000001')->>'key', (select mission_key from k), 'igual que my_mission');
select set_config('request.jwt.claims', '', true);

-- El aviso sale en el mismo barrido, sin datos de la misión.
select public.notif_derive(null);
select is((select count(*)::int from public.notifications where kind = 'mision_asignada'
            and match_id = 'cc210000-0000-0000-0000-000000000001'), 4, 'mision_asignada para los 4 de M1');
select is((select count(*)::int from public.notifications where kind = 'mision_asignada' and params <> '{}'::jsonb), 0,
  'aviso sin clave ni params');

-- Tras el inicio no se rellena a quien falta.
delete from public.mission_assignments where match_id = 'cc210000-0000-0000-0000-000000000001';
update public.matches set played_on = (now() at time zone 'Europe/Madrid' - interval '1 minute')::date,
       kickoff = (now() at time zone 'Europe/Madrid' - interval '1 minute')::time where id = 'cc210000-0000-0000-0000-000000000001';
select is(public.mission_cron(), 0, 'nada retroactivo tras el inicio');

select * from finish();
rollback;
