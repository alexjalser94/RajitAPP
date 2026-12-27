begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0158: motor de XP. 1) permisos; 2) curva; 3) baremo y claves; 4) correcciones; 5) voto en bloque; 6) trofeos, récords y cartas.
select ok(not has_function_privilege(r, f, 'execute'), f || ' sin grant a ' || r)
  from unnest(array['public.xp_rules()', 'public.xp_expected()', 'public.xp_sync()', 'public.xp_level(bigint)']) f,
       unnest(array['anon', 'authenticated']) r;
select ok(c.relrowsecurity and not has_table_privilege('authenticated', c.oid, 'select, insert, update, delete')
          and not has_table_privilege('anon', c.oid, 'select, insert, update, delete')
          and not exists (select 1 from pg_policy p where p.polrelid = c.oid), c.relname || ': RLS, sin políticas ni grants')
  from pg_class c where c.oid in ('public.xp_entries'::regclass, 'public.xp_state'::regclass);
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname in ('xp_rules', 'xp_expected', 'xp_sync', 'xp_level')), 'definer y search_path vacío');
select ok((select p.prosrc !~* '\m(ratings|award_votes|month_votes|gala_votes|card_votes|private\.)'
             from pg_proc p where p.oid = 'public.xp_expected()'::regprocedure), 'no lee votos ni contadores privados');

-- Curva (S18 §6.1 y §6.3).
select results_eq($$select x, l.prestige, l.level, l.level_xp, l.next_cost, l.maxed
                      from unnest(array[0, 99, 100, 29303, 29304, 29504, 58608, 293040, 322343, 322344, 500000]::bigint[]) with ordinality u(x, o),
                           lateral public.xp_level(x) l order by o$$,
  $$values (0::bigint, 0, 1, 0, 100, false), (99, 0, 1, 99, 100, false), (100, 0, 2, 0, 104, false), (29303, 0, 99, 491, 492, false),
           (29304, 1, 1, 0, 100, false), (29504, 1, 2, 100, 104, false), (58608, 2, 1, 0, 100, false), (293040, 10, 1, 0, 100, false),
           (322343, 10, 99, 491, 492, false), (322344, 10, 100, 0, null, true), (500000, 10, 100, 0, null, true)$$, 'fronteras de nivel y prestigio');
select results_eq($$select l.level, l.level_xp from unnest(array[424, 1044, 1764, 2584, 3312, 3504, 4524, 5412, 6864, 9604, 12744, 16284, 18204,
                      20224, 24564, 28812]::bigint[]) with ordinality u(x, o), lateral public.xp_level(x) l order by o$$,
  $$select unnest(array[5, 10, 15, 20, 24, 25, 30, 34, 40, 50, 60, 70, 75, 80, 90, 99]), 0$$, 'tabla de T(L)');
select is((select string_agg(l.rank, ' ' order by o) from unnest(array[0, 424, 1044, 1764, 2584, 3504, 4524, 6864, 9604, 12744, 16284, 20224, 24564, 322344]::bigint[])
            with ordinality u(x, o), lateral public.xp_level(x) l),
  'becario recogepelotas canterano futbolista_municipal veterano_barro cacique_vestuario general_vestuario mariscal_municipal leyenda_barrio patrimonio_municipal rajador_supremo inmortal semidios_rajadas dios_rajitapp',
  '14 rangos');
select is((select string_agg(id, ' ' order by id) from public.xp_rules() where not active), 'xp_fantasy_entry xp_porra_entry xp_porra_exact', 'inactivas');

-- Datos: 1 y 2 en 2001/02; 3 en la temporada en curso; 4, amistoso después de acabar 2002/03.
delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', '2001-01-01', '2002-06-30'), (982, '2002/03', '2002-07-01', '2003-06-30'),
  (983, '2003/04', current_date - 30, current_date + 30);
