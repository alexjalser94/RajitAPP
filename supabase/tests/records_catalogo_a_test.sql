begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- 0142 Catálogo A: una comprobación por familia. M1-M7 en la temporada 2001/02; p6 es el DT.
delete from public.matches;
delete from public.seasons;
insert into public.seasons (label, starts_on, ends_on) values ('2001/02', '2001-08-01', '2002-06-30');
create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b1420000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c1420000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a1420000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rc' || n || '@rajitapp.vercel.app' from generate_series(1, 20) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select pg_temp.p(n), ('a1420000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rc_' || n, 'RC' || n, '{MC}', 'x/a.png', true, n = 1
  from generate_series(1, 20) n;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, coach_player_id, voting_closes_at, created_by)
select pg_temp.m(i), i, date '2001-09-01' + 7 * i, '00:00', 'RC' || i, true, true, gf, ga, pg_temp.p(6), now() - interval '5 days', pg_temp.p(1)
  from (values (1, 2, 0), (2, 3, 0), (3, 1, 2), (4, 4, 1), (5, 2, 0), (6, 1, 0), (7, 0, 3)) v(i, gf, ga);
-- p1 juega todo y es portero; p2 falta M2-M4 y vuelve; p3 es suplente; p4 portero solo en M7 (dos porteros).
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select pg_temp.m(i), pg_temp.p(1), 'played'::public.attendance_role, true, true from generate_series(1, 7) i
union all select pg_temp.m(i), pg_temp.p(2), 'played', true, false from unnest(array[1, 5, 6, 7]) i
union all select pg_temp.m(i), pg_temp.p(3), 'played', false, false from generate_series(1, 7) i
union all select pg_temp.m(7), pg_temp.p(4), 'played', true, true;
insert into public.match_reports (match_id, player_id, goals, assists, own_goals, red_card, red_reason, pen_saved)
values (pg_temp.m(1), pg_temp.p(1), 0, 1, 0, false, null, 1), (pg_temp.m(2), pg_temp.p(1), 0, 0, 0, false, null, 0),
       (pg_temp.m(4), pg_temp.p(1), 0, 0, 0, false, null, 0), (pg_temp.m(1), pg_temp.p(3), 1, 1, 1, true, 'patada', 3);
insert into public.match_signups (match_id, player_id, signup_role, status)
values (pg_temp.m(1), pg_temp.p(5), 'spectator', 'attended'), (pg_temp.m(2), pg_temp.p(5), 'spectator', 'attended');
-- M1: cinco notas visibles (media del equipo).
insert into public.attendance (match_id, player_id, role) select pg_temp.m(1), pg_temp.p(n), 'played' from generate_series(7, 8) n;
insert into public.ballots (match_id, voter_id) select pg_temp.m(1), pg_temp.p(v) from generate_series(9, 13) v;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.m(1), pg_temp.p(t), 'player'::public.rating_kind, 7 from unnest(array[1, 2, 3, 7, 8]) t, generate_series(1, 5);
select set_config('request.jwt.claims', '{"sub":"a1420000-0000-0000-0000-000000000001","role":"authenticated"}', true);

create temp table rr as select * from public.record_rows_calc();
create function pg_temp.best(k text, n int) returns numeric language sql as $$
  select max(value) from rr where key = k and player_id is not distinct from case when n is null then null else pg_temp.p(n) end $$;

select is(array[pg_temp.best('ga_total', 3), pg_temp.best('propias_total', 3)], array[2, 1]::numeric[], 'deporte: G+A y propia puerta');
select is(array[pg_temp.best('racha_sin_gol', 1), pg_temp.best('racha_sin_gol', 2)], array[3, null]::numeric[], 'sin informe = sin dato: ni suma ni rompe');
select is(array[pg_temp.best('racha_jugando', 1), pg_temp.best('racha_jugando', 2), pg_temp.best('racha_ausente', 2)],
          array[7, 3, 3]::numeric[], 'asistencia: sin tolerancia');
select is(array[pg_temp.best('racha_titular', 1), pg_temp.best('racha_suplente', 3), pg_temp.best('racha_suplente', 1)],
          array[7, 7, null]::numeric[], 'titular y suplente');
select is(array[pg_temp.best('ausencias_temporada', 2), pg_temp.best('regreso_ausencias', 2), pg_temp.best('espectador_total', 5)],
          array[3, 3, 2]::numeric[], 'ausencias, regreso y espectador');
select is(array[pg_temp.best('porterias_cero_total', 1), pg_temp.best('encajados_temporada', 1), pg_temp.best('penaltis_parados_total', 1)],
          array[4, 3, 1]::numeric[], 'portero: M7 con dos porteros no atribuye goles encajados');
select ok(not exists (select 1 from rr where key like any (array['porteria%', '%portero%', 'encajados%', 'penaltis_parados%', 'racha_porteria%'])
                        and player_id not in (pg_temp.p(1), pg_temp.p(4))), 'portero solo por attendance.goalkeeper');
