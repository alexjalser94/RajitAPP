begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

-- 0143 Catálogo B. Temporada en curso alrededor de hoy (M1-M12, con notas); p1 juega todo.
delete from public.matches;
delete from public.seasons;
insert into public.seasons (label, starts_on, ends_on) values ('2001/02', current_date - 300, current_date + 60);
create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b1430000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c1430000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a1430000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rb' || n || '@rajitapp.vercel.app' from generate_series(1, 20) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select pg_temp.p(n), ('a1430000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rb_' || n, 'RB' || n, '{MC}', 'x/a.png', true, n = 1
  from generate_series(1, 20) n;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, current_date - 200 + 7 * i, '00:00', 'RB' || i, true, true, 2, 1, now() - interval '5 days', pg_temp.p(1)
  from generate_series(1, 12) i;
-- Queda un partido por jugar: la temporada sigue abierta.
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by)
values (pg_temp.m(99), current_date + 10, '12:00', 'RBX', false, now() + interval '20 days', pg_temp.p(1));
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select pg_temp.m(i), pg_temp.p(n), 'played', true, false from generate_series(1, 12) i, generate_series(1, 3) n;
insert into public.match_reports (match_id, player_id, goals, assists)
select pg_temp.m(i), pg_temp.p(1), 1, 0 from generate_series(1, 12) i;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 12) i, generate_series(4, 8) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(i), pg_temp.p(t), 'player'::public.rating_kind, case t when 1 then 8 else 4 end,
       case when t = 1 then '{mago}'::text[] else '{}'::text[] end
  from generate_series(1, 12) i, generate_series(1, 3) t, generate_series(1, 5);
-- Premio mensual congelado (con paga) y premios del Museo: uno sin revelar.
insert into public.month_award_results (month, awards, top3, pay, last_match)
values (date_trunc('month', current_date - 200 + 84)::date,
        jsonb_build_array(jsonb_build_object('key', 'bota', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(2)))),
                          jsonb_build_object('key', 'paquete', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(2))))),
        '[]', 5, pg_temp.m(12));
insert into public.season_award_results (season_id, award_key, source, winner_ids, revealed_at)
select s.id, v.k, 'auto', array[pg_temp.p(v.p)], v.at
  from public.seasons s, (values ('balon_oro', 3, null::timestamptz), ('balon_plomo', 2, now())) v(k, p, at);
select set_config('request.jwt.claims', '{"sub":"a1430000-0000-0000-0000-000000000001","role":"authenticated"}', true);

create temp table rr as select * from public.record_rows_calc();
create function pg_temp.best(k text, n int) returns numeric language sql as $$
  select value from rr where key = k and player_id = pg_temp.p(n) order by mo desc limit 1 $$;

select is(array[pg_temp.best('goles_temporada', 1), pg_temp.best('nota_media_temporada_max', 1), pg_temp.best('nota_media_historica_min', 2)],
          array[12, 8, 4]::numeric[], 'temporada y medias');
select is((select count(*)::int from rr where key = 'nota_media_historica_max' and player_id = pg_temp.p(1)), 3, 'media solo desde 10 partidos');
select is(array[pg_temp.best('premios_mes_pos', 2), pg_temp.best('premios_mes_neg', 2), pg_temp.best('premios_museo_neg', 2)],
          array[1, 1, 1]::numeric[], 'premios del mes y del Museo revelados');
select ok(not exists (select 1 from rr where key in ('premios_museo_pos', 'balones_oro')), 'Museo sin revelar no aparece');
-- El premio mensual (5 €) está en el libro, pero no en los récords de movimiento.
select ok((select max(value) from rr where key = 'mercado_subida' and player_id = pg_temp.p(2) and match_id = pg_temp.m(12))
          is not distinct from (select max(value) from rr where key = 'mercado_subida' and player_id = pg_temp.p(3) and match_id = pg_temp.m(12)),
          'premio fuera de los deltas de partido');
select is((select delta from public.market_ledger(null) where player_id = pg_temp.p(3) and match_id = pg_temp.m(12))
          - (select delta from public.market_ledger(null) where player_id = pg_temp.p(2) and match_id = pg_temp.m(12)), 5.00,
          'pero sí está en el libro de mercado');
select is(array[pg_temp.best('chapa:mago:total', 1), pg_temp.best('chapa:mago:partido', 1)], array[60, 5]::numeric[], 'chapas por id');