create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1580000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.mt(i int) returns uuid language sql immutable as $$ select ('c1580000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
insert into auth.users (id, email) select ('a1580000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x158' || i || '@rajitapp.vercel.app' from generate_series(1, 8) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.pl(i), ('a1580000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x158_' || i, 'X158 ' || i, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 8) i;
insert into public.matches (id, opponent, played_on, goals_for, goals_against, coach_player_id, voting_closes_at, published, finished)
select pg_temp.mt(i), 'Rival', d, 5, ga, cp, now() - interval '5 days', true, true
  from (values (1, date '2001-02-01', 0, pg_temp.pl(1)), (2, '2001-02-08', 1, pg_temp.pl(5)), (3, current_date - 9, 1, null), (4, '2003-07-20', 1, null)) v(i, d, ga, cp);
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select pg_temp.mt(m), pg_temp.pl(p), 'played', true, p = 3 from generate_series(1, 4) m, generate_series(1, 3) p;
insert into public.match_signups (match_id, player_id, status, signup_role) values
  (pg_temp.mt(1), pg_temp.pl(2), 'attended', 'spectator'), (pg_temp.mt(1), pg_temp.pl(4), 'attended', 'spectator'),
  (pg_temp.mt(1), pg_temp.pl(6), 'approved', 'spectator'), (pg_temp.mt(1), pg_temp.pl(7), 'attended', 'player');
insert into public.match_reports (match_id, player_id, goals, assists, red_card, red_reason, own_goals) values
  (pg_temp.mt(1), pg_temp.pl(1), 3, 2, false, null, 0), (pg_temp.mt(1), pg_temp.pl(2), 0, 0, true, 'hablar', 0),
  (pg_temp.mt(2), pg_temp.pl(1), 1, 0, false, null, 0), (pg_temp.mt(2), pg_temp.pl(2), 1, 0, false, null, 1);
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.mt(m), pg_temp.pl(p), 'player', case p when 1 then 8 when 2 then 4 else 6 end from generate_series(1, 2) m, generate_series(1, 3) p, generate_series(1, 3);
insert into public.award_votes (match_id, award, target_id) values
  (pg_temp.mt(1), 'mvp', pg_temp.pl(1)), (pg_temp.mt(1), 'dandy', pg_temp.pl(3)), (pg_temp.mt(1), 'vaya_dia', pg_temp.pl(2));
insert into public.ballots (match_id, voter_id) select pg_temp.mt(m), pg_temp.pl(p) from generate_series(1, 2) m, generate_series(1, 3) p;
insert into public.match_expectations (match_id, player_id, rating, goals, assists, rules_version) values
  (pg_temp.mt(1), pg_temp.pl(1), 7, 0, 0, 1), (pg_temp.mt(3), pg_temp.pl(1), 7, 0, 0, 1);
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status, decided_at) values
  (pg_temp.mt(1), pg_temp.pl(1), pg_temp.pl(2), 'killers', 1, 'accepted', now()), (pg_temp.mt(2), pg_temp.pl(1), pg_temp.pl(2), 'killers', 1, 'accepted', now());
insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, reward, xp, settled_status, settled_at) values
  (pg_temp.mt(1), pg_temp.pl(1), 'player', 'x', 'legendaria', 1, 1, 'completed', now()), (pg_temp.mt(2), pg_temp.pl(1), 'player', 'x', 'facil', 1, 1, 'completed', now()),
  (pg_temp.mt(1), pg_temp.pl(2), 'player', 'x', 'dificil', 1, 1, 'failed', now()), (pg_temp.mt(1), pg_temp.pl(3), 'player', 'x', 'media', 1, 1, 'completed', now()),
  (pg_temp.mt(2), pg_temp.pl(3), 'player', 'x', 'dificil', 1, 1, 'completed', now());
