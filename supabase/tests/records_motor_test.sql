begin;
create extension if not exists pgtap with schema extensions;
select plan(40);

-- 0141 Motor de récords. Temporada 1: J1-J9 (M1-M9); temporada 2: M10. La tabla J1-J9 es la de la spec 06 §12.1.
delete from public.matches;
delete from public.seasons;
insert into public.seasons (label, starts_on, ends_on) values ('2001/02', '2001-08-01', '2002-06-30'), ('2002/03', '2002-08-01', '2003-06-30');
create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rm' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.p(n), ('a1410000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rm_' || n, 'RM' || n, '{MC}', 'x/a.png', true
  from generate_series(1, 6) n;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), case when i < 10 then i else 1 end, case when i < 10 then date '2001-09-01' + 7 * i else date '2002-09-01' end,
       '00:00', 'RM' || i, true, true, 5, 5, now() - interval '5 days', pg_temp.p(1) from generate_series(1, 10) i;
-- p1: la tabla. p2: M1 marca, M2 sin informe, M3 marca. p3: M9 marca y M10 (otra temporada) marca. p4 y p5: notas en M1.
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(p), 'played'
  from (values (1, 1), (2, 1), (4, 1), (5, 1), (8, 1), (9, 1), (1, 2), (2, 2), (3, 2), (9, 3), (10, 3), (1, 4), (1, 5)) v(i, p);
insert into public.match_reports (match_id, player_id, goals, assists)
select pg_temp.m(i), pg_temp.p(p), g, 0
  from (values (1, 1, 1), (2, 1, 1), (4, 1, 1), (5, 1, 1), (8, 1, 1), (9, 1, 0), (1, 2, 1), (3, 2, 1), (9, 3, 1), (10, 3, 1)) v(i, p, g);
