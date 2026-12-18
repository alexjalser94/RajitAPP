begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

-- 0043: un jugador normal solo asiste a goleadores con informe y sin pasar sus goles.
-- p1 admin; p1-p4 juegan M (4-0, año 2005).
insert into auth.users (id, email)
select ('a7000000-0000-0000-0000-00000000000' || n)::uuid, 't7' || n || '@rajitapp.vercel.app'
  from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b7000000-0000-0000-0000-00000000000' || n)::uuid, ('a7000000-0000-0000-0000-00000000000' || n)::uuid,
       't7' || n, 'T7' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('c7000000-0000-0000-0000-000000000001', date '2005-01-01', 'R', true, true, 4, 0, now() - interval '1 day',
        'b7000000-0000-0000-0000-000000000001');
-- 0046: un partido sin terminar mantiene abierta la edición de informes de los jugadores.
insert into public.matches (id, played_on, opponent, voting_closes_at, created_by)
values ('c7000000-0000-0000-0000-0000000000ff', date '2005-12-31', 'Abierta', now(), 'b7000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c7000000-0000-0000-0000-000000000001', ('b7000000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 4) p;

set local role authenticated;
-- p2 asiste a p3, que aún no tiene informe.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b7000000-0000-0000-0000-000000000003","n":1}]')$$,
  'P0001', 'Un compañero aún no ha declarado esos goles. Pídele que rellene su informe primero.', 'goleador sin informe falla');
-- p3 declara 2 goles.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000001', 2, 0, false)$$, 'p3 declara 2 goles');
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b7000000-0000-0000-0000-000000000003","n":3}]')$$,
  'P0001', 'No puedes darle más asistencias de las que goles declaró.', 'n > goles falla');
select lives_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b7000000-0000-0000-0000-000000000003","n":1}]')$$,
  'n <= goles se acepta');
-- p4: 1 + 2 (suma con lo que ya dio p2) > 2.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000001', 0, 0, false, p_assists_to => '[{"scorer":"b7000000-0000-0000-0000-000000000003","n":2}]')$$,
  'P0001', 'No puedes darle más asistencias de las que goles declaró.', 'cuenta las asistencias de otros');
-- Admin: sigue pudiendo asignar asistencias a un goleador sin informe.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c7000000-0000-0000-0000-000000000001', 0, 0, false, 'b7000000-0000-0000-0000-000000000004',
  p_assists_to => '[{"scorer":"b7000000-0000-0000-0000-000000000001","n":1}]')$$, 'admin asiste a goleador sin informe');
reset role;
select is((select n::int from public.match_assists where match_id = 'c7000000-0000-0000-0000-000000000001'
             and assister_id = 'b7000000-0000-0000-0000-000000000004'), 1, 'asistencia del admin guardada');

select * from finish();
rollback;