insert into public.season_goals (season_id, player_id, slot, status, template_key, difficulty, result) values
  (981, pg_temp.pl(1), 1, 'active', 'x', 'trivial', 'completed'), (981, pg_temp.pl(1), 2, 'active', 'x', 'dificil', 'completed'),
  (981, pg_temp.pl(1), 3, 'active', 'x', 'legendaria', 'failed'), (981, pg_temp.pl(1), 4, 'active', 'x', 'muy_facil', 'completed');
select set_config('request.jwt.claims', '{"sub":"a1580000-0000-0000-0000-000000000001","role":"authenticated"}', true);
delete from public.record_events where key is not null;

create function pg_temp.sync() returns void language sql as $$
  update public.xp_state set at = '-infinity' where id;
  select public.xp_sync() $$;
create function pg_temp.xp(p int, k text) returns int language sql as $$
  select coalesce(sum(x.amount), 0)::int from public.xp_entries x where x.player_id = pg_temp.pl(p) and x.voided_at is null and x.key like k $$;

create temp table euros as select * from public.market_ledger(null);
select pg_temp.sync();
select is(pg_temp.xp(1, 'role:' || pg_temp.mt(1)), 100, 'jugador y DT: 100, no 200');
select is(pg_temp.xp(5, 'role:%'), 100, 'solo DT: 100');
select is(pg_temp.xp(2, 'role:' || pg_temp.mt(1)), 100, 'espectador que jugó: 100');
select is(pg_temp.xp(4, '%'), 30, 'espectador confirmado: 30');
select is(pg_temp.xp(6, '%') + pg_temp.xp(7, '%'), 0, 'convocados sin asistencia acreditada: 0');
select is(pg_temp.xp(1, 'goal:' || pg_temp.mt(1)) || ' ' || pg_temp.xp(1, 'assist:%'), '60 40', '3 goles y 2 asistencias');
select is(pg_temp.xp(1, 'mvp:%') || ' ' || pg_temp.xp(3, 'dandy:%'), '50 30', 'MVP y Dandy');
select is(pg_temp.xp(3, 'clean:%'), 30, 'puerta a cero solo en el partido sin encajar');
select is(pg_temp.xp(1, 'humo:%'), 15, 'Humómetro solo con resultados visibles');
select is(pg_temp.xp(1, 'duel%' || pg_temp.mt(1)) || ' ' || pg_temp.xp(2, 'duel%' || pg_temp.mt(1)), '40 20', 'reto ganado 40/20');
select is(pg_temp.xp(1, 'duel%' || pg_temp.mt(2)) || ' ' || pg_temp.xp(2, 'duel%' || pg_temp.mt(2)), '20 20', 'reto empatado 20/20');
select is(pg_temp.xp(1, 'mission:%') || ' ' || pg_temp.xp(2, 'mission:%') || ' ' || pg_temp.xp(3, 'mission:%'), '170 0 115', 'misiones por dificultad; fallida 0');
select is(pg_temp.xp(1, 'goal_obj:%'), 0, 'objetivos sin liquidar: nada');
select is((select count(*)::int from public.xp_entries where key ~ 'red|vaya|own' or amount = 0), 0, 'roja, propia y ÑVP sin asiento');
select is((select string_agg(distinct season_id::text, ' ') from public.xp_entries where match_id = pg_temp.mt(1)), '981', 'temporada del partido');

