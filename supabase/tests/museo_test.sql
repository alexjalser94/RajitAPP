begin;
create extension if not exists pgtap schema extensions;
select plan(43);

-- 0100 Museo. Temporadas propias: 901 (pasada) y 902 (actual, fin previsto ayer). p1..p7 jugadores, p8 admin,
-- p9..p11 votantes. M1..M6 de 902 terminados y cerrados. Notas constantes: p1 9, p2 9, p3 7, p4 6, p5 4, p6 3; p7 juega 2.
delete from public.seasons;
delete from public.matches; -- sin partidos del seed (pendientes): la última temporada se extiende hacia delante
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (901, '2024/25', date '2024-07-01', date '2025-06-30'),
 (902, '2025/26', date '2025-07-01', date '2026-06-30');

insert into auth.users (id, email)
select ('a1000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'mu' || n || '@rajitapp.vercel.app' from generate_series(1, 11) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'mu' || n, 'MU' || lpad(n::text, 2, '0'), '{MC}'::public.player_position[], 'x/a.png', true, n = 8
  from generate_series(1, 11) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;

insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, date '2025-09-01' + i * 7, '00:00', 'R' || i, true, true, false, 2, 3, now() - interval '1 minute', pg_temp.p(8)
  from generate_series(1, 6) i;
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(p), 'played' from generate_series(1, 6) i, generate_series(1, 7) p where p <= 6 or i <= 2;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 6) i, generate_series(9, 11) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(i), pg_temp.p(x.p), 'player', x.s, '{}'::text[]
  from generate_series(1, 6) i, (values (1, 9), (2, 9), (3, 7), (4, 6), (5, 4), (6, 3), (7, 8)) x(p, s), generate_series(1, 3) v
 where x.p <= 6 or i <= 2;
-- informes: p3..p6 2 goles cada uno (4 empatados); p4 2 en propia en M1..M5 (10 = agente_doble en M5)
insert into public.match_reports (match_id, player_id, goals, own_goals)
select pg_temp.m(i), pg_temp.p(p), case when i = 1 then 2 else 0 end, case when p = 4 and i <= 5 then 2 else 0 end
  from generate_series(1, 6) i, generate_series(3, 6) p;

-- 1 permisos
select ok(not has_function_privilege('authenticated', 'public.museum_params()', 'execute'), 'museum_params interna');
select ok(not has_function_privilege('authenticated', 'public.season_window(int)', 'execute'), 'season_window interna');
select ok(not has_function_privilege('authenticated', 'public.museum_compute(int)', 'execute'), 'museum_compute interna');
select ok(not has_function_privilege('authenticated', 'public.legend_rows()', 'execute'), 'legend_rows interna');
select ok(not has_function_privilege('authenticated', 'public.museum_award_json(int, text)', 'execute'), 'museum_award_json interna');
select ok(has_function_privilege('authenticated', 'public.certify_season(int)', 'execute'), 'certify_season para authenticated');
select ok(not has_function_privilege('anon', 'public.certify_season(int)', 'execute'), 'certify_season sin anon');
select ok(not has_function_privilege('anon', 'public.season_awards(int)', 'execute'), 'season_awards sin anon');
select ok(has_function_privilege('authenticated', 'public.museum_legends()', 'execute'), 'museum_legends para authenticated');
select ok(not has_table_privilege('authenticated', 'public.season_award_results', 'select'), 'season_award_results sin select');
select ok(not has_table_privilege('authenticated', 'public.museum_certifications', 'select'), 'museum_certifications sin select');

-- 2 certificación
select pg_temp.as_user(1);
select throws_ok($$select public.certify_season(902)$$, '42501', null, 'no admin: 42501');
select pg_temp.as_user(8);
select throws_ok($$select public.certify_season(902)$$, 'Crea antes la temporada siguiente.', 'última temporada abierta: no certifica');
reset role;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (903, '2026/27', date '2026-07-01', date '2027-06-30');
select pg_temp.as_user(8);
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, voting_closes_at, created_by)
values (pg_temp.m(20), 20, date '2026-06-01', '00:00', 'Pend', true, false, false, now() + interval '1 day', pg_temp.p(8));
select throws_ok($$select public.certify_season(902)$$, 'La temporada aún no ha terminado.', 'partido sin terminar: no certifica');
delete from public.matches where id = pg_temp.m(20);
-- (fin previsto futuro: imposible con la temporada siguiente ya creada; lo cubre 'Crea antes la temporada siguiente')
select is(public.certify_season(902), 79, 'certifica 79 premios automáticos');
select throws_ok($$select public.admin_upsert_season(902::smallint, '2025/26', date '2025-07-01', date '2026-06-29')$$,
  'Esa temporada ya está certificada y no se puede editar.', 'temporada certificada: no se edita');
