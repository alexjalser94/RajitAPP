begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- 0087: porteros y disciplina. 16 partidos de 2001; p1-p5 juegan todos.
delete from public.matches;
insert into auth.users (id, email)
select ('a8730000-0000-0000-0000-00000000000' || n)::uuid, 'pt' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8730000-0000-0000-0000-00000000000' || n)::uuid, ('a8730000-0000-0000-0000-00000000000' || n)::uuid,
       'pt' || n, 'PT' || n, '{POR}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 5) n;
-- Encajados: J1-J5 0, J6 7, J7 10, J8 4, resto 1.
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c8730000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       5, case when n <= 5 then 0 when n = 6 then 7 when n = 7 then 10 when n = 8 then 4 else 1 end,
       now() - interval '1 day', 'b8730000-0000-0000-0000-000000000001'
  from generate_series(1, 16) n;
-- Porteros: p1 J1-3, p2 J4-6, p3 J7, p4 J8.
insert into public.attendance (match_id, player_id, role, goalkeeper)
select ('c8730000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8730000-0000-0000-0000-00000000000' || p)::uuid, 'played',
       (p = 1 and n <= 3) or (p = 2 and n between 4 and 6) or (p = 3 and n = 7) or (p = 4 and n = 8)
  from generate_series(1, 16) n, generate_series(1, 5) p;
-- (partido, jugador, goles, encajados, amarillas, por hablar, roja)
insert into public.match_reports (match_id, player_id, goals, goals_conceded, yellow_cards, yellow_talk, red_card)
select ('c8730000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8730000-0000-0000-0000-00000000000' || v.p)::uuid,
       v.g, v.c, v.y, v.t, v.r
  from (values
    (6,2,0,7,0,0,false), (7,3,1,10,0,0,false), (8,4,1,4,0,0,false),
    (9,2,0,0,2,0,false), (10,2,0,0,2,0,false),
    (9,4,0,0,2,1,false), (10,4,0,0,2,1,false), (11,4,0,0,2,1,false), (12,4,0,0,2,0,false), (13,4,0,0,2,0,false),
    (9,5,0,0,1,1,false), (10,5,0,0,1,1,false), (11,5,0,0,1,0,false), (12,5,0,0,1,0,false), (13,5,0,0,1,0,false),
    (15,3,0,0,0,0,true)
  ) v(m, p, g, c, y, t, r);
-- Votos: J1 MVP p1 · J6 MVP p5 y ÑVP p2 · J15 ÑVP p3.
insert into public.ballots (match_id, voter_id)
select ('c8730000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8730000-0000-0000-0000-00000000000' || p)::uuid
  from unnest(array[1, 6, 15]) n, generate_series(1, 3) p;
insert into public.ratings (match_id, target_id, kind, score)
select ('c8730000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8730000-0000-0000-0000-00000000000' || v.p)::uuid, 'player', v.s
  from (values (1,1,9), (6,5,9), (6,2,2), (15,3,2)) v(m, p, s), generate_series(1, 3);
insert into public.award_votes (match_id, award, target_id)
select ('c8730000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, v.aw::public.award, ('b8730000-0000-0000-0000-00000000000' || v.p)::uuid
  from (values (1,'mvp',1), (6,'mvp',5), (6,'vaya_dia',2), (15,'vaya_dia',3)) v(m, aw, p), generate_series(1, 3);

select set_config('request.jwt.claims', '{"sub":"a8730000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 5) p(n),
       lateral public.trophy_status_v2(('b8730000-0000-0000-0000-00000000000' || p.n)::uuid) t;

select ok((select ok from ts where n = 1 and key = 'casillas'), 'Casillas: 3 seguidos a cero');
select ok(not (select ok from ts where n = 2 and key = 'casillas'), 'Casillas: 2 seguidos no');
select ok((select ok from ts where n = 3 and key = 'cajero_automatico'), 'cajero: encaja 10');
select ok(not (select ok from ts where n = 2 and key = 'cajero_automatico'), 'cajero: encaja 7 no');
select ok((select ok from ts where n = 2 and key = 'el_7_1'), '7-1: encaja 7');
select ok(not (select ok from ts where n = 4 and key = 'el_7_1'), '7-1: encaja 4 no');
select ok((select ok from ts where n = 3 and key = 'neuer_mercadillo'), 'Neuer: gol y 10 encajados');
select ok(not (select ok from ts where n = 4 and key = 'neuer_mercadillo'), 'Neuer: gol y 4 encajados no');
select ok((select ok from ts where n = 1 and key = 'san_iker'), 'San Iker: MVP portero a cero');
select ok(not (select ok from ts where n = 5 and key = 'san_iker'), 'San Iker: MVP sin portería a cero no');
select ok((select ok from ts where n = 5 and key = 'pepe'), 'Pepe: 5 amarillas');
select ok(not (select ok from ts where n = 2 and key = 'pepe'), 'Pepe: 4 amarillas no');
select ok((select ok from ts where n = 4 and key = 'coleccionista_cromos'), 'cromos: 10 amarillas');
select ok(not (select ok from ts where n = 5 and key = 'coleccionista_cromos'), 'cromos: 5 amarillas no');
select ok((select ok from ts where n = 4 and key = 'el_abogado'), 'abogado: 3 por hablar');
select ok(not (select ok from ts where n = 5 and key = 'el_abogado'), 'abogado: 2 por hablar no');
select ok((select ok from ts where n = 1 and key = 'ciudadano_ejemplar'), 'ciudadano ejemplar: 16 limpios');
select ok(not (select ok from ts where n = 3 and key = 'ciudadano_ejemplar'), 'ciudadano ejemplar: roja en el 15 no');
select ok((select ok from ts where n = 3 and key = 'servicio_comunitario'), 'servicio comunitario: roja y ÑVP');
select ok(not (select ok from ts where n = 2 and key = 'servicio_comunitario'), 'servicio comunitario: ÑVP sin roja no');

select * from finish();
rollback;
