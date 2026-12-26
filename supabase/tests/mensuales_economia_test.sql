begin;
create extension if not exists pgtap with schema extensions;
select plan(23);

-- 0139 ±5 € de los premios del mes. Mar-2020 (datos de mensuales_v2_test): Jugador = ME1 o ME3, Paquete = ME2.
delete from public.matches;
insert into auth.users (id, email)
select ('a9139000-0000-0000-0000-00000000000' || n)::uuid, 'me' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9139000-0000-0000-0000-00000000000' || n)::uuid, ('a9139000-0000-0000-0000-00000000000' || n)::uuid,
       'me' || n, 'ME' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;
create function pg_temp.m(id text) returns uuid language sql as $$ select ('c9139000-0000-0000-0000-0000000000' || id)::uuid $$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9139000-0000-0000-0000-00000000000' || n)::uuid $$;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against,
                            voting_closes_at, coach_player_id, created_by)
select pg_temp.m(x.id), x.d::date, '00:00', 'V' || x.id, true, true, x.gf, x.ga, x.v::timestamptz,
       case when x.dt is not null then pg_temp.p(x.dt) end, pg_temp.p(1)
  from (values ('01', '2020-01-10', 1, 0, '2020-01-11', null::int),
               ('11', '2020-03-05', 3, 0, '2020-03-06', 4), ('12', '2020-03-12', 2, 1, '2020-03-13', 4),
               ('13', '2020-03-19', 0, 2, '2020-03-20', 5), ('14', '2020-03-26', 1, 4, '2020-03-27', 5),
               ('21', '2020-04-02', 1, 1, '2020-04-03', null), ('22', '2020-04-09', 1, 1, '2020-04-10', null),
               ('23', '2020-04-16', 1, 1, '2020-04-17', null), ('24', '2020-04-23', 1, 1, '2020-04-24', null),
               ('25', '2020-04-30', 1, 1, '2020-05-01', null),
               ('31', '2020-12-31', 1, 0, '2021-01-01', null)) x(id, d, gf, ga, v, dt);
create temp table pl (m text, p int, s numeric);
insert into pl values ('01', 1, 7), ('11', 1, 8), ('12', 1, 8), ('13', 1, 8), ('14', 1, 8), ('11', 2, 6), ('12', 2, 6),
  ('11', 3, 9), ('21', 1, 7), ('22', 1, 7), ('23', 1, 7), ('21', 2, 7), ('22', 2, 7), ('31', 1, 7);
insert into public.attendance (match_id, player_id, role) select pg_temp.m(m), pg_temp.p(p), 'played' from pl;
insert into public.ballots (match_id, voter_id)
select pg_temp.m(m), pg_temp.p(v) from (select distinct m from pl) x, generate_series(4, 6) v;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.m(m), pg_temp.p(p), 'player', s from pl, generate_series(1, 3);
insert into public.match_reports (match_id, player_id, goals) values (pg_temp.m('01'), pg_temp.p(1), 1);

select set_config('request.jwt.claims', '{"sub":"a9139000-0000-0000-0000-000000000006","role":"authenticated"}', true);
create function pg_temp.aw(j jsonb, k text) returns jsonb language sql as $$
  select a from jsonb_array_elements(j->'awards') a where a->>'key' = k $$;
create function pg_temp.who(j jsonb, k text) returns text language sql as $$
  select string_agg(h->>'display_name', ',' order by h->>'display_name')
    from jsonb_array_elements(pg_temp.aw(j, k)->'holders') h $$;

create temp table base as select * from public.market_ledger(null);
create function pg_temp.d(n int) returns numeric language sql as $$
  select coalesce(sum(delta), 0) from public.market_extras_other(null) where source = 'monthly' and player_id = pg_temp.p(n) $$;
create function pg_temp.holder(k text) returns uuid language sql as $$
  select (a->'holders'->0->>'player_id')::uuid from public.month_award_results r, jsonb_array_elements(r.awards) a
   where r.month = '2020-03-01' and a->>'key' = k $$;

select is(public.month_pay('2026-12-01') || '/' || public.month_pay('2027-01-01'), '0/5', 'diciembre 2026 sin dinero; enero 2027 con ±5');
select ok(not has_function_privilege('authenticated', 'public.month_money_rows()', 'execute')
          and not has_function_privilege('anon', 'public.month_money(date)', 'execute')
          and not has_function_privilege('anon', 'public.player_market_moves(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.month_resettle(date)', 'execute'), 'permisos');

-- pay = 0: ledger idéntico.
select public.phase_c_freeze();
select ok(exists (select 1 from public.month_award_results where month = '2020-03-01' and pay = 0), 'congelado sin pago');
select is_empty($$(select * from public.market_ledger(null) except select * from base)
                  union all (select * from base except select * from public.market_ledger(null))$$, 'con pay = 0 el ledger no cambia');

