begin;
create extension if not exists pgtap schema extensions;
select plan(47);

-- 0146 Museo v2. Temporada 902 (la primera: mitades) con 12 partidos; p1..p10 elegibles, p11 con 4 notas en la segunda
-- mitad, p12 admin. Notas: p1..p10 = 9.5, 9, 8.5 ... 5, salvo p9 (sube de 3 a 7) y p10 (baja de 7 a 3).
delete from public.seasons;
delete from public.matches;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (902, '2024/25', date '2024-07-01', date '2025-06-30'),
 (903, '2025/26', date '2025-07-01', date '2026-06-30');
insert into auth.users (id, email)
select ('a1460000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'mv' || n || '@rajitapp.vercel.app' from generate_series(1, 15) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1460000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1460000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'mv' || n, 'MV' || lpad(n::text, 2, '0'), '{MC}'::public.player_position[], 'x/a.png', true, n = 12
  from generate_series(1, 15) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1460000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1460000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1460000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;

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

select pg_temp.as_user(12);
-- Foto previa: el valor deportivo del ledger antes de certificar.
create temp table t_led as select distinct on (l.player_id) l.player_id, l.value_after v from public.market_ledger(null) l
 where l.played_on < date '2025-07-01' order by l.player_id, l.played_on desc, l.jornada desc;
select is((select count(*)::int from public.month_award_results), 0, 'antes: ningún mes congelado');
select is(public.certify_season(902), 79, 'certifica 79 premios');
select ok((select count(*) from public.month_award_results where month < date '2025-07-01') >= 3, 'certificar congela antes los meses de la temporada');

create function pg_temp.r(k text) returns public.season_award_results language sql as $$
  select * from public.season_award_results where season_id = 902 and award_key = k $$;
create function pg_temp.w(k text) returns uuid[] language sql as $$ select (pg_temp.r(k)).winner_ids $$;

select is((select count(*)::int from public.season_award_results where award_key = 'turista_ano'), 0, 'turista_ano inactivo');
select ok(not exists (select 1 from jsonb_each_text(public.museum_params()->'badge_awards') x left join public.badges b on b.key = x.value
                       where b.key is null or (b.kind = 'negative') <> ((public.museum_params()->'shame') ? x.key)),
          'badge_awards: chapas existentes y con su polaridad');

-- Selecciones: p11 no llega a 5 en la segunda mitad pero sí es elegible global (10 de 12): 11 elegibles -> 5 + 5.
select is(cardinality(pg_temp.w('los_7_magnificos')), 5, '5 magníficos');
select is(cardinality(pg_temp.w('los_7_jinetes')), 5, '5 jinetes');
select ok(not (pg_temp.w('los_7_magnificos') && pg_temp.w('los_7_jinetes')), 'sin solape');
select is(pg_temp.w('balon_oro'), array[pg_temp.p(1)], 'oro p1');
select ok((pg_temp.r('balon_oro')).metric = trunc((pg_temp.r('balon_oro')).metric), 'S en enteros');

-- Mitades
select is(pg_temp.w('revelacion'), array[pg_temp.p(9)], 'revelación por mitades: p9 (p11 sube más con 4 notas: no elegible)');
select is((pg_temp.r('revelacion')).metric, 4::numeric, 'mejora en nota media');
select is(pg_temp.w('fraude_anual'), array[pg_temp.p(10)], 'fraude p10');
select is((pg_temp.r('fraude_anual')).metric, -4::numeric, 'caída en nota media');

-- Recuentos, disciplina y chapas
select is(pg_temp.w('bota_oro'), array[pg_temp.p(2), pg_temp.p(3)], 'bota compartida');
select is(pg_temp.w('guante_seda'), '{}'::uuid[], 'cero asistencias: desierto');
select is(pg_temp.w('punto_fuga'), '{}'::uuid[], 'cero penaltis fallados: desierto');
select is(pg_temp.w('carnicero_ano'), '{}'::uuid[], 'roja sin motivo de patada: no se deduce');
select is(pg_temp.w('bocazas'), array[pg_temp.p(5)], 'bocazas p5');
select is(pg_temp.w('agente_doble_ano'), array[pg_temp.p(6)], 'agente doble p6');
select is(pg_temp.w('ruleta_rusa'), array[pg_temp.p(5)], 'ruleta rusa p5 (6 puntos)');
select ok(pg_temp.p(1) = any(pg_temp.w('fair_play')) and not pg_temp.w('fair_play') && array[pg_temp.p(4), pg_temp.p(5)]
          and (pg_temp.r('fair_play')).metric = 0, 'fair play: cero tarjetas es válido');
select is(pg_temp.w('calientabanquillos'), array[pg_temp.p(10)], 'suplencias p10');
select is(pg_temp.w('mago_oro'), array[pg_temp.p(1)], 'mago de oro p1');
select is(pg_temp.w('bocachancla_oro'), array[pg_temp.p(10)], 'bocachancla p10');
select is(pg_temp.w('killer_oro'), '{}'::uuid[], 'chapa sin asignar: desierto');
select is(pg_temp.w('pizarra_oro') || pg_temp.w('pizarra_carton'), array[pg_temp.p(13), pg_temp.p(14)], 'pizarras por dt_score');

-- Mercado: foto previa y solo deportivo
select is((pg_temp.r('el_diamante')).metric, (select max(v) from t_led where player_id = any(array(select pg_temp.p(n) from generate_series(1, 11) n))),
          'diamante = mayor valor previo');
select ok(pg_temp.w('pelotazo_anual') = array[pg_temp.p(2)] and pg_temp.w('crack_temporada') = '{}', 'pelotazo p2 (nota y gol); sin pérdidas, crack desierto');

-- Forma
select is(pg_temp.w('hombre_moda_ano'), array[pg_temp.p(1)], 'hombre de moda p1');
select ok((pg_temp.r('hombre_moda_ano')).metric = trunc((pg_temp.r('hombre_moda_ano')).metric)
          and (pg_temp.r('montana_rusa')).metric = trunc((pg_temp.r('montana_rusa')).metric), 'forma en enteros');
select is(pg_temp.w('fenix_forma'), array[pg_temp.p(11)], 'ave fénix p11 (de 1 a 10)');
select is(pg_temp.w('titanic_forma'), array[pg_temp.p(10)], 'titanic p10');

-- Orden de la gala y secreto
select is((select array_agg(award_key order by sort desc) from (select award_key, sort from public.season_award_results
            where season_id = 902 order by sort desc limit 2) x), array['balon_oro', 'balon_plomo'], 'plomo y oro al final');
select ok((pg_temp.r('los_7_magnificos')).sort > 580 and (pg_temp.r('paciente_cronico')).sort < 510, 'votados entre el resto y los Balones');
select pg_temp.as_user(1);
select ok(not exists (select 1 from jsonb_array_elements(public.season_awards(902)) e where e ? 'winners' or e ? 'metric' or e ? 'deserted' or e ? 'nominees'),
          'antes de revelar: sin winners/metric/deserted/nominees');

-- Módulos (0147). Fixtures mínimas y museum_compute directo.
reset role;
insert into public.player_trophies (player_id, trophy_key, unlocked_at)
select pg_temp.p(x.p), x.k, timestamptz '2024-10-01 12:00+02' from (values (1, 'pepe'), (1, 'panini'), (2, 'pepe'), (2, 'chupapollas'),
  (2, 'saco_boxeo'), (2, 'diana'), (2, 'caza_tesoros'), (2, 'cristobal_colon'), (2, 'el_antiheroe'), (2, 'xp_voter'), (2, 'willy_fog')) x(p, k)
on conflict (player_id, trophy_key) do update set unlocked_at = excluded.unlocked_at;
delete from public.season_goal_settlements where season_id = 902;
insert into public.season_goal_settlements (season_id, player_id, match_id, total, completed, valid)
values (902, pg_temp.p(1), pg_temp.m(12), 0, 5, 5), (902, pg_temp.p(2), pg_temp.m(12), 0, 1, 5);
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status)
values (pg_temp.m(2), pg_temp.p(1), pg_temp.p(2), 'paquetes', 1, 'accepted');
update private.mission_seed set since = '2000-01-01' where id;
insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, reward, xp, settled_status, settled_at)
select pg_temp.m(i), pg_temp.p(3), 'player', 'x', 'legendaria', 0, 50, 'completed', now() from generate_series(1, 1) i
union all
select pg_temp.m(i), pg_temp.p(4), 'player', 'x', 'facil', 0, 5, case when i <= 2 then 'completed' else 'failed' end, now() from generate_series(1, 10) i;
delete from public.record_events where key is not null;
insert into public.record_events (key, mo, match_id, season_id, type, value, owners, displaced)
values ('goles_total', 999, pg_temp.m(3), 902, 'BROKEN', 9, array[pg_temp.p(7)], '{}');
create temp table t_mod as select * from public.museum_compute(902);
create function pg_temp.c(k text) returns text language sql as $$
  select array_to_string(winner_ids, ',') || ':' || coalesce(metric::int::text, '') from t_mod where award_key = k $$;
