begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

-- 0055: asistencias pendientes. p1 admin; p1-p4 juegan M (4-0).
insert into auth.users (id, email)
select ('ae550000-0000-0000-0000-00000000000' || n)::uuid, 'ap' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('be550000-0000-0000-0000-00000000000' || n)::uuid, ('ae550000-0000-0000-0000-00000000000' || n)::uuid,
       'ap' || n, 'AP' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1 from generate_series(1, 4) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('ce550000-0000-0000-0000-000000000001', current_date, 'R', true, true, 4, 0, now() - interval '1 day',
        'be550000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'ce550000-0000-0000-0000-000000000001', ('be550000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 4) n;

create function pg_temp.cnt(a int) returns int language sql as $$
  select coalesce(sum(counted), 0)::int from public.match_assists
   where match_id = 'ce550000-0000-0000-0000-000000000001' and assister_id = ('be550000-0000-0000-0000-00000000000' || a)::uuid $$;
create function pg_temp.rep(a int) returns int language sql as $$
  select assists from public.match_reports
   where match_id = 'ce550000-0000-0000-0000-000000000001' and player_id = ('be550000-0000-0000-0000-00000000000' || a)::uuid $$;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000001', 0, 0, false,
  p_assists_to => '[{"scorer":"be550000-0000-0000-0000-000000000003","n":2}]')$$, 'asistencia a goleador sin informe se guarda');
select is(pg_temp.cnt(2), 0, 'sin informe del goleador no cuenta');
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000001', 0, 0, false,
  p_assists_to => '[{"scorer":"be550000-0000-0000-0000-000000000003","n":1}]')$$, 'segundo asistente también se guarda');
-- p3: 3 goles, pero 1 de penalti y 1 de falta -> 1 normal.
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000001', 3, 0, false,
  p_pen_scored => 1, p_fk_goals => 1)$$, 'p3 declara 1 normal + penalti + falta');
reset role;
select is(array[pg_temp.cnt(2), pg_temp.cnt(4), pg_temp.rep(2), pg_temp.rep(4)], array[1, 0, 1, 0],
  'solo goles normales habilitan; el cupo va por assister_id (p2 antes que p4)');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000001', 3, 0, false)$$, 'p3 pasa a 3 normales');
reset role;
select is(array[pg_temp.cnt(2), pg_temp.cnt(4), pg_temp.rep(2), pg_temp.rep(4)], array[2, 1, 2, 1],
  'al subir goles se habilitan las pendientes');
-- El admin puede igualmente asignar asistencias pendientes.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000001', 0, 0, false,
  'be550000-0000-0000-0000-000000000004', p_assists_to => '[{"scorer":"be550000-0000-0000-0000-000000000002","n":1}]')$$,
  'admin asigna a un goleador sin informe');
reset role;
select is((select t.ok from public.trophy_status('be550000-0000-0000-0000-000000000004',
            extract(year from current_date)::int) t where t.key = 'metela_tu') is not true, true,
  'trofeos usan lo efectivo (sin 10 asistencias)');

-- Partido 1-0: la reclamación pendiente de p2 (a p4, sin goles) no bloquea la asistencia real de p4 a p3.
reset role;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('ce550000-0000-0000-0000-000000000002', current_date, 'S', true, true, 1, 0, now() - interval '1 day',
        'be550000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'ce550000-0000-0000-0000-000000000002', ('be550000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 4) n;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000002', 0, 0, false,
  p_assists_to => '[{"scorer":"be550000-0000-0000-0000-000000000004","n":1}]')$$, '1-0: p2 reclama asistencia a p4 (pendiente)');
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000002', 0, 0, false,
  p_assists_to => '[{"scorer":"be550000-0000-0000-0000-000000000003","n":1}]')$$, 'la pendiente ajena no bloquea la asistencia real');
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000002', 0, 0, false,
  'be550000-0000-0000-0000-000000000001', p_assists_to => '[{"scorer":"be550000-0000-0000-0000-000000000003","n":1}]')$$,
  'segundo asistente (p1) al mismo goleador');
select set_config('request.jwt.claims', '{"sub":"ae550000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ce550000-0000-0000-0000-000000000002', 1, 0, false)$$, 'p3 declara su gol');
reset role;
select is((select array_agg(counted::int order by assister_id, scorer_id) from public.match_assists
            where match_id = 'ce550000-0000-0000-0000-000000000002'), array[1, 0, 0],
  'reparto determinista: cuenta solo una (p1 por assister_id), p4 y la de p2 quedan pendientes');

select * from finish();
rollback;