delete from public.month_award_results where month >= '2020-01-01';
update public.press_state set awards_pay_from = '2020-03-01' where id;
create temp table sport0 as select * from public.market_moves_sport(null);
create temp table rec0 as select public.month_awards('2020-03-01') j;
select public.phase_c_freeze();
select public.phase_c_freeze();
select is((select count(*)::int from public.market_extras_other(null) where source = 'monthly'
             and match_id = pg_temp.m('14')), 2, 'congelar dos veces = un pago por titular, en el último partido del mes');
select is((select string_agg(distinct delta::text, ',' order by delta::text) from public.market_extras_other(null)
            where source = 'monthly'), '-5,5', '+5 y -5 (una sola vez aunque también gane la Bota)');
select is((select sum(l.delta - b.delta) from public.market_ledger(null) l join base b using (player_id, match_id)
            where l.player_id = pg_temp.holder('mejor_puntuacion')), 5::numeric, 'el ledger sube 5 al Jugador del Mes');
select is((select sum(delta) from public.goal_paid(null, null) where player_id = pg_temp.holder('paquete')), -5::numeric,
          'goal_paid lo descuenta (Museo)');
select is((select sum(delta) from public.goal_extras() where player_id = pg_temp.holder('paquete')), -5::numeric,
          'goal_extras lo descuenta (récords y noticias)');
select is_empty($$select * from public.market_moves_sport(null) except select * from sport0$$, 'no entra en pelotazo/crack');
select is((select j->'awards' from rec0), (select public.month_awards('2020-03-01')->'awards'), 'ni cambia los ganadores');
select is((select sum(delta) from public.player_market_moves(pg_temp.holder('paquete'))),
          (select sum(delta) from public.market_ledger(null) where player_id = pg_temp.holder('paquete')),
          'los orígenes suman el ledger');
select is(public.month_money('2020-03-01')->>'pay' || '/' || jsonb_array_length(public.month_money('2020-03-01')->'holders'),
          '5/2', 'month_money');

-- Suelo: con 2 € de valor, -5 deja 0.
select is((select min(value_after) >= 0 from public.market_ledger(null)), true, 'nunca negativo');

-- Compartido: cada titular íntegro.
update public.month_award_results r
   set awards = jsonb_build_array(jsonb_build_object('key', 'mejor_puntuacion', 'holders', jsonb_build_array(
         jsonb_build_object('player_id', pg_temp.p(1)), jsonb_build_object('player_id', pg_temp.p(3)))))
 where r.month = '2020-03-01';
select is(pg_temp.d(1) || '/' || pg_temp.d(3) || '/' || pg_temp.d(2), '5/5/0', 'compartido: 5 a cada uno');

-- Suelo real: un -200 deja el valor en 0.
update public.month_award_results r set pay = 200,
       awards = jsonb_build_array(jsonb_build_object('key', 'paquete', 'holders',
                  jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(2)))))
 where r.month = '2020-03-01';
select is((select value_after from public.market_ledger(null) where player_id = pg_temp.p(2) and match_id = pg_temp.m('14')),
          0::numeric, 'suelo en 0');
update public.month_award_results set pay = 5 where month = '2020-03-01';

-- Corrección: solo admin, recalcula y conserva pay.
select throws_ok($$select public.month_resettle('2020-03-01')$$, '42501', null, 'solo admin');
update public.players set is_admin = true where id = pg_temp.p(6);
update public.press_state set awards_pay_from = 'infinity' where id;
select public.month_resettle('2020-03-01');
select is((select pay from public.month_award_results where month = '2020-03-01'), 5::numeric, 'conserva pay');
select is((select count(*)::int from public.market_extras_other(null) where source = 'monthly'
             and player_id in (pg_temp.holder('mejor_puntuacion'), pg_temp.holder('paquete'))), 2, 'ganadores corregidos');

-- Pago de objetivos sin liquidar: solo lo ve su dueño (ME1); ME6 (tercero, aunque admin) no.
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (939, '1990/91', '1990-08-01', '1991-06-30');
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status)
values (939, pg_temp.p(1), 1, 'goles', 'facil', '{"t":1,"cmp":">="}', 'active');
insert into public.season_goal_payments (season_id, player_id, slot, match_id, amount)
values (939, pg_temp.p(1), 1, pg_temp.m('13'), 3);
create function pg_temp.goals() returns int language sql as $$
  select count(*)::int from public.player_market_moves(pg_temp.p(1)) where source = 'goal' $$;
select is(pg_temp.goals(), 0, 'sin liquidar: un tercero no ve el pago');
select set_config('request.jwt.claims', '{"sub":"a9139000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(pg_temp.goals(), 1, 'sin liquidar: el dueño sí');
insert into public.season_goal_settlements (season_id, player_id, match_id, total, completed, valid, paid_separately)
values (939, pg_temp.p(1), pg_temp.m('13'), 3, 1, 1, true);
select is(pg_temp.goals(), 1, 'liquidado: el dueño lo sigue viendo');
select set_config('request.jwt.claims', '{"sub":"a9139000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is(pg_temp.goals(), 1, 'liquidado: el tercero ya lo ve');

select * from finish();
rollback;
