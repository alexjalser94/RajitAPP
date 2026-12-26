begin;
create extension if not exists pgtap schema extensions;
select plan(36);

-- 0148 Euros de la gala (fixtures de museo_v2_test). Temporada 902 (la primera: mitades) con 12 partidos; p1..p10 elegibles, p11 con 4 notas en la segunda
-- mitad, p12 admin. Notas: p1..p10 = 9.5, 9, 8.5 ... 5, salvo p9 (sube de 3 a 7) y p10 (baja de 7 a 3).
delete from public.seasons;
delete from public.matches;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (902, '2024/25', date '2024-07-01', date '2025-06-30'),
 (903, '2025/26', date '2025-07-01', date '2026-06-30');
insert into auth.users (id, email)
select ('a1480000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'mz' || n || '@rajitapp.vercel.app' from generate_series(1, 15) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1480000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1480000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'mz' || n, 'MZ' || lpad(n::text, 2, '0'), '{MC}'::public.player_position[], 'x/a.png', true, n = 12
  from generate_series(1, 15) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1480000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1480000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1480000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;

-- DT: p13 gana los impares, p14 pierde los pares.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, coach_player_id, voting_closes_at, created_by)
select pg_temp.m(i), i, date '2024-09-01' + i * 7, '00:00', 'R' || i, true, true, false, case when i % 2 = 1 then 3 else 0 end, 1,
       pg_temp.p(case when i % 2 = 1 then 13 else 14 end), now() - interval '1 minute', pg_temp.p(12)
  from generate_series(1, 12) i;
insert into public.attendance (match_id, player_id, role, starter)
select pg_temp.m(i), pg_temp.p(p), 'played', p <> 10 from generate_series(1, 12) i, generate_series(1, 11) p where p <= 10 or i <= 10;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 12) i, generate_series(12, 15) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(i), pg_temp.p(p), 'player',
       case p when 9 then case when i <= 6 then 3 else 7 end when 10 then case when i <= 6 then 7 else 3 end
              when 11 then case when i <= 6 then 1 else 10 end else 10 - p * 0.5 end,
       case p when 1 then '{mago}'::text[] when 10 then '{turra}'::text[] else '{}'::text[] end
  from generate_series(1, 12) i, generate_series(1, 11) p, generate_series(1, 4) v where p <= 10 or i <= 10;
insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card, red_reason, own_goals, pen_missed)
select pg_temp.m(i), pg_temp.p(p), (p in (2, 3) and i = 1)::int, (p = 4 and i <= 3)::int, p = 5 and i <= 2,
       case when p = 5 and i = 1 then 'hablar' when p = 5 and i = 2 then 'otra' end, (p = 6 and i = 1)::int, 0
  from generate_series(1, 12) i, generate_series(1, 10) p;


create function pg_temp.w(k text) returns uuid[] language sql as $$
  select winner_ids from public.season_award_results where season_id = 902 and award_key = k $$;
create function pg_temp.set_w(k text, n int) returns void language sql as $$
  update public.season_award_results set winner_ids = array[pg_temp.p(n)] where season_id = 902 and award_key = k $$;
create function pg_temp.bal(n int) returns jsonb language sql as $$
  select b from jsonb_array_elements(public.season_balance(902)) b where b->>'player_id' = pg_temp.p(n)::text $$;
create function pg_temp.annual() returns int language sql as $$
  select count(*)::int from public.market_extras_other(null) where source = 'annual' $$;

select ok(has_function_privilege('authenticated', 'public.season_balance(int)', 'execute')
          and not has_function_privilege('anon', 'public.season_balance(int)', 'execute')
          and not has_function_privilege('authenticated', 'public.annual_money_rows()', 'execute')
          and not has_function_privilege('authenticated', 'public.market_run(int)', 'execute')
          and not has_function_privilege('authenticated', 'public.museum_pay()', 'execute'), 'permisos');
select is((select count(*)::int from jsonb_each_text(public.museum_pay()) x
            where not (public.museum_params()->(case when x.value::numeric > 0 then 'fame' else 'shame' end)) ? x.key), 0,
          'lista blanca: premios existentes y con su signo');

-- Objetivos reales: p1 cumple 5 de 5; p2 cumple 1 de 5.
update private.goal_state set since = '-infinity';
delete from public.season_goals where season_id = 902;
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status, assigned_at)
select 902, pg_temp.p(1), s, 'partidos', 'facil', '{"t":1,"cmp":">="}'::jsonb, case when s = 5 then 'signed' else 'active' end, timestamptz '2024-09-01' from generate_series(1, 5) s
union all
select 902, pg_temp.p(2), s, 'partidos', 'facil', jsonb_build_object('t', case when s = 1 then 1 else 50 end, 'cmp', '>='), case when s = 5 then 'signed' else 'active' end, timestamptz '2024-09-01' from generate_series(1, 5) s;

