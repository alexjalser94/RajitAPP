begin;
create extension if not exists pgtap schema extensions;
select plan(50);

-- 0105 Contrato del jugador. Temporadas propias: 901 (certificada) y 902 (actual). Notas constantes (3 votantes).
-- p1 solo M1 | p2 M1-M5 nota 6, ÑVP en M4 y M5 | p3 M1-M5 nota -2 y M6-M8 nota 10 | p4 M1-M4 nota 6, ausente con
-- motivo M5-M8 | p5 M1-M8 nota 10 y MVP | p6 O1-O4 (901) y M1 | p7 admin | p8-p10 votantes.
delete from public.seasons;
delete from public.matches;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (901, '2025/26', date '2025-07-01', date '2026-06-30'),
 (902, '2026/27', date '2026-07-01', date '2027-06-30');

insert into auth.users (id, email)
select ('a1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'co' || n || '@rajitapp.vercel.app' from generate_series(1, 10) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'co' || n, 'CO' || lpad(n::text, 2, '0'), '{MC}'::public.player_position[], 'x/a.png', true, n = 7
  from generate_series(1, 10) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1050000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;
create function pg_temp.ev(p int, t text) returns int language sql as $$
  select count(*)::int from public.contract_events where player_id = pg_temp.p(p) and event_type = t and voided_at is null $$;

-- M1..M8 (902) y O1..O4 = m(11..14) (901)
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, date '2026-09-01' + i * 7, '00:00'::time, 'C' || i, true, true, false, 1, 0, now() - interval '1 minute', pg_temp.p(7)
  from generate_series(1, 8) i
union all
select pg_temp.m(10 + i), 100 + i, date '2026-03-01' + i * 7, '00:00'::time, 'O' || i, true, true, false, 1, 0, now() - interval '1 minute', pg_temp.p(7)
  from generate_series(1, 4) i;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, voting_closes_at, created_by)
values (pg_temp.m(9), 9, current_date + 7, '00:00', 'Futuro', true, now() + interval '10 days', pg_temp.p(7));
create temp table plan_t (p int, i int, s int);
insert into plan_t
select 1, 1, 6
union all select 2, i, 6 from generate_series(1, 5) i
union all select 3, i, case when i <= 5 then -2 else 10 end from generate_series(1, 8) i
union all select 4, i, 6 from generate_series(1, 4) i
union all select 5, i, 10 from generate_series(1, 8) i
union all select 6, i, 6 from generate_series(11, 14) i
union all select 6, 1, 6;
insert into public.attendance (match_id, player_id, role) select pg_temp.m(i), pg_temp.p(p), 'played' from plan_t;
insert into public.ballots (match_id, voter_id)
select pg_temp.m(i), pg_temp.p(v) from (select distinct i from plan_t) x, generate_series(8, 10) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(i), pg_temp.p(p), 'player', s, '{}'::text[] from plan_t, generate_series(1, 3) v;
insert into public.award_votes (match_id, award, target_id)
select pg_temp.m(i), 'mvp'::public.award, pg_temp.p(5) from generate_series(1, 8) i
union all select pg_temp.m(i), 'vaya_dia', pg_temp.p(2) from generate_series(4, 5) i;
insert into public.match_signups (match_id, player_id, status, absence_reason)
select pg_temp.m(i), pg_temp.p(4), 'absent', 'lesion' from generate_series(5, 8) i;
insert into public.museum_certifications (season_id) values (901);
-- balón de oro aún no revelado
insert into public.season_award_results (season_id, award_key, source, winner_ids) values (902, 'balon_oro', 'vote', array[pg_temp.p(5)]);

