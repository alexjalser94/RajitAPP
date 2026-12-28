begin;
create extension if not exists pgtap with schema extensions;
select plan(49);

-- 0102 Objetivos de temporada. 901 = temporada pasada (objetivos sembrados a mano, se liquida); 902 = vigente
-- (se materializa). p1..p5 jugadores, p6 admin, p7 alta reciente (P < 3). Sin notas: solo métricas de informes
-- y asistencia (las de form_series/mercado se prueban en sus migraciones).
update private.goal_state set since = '-infinity';
delete from public.seasons;
delete from public.matches; -- sin partidos del seed (cuentan en P y en las ventanas)
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (901, '2024/25', current_date - 300, current_date - 101),
 (902, '2025/26', current_date - 100, current_date + 200);

insert into auth.users (id, email)
select ('a1020000-0000-0000-0000-00000000000' || n)::uuid, 'ob' || n || '@rajitapp.vercel.app' from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b1020000-0000-0000-0000-00000000000' || n)::uuid, ('a1020000-0000-0000-0000-00000000000' || n)::uuid,
       'ob' || n, '@ob' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 6,
       case when n = 7 then now() else now() - interval '400 days' end
  from generate_series(1, 7) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1020000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1020000-0000-0000-0000-00000000000' || n, 'role', 'authenticated')::text, true) $$;

-- 901: M1..M5 terminados y cerrados; p1..p4 juegan los 5 (p1 1 gol por partido), p5 solo 2.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select ('c1020000-0000-0000-0000-00000000000' || i)::uuid, i, current_date - 250 + i * 10, '20:00', 'P' || i, true, true, 1, 0,
       now() - interval '1 day' from generate_series(1, 5) i;
-- 902: C1..C3 terminados y cerrados, C4..C5 futuros sin publicar.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select ('c1020000-0000-0000-0000-00000000001' || i)::uuid, 10 + i,
       case when i <= 3 then current_date - 90 + i * 7 else current_date + i * 7 end, '20:00', 'C' || i,
       i <= 3, i <= 3, case when i <= 3 then 2 else 0 end, 0,
       case when i <= 3 then now() - interval '1 day' else now() + interval '60 days' end
  from generate_series(1, 5) i;
insert into public.attendance (match_id, player_id, role)
select m.id, pg_temp.p(n), 'played'
  from public.matches m, generate_series(1, 5) n
 where m.opponent ~ '^P' and (n <= 4 or m.jornada <= 2)
    or m.opponent in ('C1', 'C2', 'C3') and n <= 4;
insert into public.match_reports (match_id, player_id, goals)
select m.id, pg_temp.p(1), 1 from public.matches m where m.opponent ~ '^P';
insert into public.ballots (match_id, voter_id)
select m.id, pg_temp.p(v) from public.matches m, generate_series(1, 3) v where m.finished;