-- La liquidación falla dentro del trigger: certify_season lo revierte todo.
create function pg_temp.boom() returns trigger language plpgsql as $$ begin raise exception 'boom'; end $$;
create trigger boom before insert on public.season_goal_settlements for each row execute function pg_temp.boom();
select pg_temp.as_user(12);
select throws_ok($$select public.certify_season(902)$$,
                 'No se han podido liquidar los objetivos de la temporada: no se certifica. Inténtalo de nuevo.', 'liquidación fallida: no certifica');
select is((select count(*)::int from public.museum_certifications where season_id = 902)
          + (select count(*)::int from public.season_award_results where season_id = 902), 0, 'y no deja nada a medias');
drop trigger boom on public.season_goal_settlements;

select is(public.certify_season(902), 79, 'certificar -> liquidar real');
select is((select count(*)::int from public.season_goal_settlements where season_id = 902), 2, 'objetivos liquidados');
select is(pg_temp.w('matricula_honor'), array[pg_temp.p(1)], 'matrícula p1 desde la liquidación real');
select is(pg_temp.w('repetidor_ano'), array[pg_temp.p(2)], 'repetidor p2');
select is((select string_agg(pay::text, ',' order by award_key) from public.season_award_results where season_id = 902
            and award_key in ('balon_oro', 'balon_plomo', 'bota_oro', 'bocazas', 'mago_oro')), '25,-25,-5,10,2', 'importes congelados');
select is((select max(abs(pay)) from public.season_award_results where season_id = 902
            and not public.museum_pay() ? award_key), 0::numeric, 'lo no listado: 0');
select is((select count(*)::int from public.season_award_results where season_id = 902 and pay = 0 and award_key in
            ('pizarra_oro', 'pizarra_carton', 'fair_play', 'campeon_retos', 'agente_ano')), 5, 'Pizarras, Fair Play, Retos y Agente: 0');
create temp table base as select * from public.market_ledger(null);
create temp table sport0 as select * from public.market_moves_sport(null);
select is(public.certify_season(902), 79, 'recertificar antes de la gala');
create function pg_temp.same() returns boolean language sql as $$
  select not exists (select * from public.market_ledger(null) except select * from base)
     and not exists (select * from base except select * from public.market_ledger(null)) $$;

-- Antes de terminar: ni un céntimo, ni revelando todo en directo.
select public.gala_session(902, 'schedule', now() - interval '1 minute', now());
select public.gala_session(902, 'close_votes');
select public.gala_session(902, 'start');
select ok(not public.museum_award_json(902, 'balon_oro') ? 'pay', 'el importe no sale antes de revelar');
select public.gala_reveal(award_key) from public.season_award_results where season_id = 902;
select is((public.museum_award_json(902, 'balon_oro')->>'pay')::numeric, 25::numeric, 'revelado: importe');
select ok(pg_temp.same(), 'todo revelado sin terminar: ledger idéntico');
select ok(public.season_balance(902) is null and pg_temp.annual() = 0, 'sin balance ni origen de gala');
select is_empty($$select 1 from generate_series(1, 15) n, public.player_market_moves(pg_temp.p(n)) x where x.source = 'annual'$$,
                'player_market_moves no adelanta nada');

select public.gala_session(902, 'finish');
create temp table fin as select * from public.market_ledger(null);
select ok(pg_temp.annual() > 0 and not exists (
  select 1 from fin f join base b using (player_id, match_id)
    left join (select u.pid, sum(r.pay) s from public.season_award_results r, unnest(r.winner_ids) u(pid) where r.season_id = 902 group by 1) w on w.pid = f.player_id
   where f.delta - b.delta <> case when f.match_id = pg_temp.m(12) then coalesce(w.s, 0) else 0 end),
  'al terminar: cada ganador suma sus premios, solo en el último partido');
update public.season_award_results set sort = -sort where season_id = 902;
select public.gala_session(902, 'finish');
select is_empty($$select * from public.market_ledger(null) except select * from fin$$, 'dos finish y otro orden: un solo pago');
select is_empty($$select * from public.market_moves_sport(null) except select * from sport0$$, 'no entra en pelotazo/crack');
select ok(not exists (select 1 from public.season_award_results where source = 'vote' and pay <> 0), 'votados: 0');
select throws_ok($$update public.season_award_results set pay = 5 where source = 'vote' and season_id = 902$$, '23514', null, 'un votado no puede pagar');
select is((select sum(delta) from public.player_market_moves(pg_temp.p(1))),
          (select sum(delta) from public.market_ledger(null) where player_id = pg_temp.p(1)), 'los orígenes suman el ledger');

-- Oro + Bota = 35, y compartido íntegro.
update public.season_award_results set winner_ids = '{}' where season_id = 902;
select pg_temp.set_w('balon_oro', 7), pg_temp.set_w('fair_play', 7);
update public.season_award_results set winner_ids = array[pg_temp.p(7), pg_temp.p(8)] where season_id = 902 and award_key = 'bota_oro';
select pg_temp.as_user(3);
select is((pg_temp.bal(7)->>'total') || '/' || (pg_temp.bal(8)->>'total'), '35/10', 'Oro + Bota = 35; bota compartida = 10 a cada uno');
select is((pg_temp.bal(7)->>'after')::numeric, (select value_after + 35 from base where player_id = pg_temp.p(7) and match_id = pg_temp.m(12)),
          'valor final = previo + 35');