select throws_ok($$select public.admin_upsert_season(903::smallint, '2026/27', date '2026-08-01', date '2027-06-30')$$,
  'Ese inicio cambiaría partidos de una temporada certificada.', 'mover el inicio de la siguiente: rechazado');
select lives_ok($$select public.admin_upsert_season(903::smallint, '2026/27', date '2026-07-01', date '2027-06-29')$$,
  'la siguiente sí cambia fin/etiqueta sin mover su inicio');

create function pg_temp.w(k text) returns uuid[] language sql as $$
  select winner_ids from public.season_award_results where season_id = 902 and award_key = k $$;
create function pg_temp.nom(k text) returns uuid[] language sql as $$
  select nominee_ids from public.season_award_results where season_id = 902 and award_key = k $$;

-- 3 balones con empate (1,1,3)
select is(pg_temp.w('balon_oro'), array[pg_temp.p(1), pg_temp.p(2)], 'oro compartido p1 y p2');
select is(pg_temp.w('balon_plata'), '{}'::uuid[], 'plata desierta con 1,1,3');
select is(pg_temp.w('balon_bronce'), array[pg_temp.p(3)], 'bronce para el 3.º');
-- vergüenza sin el podio de la fama
select is(pg_temp.w('balon_plomo'), array[pg_temp.p(6)], 'plomo p6');
select is(pg_temp.w('balon_madera'), array[pg_temp.p(5)], 'madera p5');
select is(pg_temp.w('balon_carton'), array[pg_temp.p(4)], 'cartón p4');
-- 4 elegibilidad (p7 con 2 partidos fuera)
select ok(not (pg_temp.p(7) = any(pg_temp.nom('balon_oro') || pg_temp.nom('balon_plomo') || pg_temp.w('los_7_magnificos') || pg_temp.w('los_7_jinetes'))),
          'p7 (< 5 partidos) no es elegible');
-- 7 selecciones sin solape (nE = 6 -> g = 3)
select is(cardinality(pg_temp.w('los_7_magnificos')), 3, '3 magníficos');
select is(cardinality(pg_temp.w('los_7_jinetes')), 3, '3 jinetes');
select ok(not (pg_temp.w('los_7_magnificos') && pg_temp.w('los_7_jinetes')), 'magníficos y jinetes sin solape');
-- 6 recuentos
select is(cardinality(pg_temp.w('bota_oro')), 4, '4 empatados a goles: bota compartida (0146)');
select is(pg_temp.nom('bota_oro'), '{}'::uuid[], 'nominados iguales a los ganadores: ocultos');
select is((select metric from public.season_award_results where season_id = 902 and award_key = 'guante_seda'), null, 'desierto sin métrica');
select is(pg_temp.w('guante_seda'), '{}'::uuid[], '0 asistencias: guante desierto');
select is(pg_temp.w('revelacion'), '{}'::uuid[], 'sin temporada anterior con datos: revelación desierta');

-- 9 season_awards antes de revelar
select pg_temp.as_user(1);
select ok(not exists (select 1 from jsonb_array_elements(public.season_awards(902)) e where e ? 'winners' or e ? 'metric' or e ? 'deserted'),
          'antes de revelar: sin winners/metric/deserted');
select pg_temp.as_user(8);
select is(public.certify_season(902), 79, 'recertificar sin revelar reemplaza');
update public.season_award_results set revealed_at = now() where season_id = 902 and award_key = 'balon_bronce';
select throws_ok($$select public.certify_season(902)$$, 'El Museo de esa temporada ya está publicado.', 'con algo revelado no recertifica');
select pg_temp.as_user(1);
select ok((select e ? 'winners' and e ? 'metric' from jsonb_array_elements(public.season_awards(902)) e where e->>'key' = 'balon_bronce'),
          'tras revelar: winners y metric');
select ok((select not (e ? 'winners') from jsonb_array_elements(public.season_awards(902)) e where e->>'key' = 'balon_oro'),
          'el resto sigue oculto');
-- 10 congelado
update public.match_reports set goals = 9 where match_id = pg_temp.m(2) and player_id = pg_temp.p(3);
select is(cardinality(pg_temp.w('bota_oro')), 4, 'editar un informe tras certificar no cambia el palmarés');

-- 11 leyendas
select is((select match_id from public.legend_rows() where legend_key = 'agente_doble' and player_id = pg_temp.p(4)), pg_temp.m(5),
          'agente_doble: match_id del partido que llega a 10');
select ok(not exists (select 1 from public.legend_rows() where legend_key = 'dinastia_oro'), 'dinastía solo con revelados (y 3 temporadas)');
select ok(exists (select 1 from jsonb_array_elements(public.museum_legends()) l where l->>'key' = 'agente_doble' and (l->>'shame')::boolean
                  and jsonb_array_length(l->'holders') = 1), 'museum_legends: agente_doble de la vergüenza');
select ok(public.museum_seasons()::text !~ '"(votes|count|ballots|n)":', 'museum_seasons sin recuentos');

select * from finish();
rollback;
