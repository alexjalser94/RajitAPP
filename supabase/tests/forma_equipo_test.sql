begin;
create extension if not exists pgtap schema extensions;
select plan(25);

-- 0108 Forma del equipo y noticias de récords/forma. p4-p6 votan (recibos); p7 sin ficha (no miembro).
insert into auth.users (id, email)
select ('a9108000-0000-0000-0000-00000000000' || n)::uuid, 'fe' || n || '@rajitapp.vercel.app' from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9108000-0000-0000-0000-00000000000' || n)::uuid, ('a9108000-0000-0000-0000-00000000000' || n)::uuid,
       'fe' || n, 'FE' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;

-- M1 3-0, M2 1-1, M3 0-2, M4 2-1, M5 cancelado 0-9, M6 5-0 sin recibos (no visible).
create temp table sc (i int, gf int, ga int);
insert into sc values (1, 3, 0), (2, 1, 1), (3, 0, 2), (4, 2, 1), (5, 0, 9), (6, 5, 0);
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against,
                            voting_closes_at, created_by)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, i, current_date - (40 - i), '00:00', 'Eq' || i, true, i <> 5, false,
       gf, ga, now() - interval '1 minute', 'b9108000-0000-0000-0000-000000000001'
  from sc;
-- p1 juega M1; p2 y p3 juegan M2-M4 (sus notas llegan después, para la prensa).
insert into public.attendance (match_id, player_id, role)
values ('c9108000-0000-0000-0000-000000000001', 'b9108000-0000-0000-0000-000000000001', 'played');
insert into public.attendance (match_id, player_id, role)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, ('b9108000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(2, 4) i, generate_series(2, 3) p;
insert into public.ballots (match_id, voter_id)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, ('b9108000-0000-0000-0000-00000000000' || v)::uuid
  from generate_series(1, 5) i, generate_series(4, 6) v;
set local session_replication_role = replica; -- M5 con recibos y cancelado: solo lo excluye «cancelado»
update public.matches set cancelled = true where jornada = 5;
set local session_replication_role = origin;
-- Nota colectiva solo en M1: p1 saca 6 (k = 3) -> 66,67.
insert into public.ratings (match_id, target_id, kind, score)
select 'c9108000-0000-0000-0000-000000000001', 'b9108000-0000-0000-0000-000000000001', 'player', 6 from generate_series(1, 3);

select set_config('request.jwt.claims', '{"sub":"a9108000-0000-0000-0000-000000000004","role":"authenticated"}', true);

-- R1 = 50 + .2*80 + .3*66,67 = 86; R2 = 25 + 10 + .3*50 (sin nota: neutral) = 50; F = (.35 R2 + .25 R1)/.6 = 65
update public.matches set published = false where jornada in (3, 4);
select is((public.team_form()->>'form')::int, 65, 'forma desde el primer partido');
select is((select array_agg(l->>'incomplete') from jsonb_array_elements(public.team_form()->'last') l), '{true,false}', 'sin nota colectiva: incompleto');
select is((public.team_form()->>'n')::int, 2, 'n = 2');
update public.matches set published = true where jornada = 3;
-- R3 = 0 + 6 + 15 = 21; F = (.35 R3 + .25 R2 + .2 R1)/.8 = 46,3
select is((public.team_form()->>'form')::int, 46, 'F con 3 partidos');
select is((public.team_form()->>'band')::int, 40, 'banda 40-49');
update public.matches set published = true where jornada = 4;
create temp table tf as select public.team_form() j;
select is((select (j->>'form')::int from tf), 57, 'F con 4 partidos = 57,09 -> 57');
select is((select (j->>'band')::int from tf), 50, 'banda 50-59');
select is((select (j->>'n')::int from tf), 4, 'cancelado y sin results_visible fuera');
select is((select (j->>'trend')::int from tf), -29, 'tendencia contra la F de hace 3 partidos (57 - 86)');
select is((select j->'last'->0->>'res' from tf), 'V', 'último resultado primero');
select is((select jsonb_array_length(j->'last') from tf), 4, 'últimos partidos');
select is((select j->'streaks'->'unbeaten' from tf), '{"current":1,"best":2}'::jsonb, 'racha sin perder');
select is((select j->'streaks'->'winless' from tf), '{"current":0,"best":2}'::jsonb, 'racha sin ganar');
select is((select j->'streaks'->'scoring' from tf), '{"current":1,"best":2}'::jsonb, 'racha marcando');
select is((select j->'streaks'->'clean' from tf), '{"current":0,"best":1}'::jsonb, 'portería a cero');
select is((select j->'streaks'->'win' from tf), '{"current":1,"best":1}'::jsonb, 'racha de victorias');

-- Prensa: récords con línea base
reset role;
update public.records_cache set j = '[{"key":"goles_partido","dir":"max","value":3,"times_broken":1,
  "holders":[{"player_id":"b9108000-0000-0000-0000-000000000001","match_id":"c9108000-0000-0000-0000-000000000001"}]},
  {"key":"goles_total","dir":"max","value":9,"times_broken":null,"holders":[{"player_id":"b9108000-0000-0000-0000-000000000001"}]}]'
 where id = 1;
