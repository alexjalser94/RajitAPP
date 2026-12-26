begin;
create extension if not exists pgtap schema extensions;
select plan(33);

-- 0091 Estado de forma. p1 juega M1..M7 (7 sin k: solo 2 notas); p2 solo M1-M2 (oxidado, 5 ausencias); p3 en el banquillo (sin filas).
insert into auth.users (id, email)
select ('a9100000-0000-0000-0000-00000000000' || n)::uuid, 'fo' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9100000-0000-0000-0000-00000000000' || n)::uuid, ('a9100000-0000-0000-0000-00000000000' || n)::uuid,
       'fo' || n, 'FO' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;
-- 7 partidos terminados y cerrados (M1 el más antiguo)
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c9100000-0000-0000-0000-00000000000' || i)::uuid, i, current_date - (40 - i), '00:00', 'Forma' || i, true, true, 1, 0,
       now() - interval '1 minute', 'b9100000-0000-0000-0000-000000000001'
  from generate_series(1, 7) i;
insert into public.attendance (match_id, player_id, role)
select ('c9100000-0000-0000-0000-00000000000' || i)::uuid, ('b9100000-0000-0000-0000-00000000000' || p)::uuid,
       (case when p = 3 then 'injured_bench' else 'played' end)::public.attendance_role
  from generate_series(1, 7) i, generate_series(1, 3) p where p = 1 or p = 3 or i <= 2;
-- recibos: p4, p5, p6 votan todos los partidos
insert into public.ballots (match_id, voter_id)
select ('c9100000-0000-0000-0000-00000000000' || i)::uuid, ('b9100000-0000-0000-0000-00000000000' || v)::uuid
  from generate_series(1, 7) i, generate_series(4, 6) v;
-- notas de p1: M1-3 = 6, M4 = 10 (MVP, 3 chapas positivas de cada uno), M5 = -2 (ÑVP, 3 negativas), M6 = 6, M7 solo 2 notas
insert into public.ratings (match_id, target_id, kind, score, badges)
select ('c9100000-0000-0000-0000-00000000000' || i)::uuid, 'b9100000-0000-0000-0000-000000000001', 'player',
       case i when 4 then 10 when 5 then -2 else 6 end,
       case i when 4 then '{mago,muro,pulmon}'::text[] when 5 then '{escopeta,coladero}'::text[] else '{}'::text[] end
  from generate_series(1, 7) i, generate_series(4, 6) v where i < 7 or v < 6;
-- p2: M1 y M2 con nota 6; p3 (banquillo) con notas que NO deben contar
insert into public.ratings (match_id, target_id, kind, score)
select ('c9100000-0000-0000-0000-00000000000' || i)::uuid, ('b9100000-0000-0000-0000-00000000000' || t)::uuid, 'player', 9
  from generate_series(1, 2) i, generate_series(4, 6) v, (values (2), (3)) x(t);
insert into public.award_votes (match_id, award, target_id)
values ('c9100000-0000-0000-0000-000000000004', 'mvp', 'b9100000-0000-0000-0000-000000000001'),
       ('c9100000-0000-0000-0000-000000000005', 'vaya_dia', 'b9100000-0000-0000-0000-000000000001');

select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-000000000004","role":"authenticated"}', true);
create temp table pr as select * from public.perf_rows();
create temp table pf as select * from public.player_form(null);