-- 1 funciones puras
select is(public.contract_clause(42.5), 85.00, 'cláusula = 2 x valor');
select is(public.contract_clause(-10), 0.00, 'cláusula nunca negativa');
select is(public.contract_clause(0), 0.00, 'cláusula de 0');
select is(public.contract_confidence(79, 72, 65, 80), 74.3158, '§8.2 sin O: 70,60 / 0,95');
select is(public.contract_confidence(79, 72, 65, 80, 50), 73.10, '§8.2 con O');
select is(round(public.contract_confidence(79, 72, 65, 80))::int, 74, 'confianza mostrada 74');
select is(public.contract_confidence(79, null, 65, 80), 75.6667, 'F nulo: pesos renormalizados');
select is(public.contract_confidence(null, null, null, null), null, 'todo nulo: null');
select is(public.contract_role(95), 'patrimonio', 'banda 95');
select is(public.contract_role(94), 'franquicia', 'banda 94');
select is(public.contract_role(5), 'revision', 'banda 5');
select is(public.contract_role(4), 'rescision', 'banda 4');
select is((select row(s.role, s.pending_role, s.pending_n)::text from public.contract_role_step('titular', null, 0::smallint, 'pieza') s),
          '(titular,pieza,1)', 'cruzar banda una vez: sin cambio, pendiente');
select is((select s.role from public.contract_role_step('titular', 'pieza', 1::smallint, 'pieza') s), 'pieza', 'dos seguidas: cambia el rol');
select is((select row(s.role, s.pending_role, s.pending_n)::text from public.contract_role_step('titular', 'pieza', 1::smallint, 'titular') s),
          '(titular,,0)', 'volver a la banda cancela el pendiente');

-- 2 primera pasada (admin)
select pg_temp.as_user(7);
select public.contract_sync();
select is((select row(status, confidence)::text from public.contract_state where season_id = 902 and player_id = pg_temp.p(1)),
          '(observacion,)', '1 partido: observación sin confianza');
select is((select status from public.contract_state where season_id = 902 and player_id = pg_temp.p(2)), 'revision', '2 ÑVP en los últimos 3: revisión');
select ok(exists (select 1 from public.contract_events where player_id = pg_temp.p(3) and event_type = 'estado' and new_status = 'transferible'),
          'notas hundidas: transferible');
select is(pg_temp.ev(3, 'rehabilitado'), 1, 'rehabilitado una sola vez');
select is((select match_id from public.contract_state where season_id = 902 and player_id = pg_temp.p(4)), pg_temp.m(4), '4 partidos sin jugar: estado intacto');
select is((select count(*)::int from public.contract_events e join public.matches m on m.id = e.match_id
            where e.player_id = pg_temp.p(4) and m.jornada >= 5 and e.season_id = 902), 0, 'ausencias no generan eventos');
select is((select status from public.contract_state where season_id = 902 and player_id = pg_temp.p(5)), 'intransferible', 'C >= 90 y F >= 85 en los 3 últimos: intransferible');
select is((select news from public.contract_events where player_id = pg_temp.p(5) and event_type = 'mejora'), true, 'mejora es noticia');
select is((select news from public.contract_events where player_id = pg_temp.p(5) and event_type = 'estado' and new_status = 'intransferible'), false,
          'cooldown: otra noticia en las 3 jornadas anteriores');
select is(pg_temp.ev(5, 'balon_oro'), 0, 'balón de oro sin revelar: sin evento');
select is(pg_temp.ev(5, 'renovado_objetivos'), 0, 'objetivos sin liquidar: nada');
select is(pg_temp.ev(6, 'archivado'), 1, 'temporada certificada: archivado');
select is((select status from public.contract_state where season_id = 902 and player_id = pg_temp.p(6)), 'observacion', 'nueva temporada: en observación');

select is((select m from public.contract_series(902::smallint) where player_id = pg_temp.p(2) and ord = 1),
          (select 50 * (100 + sum(delta)) / 100 from public.market_moves_sport(null)
            where player_id = pg_temp.p(2) and match_id = pg_temp.m(1)), 'M: solo valor deportivo');
-- 3 honoríficos desde tablas congeladas
update public.season_award_results set revealed_at = now() where season_id = 902;
insert into public.season_goal_settlements (season_id, player_id, match_id, total, completed, valid) values (902, pg_temp.p(5), pg_temp.m(8), 0, 3, 3);
insert into public.legend_unlocks (player_id, legend_key, shame, match_id, played_on) values (pg_temp.p(5), 'leyenda_club', false, pg_temp.m(8), date '2026-10-27');
select public.contract_sync();
select is(pg_temp.ev(5, 'balon_oro'), 1, 'balón de oro revelado: evento');
select is((select confidence from public.contract_series(902::smallint) where player_id = pg_temp.p(5) and ord = 8),
          (select round(public.contract_confidence(n, f, m, a, 100), 4) from public.contract_series(902::smallint)
            where player_id = pg_temp.p(5) and ord = 8), 'O liquidado entra en el último partido');
