begin;
create extension if not exists pgtap with schema extensions;
select plan(23);

insert into auth.users (id, email)
select ('ad370000-0000-0000-0000-00000000000' || n)::uuid,
       'premio' || n || '@rajitapp.vercel.app'
  from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('bd370000-0000-0000-0000-00000000000' || n)::uuid,
       ('ad370000-0000-0000-0000-00000000000' || n)::uuid,
       'premio' || n, 'Premio ' || n, '{MC}', 'premio' || n || '/avatar.png', true
  from generate_series(1, 4) n;

insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by)
select ('cd370000-0000-0000-0000-00000000000' || n)::uuid,
       current_date, 'Premios ' || n, true,
       case when n = 6 then now() + interval '1 day' else now() - interval '1 day' end,
       'bd370000-0000-0000-0000-000000000001'
  from generate_series(1, 6) n;
insert into public.ballots (match_id, voter_id)
select ('cd370000-0000-0000-0000-00000000000' || m)::uuid,
       ('bd370000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 5) m cross join generate_series(1, 3) p;
insert into public.ballots (match_id, voter_id) values
  ('cd370000-0000-0000-0000-000000000006', 'bd370000-0000-0000-0000-000000000001'),
  ('cd370000-0000-0000-0000-000000000006', 'bd370000-0000-0000-0000-000000000002'),
  ('cd370000-0000-0000-0000-000000000006', 'bd370000-0000-0000-0000-000000000003');

insert into public.ratings (match_id, target_id, kind, score)
select ('cd370000-0000-0000-0000-00000000000' || m)::uuid,
       ('bd370000-0000-0000-0000-00000000000' || p)::uuid, 'player', 8
  from generate_series(1, 6) m, generate_series(1, 3) p, generate_series(1, 3) n;
-- Un receptor muy votado con menos de k notas no puede ganar Vaya día.
insert into public.ratings (match_id, target_id, kind, score) values
  ('cd370000-0000-0000-0000-000000000001', 'bd370000-0000-0000-0000-000000000004', 'player', 10),
  ('cd370000-0000-0000-0000-000000000001', 'bd370000-0000-0000-0000-000000000004', 'player', 10);

insert into public.award_votes (match_id, award, target_id)
select ('cd370000-0000-0000-0000-00000000000' || m)::uuid, award::public.award,
       ('bd370000-0000-0000-0000-00000000000' || p)::uuid
  from (
    values
      (1,'mvp',1,3), (1,'mvp',2,2), (1,'dandy',1,2), (1,'dandy',2,1),
      (1,'vaya_dia',1,5), (1,'vaya_dia',2,4), (1,'vaya_dia',3,3), (1,'vaya_dia',4,10),
      (2,'mvp',3,4), (2,'mvp',2,2), (2,'dandy',1,4), (2,'dandy',2,1),
      (2,'vaya_dia',1,7), (2,'vaya_dia',2,6), (2,'vaya_dia',3,5),
      (3,'dandy',1,2), (3,'dandy',2,2), (3,'vaya_dia',1,6), (3,'vaya_dia',2,6), (3,'vaya_dia',3,1),
      (4,'mvp',1,1), (4,'dandy',2,1), (4,'vaya_dia',1,5), (4,'vaya_dia',2,4),
      (5,'dandy',4,5), (5,'dandy',1,2), (5,'dandy',2,1), (5,'vaya_dia',2,4), (5,'vaya_dia',3,4),
      (6,'mvp',1,3), (6,'dandy',2,3), (6,'vaya_dia',3,3)
  ) s(m, award, p, n)
 cross join lateral generate_series(1, s.n);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ad370000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok('select * from public.match_award_winners()', '42501', null,
  'el helper de ganadores finales es interno');
reset role;

select ok((select mvp from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000001'
    and target_id = 'bd370000-0000-0000-0000-000000000001'), 'MVP se mantiene');
select ok((select dandy from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000001'
    and target_id = 'bd370000-0000-0000-0000-000000000001'), 'MVP puede ganar también Dandy');
select ok(not (select vaya_dia from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000001'
    and target_id = 'bd370000-0000-0000-0000-000000000001'), 'el MVP no puede ganar Vaya día');
select ok((select vaya_dia from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000001'
    and target_id = 'bd370000-0000-0000-0000-000000000002'), 'Vaya día pasa al siguiente candidato elegible');
select is((select awards from public.match_results('cd370000-0000-0000-0000-000000000001')
  where target_id = 'bd370000-0000-0000-0000-000000000001'),
  '{"mvp":3,"dandy":2}'::jsonb, 'chips de MVP y Dandy solo para los ganadores reales');
select is((select awards from public.match_results('cd370000-0000-0000-0000-000000000001')
  where target_id = 'bd370000-0000-0000-0000-000000000002'),
  '{"vaya_dia":4}'::jsonb, 'el chip de Vaya día muestra solo al ganador final');
select is((select awards from public.match_results('cd370000-0000-0000-0000-000000000001')
  where target_id = 'bd370000-0000-0000-0000-000000000003'),
  '{}'::jsonb, 'quien recibe votos sin ganar no muestra chips de premio');
select is((select count(*) from public.match_results('cd370000-0000-0000-0000-000000000001')
  where target_id = 'bd370000-0000-0000-0000-000000000004'),
  0::bigint, 'un receptor con menos de k valoraciones permanece oculto');
select is((public.match_summary('cd370000-0000-0000-0000-000000000001')->'mvp'), ' ["Premio 1"]'::jsonb,
  'resumen conserva el MVP único');
select is((public.match_summary('cd370000-0000-0000-0000-000000000001')->'dandy'), ' ["Premio 1"]'::jsonb,
  'resumen conserva MVP y Dandy en la misma persona');
select is((public.match_summary('cd370000-0000-0000-0000-000000000001')->'vaya_dia'), ' ["Premio 2"]'::jsonb,
  'resumen usa el ganador Vaya día elegible');
select is((public.match_summary('cd370000-0000-0000-0000-000000000002')->'mvp'), ' ["Premio 3"]'::jsonb,
  'el MVP del partido siguiente permanece sin cambios');
select is((public.match_summary('cd370000-0000-0000-0000-000000000002')->'dandy'), ' ["Premio 1"]'::jsonb,
  'Dandy mantiene su ganador por votos');
select is((public.match_summary('cd370000-0000-0000-0000-000000000002')->'vaya_dia'), ' ["Premio 2"]'::jsonb,
  'Vaya día excluye al Dandy y al MVP');
select is((select count(*) from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000003' and dandy),
  2::bigint, 'Dandy conserva todos sus ganadores empatados');
select ok((select vaya_dia from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000003'
    and target_id = 'bd370000-0000-0000-0000-000000000003'), 'Vaya día pasa a quien sigue con votos');
select is((select count(*) from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000004' and vaya_dia),
  0::bigint, 'no se asigna Vaya día si todos sus votados ganaron otro premio');
select is((select count(*) from public.stat_rows()
  where match_id = 'cd370000-0000-0000-0000-000000000005' and vaya_dia),
  2::bigint, 'los empates Vaya día entre elegibles se mantienen');
select is((select count(*) from public.match_results('cd370000-0000-0000-0000-000000000005')
  where awards ? 'vaya_dia'),
  2::bigint, 'los chips muestran a todos los ganadores Vaya día empatados');
select is((select count(*) from public.match_award_winners()
  where match_id = 'cd370000-0000-0000-0000-000000000005' and award = 'dandy'),
  0::bigint, 'Dandy no devuelve al ganador oculto ni promueve al siguiente');
select is((select count(*) from public.match_award_winners()
  where match_id = 'cd370000-0000-0000-0000-000000000006'),
  0::bigint, 'no se calculan ganadores antes del cierre');
select is((select count(*) from public.match_results('cd370000-0000-0000-0000-000000000006')),
  0::bigint, 'los resultados siguen ocultos con la votación abierta');

select * from finish();
rollback;