-- Pago de un objetivo de la temporada sin liquidar (secreto): ningún récord cambia, ni de movimiento ni de valor.
insert into public.season_goals (season_id, player_id, slot, status, template_key, difficulty, rules_version)
select s.id, pg_temp.p(2), 1, 'active', 'v2_goles', 'facil', 2 from public.seasons s where s.label = '2001/02';
insert into public.season_goal_payments (season_id, player_id, slot, match_id, amount)
select s.id, pg_temp.p(2), 1, pg_temp.m(6), 90 from public.seasons s where s.label = '2001/02';
create temp table rr_paid as select * from public.record_rows_calc();
select ok((select value_after from public.market_ledger(null) where player_id = pg_temp.p(2) and match_id = pg_temp.m(6)) > 150
          and not exists ((table rr except all table rr_paid) union all (table rr_paid except all table rr)),
          'pago sin liquidar: ningún récord lo revela');
-- Liquidada la temporada, el valor ya es público; las subidas e inversores siguen sin contarlo (0103).
insert into public.season_goal_settlements (season_id, player_id, match_id, total, completed, valid, paid_separately)
select s.id, pg_temp.p(2), pg_temp.m(12), 90, 1, 1, true from public.seasons s where s.label = '2001/02';
create temp table rr_done as select * from public.record_rows_calc();
select ok((select max(value) from rr_done where key = 'mercado_max' and player_id = pg_temp.p(2)) > 150
          and not exists (select 1 from (values ('mercado_subida'), ('mercado_inversor_total'), ('mercado_lehman_total')) k(k)
                           where exists ((select * from rr where rr.key = k.k except all select * from rr_done)
                                         union all (select * from rr_done d where d.key = k.k except all select * from rr))),
          'liquidada: el valor lo cuenta, los movimientos no');
delete from public.season_goal_settlements where player_id = pg_temp.p(2);
delete from public.season_goals where player_id = pg_temp.p(2);

update public.records_cache set at = '-infinity' where id = 1;
select public.records_cache_refresh();
create function pg_temp.j(k text) returns jsonb language sql as $$
  select e from public.records_cache c cross join jsonb_array_elements(c.j) e where c.id = 1 and e->>'key' = k $$;
select ok(pg_temp.j('goles_temporada')->'holders'->0->>'provisional' = 'true'
          and not exists (select 1 from public.record_events e join public.record_defs() d on d.key = e.key where d.grain in ('T', 'A')),
          'temporada en curso: provisional y sin eventos; las medias tampoco tienen');
select ok(pg_temp.j('chapa:mago:total')->>'minor' = 'true' and pg_temp.j('chapa:mago:total')->>'label' is not null, 'chapa: se ve como minor');
select is((select count(*)::int from public.trophy_status_a8(pg_temp.p(1)) where ok and key = 'hombre_record'), 1, 'con récords no minor');
select ok((select prosrc ~ $re$e->>'minor' is null and h->>'provisional' is null$re$ from pg_proc where oid = 'public.trophy_status_a8(uuid)'::regprocedure),
          'trofeos sin chapas ni temporada provisional');

-- Temporada cerrada (ya hay otra posterior): deja de ser provisional y nace el evento.
update public.seasons set ends_on = current_date - 51 where label = '2001/02';
insert into public.seasons (label, starts_on, ends_on) values ('2002/03', current_date - 50, current_date + 300);
update public.records_cache set at = '-infinity' where id = 1;
select public.records_cache_refresh();
select ok(pg_temp.j('goles_temporada')->'holders'->0->>'provisional' is null
          and (select type from public.record_events where key = 'goles_temporada') = 'ESTABLISHED',
          'temporada cerrada: firme y con historial');

-- Congelar el mes: la copia es reciente (dentro del TTL) y aun así cuenta la marca recién batida.
insert into public.match_reports (match_id, player_id, goals, assists) values (pg_temp.m(3), pg_temp.p(2), 3, 0);
select public.phase_c_freeze();
select ok(exists (select 1 from public.month_award_results r cross join jsonb_array_elements(r.awards) a
                   cross join jsonb_array_elements(a->'holders') h
                   where r.month = date_trunc('month', current_date - 179)::date and a->>'key' = 'recordman'
                     and h->>'player_id' = pg_temp.p(2)::text), 'recordman con la marca recién batida');

