begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

insert into auth.users (id, email)
select ('aa000000-0000-0000-0000-00000000000' || n)::uuid, 'goaltest' || n || '@rajitapp.vercel.app'
  from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('ba000000-0000-0000-0000-00000000000' || n)::uuid, ('aa000000-0000-0000-0000-00000000000' || n)::uuid,
       'goaltest' || n, 'Goal test ' || n, '{MC}', 'x/goal.png', true, n = 1
  from generate_series(1, 3) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('ca000000-0000-0000-0000-000000000001', current_date - 1, 'Rival', true, true, 6, 2,
        now() - interval '1 hour', 'ba000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'ca000000-0000-0000-0000-000000000001', id, 'played'
  from public.players where username in ('goaltest1', 'goaltest2', 'goaltest3');

select ok(not has_function_privilege('anon', 'public.review_bicycle_goals(uuid, uuid, int, boolean)', 'execute'),
  'anon no revisa chilenas');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aa000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('ca000000-0000-0000-0000-000000000001', 99, 0, false,
  p_normal_goals => 2, p_pen_scored => 1, p_fk_goals => 1, p_bicycle_goals => 1, p_bicycle_revision => 0)$$,
  'el servidor guarda el informe propio y calcula el total desde los tipos');
select is((select array[goals, normal_goals, pen_scored, fk_goals, bicycle_goals, bicycle_pending]::int[]
  from public.match_reports where match_id = 'ca000000-0000-0000-0000-000000000001'),
  array[5, 2, 1, 1, 0, 1], 'la chilena pendiente suma gol y el total enviado se ignora');
select ok((select unlocked_at is null from public.my_trophies(extract(year from current_date - 1)::int) where key = 'puskas'),
  'Puskás no se consigue con una chilena pendiente');
select throws_ok($$select public.review_bicycle_goals('ca000000-0000-0000-0000-000000000001',
  'ba000000-0000-0000-0000-000000000002', 1, true)$$, '42501', 'sin permiso', 'el dueño del informe no aprueba su chilena');

select set_config('request.jwt.claims', '{"sub":"aa000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('ca000000-0000-0000-0000-000000000001', null, 0, false,
  p_player => 'ba000000-0000-0000-0000-000000000002', p_normal_goals => 0, p_bicycle_revision => 1)$$,
  '42501', 'sin permiso', 'otro miembro no edita el informe');
select throws_ok($$select public.set_match_report('ca000000-0000-0000-0000-000000000001', null, 0, false,
  p_normal_goals => 2, p_bicycle_revision => 0)$$,
  'P0001', 'Los goles de los jugadores superan el marcador (6).', 'las chilenas pendientes cuentan para el límite de equipo');
select lives_ok($$select public.set_match_report('ca000000-0000-0000-0000-000000000001', null, 0, false,
  p_normal_goals => 0, p_bicycle_revision => 0,
  p_assists_to => '[{"scorer":"ba000000-0000-0000-0000-000000000002","n":5}]')$$, 'las asistencias pueden cubrir los cinco goles');

select set_config('request.jwt.claims', '{"sub":"aa000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.review_bicycle_goals('ca000000-0000-0000-0000-000000000001',
  'ba000000-0000-0000-0000-000000000002', 1, true)$$, 'un admin aprueba la chilena de otro jugador');
select is((select array[goals, normal_goals, bicycle_goals, bicycle_pending]::int[]
  from public.match_reports where match_id = 'ca000000-0000-0000-0000-000000000001'
  and player_id = 'ba000000-0000-0000-0000-000000000002'),
  array[5, 2, 1, 0], 'la aprobación clasifica el gol y conserva el total');
select throws_ok($$select public.review_bicycle_goals('ca000000-0000-0000-0000-000000000001',
  'ba000000-0000-0000-0000-000000000002', 1, false)$$,
  'P0001', 'La solicitud de chilena ha cambiado. Recarga el partido.', 'el admin no puede repetir una revisión antigua');

select set_config('request.jwt.claims', '{"sub":"aa000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select ok((select unlocked_at is not null from public.my_trophies(extract(year from current_date - 1)::int) where key = 'puskas'),
  'Puskás se concede al confirmar el tipo de gol');
select throws_ok($$select public.set_match_report('ca000000-0000-0000-0000-000000000001', null, 0, false,
  p_normal_goals => 2, p_pen_scored => 1, p_fk_goals => 1, p_bicycle_goals => 1, p_bicycle_revision => 1)$$,
  'P0001', 'La solicitud de chilena ha cambiado. Recarga el partido.', 'un formulario antiguo no sobrescribe la revisión');
select lives_ok($$select public.set_match_report('ca000000-0000-0000-0000-000000000001', null, 1, false,
  p_normal_goals => 2, p_pen_scored => 1, p_fk_goals => 1, p_bicycle_goals => 1, p_bicycle_revision => 2)$$,
  'cambiar solo una tarjeta preserva la aprobación y la revisión');
select lives_ok($$select public.set_match_report('ca000000-0000-0000-0000-000000000001', null, 1, false,
  p_normal_goals => 1, p_pen_scored => 1, p_fk_goals => 1, p_bicycle_goals => 2, p_bicycle_revision => 2)$$,
  'se puede solicitar otra chilena tras haber aprobado una');
select is((select array[goals, bicycle_goals, bicycle_pending, bicycle_revision]::int[]
  from public.match_reports where match_id = 'ca000000-0000-0000-0000-000000000001'
  and player_id = 'ba000000-0000-0000-0000-000000000002'),
  array[5, 1, 1, 3], 'la chilena adicional necesita revisión y la anterior sigue aprobada');

select set_config('request.jwt.claims', '{"sub":"aa000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.review_bicycle_goals('ca000000-0000-0000-0000-000000000001',
  'ba000000-0000-0000-0000-000000000002', 3, false)$$, 'el admin puede reclasificar la chilena pendiente como gol normal');
select is((select array[goals, normal_goals, bicycle_goals, bicycle_pending]::int[]
  from public.match_reports where match_id = 'ca000000-0000-0000-0000-000000000001'
  and player_id = 'ba000000-0000-0000-0000-000000000002'),
  array[5, 2, 1, 0], 'el rechazo conserva cinco goles y la chilena aprobada');
select is((select sum(n)::int from public.match_assists where match_id = 'ca000000-0000-0000-0000-000000000001'),
  5, 'la reclasificación conserva las asistencias');

select * from finish();
rollback;