insert into public.ballots (match_id, voter_id) select pg_temp.m(1), pg_temp.p(v) from generate_series(1, 5) v;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.m(1), pg_temp.p(4), 'player'::public.rating_kind, 10 from generate_series(1, 4)
union all select pg_temp.m(1), pg_temp.p(5), 'player', 7 from generate_series(1, 5);
select set_config('request.jwt.claims', '{"sub":"a1410000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Rachas
create temp table rr as select * from public.record_rows_calc();
create function pg_temp.run(n int) returns text language sql as $$
  select string_agg('J' || r.mo || '=' || r.value, ' ' order by r.mo) from rr r where r.key = 'racha_goles' and r.player_id = pg_temp.p(n) $$;
select is(pg_temp.run(1), 'J1=1 J2=2 J4=3 J5=4 J8=1', 'spec §12.1: una ausencia pausa, dos rompen, jugar sin marcar corta');
select is(pg_temp.run(2), 'J1=1 J3=2', 'jugar sin informe: ni suma ni rompe');
select is(pg_temp.run(3), 'J9=1 J10=1', 'el cambio de temporada rompe la racha');
select is((select string_agg(mo || '=' || value, ' ' order by mo) from rr where key = 'goles_total' and player_id = pg_temp.p(1)),
          '1=1 2=2 4=3 5=4 8=5', 'acumulado: total tras cada partido que lo cambia');
select is((select array_agg(season_id order by mo) from rr where key = 'goles_total' and player_id = pg_temp.p(3)),
          (select array_agg(s.id order by s.starts_on) from public.seasons s), 'cada fila lleva su temporada');

-- Notas: 5 valoraciones
select is((select array_agg(distinct player_id) from rr where key in ('nota_max', 'nota_min')), array[pg_temp.p(5)], '4 votantes: fuera de nota_max y nota_min');
select ok((select r.score = 10 and r.n = 4 from public.perf_rows() r where r.player_id = pg_temp.p(4)), 'esa nota sí es visible en su partido');
select is((select (e->>'value')::numeric from jsonb_array_elements(public.records_book()) e where e->>'key' = 'nota_max'), 7::numeric, 'mejor nota con muestra');
select is((select array_agg(distinct k order by k) from jsonb_array_elements(public.records_book()) e, jsonb_object_keys(e) k),
          array['dir', 'holders', 'key', 'times_broken', 'value'], 'JSON sin claves nuevas (ni muestra ni motivo)');

-- Caché = vivo; refrescar dos veces deja los mismos eventos
update public.records_cache set at = '-infinity' where id = 1;
select public.records_cache_refresh();
select is((select j from public.records_cache), public.records_book(), 'la copia es el libro en vivo');
select set_eq('select key, player_id, match_id, mo, value from public.record_rows', 'select key, player_id, match_id, mo, value from rr', 'record_rows = candidatos');
create temp table e1 as select * from public.record_events;
select ok((select count(*) > 0 from e1), 'hay historial');
update public.records_cache set at = '-infinity' where id = 1;
select public.records_cache_refresh();
select set_eq('select * from public.record_events', 'select * from e1', 'refrescar dos veces = mismos eventos');
select ok((select bool_and(b.tb = coalesce(x.n, 0)) from (
             select e->>'key' k, (e->>'times_broken')::int tb from jsonb_array_elements(public.records_book()) e where e->>'times_broken' is not null) b
             left join (select key, count(*)::int n from public.record_events where type in ('BROKEN', 'SELF_IMPROVED', 'RECAPTURED') group by key) x
               on x.key = b.k), 'times_broken cuadra con el historial');
-- TTL
insert into public.record_rows (key, player_id, match_id, mo, value) values ('goles_partido', pg_temp.p(6), pg_temp.m(1), 1, 99);
select public.records_cache_refresh();
select ok(exists (select 1 from public.record_rows where value = 99), 'dentro del TTL no recalcula');

-- Historial con filas a mano: A = p1, B = p2, C = p3
delete from public.record_rows where key is not null;
insert into public.record_rows (key, player_id, match_id, mo, value)
select k, pg_temp.p(p), pg_temp.m(mo), mo, v from (values
  ('goles_partido', 1, 1, 2), ('goles_partido', 2, 2, 2), ('goles_partido', 1, 3, 2), ('goles_partido', 2, 4, 3), ('goles_partido', 3, 4, 3),
  ('goles_partido', 1, 5, 4), ('goles_partido', 1, 6, 5), ('goles_partido', 2, 7, 5), ('goles_partido', 3, 7, 4), ('goles_partido', 1, 8, 6),
  ('asistencias_partido', 1, 1, 1), ('asistencias_partido', 2, 2, 2), ('asistencias_partido', 3, 2, 2),
  ('nota_min', 1, 1, 5), ('nota_min', 2, 2, 6), ('nota_min', 3, 3, 4),
  ('retos_balance', 1, 1, -5), ('retos_balance', 2, 2, 10), ('retos_balance', 2, 3, 4), ('retos_balance', 1, 4, 7)) t(k, p, mo, v);
insert into public.record_rows (key, player_id, match_id, mo, value)
select 'goles_favor', null, pg_temp.m(mo), mo, v from (values (1, 3), (2, 3), (3, 4)) t(mo, v);
create temp table ev as select * from public.record_events_calc();
create function pg_temp.e(k text, o int) returns text language sql as $$
  select type || ' ' || value || ' ' || coalesce(prev_value::text, '-') || ' +' || (select string_agg(right(u::text, 1), '' order by u) from unnest(owners) u)
         || ' -' || coalesce((select string_agg(right(u::text, 1), '' order by u) from unnest(displaced) u), '')
    from ev where key = k and mo = o $$;
select is(pg_temp.e('goles_partido', 1), 'ESTABLISHED 2 - +1 -', 'primera marca: no bate nada');
select is(pg_temp.e('goles_partido', 2), 'TIED 2 2 +12 -', 'igualar no bate: copropiedad');
select is(pg_temp.e('goles_partido', 3), null, 'repetir la marca propia no es evento');
select is(pg_temp.e('goles_partido', 4), 'BROKEN 3 2 +23 -1', 'un dueño y un aspirante superan a la vez: cambia de manos');
select is(pg_temp.e('goles_partido', 5), 'RECAPTURED 4 3 +1 -23', 'reconquista');
select is(pg_temp.e('goles_partido', 6), 'SELF_IMPROVED 5 4 +1 -', 'mejora propia');
select is(pg_temp.e('goles_partido', 7), 'TIED 5 5 +12 -', 'en el lote solo cuenta la mejor marca');
select is(pg_temp.e('goles_partido', 8), 'SELF_IMPROVED 6 5 +1 -2', 'un copropietario mejora: el otro la pierde');
select is(pg_temp.e('asistencias_partido', 2), 'BROKEN 2 1 +23 -1', 'dos superan a la vez: un evento, dos dueños');
select is((select count(*)::int from ev where key = 'asistencias_partido'), 2, 'sin cadena de conquistas dentro del lote');
select is(pg_temp.e('nota_min', 3), 'BROKEN 4 5 +3 -1', 'sentido mínimo');
select is((select count(*)::int from ev where key = 'nota_min'), 2, 'peor nota: 6 no bate a 5');
select is((select string_agg(mo || type, ' ' order by mo) from ev where key = 'retos_balance'), '2ESTABLISHED', 'acumulado: ni negativos ni bajadas son marca');
select is((select string_agg(type || cardinality(owners), ' ' order by mo) from ev where key = 'goles_favor'), 'ESTABLISHED0 TIED0 BROKEN0', 'equipo: el dueño es el partido');
select is((select e->'holders'->0->>'player_id' from jsonb_array_elements(public.record_book_json(false)) e where e->>'key' = 'retos_balance'),
          pg_temp.p(1)::text, 'el libro sigue enseñando el neto vigente (7 > 4)');

-- Definiciones: polaridad de trophy_status_a8, sección de lib/records.ts, minor marcadas en el libro
select is((select array_agg(key order by key) from public.record_defs() where neg and section not in ('equipo', 'chapas')),
          array['amarillas_total', 'ausencias_temporada', 'carta_min', 'chapas_neg', 'chapas_neg_temporada', 'chapas_neg_total', 'dt_derrotas', 'dt_dif_contra_total',
                'dt_peor_diferencia', 'dt_racha_derrotas', 'encajados_partido', 'encajados_temporada', 'forma_min', 'humo_error_max',
                'humo_mae_max', 'mercado_caida', 'mercado_caida_sport', 'mercado_drawdown', 'mercado_jornadas_bottom',
                'mercado_lehman_sport', 'mercado_lehman_total', 'mercado_min', 'mercado_racha_bajada', 'misiones_pct_min',
                'misiones_racha_fallos', 'nota_media_historica_min', 'nota_media_temporada_min', 'nota_min', 'nvp_temporada',
                'nvp_total', 'penaltis_cometidos_total', 'penaltis_fallados_total', 'premios_mes_neg', 'premios_museo_neg',
                'propias_total', 'racha_ausente', 'racha_con_negativa', 'racha_derrotas', 'racha_forma_baja', 'racha_nota_baja',
                'racha_nvp', 'racha_sin_asistencia', 'racha_sin_gol', 'racha_sin_positiva', 'racha_suplente', 'retos_derrotas',
                'retos_pct_min', 'retos_perdida', 'retos_racha_derrotas', 'rojas_hablar_total', 'rojas_patada_total', 'rojas_total'],
          'negativos (los lee trophy_status_a8)');
select ok(not exists (select key from rr except select key from public.record_defs()), 'toda fila tiene definición');
create or replace function public.record_defs()
returns table (key text, dir int, neg boolean, section text, grain text, minor boolean) language sql immutable set search_path = '' as $$
  values ('goles_partido', 1, false, 'partido', 'P', true), ('nota_min', -1, true, 'partido', 'P', false) $$;
select is((select jsonb_agg(e->>'key' || ':' || coalesce(e->>'minor', '-') order by e->>'key') from jsonb_array_elements(public.record_book_json(false)) e),
          '["goles_partido:true", "nota_min:-"]'::jsonb, 'las minor salen marcadas (0143)');

-- Permisos
select ok(not exists (select 1 from unnest(array['record_defs()', 'record_rows_calc()', 'record_events_calc()', 'record_book_json(boolean)', 'records_cache_refresh()']) f(f),
                        unnest(array['anon', 'authenticated']) r(r)
                       where has_function_privilege(r.r, 'public.' || f.f, 'execute')), 'internas sin grant');
select ok(has_function_privilege('authenticated', 'public.records_book_cached()', 'execute')
      and not has_function_privilege('anon', 'public.records_book_cached()', 'execute'), 'records_book_cached: solo authenticated');
select ok(not exists (select 1 from unnest(array['record_rows', 'record_events']) t(t), unnest(array['anon', 'authenticated']) r(r)
                       where has_table_privilege(r.r, 'public.' || t.t, 'select, insert, update, delete')), 'tablas sin grants');
select is((select count(*)::int from pg_class c where c.oid in ('public.record_rows'::regclass, 'public.record_events'::regclass) and c.relrowsecurity
             and not exists (select 1 from pg_policy p where p.polrelid = c.oid)), 2, 'RLS sin políticas');
select ok((select bool_and(p.prosrc !~* '\m(ratings|award_votes|month_votes|gala_votes|ballots|private\.)') from pg_proc p
            where p.oid in ('public.record_rows_calc()'::regprocedure, 'public.record_events_calc()'::regprocedure, 'public.record_book_json(boolean)'::regprocedure,
                            'public.records_cache_refresh()'::regprocedure, 'public.records_book_cached()'::regprocedure)), 'el motor no lee votos ni recibos');
set local role authenticated;
select ok(jsonb_array_length(public.records_book_cached()) > 0, 'un miembro lee la copia');
select set_config('request.jwt.claims', '{"sub":"a1410000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select throws_ok('select public.records_book_cached()', '42501', 'sin permiso', 'no miembro: sin permiso');

select * from finish();
rollback;