select ok((select sum(delta) from public.goal_extras() where player_id = pg_temp.p(7)) = 35
          and (select sum(delta) from public.goal_paid(null, null) where player_id = pg_temp.p(7)) = 35, 'goal_extras y goal_paid lo descuentan');

-- Suelo: previo 8, -33 -> 0 con ajuste +25. Y con previo en el suelo, un +25 vale 25.
update public.month_award_results r set last_match = pg_temp.m(12),
       pay = (select value_after from base where player_id = pg_temp.p(5) and match_id = pg_temp.m(12)) - 8,
       awards = jsonb_build_array(jsonb_build_object('key', 'paquete', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(5)))))
 where r.month = '2024-11-01';
update public.season_award_results set winner_ids = '{}' where season_id = 902;
select pg_temp.set_w('balon_plomo', 5), pg_temp.set_w('cono_oro', 5), pg_temp.set_w('mago_oro', 5);
select is((select concat_ws('/', (b->>'before')::numeric::int, (b->>'total')::int, (b->>'floor')::numeric::int, (b->>'after')::numeric::int) from pg_temp.bal(5) b),
          '8/-33/25/0', 'suelo de la gala');

-- 0150: último partido sin papeletas (no visible, pero mueve mercado): la gala va detrás. 8 + 6 - 33 -> 0.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values (pg_temp.m(16), 13, '2024-12-15', '00:00', 'R16', true, true, 2, 0, now() - interval '1 minute', pg_temp.p(12));
insert into public.attendance (match_id, player_id, role) values (pg_temp.m(16), pg_temp.p(5), 'played');
insert into public.match_reports (match_id, player_id, goals) values (pg_temp.m(16), pg_temp.p(5), 3);
select ok(not public.results_visible(pg_temp.m(16)), 'el último partido no tiene resultados visibles');
select is((select concat_ws('/', (b->>'before')::numeric::int, (b->>'total')::int, (b->>'after')::numeric::int) from pg_temp.bal(5) b),
          '14/-33/0', 'ancla en el último partido: 8 + 6 - 33 -> 0');
select is((pg_temp.bal(5)->>'after')::numeric,
          (select l.value_after from public.market_ledger(null) l join public.matches m on m.id = l.match_id
            where l.player_id = pg_temp.p(5) order by m.played_on desc, m.jornada desc, m.id desc limit 1),
          'balance = valor final de la temporada');
delete from public.matches where id = pg_temp.m(16);
update public.month_award_results set pay = pay + 100 where month = '2024-11-01';
update public.season_award_results set winner_ids = '{}' where season_id = 902;
select pg_temp.set_w('balon_oro', 5);
select is((select concat_ws('/', (b->>'before')::numeric::int, (b->>'floor')::numeric::int, (b->>'after')::numeric::int) from pg_temp.bal(5) b),
          '0/0/25', 'previo en el suelo: el premio entra entero');

-- La temporada siguiente sigue empezando en 100.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values (pg_temp.m(13), 1, '2025-09-07', '00:00', 'R13', true, true, 1, 1, now() - interval '1 minute', pg_temp.p(12));
insert into public.attendance (match_id, player_id, role) values (pg_temp.m(13), pg_temp.p(5), 'played');
insert into public.match_reports (match_id, player_id, goals) values (pg_temp.m(13), pg_temp.p(5), 1);
select ok((select value_after - delta = 100 from public.market_ledger(null) where player_id = pg_temp.p(5) and match_id = pg_temp.m(13)),
          'la siguiente temporada empieza en 100');

-- Reliquidar objetivos después de la gala: el de valor no se cumple con dinero de la gala.
select pg_temp.set_w('balon_oro', 7);
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status, assigned_at)
select 902, pg_temp.p(7), 1, c.key, c.diffs[1], jsonb_build_object('cmp', '>=', 't', (select value_after + 5 from base where player_id = pg_temp.p(7) and match_id = pg_temp.m(12))),
       'active', timestamptz '2024-09-01' from public.goal_catalog() c where c.metric = 'valor' limit 1;
select pg_temp.as_user(12);
select public.goal_resettle(902);
select is((select result from public.season_goals where season_id = 902 and player_id = pg_temp.p(7) and slot = 1), 'failed', 'objetivo de valor sin los euros de la gala');

-- Certificación anterior a 0148: recertificar tampoco paga.
update public.season_award_results set revealed_at = null where season_id = 902;
select is(pg_temp.annual(), 0, 'sin revelar no paga aunque la gala conste terminada');
delete from public.gala_sessions where season_id = 902;
update public.museum_certifications set pays = false where season_id = 902;
select public.certify_season(902);
select is((select max(abs(pay)) from public.season_award_results where season_id = 902), 0::numeric, 'sin retroactividad');
-- Sin objetivos no se bloquea.
delete from public.season_goal_settlements where season_id = 902;
delete from public.season_goals where season_id = 902;
select is(public.certify_season(902), 79, 'temporada sin objetivos: certifica');

select * from finish();
rollback;
