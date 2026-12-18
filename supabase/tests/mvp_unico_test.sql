begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

insert into auth.users (id, email)
select ('ad360000-0000-0000-0000-00000000000' || n)::uuid,
       'mvp' || n || '@rajitapp.vercel.app'
  from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('bd360000-0000-0000-0000-00000000000' || n)::uuid,
       ('ad360000-0000-0000-0000-00000000000' || n)::uuid,
       'mvp' || n, 'MVP ' || n, '{MC}', 'mvp' || n || '/avatar.png', true
  from generate_series(1, 4) n;

insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by)
select ('cd360000-0000-0000-0000-00000000000' || n)::uuid,
       current_date, 'Prueba ' || n, true,
       case when n = 6 then now() + interval '1 day' else now() - interval '1 day' end,
       'bd360000-0000-0000-0000-000000000001'
  from generate_series(1, 6) n;
insert into public.ballots (match_id, voter_id)
select ('cd360000-0000-0000-0000-00000000000' || m)::uuid,
       ('bd360000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 4) m cross join generate_series(1, 3) p;
-- Partido 5 cierra, pero no alcanza el umbral de recibos.
insert into public.ballots (match_id, voter_id) values
  ('cd360000-0000-0000-0000-000000000005', 'bd360000-0000-0000-0000-000000000001'),
  ('cd360000-0000-0000-0000-000000000005', 'bd360000-0000-0000-0000-000000000002'),
  ('cd360000-0000-0000-0000-000000000006', 'bd360000-0000-0000-0000-000000000001'),
  ('cd360000-0000-0000-0000-000000000006', 'bd360000-0000-0000-0000-000000000002'),
  ('cd360000-0000-0000-0000-000000000006', 'bd360000-0000-0000-0000-000000000003');

-- Cada objetivo visible recibe al menos tres valoraciones.
insert into public.ratings (match_id, target_id, kind, score)
select ('cd360000-0000-0000-0000-00000000000' || m)::uuid,
       ('bd360000-0000-0000-0000-00000000000' || p)::uuid,
       'player', score
  from (values
    (1, 1, 9::numeric), (1, 1, 9), (1, 1, 10), (1, 2, 6), (1, 2, 6), (1, 2, 6), (1, 3, 8), (1, 3, 8), (1, 3, 8),
    (2, 1, 10), (2, 1, 10), (2, 1, 8), (2, 2, 9), (2, 2, 9), (2, 2, 10), (2, 3, 8), (2, 3, 8),
    (3, 1, 9), (3, 1, 9), (3, 1, 10), (3, 2, 9), (3, 2, 9), (3, 2, 10), (3, 3, 8), (3, 3, 8), (3, 3, 8),
    (4, 1, 5), (4, 1, 5), (4, 1, 5), (4, 2, 10), (4, 2, 10), (4, 2, 10), (4, 3, 7), (4, 3, 7),
    (5, 1, 9), (5, 1, 9), (5, 1, 9), (5, 2, 8), (5, 2, 8), (5, 2, 8),
    (6, 1, 9), (6, 1, 9), (6, 1, 9), (6, 2, 8), (6, 2, 8), (6, 2, 8)
  ) v(m, p, score);

insert into public.award_votes (match_id, award, target_id)
select ('cd360000-0000-0000-0000-00000000000' || m)::uuid, 'mvp',
       ('bd360000-0000-0000-0000-00000000000' || p)::uuid
  from (values
    (1, 1), (1, 1), (1, 2), (1, 2), (1, 3),
    (2, 1), (2, 1), (2, 2), (2, 2), (2, 3), (2, 3), (2, 3), (2, 3), (2, 3),
    (3, 1), (3, 1), (3, 2), (3, 2),
    (4, 1), (4, 1), (4, 1), (4, 2), (4, 2), (4, 3), (4, 3), (4, 3), (4, 3), (4, 3),
    (5, 1), (5, 1), (5, 2),
    (6, 1), (6, 1), (6, 2)
  ) v(m, p);
-- Dandy conserva el empate; Vaya solo se asigna a un candidato aún elegible.
insert into public.award_votes (match_id, award, target_id) values
  ('cd360000-0000-0000-0000-000000000001', 'dandy', 'bd360000-0000-0000-0000-000000000001'),
  ('cd360000-0000-0000-0000-000000000001', 'dandy', 'bd360000-0000-0000-0000-000000000002'),
  ('cd360000-0000-0000-0000-000000000001', 'vaya_dia', 'bd360000-0000-0000-0000-000000000001'),
  ('cd360000-0000-0000-0000-000000000001', 'vaya_dia', 'bd360000-0000-0000-0000-000000000002');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ad360000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok('select * from public.mvp_winners()', '42501', null,
  'el helper no es ejecutable directamente por authenticated');
select throws_ok('select * from public.match_award_winners(''cd360000-0000-0000-0000-000000000001''::uuid)', '42501', null,
  'el helper acotado tampoco es ejecutable por authenticated');
reset role;

select is((select target_id from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000001'),
  'bd360000-0000-0000-0000-000000000001'::uuid, 'empate de votos se decide por media');
select is((select target_id from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000002'),
  'bd360000-0000-0000-0000-000000000001'::uuid, 'empate de media se decide por notas de 10');
select is((select target_id from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000003'),
  (select target_id from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000003'),
  'el sorteo estable devuelve el mismo jugador al repetirlo');
select is((select target_id from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000003'),
  (select id from (values ('bd360000-0000-0000-0000-000000000001'::uuid),
                          ('bd360000-0000-0000-0000-000000000002'::uuid)) t(id)
    order by md5('cd360000-0000-0000-0000-000000000003:' || id::text), id limit 1),
  'sorteo estable usa el hash de partido y candidato');
select is((select target_id from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000004'),
  'bd360000-0000-0000-0000-000000000001'::uuid, 'más votos prevalecen sobre media');
select is((select count(*) from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000001'),
  1::bigint, 'solo hay un ganador elegible');
select is((select count(*) from public.match_results('cd360000-0000-0000-0000-000000000001') where awards ? 'mvp'),
  1::bigint, 'resultados muestran el MVP en un único jugador');
select is((select count(*) from public.stat_rows() where match_id = 'cd360000-0000-0000-0000-000000000003' and mvp),
  1::bigint, 'stat_rows mantiene un ganador estable');
select is((public.match_summary('cd360000-0000-0000-0000-000000000003')->'mvp'),
  (select jsonb_build_array(p.display_name) from public.mvp_winners() w join public.players p on p.id = w.target_id
    where w.match_id = 'cd360000-0000-0000-0000-000000000003'),
  'el resumen comparte el mismo ganador único');
select is((select count(*) from public.stat_rows() where match_id = 'cd360000-0000-0000-0000-000000000001' and dandy),
  1::bigint, '0054: Dandy único (empate por media)');
select is((select count(*) from public.stat_rows() where match_id = 'cd360000-0000-0000-0000-000000000001' and vaya_dia),
  1::bigint, '0054: el empatado que no ganó Dandy queda elegible para Vaya día');
select is((select count(*) from public.mvp_winners() where match_id = 'cd360000-0000-0000-0000-000000000005'),
  0::bigint, 'no se calcula MVP sin suficientes recibos');
select is((select count(*) from public.match_results('cd360000-0000-0000-0000-000000000002')
            where target_id = 'bd360000-0000-0000-0000-000000000003'),
  0::bigint, 'un objetivo sin umbral no aparece en los resultados');
select is((select count(*) from public.match_results('cd360000-0000-0000-0000-000000000006')),
  0::bigint, 'no se muestran resultados mientras sigue abierta la votación');

select is((select array_agg(award::text || ':' || target_id::text order by award, target_id)
             from public.match_award_winners('cd360000-0000-0000-0000-000000000001')),
          (select array_agg(award::text || ':' || target_id::text order by award, target_id)
             from public.match_award_winners() where match_id = 'cd360000-0000-0000-0000-000000000001'),
          'scoped helper keeps awards identical to history helper');
select is((select count(*) from public.match_award_winners('cd360000-0000-0000-0000-000000000006')),
          0::bigint, 'scoped helper respects open voting');
select * from finish();
rollback;