-- Fórmula N/P/C/R
select is((select round(n_pct, 3) from pr where player_id = 'b9100000-0000-0000-0000-000000000001' and ord = 1), 66.667, 'N = 100(6+2)/12');
select is((select p_score from pr where player_id = 'b9100000-0000-0000-0000-000000000001' and ord = 1), 50::numeric, 'P ninguno = 50');
select is((select c_score from pr where player_id = 'b9100000-0000-0000-0000-000000000001' and ord = 1), 50::numeric, 'C sin chapas = 50');
select is((select round(r, 3) from pr where player_id = 'b9100000-0000-0000-0000-000000000001' and ord = 1), 63.333, 'R = .8N + .15P + .05C');
select is((select r from pr where player_id = 'b9100000-0000-0000-0000-000000000001' and ord = 4), 100::numeric, 'MVP, 10 y chapas: R = 100');
select is((select round(r, 3) from pr where player_id = 'b9100000-0000-0000-0000-000000000001' and ord = 5), 0.833, 'ÑVP, -2 y chapas negativas: R = 0,05C');
select is((select count(*)::int from pr where player_id = 'b9100000-0000-0000-0000-000000000001'), 6, 'M7 sin k = 3 no genera fila');
select ok(not exists (select 1 from pr where player_id = 'b9100000-0000-0000-0000-000000000003'), 'banquillo no genera fila');

-- Reponderación y mínimo
select is((select f from public.form_history('b9100000-0000-0000-0000-000000000001') where jornada = 2), 63, '2 partidos: índice provisional');
select is((select f from public.form_history('b9100000-0000-0000-0000-000000000001') where jornada = 3), 63, '3 partidos: pesos renormalizados');
select is((select f from public.form_history('b9100000-0000-0000-0000-000000000001') where jornada = 4), 77, '4 partidos: pesos / 0,92');
select is((select f from public.form_history('b9100000-0000-0000-0000-000000000001') where jornada = 5), 51, '5 partidos: 35/25/20/12/8');
select is((select round(f, 2) from public.form_series() where player_id = 'b9100000-0000-0000-0000-000000000001' and ord = 6), 55.04, 'F consolidada con 6 partidos (ventana de 5)');
select is((select form from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), 55, 'índice publicado redondeado');
select is((select n from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), 6, 'n = partidos jugados con k');
select is((select trend from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), -8, 'tendencia: F actual - F de hace 3 partidos propios (55 - 63)');
select is((select form || '/' || base || '/' || penalty || '/' || misses || '/' || provisional from pf where player_id = 'b9100000-0000-0000-0000-000000000002'), '70/83/13/5/true', 'p2: forma = base - rodaje, provisional');
select is((select max(f) from public.form_series() where player_id = 'b9100000-0000-0000-0000-000000000002'), null, '< 5 partidos: sin F consolidada');
select is((select provisional from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), false, '5 o más partidos: consolidado');
select is((select trend from pf where player_id = 'b9100000-0000-0000-0000-000000000002'), null, '< 4 partidos: sin tendencia');
select is((select last_scores from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), '{6,-2,10,6,6}'::numeric[], 'últimas notas, la más reciente primero');
select is((select recent from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), 5.2, 'media reciente');
select is((select habitual from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), null, 'habitual exige 5 partidos anteriores');

-- Oxidado y ausencias
select ok((select rusty from pf where player_id = 'b9100000-0000-0000-0000-000000000002'), 'oxidado: 4 partidos del equipo sin jugar');
select ok(not (select rusty from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), 'quien juega no está oxidado');
select ok(not (select rusty from pf where player_id = 'b9100000-0000-0000-0000-000000000003'), 'sin partidos jugados no hay oxidado');

-- Rachas
select is((select (streaks->>'ge6')::int from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), 1, 'racha nota >= 6');
select is((select (streaks->>'improving')::int from pf where player_id = 'b9100000-0000-0000-0000-000000000001'), 1, 'racha de mejora estricta');
select is(public.form_run('{t,t,f,t}'::boolean[]), 2, 'form_run cuenta desde el más reciente');

-- Permisos
select ok(not has_function_privilege('authenticated', 'public.perf_rows()', 'execute'), 'perf_rows interna (authenticated)');
select ok(not has_function_privilege('anon', 'public.form_series()', 'execute'), 'form_series interna (anon)');
select ok(has_function_privilege('authenticated', 'public.player_form(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.player_form(uuid)', 'execute'), 'player_form: solo authenticated');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9100000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select is((select count(*)::int from public.player_form(null)), 0, 'no miembro: sin filas');

select * from finish();
rollback;
