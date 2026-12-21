begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

-- 0046: cierre de informes al acabar la temporada. Año 2009 aislado; p1 admin, p2 jugador.
-- M1 (2009-01-01) terminado; M2 (2009-02-01) sin terminar. M3 reciente (hace 3 días).
insert into auth.users (id, email)
select ('a9000000-0000-0000-0000-00000000000' || n)::uuid, 't9' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b9000000-0000-0000-0000-00000000000' || n)::uuid, ('a9000000-0000-0000-0000-00000000000' || n)::uuid,
       't9' || n, 'T9' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 2) n;
-- 0076: la temporada es el calendario entero; se aísla quitando los partidos de la semilla (rollback).
delete from public.matches;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('c9000000-0000-0000-0000-000000000001', date '2009-01-01', 'R1', true, true, 2, 0, now() - interval '1 day', 'b9000000-0000-0000-0000-000000000001'),
       ('c9000000-0000-0000-0000-000000000002', date '2009-02-01', 'R2', true, false, 0, 0, now() - interval '1 day', 'b9000000-0000-0000-0000-000000000001'),
       ('c9000000-0000-0000-0000-000000000003', current_date - 3, 'R3', true, true, 2, 0, now() - interval '1 hour', 'b9000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select m, ('b9000000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from unnest(array['c9000000-0000-0000-0000-000000000001', 'c9000000-0000-0000-0000-000000000003']::uuid[]) m,
       generate_series(1, 2) p;

select ok(not has_function_privilege('authenticated', 'public.report_edit_closed(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.report_edit_closed(uuid)', 'execute'),
          'report_edit_closed es interna');
select ok(has_function_privilege('authenticated', 'public.report_edit_open(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.report_edit_open(uuid)', 'execute'),
          'report_edit_open solo para authenticated');

select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000001', 1, 0, false)$$,
  'temporada con un partido sin terminar: el jugador edita');
select ok(public.report_edit_open('c9000000-0000-0000-0000-000000000001'), 'abierta con un partido sin terminar');
select lives_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000003', 1, 0, false)$$,
  'último partido hace menos de 14 días: el jugador edita');
reset role;

update public.matches set finished = true where id = 'c9000000-0000-0000-0000-000000000002';
select ok(not public.report_edit_closed('c9000000-0000-0000-0000-000000000001'), 'último partido de la temporada reciente: abierta aunque el suyo sea antiguo');
select ok(not public.report_edit_closed('c9000000-0000-0000-0000-000000000003'), 'último partido reciente: abierta');
update public.matches set played_on = current_date - 20 where id = 'c9000000-0000-0000-0000-000000000003';
select ok(public.report_edit_closed('c9000000-0000-0000-0000-000000000001'), 'todos terminados y >= 14 días desde el último de la temporada: cerrada');
select ok(public.report_edit_closed('c9000000-0000-0000-0000-000000000003'), 'cierre único para toda la temporada');

set local role authenticated;
select throws_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000001', 2, 0, false)$$,
  'P0001', 'La temporada ha terminado: ya no se pueden editar los informes. Pide a un administrador que lo corrija.',
  'temporada cerrada: el jugador no edita');
select ok(not public.report_edit_open('c9000000-0000-0000-0000-000000000001'), 'report_edit_open false para el jugador');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c9000000-0000-0000-0000-000000000001', 2, 0, false, 'b9000000-0000-0000-0000-000000000002')$$,
  'temporada cerrada: el admin edita');
select ok(public.report_edit_open('c9000000-0000-0000-0000-000000000001'), 'report_edit_open true para el admin');
reset role;

select * from finish();
rollback;
