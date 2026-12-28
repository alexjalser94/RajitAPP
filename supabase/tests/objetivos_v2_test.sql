-- 0128: objetivos v2 (renegociación, pago único, cierre y convivencia con v1).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(31);

update private.goal_state set since = '-infinity';
delete from public.seasons;
delete from public.matches;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (901, '2026/27', current_date - 100, current_date + 200);
insert into auth.users (id, email)
select ('a1280000-0000-0000-0000-00000000000' || n)::uuid, 'ov' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b1280000-0000-0000-0000-00000000000' || n)::uuid, ('a1280000-0000-0000-0000-00000000000' || n)::uuid,
       'ov' || n, '@ov' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 4, now() - interval '400 days'
  from generate_series(1, 4) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1280000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1280000-0000-0000-0000-00000000000' || n, 'role', 'authenticated')::text, true)
$$;
-- M1..M6 jugados (p1..p3; p1 1 gol por partido), 24 por jugar.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select ('c1280000-0000-0000-0000-00000000000' || n)::uuid, n, current_date - 20 + n, '20:00', 'P' || n, true, true, 1, 0,
       now() - interval '1 day' from generate_series(1, 6) n;
insert into public.matches (jornada, played_on, kickoff, opponent, published, voting_closes_at)
select 10 + n, current_date + n, '20:00', 'F' || n, true, now() + interval '90 days' from generate_series(1, 24) n;
insert into public.attendance (match_id, player_id, role)
select m.id, pg_temp.p(n), 'played' from public.matches m, generate_series(1, 3) n where m.finished;
insert into public.match_reports (match_id, player_id, goals)
select m.id, pg_temp.p(n), case when n = 1 then 1 else 0 end from public.matches m, generate_series(1, 3) n where m.finished;

insert into public.ballots (match_id, voter_id) select m.id, pg_temp.p(v) from public.matches m, generate_series(1, 3) v where m.finished;

-- 0177: restantes sobre la temporada completa (6 pasados).
select is(public.goal2_remaining(901), 24, 'calendario completo: los partidos por jugar');
update public.matches set cancelled = true where jornada > 15;
select is(public.goal2_remaining(901), 14, 'calendario incompleto: planned_default menos los pasados');
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (900, '2025/26', current_date - 500, current_date - 101);
insert into public.matches (jornada, played_on, opponent, published, voting_closes_at)
select 100 + n, current_date - 400 + n, 'A' || n, true, now() from generate_series(1, 30) n;
select is(public.goal2_remaining(901), 24, 'calendario incompleto: temporada anterior menos los pasados');
update public.matches set cancelled = true where jornada between 11 and 15;
select is(public.goal2_remaining(901), 0, 'sin partidos por jugar no hay restantes');
delete from public.matches where jornada > 100;
delete from public.seasons where id = 900;
update public.matches set cancelled = false;

select pg_temp.as_user(1);
select public.goal_materialize(901);

-- p2 firma v2 con 6 partidos ya jugados (fixture: committed_at atrasado); p3 conserva v1.
delete from public.season_goals where player_id in (pg_temp.p(1), pg_temp.p(3));
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status, committed_at, rules_version)
select 901, pg_temp.p(1), v.slot, v.k, v.d, v.p::jsonb, 'active', now() - interval '60 days', 2
  from (values (1, 'v2_goles', 'dificil', '{"t":3,"cmp":">=","kind":"count","reward":15}'),
               (2, 'v2_amarillas', 'facil', '{"t":4,"cmp":"<=","kind":"limit","reward":3}'),
               (3, 'v2_rojas', 'trivial', '{"t":4,"cmp":"<=","kind":"limit","reward":0}'),
               (4, 'v2_asistencias', 'media', '{"t":5,"cmp":">=","kind":"count","reward":6}'),
               (5, 'v2_asistencia', 'legendaria', '{"t":95,"cmp":">=","kind":"pct","reward":30}')) v(slot, k, d, p);
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status)
values (901, pg_temp.p(3), 1, 'partidos', 'facil', '{"t":1,"cmp":">="}', 'active');

-- Foto de posiciones: cambiar la posición después no cambia las opciones.
insert into private.goal2_positions (player_id, pos) values (pg_temp.p(4), 'MED');
create temp table antes as select option from public.goal2_options(901, pg_temp.p(4));
update public.players set positions = '{DEL}' where id = pg_temp.p(4);
select set_eq($$select option from public.goal2_options(901, pg_temp.p(4))$$, 'select option from antes',
              'mismas opciones tras cambiar de posición');
select pg_temp.as_user(4);
select is(public.goal_options()->>'position', 'MED', 'posición de la foto');