update public.press_state set record_base = '{"goles_partido":3}', forma_base = now(), forma_check = '-infinity' where id;
select public.press_records_forma();
select is((select count(*)::int from public.news where kind in ('record', 'forma')), 0, 'línea base: sin noticias');
update public.records_cache set j = jsonb_set(j, '{0,value}', '4') where id = 1;
select public.press_records_forma();
select is((select count(*)::int from public.news where event_key = 'record:goles_partido:4' and kind = 'record'
             and player_ids = '{b9108000-0000-0000-0000-000000000001}'), 1, 'récord batido: noticia');
select is((select record_base->>'goles_partido' from public.press_state), '4', 'la línea base sube');
select ok(not exists (select 1 from public.news where event_key like 'record:goles_total%'), 'acumulados sin noticia');

-- Forma: p2 juega 5 partidos con 10 (R = 90) -> cruza 85; p3 con -2 y ÑVP (R = 2,5) -> cruza 15. Con M2-M4 no basta: la
-- noticia exige F consolidada (5 partidos), así que se añaden dos anteriores (M7 y M8).
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, i, current_date - (60 - i), '00:00', 'Eq' || i, true, true, 1, 0,
       now() - interval '1 minute', 'b9108000-0000-0000-0000-000000000001' from generate_series(7, 8) i;
insert into public.attendance (match_id, player_id, role)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, ('b9108000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(7, 8) i, generate_series(2, 3) p;
insert into public.ballots (match_id, voter_id)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, ('b9108000-0000-0000-0000-00000000000' || v)::uuid
  from generate_series(7, 8) i, generate_series(4, 6) v;
insert into public.ratings (match_id, target_id, kind, score)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, ('b9108000-0000-0000-0000-00000000000' || p)::uuid, 'player',
       case p when 2 then 10 else -2 end
  from unnest('{2,3,4,7,8}'::int[]) i, generate_series(2, 3) p, generate_series(1, 3);
insert into public.award_votes (match_id, award, target_id)
select ('c9108000-0000-0000-0000-00000000000' || i)::uuid, 'vaya_dia', 'b9108000-0000-0000-0000-000000000003'
  from unnest('{2,3,4,7,8}'::int[]) i;
select public.press_records_forma();
select is((select count(*)::int from public.news where kind = 'forma'), 0, 'forma: partidos anteriores a la línea base, sin noticias');
update public.press_state set forma_base = '-infinity', forma_check = '-infinity' where id;
select public.press_records_forma();
select is((select params->>'type' from public.news where kind = 'forma' and player_ids = '{b9108000-0000-0000-0000-000000000002}'),
          'on_fire', 'cruza 85: noticia');
select is((select params->>'type' from public.news where kind = 'forma' and player_ids = '{b9108000-0000-0000-0000-000000000003}'),
          'hundido', 'cruza 15: noticia');

-- Permisos
select set_config('request.jwt.claims', '{"sub":"a9108000-0000-0000-0000-000000000007","role":"authenticated"}', true);
set local role authenticated;
select throws_ok('select public.team_form()', '42501', null, 'no miembro: 42501');
reset role;
select ok(not has_function_privilege('authenticated', 'public.press_records_forma()', 'execute')
          and not has_function_privilege('authenticated', 'public.team_form_params()', 'execute'), 'internas sin grant');

select * from finish();
rollback;
