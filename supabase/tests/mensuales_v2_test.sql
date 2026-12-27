begin;
create extension if not exists pgtap with schema extensions;
select plan(26);

-- 0138 Premios mensuales v2. Ene-2020: E1 (M=1). Mar-2020: M1-M4 (p1 juega 4, p2 2, p3 1; DT p4 gana M1-M2 y
-- p5 pierde M3-M4). Abr-2020: A1-A5 (mínimo 3: solo p1 elegible, nadie marca). 31/12 con votación cerrada el 01/01.
delete from public.matches;
insert into auth.users (id, email)
select ('a9138000-0000-0000-0000-00000000000' || n)::uuid, 'mv' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9138000-0000-0000-0000-00000000000' || n)::uuid, ('a9138000-0000-0000-0000-00000000000' || n)::uuid,
       'mv' || n, 'MV' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;
create function pg_temp.m(id text) returns uuid language sql as $$ select ('c9138000-0000-0000-0000-0000000000' || id)::uuid $$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9138000-0000-0000-0000-00000000000' || n)::uuid $$;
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

select set_config('request.jwt.claims', '{"sub":"a9138000-0000-0000-0000-000000000006","role":"authenticated"}', true);
create function pg_temp.aw(j jsonb, k text) returns jsonb language sql as $$
  select a from jsonb_array_elements(j->'awards') a where a->>'key' = k $$;
create function pg_temp.who(j jsonb, k text) returns text language sql as $$
  select string_agg(h->>'display_name', ',' order by h->>'display_name')
    from jsonb_array_elements(pg_temp.aw(j, k)->'holders') h $$;

-- Con las funciones reales (comprueba columnas y tipos).
create temp table real3 as select public.month_awards('2020-03-01') j;
select is(pg_temp.who(j, 'guardiola') || '/' || pg_temp.who(j, 'pizarra_carton_mes'), 'MV4/MV5', 'mejor y peor DT') from real3;
select is((select round(s, 2) from public.dt_score('2020-03-01', '2020-03-31', 2) where player_id = pg_temp.p(5)),
          (select round(.25 * 25 + .10 * 100 * (avg(score) + 2) / 12, 2) from public.perf_rows()
            where match_id in (pg_temp.m('13'), pg_temp.m('14'))), 'S_DT: 0 puntos, DG -2,5, 0 victorias y nota');
select is((select j->'top3' from real3),
          jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1), 'rank', 1),
                            jsonb_build_object('player_id', pg_temp.p(2), 'rank', 2)), 'top3 de la carrera');
select is((select (select count(*) from jsonb_object_keys(j->'status_by_key'))::int + jsonb_array_length(j->'awards')
             from real3), 40, 'cada categoría tiene ganador o estado');
select is((select string_agg(k, ',' order by k) from real3, jsonb_each(j->'status_by_key') s(k, v)
            where v->>'status' = 'inactivo'),
          'fantasy_alto,fantasy_bajo,nostradamus,pitonisa,turista', 'inactivas');
select is((select j->'status_by_key'->'revelacion'->>'status' from real3), 'desierto', 'mes anterior vacío: sin revelación');

-- M = 1, 5 y 31/12
create temp table e as select public.month_awards('2020-01-01') j;
select is(pg_temp.who(j, 'bota'), 'MV1', 'M = 1: acumulativos válidos') from e;
select is((select j->'status_by_key'->'mejor_puntuacion'->>'status' from e), 'desierto', 'M = 1: sin principales');
select is((select j->'top3' from e), '[]'::jsonb, 'M = 1: sin carrera');
create temp table a as select public.month_awards('2020-04-01') j;
select is((select (j->>'min_matches')::int from a), 3, 'M = 5: mínimo 3');
select ok((select pg_temp.aw(j, 'mejor_puntuacion') is null and pg_temp.aw(j, 'paquete') is null from a),
          'un solo elegible: principales desiertos');
select is((select j->'status_by_key'->'bota'->>'status' from a), 'desierto', 'nadie marca: Bota desierta');
select is(public.month_awards('2020-12-01')->>'status' || '/' || (public.month_awards('2020-12-01')->>'team_matches'),
          'final/1', '31/12 con cierre el 01/01: diciembre');

