begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

-- 0068: informe con la votación abierta y cierre automático (0072: solo votos).
-- p1 admin; p1, p2 juegan; p3 lesionado en el banquillo (vota, sin informe).
insert into auth.users (id, email)
select ('a6800000-0000-0000-0000-00000000000' || n)::uuid, 'te' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b6800000-0000-0000-0000-00000000000' || n)::uuid, ('a6800000-0000-0000-0000-00000000000' || n)::uuid,
       'te' || n, 'TE' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, now() - interval '30 days'
  from generate_series(1, 3) n;
insert into public.matches (id, played_on, kickoff, opponent, published, goals_for, voting_closes_at, created_by) values
  ('c6800000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Cierre', true, 1, now() + interval '1 day', 'b6800000-0000-0000-0000-000000000001'),
  ('c6800000-0000-0000-0000-000000000002', current_date - 1, '00:00', 'SinAlineacion', true, 0, now() + interval '1 day', 'b6800000-0000-0000-0000-000000000001'),
  ('c6800000-0000-0000-0000-000000000003', current_date + 5, '20:00', 'Futuro', true, 0, now() + interval '9 day', 'b6800000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c6800000-0000-0000-0000-000000000001', 'b6800000-0000-0000-0000-000000000001', 'played'),
  ('c6800000-0000-0000-0000-000000000001', 'b6800000-0000-0000-0000-000000000002', 'played'),
  ('c6800000-0000-0000-0000-000000000001', 'b6800000-0000-0000-0000-000000000003', 'injured_bench'),
  ('c6800000-0000-0000-0000-000000000003', 'b6800000-0000-0000-0000-000000000002', 'played');

select ok(not has_function_privilege('authenticated', 'public.close_match_if_complete(uuid)', 'execute'), 'cierre interno sin grant');

create temp table pap (n int primary key, r jsonb, a jsonb);
insert into pap select v, (select jsonb_agg(jsonb_build_object('target_id', 'b6800000-0000-0000-0000-00000000000' || t, 'kind', 'player', 'score', 6))
                             from generate_series(1, 2) t where t <> v),
  (select jsonb_build_object('mvp', x, 'dandy', x, 'vaya_dia', x) from (select 'b6800000-0000-0000-0000-00000000000' || case when v = 1 then 2 else 1 end x) y)
  from generate_series(1, 3) v;
grant select on pap to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6800000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c6800000-0000-0000-0000-000000000003', 0, 0, false)$$,
  'P0001', 'partido no disponible', 'informe antes de abrir la votación: no');
select lives_ok($$select public.set_match_report('c6800000-0000-0000-0000-000000000001', 1, 0, false)$$, 'informe con votación abierta sin terminar');
select lives_ok($$select public.submit_ballot('c6800000-0000-0000-0000-000000000001', (select r from pap where n = 2), (select a from pap where n = 2))$$, 'vota p2');
select set_config('request.jwt.claims', '{"sub":"a6800000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c6800000-0000-0000-0000-000000000001', (select r from pap where n = 3), (select a from pap where n = 3))$$, 'vota p3');
select set_config('request.jwt.claims', '{"sub":"a6800000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select row(voted, total, reports_missing)::text from public.match_vote_status('c6800000-0000-0000-0000-000000000001')), '(2,3,1)', 'admin: votos e informes pendientes');
select lives_ok($$select public.submit_ballot('c6800000-0000-0000-0000-000000000001', (select r from pap where n = 1), (select a from pap where n = 1))$$, 'vota p1');
reset role;
select ok((select finished from public.matches where id = 'c6800000-0000-0000-0000-000000000001'), 'todos votaron (falta un informe): terminado');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6800000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.set_match_report('c6800000-0000-0000-0000-000000000001', 1, 0, false)$$,
  'P0001', 'Los goles de los jugadores superan el marcador (1).', 'goles por encima del marcador');
select lives_ok($$select public.set_match_report('c6800000-0000-0000-0000-000000000001', 0, 0, false)$$, 'informe p1');
reset role;
select ok((select finished from public.matches where id = 'c6800000-0000-0000-0000-000000000001'), 'informe tras el cierre: sigue terminado');
select ok(not public.results_visible('c6800000-0000-0000-0000-000000000001'), 'terminado no abre resultados con la votación abierta');

-- Ya terminado: sin efecto. Sin alineación: no se cierra.
select lives_ok($$select public.close_match_if_complete('c6800000-0000-0000-0000-000000000001')$$, 'repetir cierre sin efecto');
select public.close_match_if_complete('c6800000-0000-0000-0000-000000000002');
select ok(not (select finished from public.matches where id = 'c6800000-0000-0000-0000-000000000002'), 'sin alineación: no se cierra');

select * from finish();
rollback;