-- Idempotencia, TTL y sesión.
create temp table foto as select * from public.xp_entries;
select pg_temp.sync();
select set_eq('select * from public.xp_entries', 'select * from foto', 'dos sincronizaciones = mismas filas');
update public.match_reports set goals = 2 where match_id = pg_temp.mt(1) and player_id = pg_temp.pl(1);
select public.xp_sync();
select is(pg_temp.xp(1, 'goal:' || pg_temp.mt(1)), 60, 'TTL: antes de 3 minutos no recalcula');
select set_config('request.jwt.claims', '', true);
select throws_ok('select pg_temp.sync()', '42501', 'sin permiso', 'sin sesión de miembro no anula nada');
select set_config('request.jwt.claims', '{"sub":"a1580000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Correcciones: misma obligación.
select pg_temp.sync();
select is((select amount || ' ' || revision from public.xp_entries where player_id = pg_temp.pl(1) and key = 'goal:' || pg_temp.mt(1)), '40 2', 'gol corregido 3 a 2: -20, misma clave');
update public.matches set published = false where id = pg_temp.mt(1);
select pg_temp.sync();
select ok((select bool_and((voided_at is null) = (rule = 'xp_vote')) from public.xp_entries where match_id = pg_temp.mt(1)),
          'partido retirado: anulado, no borrado; el voto ya abonado no se mueve (0168)');
update public.matches set published = true where id = pg_temp.mt(1);
select pg_temp.sync();
select is((select count(voided_at)::int from public.xp_entries), 0, 'restituido');
update public.players set active = false where id = pg_temp.pl(3);
create temp table foto3 as select * from public.xp_entries where player_id = pg_temp.pl(3);
select pg_temp.sync();
select set_eq($$select * from public.xp_entries where player_id = pg_temp.pl(3)$$, 'select * from foto3', 'la baja conserva su XP');
update public.players set active = true where id = pg_temp.pl(3);

-- Objetivos: al liquidar, con su dificultad.
insert into public.season_goal_settlements (season_id, player_id, match_id, total, completed, valid) values (981, pg_temp.pl(1), pg_temp.mt(2), 0, 3, 4);
select pg_temp.sync();
select is(pg_temp.xp(1, 'goal_obj:%'), 160, 'liquidado: trivial 0, muy fácil 10, difícil 150, fallido 0');

-- D1: el voto se abona junto al acabar la temporada; antes, votar no cambia nada.
select is(pg_temp.xp(1, 'vote:%'), 100, 'temporada acabada: 50 por recibo');
create temp table antes as select player_id, sum(amount) s from public.xp_entries where voided_at is null group by 1;
insert into public.ballots (match_id, voter_id) values (pg_temp.mt(3), pg_temp.pl(1)), (pg_temp.mt(3), pg_temp.pl(8)), (pg_temp.mt(4), pg_temp.pl(8));
select pg_temp.sync();
select set_eq('select player_id, sum(amount) from public.xp_entries where voided_at is null group by 1', 'select player_id, s from antes',
              'votar en la temporada en curso, o en un amistoso posterior a la acabada, no cambia ningún total');
insert into public.ballots (match_id, voter_id) values (pg_temp.mt(3), pg_temp.pl(2)); -- tercer recibo: ya hay resultados
update public.seasons set ends_on = current_date - 1 where id = 983;
-- 0168: un partido de 2001/02 que nadie cerró no bloquea ni anula los lotes de otras temporadas.
insert into public.matches (id, opponent, played_on, voting_closes_at, published, finished) values (pg_temp.mt(6), 'Rival', '2001-03-01', '2001-03-03', true, false);
select pg_temp.sync();
select is(pg_temp.xp(8, 'vote:%') || ' ' || pg_temp.xp(1, 'vote:' || pg_temp.mt(3)), '100 50', 'al acabar la siguiente, todo junto');
insert into public.matches (id, opponent, played_on, voting_closes_at, published, finished) values (pg_temp.mt(5), 'Rival', current_date - 2, now() + interval '1 day', true, true);
update public.xp_entries set voided_at = now() where key like 'vote:%' and season_id = 983;
delete from public.xp_vote_lots where season_id = 983; -- como si aún no se hubiera liquidado (0169)
select pg_temp.sync();
select is(pg_temp.xp(8, 'vote:%'), 0, 'con una votación abierta la temporada no ha acabado');
delete from public.matches where id in (pg_temp.mt(5), pg_temp.mt(6));
select pg_temp.sync();
select is((select string_agg(distinct season_id::text, ' ') from public.xp_entries where key = 'vote:' || pg_temp.mt(4) and voided_at is null), '983',
          'el amistoso de verano cuenta en la temporada de su lote, no en la ya cerrada (0168)');

-- 0168: reabrir una temporada ya abonada no mueve el total de nadie, y lo votado después va con el lote siguiente.
create temp table lote as select player_id, sum(amount) s from public.xp_entries where voided_at is null and rule = 'xp_vote' group by 1;
create function pg_temp.igual(t text) returns text language sql as $$
  select set_eq('select player_id, sum(amount) from public.xp_entries where voided_at is null and rule = ''xp_vote'' group by 1', 'select player_id, s from lote', t) $$;
insert into public.matches (id, opponent, played_on, voting_closes_at, published, finished) values (pg_temp.mt(5), 'Rival', current_date - 4, now() - interval '1 hour', true, false);
select pg_temp.sync();
select pg_temp.igual('temporada reabierta: nada se anula');
update public.matches set finished = true, voting_closes_at = now() - interval '1 hour' where id = pg_temp.mt(5);
insert into public.ballots (match_id, voter_id) values (pg_temp.mt(5), pg_temp.pl(8));
select pg_temp.sync();
select pg_temp.igual('vuelta a cerrar: el voto nuevo no sale suelto');
update public.seasons set ends_on = current_date - 3 where id = 983;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (984, '2004/05', current_date - 2, current_date - 1);
select pg_temp.sync();
select is((select amount || ' ' || season_id from public.xp_entries where key = 'vote:' || pg_temp.mt(5) and voided_at is null), '50 984', 'se abona con el lote siguiente');

-- Trofeos: base al primer grado y diferencias acumuladas después.
update public.trophies set rarity = 'rare' where key = 'constante'; -- no hay ninguno raro con la escala de la spec
insert into public.trophy_occurrences (player_id, trophy_key, occ_key, effective_on) select pg_temp.pl(6), 'constante', 'b' || i, date '2001-03-01' + i from generate_series(1, 5) i;
select pg_temp.sync();
select is(pg_temp.xp(6, 'trophy:constante:%'), 175, 'raro con 5: Madera 100, Bronce 25, Plata 50');
insert into public.trophy_occurrences (player_id, trophy_key, occ_key, effective_on) select pg_temp.pl(6), 'constante', 'b' || i, date '2001-03-01' + i from generate_series(6, 20) i;
select pg_temp.sync();
select is(pg_temp.xp(6, 'trophy:constante:g4') || ' ' || pg_temp.xp(6, 'trophy:constante:g5'), '75 100', 'de 5 a 20: Oro y Platino por separado');
update public.trophy_occurrences set voided_at = now() where player_id = pg_temp.pl(6) and occ_key in (select 'b' || i from generate_series(10, 20) i);
select pg_temp.sync();
select is(pg_temp.xp(6, 'trophy:constante:%'), 175, '9 obtenciones: fuera Oro y Platino');
update public.trophy_occurrences set voided_at = null where player_id = pg_temp.pl(6) and occ_key = 'b10';
select pg_temp.sync();
select is(pg_temp.xp(6, 'trophy:constante:%') || ' ' || (select count(*) from public.xp_entries where key = 'trophy:constante:g4'), '250 1', 'restituido: +75 con la misma obligación');
insert into public.trophy_occurrences (player_id, trophy_key, occ_key) select pg_temp.pl(7), t.key, case when t.mode = 'unique' then 'u' else 'legacy' end from public.trophies t;
select pg_temp.sync();
select is_empty($$select 1 from public.xp_entries x join public.trophies t on t.key = x.trophy_key where t.negative or t.xp_policy <> 'ELIGIBLE'$$, 'negativos y excluidos: 0 XP');
select is(pg_temp.xp(7, 'trophy:%'), (select sum(public.rarity_xp(rarity))::int from public.trophies where xp_policy = 'ELIGIBLE'), 'cada elegible, su base una vez');
select ok((select bool_and(match_id is null and season_id is null and effective_on is null) from public.xp_entries where player_id = pg_temp.pl(7)), 'sin fecha conocida no se inventa');

-- Récords: batir y recuperar pagan; establecer, igualar, negativos, equipo, chapas, circulares y acumulados propios, no.
insert into public.record_events (key, mo, match_id, season_id, type, value, owners, displaced) values
  ('goles_partido', 1, pg_temp.mt(1), 981, 'ESTABLISHED', 1, array[pg_temp.pl(8)], '{}'), ('goles_partido', 2, pg_temp.mt(2), 981, 'SELF_IMPROVED', 2, array[pg_temp.pl(8)], '{}'),
  ('ga_partido', 1, pg_temp.mt(1), 981, 'BROKEN', 1, array[pg_temp.pl(8)], '{}'), ('ga_partido', 2, pg_temp.mt(2), 981, 'TIED', 1, array[pg_temp.pl(8), pg_temp.pl(6)], '{}'),
  ('racha_goles', 2, pg_temp.mt(2), 981, 'RECAPTURED', 1, array[pg_temp.pl(8)], '{}'), ('goles_total', 2, pg_temp.mt(2), 981, 'SELF_IMPROVED', 2, array[pg_temp.pl(8)], '{}'),
  ('nota_min', 2, pg_temp.mt(2), 981, 'BROKEN', 1, array[pg_temp.pl(8)], '{}'), ('trofeos_total', 2, pg_temp.mt(2), 981, 'BROKEN', 2, array[pg_temp.pl(8)], '{}'),
  ('victoria_max', 2, pg_temp.mt(2), 981, 'BROKEN', 2, '{}', '{}'), ('chapa:muro:partido', 2, pg_temp.mt(2), 981, 'BROKEN', 2, array[pg_temp.pl(8)], '{}');
-- Cartas: dos POTM y un WOTM.
insert into public.month_award_results (month, awards, last_match)
select v.m, jsonb_build_array(jsonb_build_object('key', v.k, 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.pl(v.p))))), pg_temp.mt(v.i)
  from (values (date '2001-01-01', 'mejor_puntuacion', 6, 1), ('2001-02-01', 'mejor_puntuacion', 6, 2), ('2001-03-01', 'paquete', 8, 2)) v(m, k, p, i);