-- Fuentes de módulos sustituidas (se deshacen con el rollback).
create or replace function public.challenge_results(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable security definer set search_path = '' as $$
  select null::uuid, ('c9138000-0000-0000-0000-0000000000' || x.m)::uuid, ('b9138000-0000-0000-0000-000000000001')::uuid,
         ('b9138000-0000-0000-0000-000000000002')::uuid, 'x', 1::numeric, x.st,
         case when x.st = 'win' then ('b9138000-0000-0000-0000-000000000001')::uuid end, null::numeric, null::numeric
    from (values ('11', 'win'), ('12', 'draw')) x(m, st)
$$;
create or replace function public.mission_results(p_match uuid default null)
returns table (assignment_id uuid, match_id uuid, player_id uuid, role text, mission_key text, difficulty text,
               params jsonb, reward numeric, xp int, revealed boolean, state text)
language sql stable security definer set search_path = '' as $$
  select null::uuid, 'c9138000-0000-0000-0000-000000000011'::uuid, ('b9138000-0000-0000-0000-00000000000' || x.p)::uuid,
         'player', 'k', 'facil', '{}'::jsonb, 1::numeric, x.xp, x.rv, x.st
    from (values (1, 30, true, 'completed'), (2, 10, true, 'completed'), (2, 10, true, 'failed'),
                 (3, 100, false, 'completed')) x(p, xp, rv, st)
$$;
create or replace function public.humo_rows(p_match uuid default null, p_player uuid default null)
returns table (match_id uuid, player_id uuid, played_on date, jornada smallint, season_id smallint, state text,
               exp_rating numeric, exp_goals int, exp_assists int, real_rating numeric, real_goals int, real_assists int,
               d_rating numeric, d_goals int, d_assists int, label text,
               rules_version smallint, "position" text, extras jsonb, x_n int, x_ok int, delta numeric)
language sql stable security definer set search_path = '' as $$
  select ('c9138000-0000-0000-0000-0000000000' || x.m)::uuid, ('b9138000-0000-0000-0000-00000000000' || x.p)::uuid,
         null::date, null::smallint, null::smallint, 'resolved', null::numeric, null::int, null::int, null::numeric,
         null::int, null::int, x.d, null::int, null::int, null::text, null::smallint, null::text, null::jsonb,
         null::int, null::int, null::numeric
    from (values ('11', 1, 0.5), ('12', 1, -0.5), ('11', 2, 2.0), ('12', 2, -3.0), ('11', 3, 0.0)) x(m, p, d)
$$;
create or replace function public.card_v2_rows()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, family text, pos text,
               attrs jsonb, a numeric, d numeric, m numeric, note numeric, h numeric, h_provisional boolean, breakdown jsonb)
language sql stable security definer set search_path = '' as $$
  select ('b9138000-0000-0000-0000-00000000000' || x.p)::uuid,
         case when x.mm is not null then ('c9138000-0000-0000-0000-0000000000' || x.mm)::uuid end, x.d::date,
         null::smallint, x.o, 'field', x.pos, '{}'::jsonb, null::numeric, null::numeric, x.v, null::numeric,
         null::numeric, null::boolean, null::jsonb
    from (values (1, null, '2020-02-01', 0, 'MED', 60.0), (1, '11', '2020-03-05', 1, 'MED', 63.0),
                 (2, null, '2020-02-01', 0, 'MED', 60.0), (2, '11', '2020-03-05', 1, 'DEF', 90.0))
         x(p, mm, d, o, pos, v)
$$;
insert into public.player_trophies (player_id, trophy_key, unlocked_at)
select pg_temp.p(x.p), t.key, x.at::timestamptz
  from (values (1, 1, '2020-03-10 12:00+01'), (1, 2, '2020-03-31 23:30+02'), (2, 3, '2020-04-01 00:30+02'))
       x(p, n, at)
  join (select key, row_number() over (order by key) n from public.trophies) t on t.n = x.n;
