begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- 0106: misiones de portero. p1 portero en 2 de sus 3 últimos, p2 nunca, p3 en 1 de 3. g1..g8 en el partido R.
update private.mission_seed set since = '-infinity', gk_since = 'infinity', v2_since = 'infinity'; -- portero apagado: foto «antes»; 0115: v1
insert into auth.users (id, email)
select ('a9610000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'gk' || n || '@rajitapp.vercel.app' from generate_series(1, 11) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b9610000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a9610000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'gk' || n, '@gk' || n, '{MC}'::public.player_position[], 'x/a.png', true, now() - interval '60 days'
  from generate_series(1, 11) n;
-- H1..H3 historial; T objetivo (mañana); R terminado con resultados visibles (2-1).
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c9610000-0000-0000-0000-000000000001', current_date - 30, '20:00', 'H1', true, true, 0, 0, now() - interval '25 days'),
  ('c9610000-0000-0000-0000-000000000002', current_date - 29, '20:00', 'H2', true, true, 0, 0, now() - interval '24 days'),
  ('c9610000-0000-0000-0000-000000000003', current_date - 28, '20:00', 'H3', true, true, 0, 0, now() - interval '23 days'),
  ('c9610000-0000-0000-0000-000000000004', current_date + 1, '20:00', 'T', true, false, 0, 0, now() + interval '5 days'),
  ('c9610000-0000-0000-0000-000000000005', current_date - 3, '20:00', 'R', true, true, 2, 1, now() - interval '1 day');
insert into public.attendance (match_id, player_id, role, goalkeeper)
select ('c9610000-0000-0000-0000-00000000000' || h)::uuid, ('b9610000-0000-0000-0000-0000000000' || lpad(p::text, 2, '0'))::uuid, 'played',
       (p = 1 and h in (1, 2)) or (p = 3 and h = 3)
  from generate_series(1, 3) h, generate_series(1, 3) p;
insert into public.attendance (match_id, player_id, role, goalkeeper)
select 'c9610000-0000-0000-0000-000000000005', ('b9610000-0000-0000-0000-0000000000' || lpad(g::text, 2, '0'))::uuid, 'played', g <> 9
  from generate_series(4, 11) g;

create temp table snap as
select p, (select x::text from public.mission_pick('c9610000-0000-0000-0000-000000000004',
           ('b9610000-0000-0000-0000-00000000000' || p)::uuid, 'player') x) k from generate_series(1, 3) p;

-- Sal forzada: gk_share = 1 solo en esta transacción.
do $$ begin
  execute format('create or replace function public.mission_params() returns jsonb language sql immutable set search_path = '''' as %L',
                 'select ' || quote_literal((public.mission_params() || '{"gk_share":1}')::text) || '::jsonb');
end $$;

select ok((select c.role from public.mission_pick('c9610000-0000-0000-0000-000000000004', 'b9610000-0000-0000-0000-000000000001', 'player') p
             join public.mission_catalog() c on c.key = p.mission_key) <> 'goalkeeper',
  'partido anterior a gk_since: sin catálogo de portero');
update private.mission_seed set gk_since = '-infinity';
select is((select c.role from public.mission_pick('c9610000-0000-0000-0000-000000000004', 'b9610000-0000-0000-0000-000000000001', 'player') p
             join public.mission_catalog() c on c.key = p.mission_key), 'goalkeeper', 'portero elegible: misión de portero');
select results_eq($$select p, (select x::text from public.mission_pick('c9610000-0000-0000-0000-000000000004',
                      ('b9610000-0000-0000-0000-00000000000' || p)::uuid, 'player') x) k from generate_series(2, 3) p order by 1$$,
  $$select p, k from snap where p in (2, 3) order by 1$$, 'no portero (o 1 de 3): misma misión que antes');
select is((select count(*) from public.mission_catalog() where role = 'goalkeeper'), 9::bigint, '9 misiones de portero');

-- Resultados en R. g4..g11 con nota; g9 no fue portero.
insert into public.ballots (match_id, voter_id)
select 'c9610000-0000-0000-0000-000000000005', ('b9610000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid from generate_series(4, 6) n;
insert into public.ratings (match_id, target_id, kind, score)
select 'c9610000-0000-0000-0000-000000000005', ('b9610000-0000-0000-0000-0000000000' || lpad(g::text, 2, '0'))::uuid, 'player', 6
  from generate_series(4, 11) g, generate_series(1, 3);
insert into public.match_reports (match_id, player_id, goals, assists, goals_conceded, pen_saved) values
  ('c9610000-0000-0000-0000-000000000005', 'b9610000-0000-0000-0000-000000000005', 0, 0, 1, 0),
  ('c9610000-0000-0000-0000-000000000005', 'b9610000-0000-0000-0000-000000000006', 0, 0, 1, 0),
  ('c9610000-0000-0000-0000-000000000005', 'b9610000-0000-0000-0000-000000000007', 1, 0, 0, 0),
  ('c9610000-0000-0000-0000-000000000005', 'b9610000-0000-0000-0000-000000000009', 0, 1, 0, 0);
insert into public.mission_assignments (id, match_id, player_id, role, mission_key, difficulty, reward, xp, settled_status, settled_at)
select ('d9610000-0000-0000-0000-0000000000' || lpad(g::text, 2, '0'))::uuid, 'c9610000-0000-0000-0000-000000000005',
       ('b9610000-0000-0000-0000-0000000000' || lpad(g::text, 2, '0'))::uuid, 'player', k, 'dificil', 5, 50, s, case when s is not null then now() end
  from (values (4, 'guantes_nuevos', null), (5, 'aqui_no_pasa', null), (6, 'especialista', null), (7, 'chilavert', null),
               (8, 'cerrado_vacaciones', null), (9, 'neuer_barrio', null), (10, 'neuer_barrio', null),
               (11, 'santo_subito', 'completed')) v(g, k, s);
select set_config('request.jwt.claims', '{"sub":"a9610000-0000-0000-0000-000000000004","role":"authenticated"}', true);
create temp table res as
select right(assignment_id::text, 2)::int g, state from public.mission_results('c9610000-0000-0000-0000-000000000005');
select is((select state from res where g = 4), 'completed', 'guantes_nuevos: sin Manos de mantequilla');
select is((select state from res where g = 5), 'completed', 'aqui_no_pasa: encaja 1');
select is((select state from res where g = 6), 'failed', 'especialista: no para penaltis');
select is((select state from res where g = 7), 'completed', 'chilavert: marca');
select is((select state from res where g = 8), 'failed', 'cerrado_vacaciones: el equipo encaja');
select is((select state from res where g = 9), 'void', 'no fue portero ese día: anulada');
select is((select state from res where g = 10), 'pending', 'sin informe antes del plazo: pendiente');
select is((select state from res where g = 11), 'completed', 'fijada: no se recalcula');

select * from finish();
rollback;