-- Prensa: ni mejoras propias ni chapas; un relevo sí.
delete from public.news where id is not null;
delete from public.record_events where key is not null;
update public.press_state set forma_check = now() where id;
update public.records_cache set j = (
  select jsonb_agg(jsonb_build_object('key', k, 'dir', 'max', 'value', 5, 'times_broken', 1,
           'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1), 'match_id', pg_temp.m(1))))
         || case when k like 'chapa:%' then '{"minor":true}'::jsonb else '{}' end)
    from unnest(array['goles_partido', 'ga_partido', 'chapa:mago:partido']) k) where id = 1;
update public.press_state set record_base = '{"goles_partido":3,"ga_partido":3,"chapa:mago:partido":3}' where id;
insert into public.record_events (key, mo, match_id, type, value, owners, displaced)
values ('goles_partido', 2, pg_temp.m(2), 'SELF_IMPROVED', 5, '{}', '{}'),
       ('ga_partido', 2, pg_temp.m(2), 'BROKEN', 4, '{}', '{}'), ('ga_partido', 3, pg_temp.m(3), 'SELF_IMPROVED', 5, '{}', '{}');
select public.press_records_forma();
select is((select string_agg(params->>'key', ',') from public.news where kind = 'record'), 'ga_partido',
          'sin noticia por mejora propia ni por chapa; con relevo previo sí');
select is((select record_base->>'goles_partido' from public.press_state), '5', 'la base sube igualmente');

select ok(not exists (select 1 from unnest(array['record_defs()', 'record_rows_calc()', 'record_events_calc()', 'record_book_json(boolean)',
                        'trophy_status_a8(uuid)', 'press_records_forma()']) f(f),
                        unnest(array['anon', 'authenticated']) r(r) where has_function_privilege(r.r, 'public.' || f.f, 'execute')), 'internas sin grant');

-- Rendimiento: 30 partidos y 20 jugadores, con notas, chapas e informes.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, coach_player_id, voting_closes_at, created_by)
select pg_temp.m(i), i, current_date - 200 + 5 * i, '00:00', 'RB' || i, true, true, i % 5, i % 3, pg_temp.p(20), now() - interval '5 days', pg_temp.p(1)
  from generate_series(13, 30) i;
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select pg_temp.m(i), pg_temp.p(n), 'played', n <= 7, n = 1 from generate_series(13, 30) i, generate_series(1, 16) n
 where (i + n) % 5 <> 0 on conflict do nothing;
insert into public.match_reports (match_id, player_id, goals, assists)
select a.match_id, a.player_id, 1, 1 from public.attendance a on conflict do nothing;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(13, 30) i, generate_series(16, 20) v
  on conflict do nothing;
insert into public.ratings (match_id, target_id, kind, score, badges)
select a.match_id, a.player_id, 'player'::public.rating_kind, 4 + (ascii(right(a.player_id::text, 1)) + v) % 6, '{mago,escopeta}'
  from public.attendance a, generate_series(1, 5) v;
-- Estadísticas como en producción (autovacuum): sin ellas card_badge_balance (0112) elige un plan de decenas de segundos.
analyze public.matches, public.players, public.attendance, public.match_reports, public.ballots, public.ratings;
update public.records_cache set at = '-infinity' where id = 1;
select performs_ok('select public.records_cache_refresh()', 3000, 'refresco < 3 s con 30 partidos y 20 jugadores');
select ok((select count(*) from public.record_rows) > 2000, 'con filas');

-- 0169: un trofeo privado no mueve el récord público de trofeos; uno público sí.
create temp table t_antes as select player_id, sum(value) n from public.record_rows_calc() where key = 'trofeos_total' group by 1;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(1), t.key from public.trophies t where t.private on conflict do nothing;
select set_eq($$select player_id, sum(value) from public.record_rows_calc() where key = 'trofeos_total' group by 1$$,
              'select player_id, n from t_antes', 'trofeos_total no cuenta los privados');
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(20), t.key from public.trophies t where t.key in ('pepe', 'panini') on conflict do nothing;
select set_ne($$select player_id, sum(value) from public.record_rows_calc() where key = 'trofeos_total' group by 1$$,
              'select player_id, n from t_antes', 'los públicos sí');
select * from finish();
rollback;
