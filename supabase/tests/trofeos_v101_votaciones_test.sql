begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

-- 0087: trofeos de votaciones. 12 partidos de 2001 cerrados con 3 recibos; 15 jugadores.
delete from public.matches;
insert into auth.users (id, email)
select ('a8740000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'vt' || n || '@rajitapp.vercel.app' from generate_series(1, 15) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8740000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a8740000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'vt' || n, 'VT' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 15) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c8740000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       1, 0, now() - interval '1 day', 'b8740000-0000-0000-0000-000000000001'
  from generate_series(1, 12) n;
insert into public.attendance (match_id, player_id, role)
select ('c8740000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8740000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid, 'played'
  from generate_series(1, 12) n, generate_series(1, 15) p;
insert into public.ballots (match_id, voter_id)
select ('c8740000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8740000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid
  from generate_series(1, 12) n, generate_series(1, 3) p;
-- (partido, jugador, notas). Cada nota es una valoración.
insert into public.ratings (match_id, target_id, kind, score)
select ('c8740000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8740000-0000-0000-0000-' || lpad(v.p::text, 12, '0'))::uuid, 'player', s
  from (values
    (1, 1, '{10,10,10}'::numeric[]), (1, 2, '{10,10,9.5}'), (1, 7, '{10,10}'),
    (1, 3, '{4,4,4.5}'), (1, 4, '{4,4,5}'),
    (1, 5, '{10,-1,5}'), (1, 6, '{10,0,5}'),
    (2, 8, '{9,9,9}'), (3, 8, '{2,2,2}'),
    (5, 9, '{9,9,9}'), (6, 9, '{6,6,6}'), (7, 9, '{2,2,2}'),
    (1, 10, '{4,4,4}'), (2, 10, '{4,4,4}'), (3, 10, '{4,4,4}'), (4, 10, '{9,9,9}'),
    (9, 11, '{4,4,4}'), (10, 11, '{4,4,4}'), (11, 11, '{5,5,5}'), (12, 11, '{9.5,9.5,9.5}'),
    (1, 12, '{9,9,9}'), (2, 12, '{8,8,8}'), (3, 12, '{7,7,7}'), (4, 12, '{6,6,6}'), (5, 12, '{5,5,5}'),
    (1, 13, '{9,9,9}'), (2, 13, '{8,8,8}'), (3, 13, '{7,7,7}'), (4, 13, '{6,6,6}'), (5, 13, '{6,6,6}'),
    (1, 14, '{2,2,2}'), (2, 14, '{8.5,8.5,8.5}'),
    (1, 15, '{2,2,2}'), (2, 15, '{8,8,8}')
  ) v(m, p, ss), unnest(v.ss) s;
-- MVP/ÑVP: p8 MVP J2 y ÑVP J3 (seguidos); p9 MVP J5 y ÑVP J7 (J6 en medio); p10 MVP J4; p11 MVP J12.
insert into public.award_votes (match_id, award, target_id)
select ('c8740000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, v.aw::public.award, ('b8740000-0000-0000-0000-' || lpad(v.p::text, 12, '0'))::uuid
  from (values (2,'mvp',8), (3,'vaya_dia',8), (5,'mvp',9), (7,'vaya_dia',9), (4,'mvp',10), (12,'mvp',11)) v(m, aw, p), generate_series(1, 3);

select set_config('request.jwt.claims', '{"sub":"a8740000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 15) p(n),
       lateral public.trophy_status_v2(('b8740000-0000-0000-0000-' || lpad(p.n::text, 12, '0'))::uuid) t;

select ok((select ok from ts where n = 1 and key = 'el_pueblo_ha_hablado'), 'pueblo: tres dieces');
select ok(not (select ok from ts where n = 2 and key = 'el_pueblo_ha_hablado'), 'pueblo: un 9,5 no');
select ok(not (select ok from ts where n = 7 and key = 'el_pueblo_ha_hablado'), 'pueblo: 2 notas (< k) no');
select ok((select ok from ts where n = 3 and key = 'persona_non_grata'), 'non grata: todas < 5');
select ok(not (select ok from ts where n = 4 and key = 'persona_non_grata'), 'non grata: un 5 no');
select ok((select ok from ts where n = 5 and key = 'el_incomprendido'), 'incomprendido: 10 y -1');
select ok(not (select ok from ts where n = 6 and key = 'el_incomprendido'), 'incomprendido: 0 no es negativa');
select ok((select ok from ts where n = 8 and key = 'montana_rusa'), 'montaña rusa: MVP y ÑVP seguidos');
select ok(not (select ok from ts where n = 9 and key = 'montana_rusa'), 'montaña rusa: con un partido en medio no');
select ok((select ok from ts where n = 10 and key = 'flor_de_un_dia'), 'flor: MVP tras 3 suspensos');
select ok(not (select ok from ts where n = 11 and key = 'flor_de_un_dia'), 'flor: un 5 en medio no');
select ok((select ok from ts where n = 12 and key = 'guatemala_guatepeor') and not (select ok from ts where n = 13 and key = 'guatemala_guatepeor'),
          'guatemala: 4 bajadas sí, 3 no');
select ok((select ok from ts where n = 14 and key = 'el_resucitado'), 'resucitado: < 3 y luego > 8');
select ok(not (select ok from ts where n = 15 and key = 'el_resucitado'), 'resucitado: 8 no basta');

select * from finish();
rollback;