select is(pg_temp.ev(5, 'renovado_objetivos'), 1, 'objetivos liquidados y completos: renovado');
select is(pg_temp.ev(5, 'vitalicio'), 1, 'leyenda: vitalicio');

-- 4 idempotencia (contract_sync + press_generate dos veces)
create temp table snap1 as select count(*) c, sum(revision) r, count(*) filter (where voided_at is null) v from public.contract_events where season_id = 902;
select public.contract_sync(); select public.press_generate();
select public.contract_sync(); select public.press_generate();
select is((select row(count(*), sum(revision), count(*) filter (where voided_at is null))::text from public.contract_events where season_id = 902),
          (select row(c, r, v)::text from snap1), 'repetir: mismos eventos y revisiones');
select is((select count(*)::int from public.news where kind = 'contrato' and status = 'published'),
          (select count(distinct (player_id, match_id))::int from public.contract_events
            where news and voided_at is null and event_type not in ('balon_oro', 'balon_plomo')), '1 noticia por jugador y partido');
select ok(not exists (select 1 from public.news where kind = 'contrato' and params->'types' ? 'balon_oro'), 'balón sin gala terminada: sin noticia');

-- 5 corrección: sin el ÑVP de M5 la revisión deja de sostenerse
delete from public.award_votes where match_id = pg_temp.m(5) and award = 'vaya_dia';
select public.contract_sync();
select ok((select voided_at is not null from public.contract_events where event_key = '902:' || pg_temp.p(2) || ':estado:' || pg_temp.m(5)),
          'corrección: el evento viejo queda anulado (no se borra)');

-- 6 RPC y privacidad
select is((select (public.player_contract(pg_temp.p(5)))->>'role') is not null, true, 'player_contract devuelve rol');
select is((public.player_contract(pg_temp.p(6)))->'archive'->0->>'label', '2025/26', 'archivo de la temporada certificada');
set local role authenticated;
select pg_temp.as_user(8);
select is((public.player_contract(pg_temp.p(5)))->'components', 'null'::jsonb, 'otro miembro: sin componentes');
select is((public.player_contract(pg_temp.p(2)))->'goals', 'null'::jsonb, 'objetivos sin liquidar: null');
select ok((public.player_contract(pg_temp.p(1)))->'confidence' = 'null'::jsonb and (public.player_contract(pg_temp.p(1)))->'trend' = 'null'::jsonb
          and (public.player_contract(pg_temp.p(6)))->'archive'->0->'confidence' = 'null'::jsonb, 'otro miembro: sin confianza ni tendencia (M4)');
select ok((public.player_contract(pg_temp.p(4)))::text !~ 'lesion', 'el motivo de ausencia nunca sale');
select pg_temp.as_user(5);
select ok((public.player_contract(null))->'components' <> 'null'::jsonb and ((public.player_contract(null))->>'lifetime')::boolean,
          'uno mismo: componentes y contrato vitalicio');
select pg_temp.as_user(3);
select lives_ok($$select public.set_my_attendance('c1050000-0000-0000-0000-000000000009', true)$$, 'tras transferible, set_my_attendance sigue funcionando');
select set_config('request.jwt.claims', '{"sub":"a1050000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select throws_ok($$select public.player_contract(null)$$, '42501', null, 'no miembro: 42501');
reset role;
select ok(not has_table_privilege('authenticated', 'public.contract_state', 'select')
      and not has_table_privilege('authenticated', 'public.contract_events', 'select'), 'tablas sin select para authenticated');
select ok(not has_function_privilege('authenticated', 'public.contract_sync()', 'execute')
      and not has_function_privilege('authenticated', 'public.contract_series(smallint)', 'execute'), 'contract_sync/series internas');
select ok(has_function_privilege('authenticated', 'public.player_contract(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.player_contract(uuid)', 'execute'), 'player_contract: solo authenticated');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and (p.proname like 'contract%' or p.proname = 'player_contract')
                         and p.prosrc ~ 'public\.(ratings|award_votes|month_votes|ballots|month_ballots|gala_votes|gala_ballots)\M'),
          'contrato no lee tablas de voto');

select * from finish();
rollback;