set local role authenticated;
select pg_temp.as_user(2);
select ok((public.goal_options()->>'open')::boolean, 'ventana abierta');
select is(public.goal_options()->>'position', 'MED', 'posición favorita');
select throws_ok($$select public.goal_sign(array['goles:1','goles:2','mvp:1','dandy:1','amarillas:4'])$$, 'P0001', null, 'familias repetidas');
select is(jsonb_array_length(public.goal_sign(array['goles:5','mvp:2','dandy:2','amarillas:4','nota:7'])), 5, 'firma 5');
select throws_ok($$select public.goal_sign(array['goles:5','mvp:2','dandy:2','amarillas:4','nota:7'])$$, 'P0001', null, 'solo una vez');
select pg_temp.as_user(1);
select ok((select count(*) = 5 and bool_and(g ? 't' and g ? 'state' and not (g ?| array['void_reason', 'baseline', 'options']))
             from jsonb_array_elements(public.player_goal_commitment(pg_temp.p(2))->'goals') g), '0179: otro miembro ve sus cinco v2, sin privados');
select pg_temp.as_user(2);
select throws_ok($$select * from public.season_goal_payments$$, '42501', null, 'pagos sin acceso directo');
reset role;
select is((select count(*) from private.season_goals_replaced where player_id = pg_temp.p(2)), 1::bigint, 'v1 sustituidos archivados');
select is((select (params->>'reward')::numeric from public.season_goals where player_id = pg_temp.p(2) and slot = 5), 15::numeric,
          'recompensa calculada en servidor');
select is((select count(*) from public.goal_progress(901, pg_temp.p(2)) where value > 0), 0::bigint, 'nada anterior a la firma cuenta');

select pg_temp.as_user(1);
select public.goal_materialize(901);
select public.goal_materialize(901);
select is((select array_agg(amount || '@' || match_id) from public.season_goal_payments where player_id = pg_temp.p(1)),
          array['15.00@c1280000-0000-0000-0000-000000000003'], 'acumulativo: un pago, en el partido que lo cumple');
select is((select sum(delta) from public.market_extras(null) where source = 'goal' and player_id = pg_temp.p(1)), 15::numeric, 'mercado');
select is((select sum(delta) from public.goal_paid(null, null) where player_id = pg_temp.p(1)), 15::numeric, 'goal_paid');
select is((select count(*) from public.season_goals where player_id = pg_temp.p(3) and rules_version = 1), 1::bigint, 'v1 intacto');

-- Actas corregidas: el pago se mueve o se retira.
update public.match_reports set goals = 0 where player_id = pg_temp.p(1) and match_id = 'c1280000-0000-0000-0000-000000000003';
select public.goal_materialize(901);
select is((select match_id from public.season_goal_payments where player_id = pg_temp.p(1)),
          'c1280000-0000-0000-0000-000000000004'::uuid, 'el pago se mueve al partido que ahora cumple');
update public.match_reports set goals = 0 where player_id = pg_temp.p(1) and match_id <> 'c1280000-0000-0000-0000-000000000001';
select public.goal_materialize(901);
select is((select count(*) from public.season_goal_payments where player_id = pg_temp.p(1)), 0::bigint, 'acta corregida retira el pago');
select is((select state from public.goal_progress(901, pg_temp.p(1)) where slot = 1), 'en_progreso', 'progreso sin completar');
-- Vuelve a cumplirse y se corrige justo antes del cierre, sin materializar entre medias.
update public.match_reports set goals = 1 where player_id = pg_temp.p(1);
select public.goal_materialize(901);
update public.match_reports set goals = 0 where player_id = pg_temp.p(1) and match_id <> 'c1280000-0000-0000-0000-000000000001';

-- Cierre.
update public.seasons set ends_on = current_date - 1 where id = 901;
delete from public.matches where not finished;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (902, '2027/28', current_date, current_date + 100);
insert into public.museum_certifications (season_id) values (901);
select public.goal_settle(901);
select is((select array_agg(result order by slot) from public.season_goals where player_id = pg_temp.p(1)),
          array['failed', 'completed', 'completed', 'failed', 'completed'], 'cierre v2');
select is((select sum(delta) from public.goal_extras() where player_id = pg_temp.p(1)), 33::numeric, '3+30, sin bonus ni el pago retirado');
select is((select total || '/' || completed || '/' || paid_separately from public.season_goal_settlements where player_id = pg_temp.p(1)),
          '33.00/3/true', 'boletín informativo');
select is((select total from public.season_goal_settlements where player_id = pg_temp.p(3) and not paid_separately), 3::numeric, 'v1 liquida igual');
select is(public.goal_settle(901), 0, 'segunda liquidación no hace nada');
update public.match_reports set goals = 1 where player_id = pg_temp.p(1);
select public.goal_materialize(901);
select public.goal2_pay(901);
select is((select sum(delta) from public.goal_extras() where player_id = pg_temp.p(1)), 33::numeric, 'temporada liquidada no cambia');
select pg_temp.as_user(4);
select public.goal_resettle(901);
select is((select sum(delta) from public.goal_extras() where player_id = pg_temp.p(1)), 48::numeric, 'reliquidar aplica el acta sin duplicar');
select is((select sum(delta) from public.market_extras(null) where source = 'goal' and player_id = pg_temp.p(1)), 48::numeric, 'mercado sin doble pago');

select * from finish();
rollback;