select is(array[pg_temp.best('rojas_total', 3), pg_temp.best('rojas_patada_total', 3), pg_temp.best('rojas_hablar_total', 3)],
          array[1, 1, null]::numeric[], 'disciplina');
select is(array[pg_temp.best('dt_victorias', 6), pg_temp.best('dt_derrotas', 6), pg_temp.best('dt_racha_victorias', 6),
                pg_temp.best('dt_mejor_diferencia', 6), pg_temp.best('dt_peor_diferencia', 6), pg_temp.best('dt_porterias_cero', 6)],
          array[5, 2, 3, 3, 3, 4]::numeric[], 'DT');
select is((select string_agg(mo || '=' || value, ' ' order by mo) from rr where key = 'dt_pct_victorias'), '5=80.0 6=83.3 7=71.4', 'DT: % desde 5 dirigidos');
select is(array[pg_temp.best('equipo_racha_victorias', null), pg_temp.best('equipo_racha_sin_encajar', null), pg_temp.best('goles_total_partido', null),
                pg_temp.best('jugadores_max', null)], array[3, 2, 5, 5]::numeric[], 'equipo');
select is((select string_agg(mo || '=' || value, ' ') from rr where key = 'media_max'), '1=7.00', 'media colectiva solo con 5 notas visibles');
select ok(not exists (select key from rr except select key from public.record_defs()), 'toda fila tiene definición');
select ok((select p.prosrc !~* '\m(ratings|award_votes|month_votes|gala_votes|ballots|private\.|absence_reason)'
             from pg_proc p where p.oid = 'public.record_rows_calc()'::regprocedure), 'ni votos ni motivos de ausencia');
select ok((select prosrc ~ 'record_defs\(\) d where d.neg' from pg_proc where oid = 'public.trophy_status_a8(uuid)'::regprocedure),
          'polaridad de trofeos desde record_defs');

-- Récordman: definiciones distintas batidas en el mes; primeras marcas y negativas no cuentan.
select ok(not (public.month_params()->'off') ? 'recordman', 'recordman activo');
delete from public.record_events where key is not null;
insert into public.record_events (key, mo, match_id, type, value, owners, displaced)
select k, mo, pg_temp.m(mo), t, 1, array(select pg_temp.p(x) from unnest(o) x), '{}' from (values
  ('goles_partido', 2, 'BROKEN', array[2]), ('ga_partido', 3, 'RECAPTURED', array[2]), ('asistencias_partido', 2, 'SELF_IMPROVED', array[2]),
  ('nota_max', 2, 'TIED', array[3]), ('nota_min', 3, 'BROKEN', array[3]),
  ('goles_total', 1, 'ESTABLISHED', array[3]), ('goles_total', 2, 'BROKEN', array[2, 3])) v(k, mo, t, o);
select is((select (a->>'value') || ' ' || (select string_agg(right(h->>'player_id', 1), '' order by h->>'player_id') from jsonb_array_elements(a->'holders') h)
             from jsonb_array_elements(public.month_awards('2001-09-01')->'awards') a where a->>'key' = 'recordman'),
          '3 2', 'recordman: batidas estrictas; no primeras marcas, empates, mejoras, negativas ni lo ya propio');
select ok(not exists (select 1 from unnest(array['record_defs()', 'record_rows_calc()', 'trophy_status_a8(uuid)', 'phase_c_freeze()']) f(f),
                        unnest(array['anon', 'authenticated']) r(r) where has_function_privilege(r.r, 'public.' || f.f, 'execute')), 'internas sin grant');

-- Rendimiento: 30 partidos y 20 jugadores, con notas.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, coach_player_id, voting_closes_at, created_by)
select pg_temp.m(i), i, date '2001-09-01' + 7 * i, '00:00', 'RC' || i, true, true, i % 5, i % 3, pg_temp.p(20), now() - interval '5 days', pg_temp.p(1)
  from generate_series(8, 30) i;
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select pg_temp.m(i), pg_temp.p(n), 'played', n <= 7, n = 1 from generate_series(8, 30) i, generate_series(1, 16) n where (i + n) % 5 <> 0;
insert into public.match_reports (match_id, player_id, goals, assists)
select a.match_id, a.player_id, 1, 1 from public.attendance a where a.match_id >= pg_temp.m(8) on conflict do nothing;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(8, 30) i, generate_series(16, 20) v;
insert into public.ratings (match_id, target_id, kind, score)
select a.match_id, a.player_id, 'player'::public.rating_kind, 4 + (ascii(right(a.player_id::text, 1)) + v) % 6
  from public.attendance a, generate_series(1, 5) v where a.match_id >= pg_temp.m(8) and a.match_id <= pg_temp.m(30);
update public.records_cache set at = '-infinity' where id = 1;
analyze; -- como en producción: con las estadísticas de una BD casi vacía el plan tarda el triple
select performs_ok('select public.records_cache_refresh()', 3000, 'refresco < 3 s con 30 partidos y 20 jugadores');
select ok((select count(*) from public.record_rows) > 500, 'con filas');

select * from finish();
rollback;
