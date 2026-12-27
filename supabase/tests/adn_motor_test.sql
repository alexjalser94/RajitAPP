begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0161: motor de ADN. 1) permisos y catálogo; 2) métricas y compatibilidad con las fuentes sustituidas; 3) cortes; 4) estabilidad.
select ok(not has_function_privilege(r, f, 'execute'), f || ' sin grant a ' || r)
  from unnest(array['public.adn_catalog_def()', 'public.adn_matches(smallint)', 'public.adn_metrics(smallint, int)', 'public.adn_eval(smallint, int)',
                    'public.adn_pick(uuid, uuid, uuid, text, text, int, text)', 'public.adn_publish(smallint, boolean)', 'public.adn_sync()']) f,
       unnest(array['anon', 'authenticated']) r;
select ok(not has_function_privilege('anon', 'public.adn_rebuild(smallint)', 'execute')
          and has_function_privilege('authenticated', 'public.adn_rebuild(smallint)', 'execute'), 'adn_rebuild: solo con sesión');
select ok(c.relrowsecurity and not has_table_privilege('authenticated', c.oid, 'select, insert, update, delete')
          and not has_table_privilege('anon', c.oid, 'select, insert, update, delete')
          and not exists (select 1 from pg_policy p where p.polrelid = c.oid), c.relname || ': RLS, sin políticas ni grants')
  from pg_class c where c.oid in ('public.adn_publications'::regclass, 'public.adn_scores'::regclass, 'public.adn_states'::regclass);
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'adn\_%'
             and p.prosecdef and p.proconfig @> array['search_path=""']), 10, 'definer y search_path vacío');
select is_empty($$select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'adn\_%'
                    and p.prosrc ~* '\m(ratings|award_votes|month_votes|gala_votes|card_votes|ballots|absence_reason|private\.)'$$,
                'no lee votos, recibos, motivos de ausencia ni contadores privados');
select is((select string_agg(n::text, '/' order by o) from (select count(*) n, min(ord) o from public.adn_catalog_def() group by family) z), '8/11/6/5/9', 'por familia');
select is((select count(*) || ' ' || string_agg(id, ' ' order by id) filter (where not enabled) from public.adn_catalog_def()),
          '39 adn_prophetess adn_traveler', '39 definiciones, 2 inactivas');
select is_empty('select 1 from public.adn_catalog_def() c where c.badge is not null and not exists (select 1 from public.badges b where b.key = c.badge)', 'chapas del catálogo real');