-- Derivados del voto propio, metas y privados (0169): no cuentan para coleccionista (con ellos ganaría MV2).
insert into public.player_trophies (player_id, trophy_key, unlocked_at)
select pg_temp.p(2), k, '2020-03-15 12:00+01' from unnest(array['chupapollas', 'saco_boxeo', 'diana', 'caza_tesoros', 'cristobal_colon', 'el_antiheroe', 'xp_voter', 'willy_fog', 'el_pupas']) k;
insert into public.news (id, event_key, kind, player_ids) values
  ('d9138000-0000-0000-0000-000000000001', 'mv:portada', 'portada', array[pg_temp.p(2)]);
insert into public.press_issues (id, issue_type, week_start, state, backfill) values
  ('e9138000-0000-0000-0000-000000000001', 'ordinaria', '2020-03-09', 'published', true);
insert into public.press_issue_items (issue_id, news_id, ord) values
  ('e9138000-0000-0000-0000-000000000001', 'd9138000-0000-0000-0000-000000000001', 1);

create temp table s as select public.month_awards('2020-03-01') j;
select is(pg_temp.who(j, 'gladiador') || '/' || pg_temp.who(j, 'saco'), 'MV1/MV2', 'retos ganados y perdidos') from s;
select is(pg_temp.who(j, 'agente') || '/' || pg_temp.who(j, 'mortadelo'), 'MV1/MV2', 'XP y fallos, solo revelados') from s;
select is(pg_temp.who(j, 'oraculo') || '/' || pg_temp.who(j, 'humo_mes'), 'MV1/MV2', 'Humómetro con >= 2') from s;
select is(pg_temp.who(j, 'galactico') || ':' || (pg_temp.aw(j, 'galactico')->>'value'), 'MV1:3',
          'carta base; cambio de posición fuera') from s;
select is(pg_temp.who(j, 'coleccionista') || ':' || (pg_temp.aw(j, 'coleccionista')->>'value'), 'MV1:2',
          'trofeos del mes en hora de Madrid') from s;
select is(pg_temp.who(j, 'portadista'), 'MV2', 'portada semanal') from s;

-- Congelado y negativos de trophy_status_v4
select public.phase_c_freeze();
select is((select jsonb_array_length(top3) from public.month_award_results where month = '2020-03-01'), 2,
          'el acta congela top3');
select is((select top3 from public.month_award_results where month = '2020-04-01'), '[]'::jsonb, 'sin carrera: vacío');

delete from public.month_award_results where true;
insert into public.month_award_results (month, awards)
select '2020-03-01', jsonb_agg(jsonb_build_object('key', k, 'value', 1,
         'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(n)))))
  from (values (1, 'guardiola'), (1, 'gladiador'), (1, 'agente'), (1, 'coleccionista'), (1, 'portadista'),
               (2, 'pizarra_carton_mes'), (2, 'saco'), (2, 'mortadelo'), (2, 'humo_mes'), (2, 'turista')) x(n, k);
select is((select ok from public.trophy_status_v4(pg_temp.p(1)) where key = 'acaparador_mensual'), true,
          '5 categorías positivas nuevas');
select is((select ok from public.trophy_status_v4(pg_temp.p(2)) where key = 'acaparador_mensual'), false,
          'las negativas nuevas no cuentan');

-- Catálogo, permisos y anonimato
select is((select jsonb_array_length(public.month_params()->'catalog')), 40, '40 categorías');
select ok(not has_function_privilege('authenticated', 'public.dt_score(date, date, int)', 'execute')
      and not has_function_privilege('authenticated', 'public.month_params()', 'execute')
      and not has_function_privilege('authenticated', 'public.phase_c_freeze()', 'execute')
      and not has_function_privilege('authenticated', 'public.trophy_status_v4(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.month_awards(date)', 'execute')
      and has_function_privilege('authenticated', 'public.month_awards(date)', 'execute'), 'permisos');
select ok(pg_get_functiondef('public.month_awards(date)'::regprocedure)
            || pg_get_functiondef('public.dt_score(date, date, int)'::regprocedure)
          !~ 'public\.(ratings|ballots|award_votes|month_votes|month_ballots)|private\.|absence_reason|match_signups',
          'sin tablas de voto ni motivos de ausencia');

select * from finish();
rollback;