-- Objetivos sembrados de 901.
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status, assigned_at) values
 (901, pg_temp.p(1), 1, 'goles', 'facil', '{"t":3,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(1), 2, 'asistencias', 'media', '{"t":10,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(1), 3, 'partidos', 'dificil', '{"t":4,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(1), 4, 'goles', 'legendaria', '{"t":100,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(1), 5, 'goles', 'media', '{"t":50,"cmp":">="}', 'signed', now() - interval '200 days'),
 (901, pg_temp.p(2), 1, 'partidos', 'facil', '{"t":1,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(2), 2, 'partidos', 'media', '{"t":1,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(2), 3, 'partidos', 'dificil', '{"t":1,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(2), 4, 'partidos', 'legendaria', '{"t":1,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(2), 5, 'partidos', 'dificil', '{"t":1,"cmp":">="}', 'signed', now() - interval '200 days'),
 (901, pg_temp.p(3), 1, 'partidos', 'facil', '{"t":1,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(4), 1, 'partidos', 'facil', '{"t":1,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(4), 5, 'goles', 'dificil', '{"t":50,"cmp":">="}', 'signed', now() - interval '200 days'),
 (901, pg_temp.p(5), 1, 'partidos', 'facil', '{"t":1,"cmp":">="}', 'active', now() - interval '200 days'),
 (901, pg_temp.p(5), 5, 'partidos', 'dificil', '{"t":10,"cmp":">="}', 'signed', now() - interval '200 days');
insert into public.season_goals (season_id, player_id, slot, params, status, assigned_at) values
 (901, pg_temp.p(3), 5, '{"options":[{"key":"partidos","difficulty":"media","params":{"t":1,"cmp":">="}}]}', 'offered', now() - interval '200 days');

-- 1 permisos
select ok(not has_table_privilege('authenticated', 'public.season_goals', 'select'), 'season_goals sin select');
select ok(not has_table_privilege('authenticated', 'public.season_goal_settlements', 'select'), 'settlements sin select');
select ok(not has_function_privilege('authenticated', 'public.goal_settle(int, boolean)', 'execute'), 'goal_settle interna');
select ok(not has_function_privilege('authenticated', 'public.goal_metrics(uuid[], uuid[], text[])', 'execute'), 'goal_metrics interna');
select ok(not has_function_privilege('anon', 'public.my_goals(int)', 'execute'), 'anon sin my_goals');
select ok(has_function_privilege('authenticated', 'public.player_goal_commitment(uuid)', 'execute'), 'player_goal_commitment para miembros');
select ok(not exists (select 1 from pg_proc p where p.proname like 'goal%'
                       and p.prosrc ~ 'public\.(ratings|award_votes|month_votes|ballots|month_ballots)\M'),
  'ninguna función de objetivos lee votos ni recibos');

-- 2 sin retroactividad: con el corte ahora, la temporada vigente no tiene partidos que cuenten
select pg_temp.as_user(1);
update private.goal_state set since = now();
select is((select count(*) from public.goal_scope(902)), 0::bigint, 'corte: partidos anteriores no cuentan');
update private.goal_state set since = '-infinity';
select is((select count(*) from public.goal_scope(902)), 3::bigint, 'sin corte: los 3 terminados cuentan');

-- 3 materializar la temporada vigente
set local role authenticated;
select pg_temp.as_user(1);
select throws_ok($$select * from public.season_goals$$, '42501', null, 'select directo denegado');
select ok((public.my_goals()->>'season_id')::int = 902, 'my_goals usa la temporada vigente');
reset role;
select is((select count(*) from public.season_goals where season_id = 902 and player_id = pg_temp.p(1) and slot <= 4), 4::bigint,
  '4 objetivos automáticos');
select is((select count(distinct c.family) from public.season_goals g join public.goal_catalog() c on c.key = g.template_key
            where g.season_id = 902 and g.player_id = pg_temp.p(1) and g.slot <= 4), 4::bigint, 'de familias distintas');
select is((select array_agg(difficulty order by slot) from public.season_goals where season_id = 902 and player_id = pg_temp.p(1) and slot <= 4),
  array['facil', 'media', 'dificil', 'legendaria'], 'una por dificultad');
select ok((select status = 'offered' and jsonb_array_length(params->'options') between 1 and 3
             from public.season_goals where season_id = 902 and player_id = pg_temp.p(1) and slot = 5), 'compromiso ofrecido');
create temp table ids as select id from public.season_goals where season_id = 902;
set local role authenticated;
select pg_temp.as_user(1);
select ok(not exists (select 1 from jsonb_array_elements(public.my_goals()->'slots') s where s->>'result' is not null),
  'nunca completed antes del cierre');
reset role;
select is((select count(*) from public.season_goals g where g.season_id = 902 and g.id not in (select id from ids)), 0::bigint,
  'segunda llamada: mismas filas');
select is((select count(*) from public.season_goals where season_id = 902 and player_id = pg_temp.p(7)), 0::bigint,
  'alta con P < 3: sin objetivos');

-- 4 compromiso
set local role authenticated;
select pg_temp.as_user(1);
select throws_ok($$select public.goal_commit(4)$$, 'P0001', 'Opción no válida.', 'opción 4 no válida');
select ok(public.goal_commit(1) ? 'key', 'firma en plazo');
select throws_ok($$select public.goal_commit(1)$$, 'P0001', 'Ya has firmado tu compromiso.', 'doble firma');
reset role;
update public.season_goals set assigned_at = now() - interval '8 days' where season_id = 902 and player_id = pg_temp.p(2) and slot = 5;
select throws_ok($$update public.season_goals set params = '{}' where season_id = 902 and player_id = pg_temp.p(1) and slot = 5$$,
  'P0001', 'El objetivo es inmutable.', 'compromiso firmado inmutable');
set local role authenticated;
select pg_temp.as_user(2);
select throws_ok($$select public.goal_commit(1)$$, 'P0001', 'El plazo para elegir tu compromiso ha terminado.', 'fuera de plazo');
select is(public.player_goal_commitment(pg_temp.p(1))->'current'->>'slot', '5', 'otro miembro ve el compromiso firmado');
select ok(not (public.player_goal_commitment(pg_temp.p(1))->'current' ? 'void_reason'), 'sin motivo de anulación');
select is(jsonb_array_length(public.player_goal_commitment(pg_temp.p(1))->'history'), 0, 'sin boletines antes de liquidar');

-- 4b (0179): un tercero ve los objetivos en curso, sin motivo, línea base ni opciones; leer no escribe
select is(jsonb_array_length(public.player_goal_commitment(pg_temp.p(1))->'goals'), 5, 'tercero ve los 4 automáticos y el compromiso');
select ok((select bool_and(s ? 't' and s ? 'state' and s ? 'reward' and not (s ?| array['void_reason', 'baseline', 'options']))
             from jsonb_array_elements(public.player_goal_commitment(pg_temp.p(1))->'goals') s), 'meta y estado, sin motivo ni línea base');
select is(jsonb_array_length(public.player_goal_commitment(pg_temp.p(3))->'goals'), 4, 'las opciones sin firmar no salen');
reset role;
create temp table antes as select (select count(*) from public.season_goals) g, (select count(*) from public.season_goal_settlements) s;
grant select on antes to authenticated;
set local role authenticated;
select lives_ok($$select public.player_goal_commitment(pg_temp.p(7))$$, 'lectura de quien no tiene objetivos');
reset role;
select ok((select g = (select count(*) from public.season_goals) and s = (select count(*) from public.season_goal_settlements) from antes),
  'leer a otro no crea ni liquida');
select ok(not has_function_privilege('anon', 'public.player_goal_commitment(uuid)', 'execute'), 'anon no ve objetivos');
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
select throws_ok($$select public.player_goal_commitment(pg_temp.p(1))$$, '42501', null, 'no miembro: nada');
select pg_temp.as_user(2);

-- 5 liquidación de 901
select is(public.my_goals(901)->'settlement', 'null'::jsonb, 'sin museo certificado: no liquida');
reset role;
insert into public.museum_certifications (season_id) values (901);
set local role authenticated;
select pg_temp.as_user(1);
select is((public.my_goals(901)->'settlement'->>'total')::numeric, 10::numeric, 'p1: +3 +10 -3 (compromiso M fallido)');
reset role;
select is((select total from public.season_goal_settlements where season_id = 901 and player_id = pg_temp.p(2)), 53::numeric,
  'p2: 5/5 = 43 + 10');
select is((select grade from public.season_goal_settlements where season_id = 901 and player_id = pg_temp.p(2)), 'matricula', 'matrícula');
select is((select total from public.season_goal_settlements where season_id = 901 and player_id = pg_temp.p(4)), -2::numeric,
  'p4: +3 y compromiso D fallido -5');
select ok((select bool_and(result = 'void' and reward = 0 and void_reason = 'no_juega') from public.season_goals
            where season_id = 901 and player_id = pg_temp.p(5)), 'no jugó: anulado sin penalización');
select ok((select result = 'void' and reward = 0 and status = 'expired' from public.season_goals
            where season_id = 901 and player_id = pg_temp.p(3) and slot = 5), 'sin firmar: caduca a 0 €');
select is(public.goal_settle(901), 0, 'segunda liquidación: nada');
select is((select max(revision) from public.season_goal_settlements where season_id = 901), 1, 'revisión intacta');
select is((select count(*) from public.goal_extras() g where g.match_id = 'c1020000-0000-0000-0000-000000000005'), 4::bigint,
  'pago colgado del último partido (p1..p4; p5 total 0)');
set local role authenticated;
select throws_ok($$select public.goal_resettle(901)$$, '42501', null, 'resettle solo admin');
select pg_temp.as_user(6);
select is(public.goal_resettle(901), 5, 'admin re-liquida');
reset role;
select is((select array_agg(total order by player_id) from public.season_goal_settlements where season_id = 901),
  array[10, 53, 3, -2, 0]::numeric[], 'resettle idempotente');

-- 6 (0180): vigente ya liquidada: el compromiso firmado sale solo en el boletín; boletín sin objetivos = []
insert into public.season_goal_settlements (season_id, player_id, match_id, total, completed, valid)
select 902, pg_temp.p(n), 'c1020000-0000-0000-0000-000000000013', 0, 0, 0 from unnest(array[1, 7]) n;
set local role authenticated;
select pg_temp.as_user(2);
select is(public.player_goal_commitment(pg_temp.p(1))->'current', 'null'::jsonb, 'liquidada la vigente: sin compromiso en curso');
select ok(jsonb_path_exists(public.player_goal_commitment(pg_temp.p(1)), '$.history[*] ? (@.season_id == 902).goals[*] ? (@.slot == 5)'),
  'el compromiso firmado sigue en el boletín');
select is(public.player_goal_commitment(pg_temp.p(7))->'history'->0->'goals', '[]'::jsonb, 'boletín sin objetivos: lista vacía');
reset role;

select * from finish();
rollback;