-- Datos: 981 (anterior) y 983 (en curso, con 18 jornadas y un amistoso). Jugadores 1-8.
delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', '2001-01-01', '2002-06-30'), (983, '2002/03', current_date - 200, current_date + 100);
create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1610000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.mt(i int) returns uuid language sql immutable as $$ select ('c1610000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
insert into auth.users (id, email) select ('a1610000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x161' || i || '@rajitapp.vercel.app' from generate_series(1, 8) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select pg_temp.pl(i), ('a1610000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x161_' || i, 'X161 ' || i,
       case when i = 2 then '{POR}' else '{MC}' end::public.player_position[], 'x/a.png', true, i = 8, now() - interval '300 days' from generate_series(1, 8) i;
create function pg_temp.partido(i int, j int default null) returns void language sql as $$
  insert into public.matches (id, jornada, opponent, played_on, goals_for, voting_closes_at, published, finished)
  values (pg_temp.mt(i), j, 'Rival', current_date - 190 + 7 * i, 5, now() - make_interval(days => 185 - 7 * i), true, true);
  insert into public.attendance (match_id, player_id, role, starter) select pg_temp.mt(i), pg_temp.pl(p), 'played', p <> 6 from generate_series(1, 8) p $$;
select pg_temp.partido(i, i) from generate_series(1, 6) i;
select pg_temp.partido(20); -- amistoso
select set_config('request.jwt.claims', '{"sub":"a1610000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Fuentes sustituidas (deshecho con el rollback).
create table public.t_perf as select * from public.perf_rows() limit 0;
create table public.t_badge as select * from public.badge_rows() limit 0;
create table public.t_led as select * from public.market_ledger(null) limit 0;
create table public.t_sport as select * from public.market_moves_sport(null) limit 0;
create table public.t_chal as select * from public.challenge_results_core(null) limit 0;
create table public.t_humo as select * from public.humo_rows() limit 0;
do $$
declare r record;
begin
  for r in select * from (values ('perf_rows', 't_perf'), ('badge_rows', 't_badge'), ('market_ledger', 't_led'), ('market_moves_sport', 't_sport'),
                                 ('challenge_results_core', 't_chal'), ('humo_rows', 't_humo')) v(f, t) loop
    execute (select format('create or replace function public.%I(%s) returns %s language sql stable security definer set search_path = '''' as %L',
                           r.f, pg_get_function_arguments(p.oid), pg_get_function_result(p.oid), 'select * from public.' || r.t)
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.f);
  end loop;
end $$;
create function pg_temp.nota(p int, i int, s numeric, mvp boolean default false, vaya boolean default false) returns void language sql as $$
  insert into public.t_perf (player_id, match_id, score, mvp, vaya, pos, neg, n) values (pg_temp.pl(p), pg_temp.mt(i), s, mvp, vaya, 0, 0, 3) $$;
create function pg_temp.ev(p int, a text) returns text language sql as $$
  select coalesce(round(e.raw, 2)::text, '-') || ' ' || coalesce(e.ok::text, '-') from public.adn_eval(983::smallint, 6) e where e.player_id = pg_temp.pl(p) and e.archetype = a $$;

select is((select count(*)::int from public.adn_matches(983::smallint)), 6, 'el amistoso no cuenta');
select pg_temp.nota(p, i, 6) from generate_series(1, 7) p, generate_series(1, 6) i where p < 7 or i <= 4;
select is((select count(distinct player_id)::int from public.adn_eval(983::smallint, 6)), 6, '4 partidos con nota: sin evaluar');
select is((select count(distinct archetype)::int from public.adn_eval(983::smallint, 6)), 37, '37 activos');

-- Chapas: 15 en un partido no es costumbre; en 5 de 6, sí.
insert into public.t_badge values (pg_temp.mt(1), pg_temp.pl(1), 'desaparecido', 15);
insert into public.t_badge select pg_temp.mt(i), pg_temp.pl(p), k, 3 from generate_series(2, 6) i, (values (2, 'desaparecido'), (2, 'manos_hierro'), (3, 'manos_hierro')) v(p, k);
select is(pg_temp.ev(1, 'adn_xfiles'), '26.67 false', '15 chapas en 1 de 6: no');
select is(pg_temp.ev(2, 'adn_xfiles'), '93.33 true', '5 de 6: sí');
select is(pg_temp.ev(1, 'adn_wall'), '10.00 false', 'votación sin la chapa: cero válido');
select is(pg_temp.ev(2, 'adn_steelglove') || ' ' || pg_temp.ev(3, 'adn_steelglove'), '93.33 true 93.33 false', 'manos: solo porteros');

-- Sin informes no hay dato; con todos a 0, percentil 50 y nada de pirómano.
select is(pg_temp.ev(1, 'adn_killer') || ' ' || pg_temp.ev(1, 'adn_pyro') || ' ' || pg_temp.ev(1, 'adn_diplomat'), '- - - - - -', 'sin informe = no evaluable');
insert into public.match_reports (match_id, player_id) select pg_temp.mt(i), pg_temp.pl(p) from generate_series(1, 6) i, generate_series(1, 6) p;
select is(pg_temp.ev(1, 'adn_killer'), round(((60 - 40 * 0.30 / 0.90) + (60 - 40 * 25.0 / 23)) / 2, 2) || ' false', 'todos a 0 goles: percentil 50');
select is((select count(*)::int from public.adn_eval(983::smallint, 6) where archetype = 'adn_pyro' and ok), 0, 'nadie con tarjetas: sin pirómano');
update public.match_reports set goals = 1, yellow_cards = 2, red_card = true where player_id = pg_temp.pl(1) and match_id in (pg_temp.mt(1), pg_temp.mt(2), pg_temp.mt(3));
select ok(pg_temp.ev(1, 'adn_killer') like '% true', 'goleador: 0,5 por partido y percentil 91,67');
select is((select cards from public.adn_metrics(983::smallint, 6) where player_id = pg_temp.pl(1)), 6, 'doble amarilla sin sumar la roja');
select ok(pg_temp.ev(1, 'adn_specialist') like '% true', 'especialista: destaca en una sola métrica');
delete from public.t_perf where player_id = pg_temp.pl(6);
select is(pg_temp.ev(1, 'adn_killer'), '- -', 'cohorte de 5: percentil no evaluable');
select pg_temp.nota(6, i, 6) from generate_series(1, 6) i;

-- Asistencia, banquillo, tendencia, reconocimientos, mercado, retos y Humómetro.
select is(pg_temp.ev(1, 'adn_soldier') || ' ' || pg_temp.ev(6, 'adn_bench') || ' ' || pg_temp.ev(1, 'adn_bench'), '100.00 true 100.00 true 0.00 false', 'presencia y suplencias');
update public.t_perf set score = case when match_id in (pg_temp.mt(1), pg_temp.mt(2), pg_temp.mt(3)) then 3 else 7 end where player_id = pg_temp.pl(3);
select is(pg_temp.ev(3, 'adn_reborn') || ' ' || pg_temp.ev(3, 'adn_shipwreck'), '100.00 true 0.00 false', 'de 3 a 7: renacido');
update public.t_perf set score = 8, mvp = match_id in (pg_temp.mt(1), pg_temp.mt(2)) where player_id = pg_temp.pl(4);
select is(pg_temp.ev(4, 'adn_galactic'), round((76 + 60 + 40 * (1.0 / 3 - 0.2) / 0.4) / 2, 2) || ' true', 'galáctico: media de las dos señales');
update public.t_perf set score = 3, vaya = match_id in (pg_temp.mt(1), pg_temp.mt(2)) where player_id = pg_temp.pl(5);
select ok(pg_temp.ev(5, 'adn_cone') like '% true' and pg_temp.ev(5, 'adn_civilservant') like '% true', 'cono y funcionario');
insert into public.t_sport (player_id, match_id, delta) select pg_temp.pl(p), pg_temp.mt(i), -d from generate_series(1, 6) i, (values (5, 3), (4, 1)) v(p, d);
select is(pg_temp.ev(5, 'adn_toxicasset') || ' ' || pg_temp.ev(4, 'adn_toxicasset'), '80.00 true 60.00 false', 'tóxico: hacen falta -10 en total');
insert into public.t_led (player_id, match_id, played_on, value_after) select pg_temp.pl(p), pg_temp.mt(i), current_date - 190 + 7 * i, 100 + 10 * p + i from generate_series(1, 6) i, generate_series(1, 6) p;
select is((select vm from public.adn_metrics(983::smallint, 3) where player_id = pg_temp.pl(6)), null, 'con 3 partidos nadie llega a la muestra');
select is((select vm::int from public.adn_metrics(983::smallint, 5) where player_id = pg_temp.pl(6)), 165, 'valor al corte, no el actual');
select ok(pg_temp.ev(6, 'adn_millionaire') like '% true', 'millonario');
insert into public.t_chal (challenge_id, match_id, sender_id, receiver_id, state, winner_id)
select gen_random_uuid(), pg_temp.mt(i), pg_temp.pl(1), pg_temp.pl(2), case when i <= 4 then 'win' when i = 5 then 'draw' else 'void' end, case when i <= 4 then pg_temp.pl(1) end from generate_series(1, 6) i;
select is(pg_temp.ev(1, 'adn_gladiator') || ' ' || pg_temp.ev(3, 'adn_gladiator'), round(60 + 40 * 0.15 / 0.35, 2) || ' true - -', '4 de 5: empate resuelto, nulo no');
insert into public.t_humo (match_id, player_id, state, d_rating) select pg_temp.mt(i), pg_temp.pl(p), 'resolved', d from generate_series(1, 5) i, (values (1, -2.75), (2, 0.5)) v(p, d);
select is(pg_temp.ev(1, 'adn_smoke') || ' ' || pg_temp.ev(2, 'adn_visionary') || ' ' || pg_temp.ev(3, 'adn_smoke'), '80.00 true 80.00 true - -', 'Humómetro propio: humo y visionario');
-- Trofeos: los de ADN, XP y privados no cuentan; portadas de ADN tampoco (no existe aún ese tipo de noticia).
insert into public.player_trophies (player_id, trophy_key, unlocked_at)
select pg_temp.pl(1), t.key, now() - interval '180 days' from public.trophies t where t.key like 'xp\_%' or t.private or t.key in ('hat_trick', 'puskas');
select is((select trophies from public.adn_metrics(983::smallint, 6) where player_id = pg_temp.pl(1)), 2, 'coleccionista: solo los que cuentan');

-- Cortes: evaluación con las compatibilidades sustituidas.
create table public.t_eval (upto int, p int, archetype text, raw numeric, ok boolean, obs int);
create or replace function public.adn_eval(p_season smallint, p_upto int)
returns table (player_id uuid, archetype text, raw numeric, ok boolean, obs int, ev jsonb)
language sql stable security definer set search_path = '' as $$
  select ('b1610000-0000-0000-0000-' || lpad(e.p::text, 12, '0'))::uuid, e.archetype, e.raw, e.ok, e.obs,
         jsonb_build_array(jsonb_build_object('m', e.archetype, 'v', 1, 'd', e.obs), jsonb_build_object('m', 'nota', 'v', 1, 'd', 6))
    from public.t_eval e where e.upto = p_upto $$;
create function pg_temp.st(p int, q int default null) returns text language sql as $$
  select concat_ws(' ', s.state, s.primary_id, s.secondary_id, 'P:' || s.pend_primary || s.pend_primary_n, 'S:' || s.pend_secondary || s.pend_secondary_n)
    from public.adn_states s join public.adn_publications b on b.id = s.publication_id
   where s.player_id = pg_temp.pl(p) and b.season_id = 983 and (q is null or b.seq = q) order by b.seq desc limit 1 $$;
create function pg_temp.corte(i int) returns void language sql as $$ select pg_temp.partido(j, j) from generate_series(i - 2, i) j; select public.adn_sync() $$;

-- Temporada anterior cerrada (final) con 90 de galáctico para el jugador 2.
insert into public.adn_publications (id, season_id, seq, upto, final, version) values (pg_temp.mt(901), 981, 1, 6, true, 1);
insert into public.adn_scores (publication_id, player_id, archetype, raw, score, ok, obs, ev) values
  (pg_temp.mt(901), pg_temp.pl(2), 'adn_galactic', 90, 50, true, 6, '[]');

-- J6 A=80 B=70 · J9 77/85 (ventaja 8) · J12 73/84 (pendiente) · J15 72/86 (cambio) · J18 69/83 (sigue). A = galáctico, B = muro.
insert into public.t_eval select u, 1, a, r, true, u from (values (6, 80, 70), (9, 77, 85), (12, 73, 84), (15, 72, 86), (18, 69, 83)) v(u, x, y),
  lateral (values ('adn_galactic', x), ('adn_wall', y)) w(a, r);
-- 2: 80/20 y requisito actual incumplido con buen histórico. 3: ningún candidato. 4: ventaja sin datos nuevos y cambio de aspirante.
insert into public.t_eval select u, 2, 'adn_galactic', case when u = 6 then 70 else 95 end, u <> 9, u from unnest(array[6, 9, 12, 15, 18]) u;
insert into public.t_eval select u, 2, 'adn_killer', 62, u = 9, u from unnest(array[6, 9, 12, 15, 18]) u;
insert into public.t_eval select u, 3, 'adn_killer', 90, false, u from unnest(array[6, 9, 12, 15, 18]) u;
insert into public.t_eval select u, 3, 'adn_cone', 40, true, u from unnest(array[6, 9, 12, 15, 18]) u;
insert into public.t_eval values
  (6, 4, 'adn_wall', 70, true, 6), (6, 4, 'adn_soldier', 65, true, 6), (6, 4, 'adn_clock', 60, true, 6),
  (9, 4, 'adn_wall', 70, true, 9), (9, 4, 'adn_soldier', 85, true, 9), (9, 4, 'adn_clock', 60, true, 9),     -- soldado pendiente
  (12, 4, 'adn_wall', 70, true, 12), (12, 4, 'adn_soldier', 85, true, 9), (12, 4, 'adn_clock', 60, true, 12), -- sin observación nueva
  (15, 4, 'adn_wall', 70, true, 15), (15, 4, 'adn_soldier', 85, true, 9), (15, 4, 'adn_clock', 90, true, 15), -- otro aspirante: reinicia
  (18, 4, 'adn_wall', null, null, 15), (18, 4, 'adn_soldier', 85, true, 18), (18, 4, 'adn_clock', 90, true, 18); -- falta el dato del vigente
-- 5: empate exacto con el vigente y secundario de su misma familia.
insert into public.t_eval select u, 5, a, 80, true, u from unnest(array[6, 9, 12, 15, 18]) u, unnest(array['adn_wall', 'adn_locomotive']) a where u > 6 or a = 'adn_wall';

-- Queda un partido por jugar: la temporada no ha acabado.
insert into public.matches (id, jornada, opponent, played_on, voting_closes_at) values (pg_temp.mt(30), 30, 'Rival', current_date + 5, now() + interval '7 days');
select is((select count(*)::int from public.adn_publications where season_id = 983), 0, 'nada publicado aún');
select public.adn_sync();
select is((select seq || ' ' || upto from public.adn_publications where season_id = 983), '1 3', 'primer corte en J3');
select is(pg_temp.st(1), 'evaluacion', 'sin muestra: en evaluación');
select public.adn_sync();
select is((select string_agg(upto::text, ' ' order by seq) from public.adn_publications where season_id = 983), '3 6', 'atraso: el corte siguiente en la llamada siguiente');
select public.adn_sync();
select is((select count(*)::int from public.adn_publications where season_id = 983), 2, 'repetir no publica dos veces');
select throws_ok('insert into public.adn_publications (season_id, seq, upto, version) values (983, 2, 6, 1)', '23505', null, 'una fila por corte');
select is(pg_temp.st(1), 'consolidado adn_galactic adn_wall', 'J6: primera identidad inmediata, secundario de otra familia');
select is((select s.primary_score from public.adn_states s join public.adn_publications b on b.id = s.publication_id where b.season_id = 983 and b.seq = 2 and s.player_id = pg_temp.pl(2)), 74.0, '70 y 90 = 74');
select is(pg_temp.st(3), 'sin_dominante', 'nadie cumple: sin dominante');
select is(pg_temp.st(5), 'consolidado adn_wall', 'un solo candidato: sin secundario');
select is(pg_temp.st(7), 'evaluacion', 'sin puntuaciones: en evaluación');
select is((select string_agg(e->>'a', ' ' order by o) from public.adn_states s join public.adn_publications b on b.id = s.publication_id and b.season_id = 983 and b.seq = 2,
             jsonb_array_elements(s.evidence) with ordinality t(e, o) where s.player_id = pg_temp.pl(1)), 'adn_galactic adn_wall adn_galactic', 'pruebas de los dos, sin repetir métrica');
select pg_temp.partido(7, 7), pg_temp.partido(8, 8);
select public.adn_sync();
select is((select count(*)::int from public.adn_publications where season_id = 983), 2, 'J8: espera al bloque');
select pg_temp.partido(9, 9);
select public.adn_sync();
select is(pg_temp.st(1), 'consolidado adn_galactic adn_wall', 'J9: ventaja 8, no cambia');
select is(pg_temp.st(2), 'consolidado adn_killer', 'requisito perdido: cambia ya, aunque el histórico sea alto');
select is(pg_temp.st(4), 'consolidado adn_wall adn_soldier P:adn_soldier1', 'ventaja 15 en un corte: pendiente');
select is(pg_temp.st(5), 'consolidado adn_wall', 'empate exacto: sigue el vigente');
select pg_temp.corte(12);
select is(pg_temp.st(1), 'consolidado adn_galactic adn_wall P:adn_wall1', 'J12: ventaja 11, pendiente');
select is(pg_temp.st(4), 'consolidado adn_wall adn_soldier P:adn_soldier1', 'mismo aspirante sin datos nuevos: no suma');
select pg_temp.corte(15);
select is(pg_temp.st(1), 'consolidado adn_wall adn_galactic', 'J15: confirmado, y el secundario se reelige');
select is(pg_temp.st(4), 'consolidado adn_wall adn_soldier P:adn_clock1', 'otro aspirante: vuelve a empezar');

-- Fin de temporada: el último corte es el final, sin duplicarlo; una baja no tiene fila nueva y conserva las suyas.
update public.players set active = false where id = pg_temp.pl(5);
select pg_temp.corte(18);
select is(pg_temp.st(1), 'consolidado adn_wall adn_galactic', 'J18: sigue');
select is(pg_temp.st(4), 'desactualizado adn_wall adn_soldier P:adn_clock1', 'falta el dato del vigente: se mantiene');
select is(pg_temp.st(5, 6) is null and pg_temp.st(5) is not null, true, 'baja: histórico sí, corte nuevo no');
select is((select count(*) filter (where final)::int from public.adn_publications where season_id = 983), 0, 'queda un partido: no es el final');
delete from public.matches where id = pg_temp.mt(30);
select public.adn_sync();
select is((select string_agg(seq || ':' || final, ' ' order by seq) from public.adn_publications where season_id = 983), '1:false 2:false 3:false 4:false 5:false 6:true', 'acabada: el último pasa a final sin repetirse');
select pg_temp.partido(19, 19);
select public.adn_sync();
select is((select string_agg(upto || ':' || final, ' ' order by seq) from public.adn_publications where season_id = 983 and seq > 5), '18:false 19:true', 'bloque incompleto al acabar: corte final único');

-- Reconstrucción y permisos.
create temp table antes as select s.player_id, b.seq, s.state, s.primary_id, s.secondary_id, s.primary_score from public.adn_states s join public.adn_publications b on b.id = s.publication_id
 where b.season_id = 983 and s.player_id <> pg_temp.pl(5);
select throws_ok('select public.adn_rebuild(983::smallint)', '42501', 'solo admin', 'un miembro no reconstruye');
select set_config('request.jwt.claims', '', true);
select throws_ok('select public.adn_sync()', '42501', 'sin permiso', 'sin sesión no publica en blanco');
select set_config('request.jwt.claims', '{"sub":"a1610000-0000-0000-0000-000000000008","role":"authenticated"}', true);
create temp table avisos as select (select count(*) from public.notifications) n, (select count(*) from public.news) w, (select count(*) from public.player_trophies) t;
select is(public.adn_rebuild(983::smallint), 7, 'reconstruye los 7 cortes');
select set_eq($$select s.player_id, b.seq, s.state, s.primary_id, s.secondary_id, s.primary_score from public.adn_states s join public.adn_publications b on b.id = s.publication_id where b.season_id = 983$$,
              'select * from antes', 'mismas fuentes = mismos cortes');
select ok((select bool_and(silent) from public.adn_publications where season_id = 983), 'marcados como silenciosos');
select is((select n || ' ' || w || ' ' || t from avisos), (select count(*) from public.notifications) || ' ' || (select count(*) from public.news) || ' ' || (select count(*) from public.player_trophies),
          'sin avisos, noticias ni trofeos');
update public.adn_publications set version = 0 where id = pg_temp.mt(901);
select public.adn_rebuild(983::smallint);
select is((select s.primary_score from public.adn_states s join public.adn_publications b on b.id = s.publication_id where b.season_id = 983 and b.seq = 2 and s.player_id = pg_temp.pl(2)), 70::numeric,
          'histórico de otra versión de reglas: no se mezcla');
select throws_ok('select public.adn_rebuild(999::smallint)', '22023', null, 'temporada desconocida');
select ok(not public.progress_cron('adn'), 'el cron lo llama sin errores');

select * from finish();
rollback;