select is(pg_temp.c('coleccionista_ano'), pg_temp.p(1) || ':2', 'coleccionista: sin trofeos del voto propio ni meta');
select is(pg_temp.c('matricula_honor'), pg_temp.p(1) || ':5', 'matrícula p1');
select is(pg_temp.c('repetidor_ano'), pg_temp.p(2) || ':1', 'repetidor p2');
select is(pg_temp.c('campeon_retos'), pg_temp.p(1) || ':1', 'campeón de retos p1');
select is(pg_temp.c('diana_retos'), pg_temp.p(2) || ':1', 'diana p2');
select is(pg_temp.c('cara_a_cara'), ':', 'menos de 5 retos: desierto');
select is(pg_temp.c('agente_ano'), pg_temp.p(3) || ':50', 'agente p3');
select is(pg_temp.c('maestro_legendarias'), pg_temp.p(3) || ':1', 'legendarias p3');
select is(pg_temp.c('agente_practicas'), pg_temp.p(4) || ':20', 'en prácticas p4 (10 resueltas)');
select is(pg_temp.c('rey_records'), pg_temp.p(7) || ':1', 'rey de los récords p7');

-- Empate total: todos con la misma nota y nada más -> Balones, grupos y extremos desiertos.
delete from public.match_reports where match_id in (select pg_temp.m(i) from generate_series(1, 12) i);
update public.ratings set score = 6, badges = '{}' where match_id in (select pg_temp.m(i) from generate_series(1, 12) i);
select is((select count(*)::int from public.museum_compute(902) c where cardinality(c.winner_ids) > 0
            and c.award_key in ('balon_oro', 'balon_plata', 'balon_bronce', 'balon_plomo', 'balon_madera', 'balon_carton', 'los_7_magnificos',
                                'los_7_jinetes', 'el_diamante', 'wallapop', 'revelacion', 'fraude_anual', 'metronomo', 'montana_rusa', 'intermitente')),
          0, 'empate total: desiertos');

select * from finish();
rollback;