select pg_temp.sync();
select is((select string_agg(split_part(key, ':', 2), ' ' order by key) || ' ' || sum(amount) from public.xp_entries where player_id = pg_temp.pl(8) and rule = 'xp_record'),
          'ga_partido goles_partido racha_goles 225', 'récords: 75 por batida válida');
select is(pg_temp.xp(6, 'card:%') || ' ' || pg_temp.xp(8, 'card:%'), '50 0', 'primera POTM 50, segunda y WOTM 0');
select ok((select match_id is null and season_id = 981 from public.xp_entries where key = 'card:potm'), 'la carta del mes no cuenta en una jornada');
select is_empty($$select 1 from public.xp_entries where key in ('card:mvp', 'card:dandy', 'card:record_breaker', 'card:nvp', 'card:wotm')$$, 'cartas ya pagadas o negativas, 0');

-- Nada llega al mercado.
delete from public.month_award_results where last_match in (pg_temp.mt(1), pg_temp.mt(2));
delete from public.season_goal_settlements where season_id = 981;
update public.match_reports set goals = 3 where match_id = pg_temp.mt(1) and player_id = pg_temp.pl(1);
select set_eq($$select player_id, match_id, delta from public.market_ledger(null) where match_id in (pg_temp.mt(1), pg_temp.mt(2))$$,
              $$select player_id, match_id, delta from euros where match_id in (pg_temp.mt(1), pg_temp.mt(2))$$, 'ningún euro');

select * from finish();
rollback;
