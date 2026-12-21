begin;
create extension if not exists pgtap with schema extensions;
select plan(21);

-- 0087: trofeos secretos (sin los de mercado: Club 27 está en trofeos_v101_mercado_test.sql).
-- 12 partidos de 2001 cerrados con 3 recibos; 26 jugadores juegan todos.
delete from public.matches;
insert into auth.users (id, email)
select ('a8780000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'se' || n || '@rajitapp.vercel.app' from generate_series(1, 26) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8780000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a8780000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'se' || n, 'SE' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 26) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c8780000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       30, 1, now() - interval '1 day', 'b8780000-0000-0000-0000-000000000001'
  from generate_series(1, 12) n;
insert into public.attendance (match_id, player_id, role)
select ('c8780000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8780000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid, 'played'
  from generate_series(1, 12) n, generate_series(1, 26) p;
insert into public.ballots (match_id, voter_id)
select ('c8780000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8780000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid
  from generate_series(1, 12) n, generate_series(1, 3) p;

-- (partido, jugador, nota, nº de valoraciones iguales).
create temp table fr (m int, p int, s numeric, c int);
insert into fr values
  -- 666: 17 x 6,5 + 8 x 7 = 6,66 (p1); 14 x 6,5 + 6 x 7 = 6,65 (p2).
  (9,1,6.5,17), (9,1,7,8), (9,2,6.5,14), (9,2,7,6),
  -- número de la bestia: tres -2 (p3) vs dos (p4).
  (10,3,-2,3), (10,4,-2,2), (10,4,0,1),
  -- Neo: MVP con 10 (p7, J1) vs 9,5 (p8, J2). Innombrable: ÑVP con -1 (p9, J2) vs 0 (p10, J3).
  (1,7,10,3), (2,8,9.5,3), (2,9,-1,3), (3,10,0,3),
  -- Multiverso: p11 MVP J4, Dandy J5, ÑVP J6; p12 MVP y Dandy en J7 y ÑVP J8.
  (4,11,8,3), (5,11,8,3), (6,11,2,3), (7,12,8,3), (8,12,2,3),
  -- Encefalograma: p13 tres 6 seguidos; p14 6, 6, 6,5, 6.
  (1,13,6,3), (2,13,6,3), (3,13,6,3), (1,14,6,3), (2,14,6,3), (3,14,6.5,3), (4,14,6,3);
insert into public.ratings (match_id, target_id, kind, score)
select ('c8780000-0000-0000-0000-' || lpad(fr.m::text, 12, '0'))::uuid, ('b8780000-0000-0000-0000-' || lpad(fr.p::text, 12, '0'))::uuid, 'player', fr.s
  from fr, generate_series(1, fr.c);
insert into public.award_votes (match_id, award, target_id)
select ('c8780000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, v.aw::public.award, ('b8780000-0000-0000-0000-' || lpad(v.p::text, 12, '0'))::uuid
  from (values (1,'mvp',7), (2,'mvp',8), (2,'vaya_dia',9), (3,'vaya_dia',10),
               (4,'mvp',11), (5,'dandy',11), (6,'vaya_dia',11), (7,'mvp',12), (7,'dandy',12), (8,'vaya_dia',12)) v(m, aw, p),
       generate_series(1, 3);

-- Informes: James Bond p5 (gol en J8) vs p6 (gol en J7); Trinidad p15 (gol, asistencia y roja en J1) vs p16 (roja en J2).
insert into public.match_reports (match_id, player_id, goals, assists, red_card)
select ('c8780000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8780000-0000-0000-0000-' || lpad(v.p::text, 12, '0'))::uuid, v.g, v.a, v.r
  from (values (8,5,1,0,false), (7,6,1,0,false), (1,15,1,1,true), (1,16,1,1,false), (2,16,0,0,true)) v(m, p, g, a, r);
-- Asistencias contadas (asistente, goleador): círculo p17<->p18 en J1 vs p19->p20 J1 y p20->p19 J2;
-- amor p21->p22 3 sin vuelta; p23->p24 3 con una de vuelta; p25->p26 solo 2.
insert into public.match_assists (match_id, assister_id, scorer_id, n, counted)
select ('c8780000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8780000-0000-0000-0000-' || lpad(v.a::text, 12, '0'))::uuid,
       ('b8780000-0000-0000-0000-' || lpad(v.s::text, 12, '0'))::uuid, v.n, v.n
  from (values (1,17,18,1), (1,18,17,1), (1,19,20,1), (2,20,19,1),
               (3,21,22,2), (4,21,22,1), (3,23,24,2), (4,23,24,1), (5,24,23,1), (3,25,26,2)) v(m, a, s, n);

select set_config('request.jwt.claims', '{"sub":"a8780000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 26) p(n),
       lateral public.trophy_status_v2(('b8780000-0000-0000-0000-' || lpad(p.n::text, 12, '0'))::uuid) t;
create function pg_temp.t(p int, k text) returns boolean language sql as $f$ select ok from ts where n = p and key = k $f$;

select is((select avg_score from public.stat_rows() where target_id = 'b8780000-0000-0000-0000-000000000001'), 6.66, 'media 6,66');
select ok(pg_temp.t(1, 'seis_seis_seis'), '666: media 6,66');
select ok(not pg_temp.t(2, 'seis_seis_seis'), '666: media 6,65 no');
select ok(pg_temp.t(3, 'numero_bestia'), 'bestia: tres -2');
select ok(not pg_temp.t(4, 'numero_bestia'), 'bestia: dos -2 no');
select ok(pg_temp.t(5, 'james_bond'), 'James Bond: 7 primeros sin gol ni asistencia');
select ok(not pg_temp.t(6, 'james_bond'), 'James Bond: gol en el 7º no');
select ok(pg_temp.t(7, 'neo'), 'Neo: MVP con 10');
select ok(not pg_temp.t(8, 'neo'), 'Neo: MVP con 9,5 no');
select ok(pg_temp.t(9, 'el_innombrable'), 'innombrable: ÑVP con -1');
select ok(not pg_temp.t(10, 'el_innombrable'), 'innombrable: ÑVP con 0 no');
select ok(pg_temp.t(11, 'el_multiverso'), 'multiverso: MVP, Dandy y ÑVP en partidos distintos');
select ok(not pg_temp.t(12, 'el_multiverso'), 'multiverso: MVP y Dandy en el mismo partido no');
select ok(pg_temp.t(15, 'santisima_trinidad'), 'Trinidad: gol, asistencia y roja');
select ok(not pg_temp.t(16, 'santisima_trinidad'), 'Trinidad: roja en otro partido no');
select ok(pg_temp.t(17, 'circulo_de_la_vida') and pg_temp.t(18, 'circulo_de_la_vida'), 'círculo: ida y vuelta en el mismo partido');
select ok(not pg_temp.t(19, 'circulo_de_la_vida'), 'círculo: en partidos distintos no');
select ok(pg_temp.t(21, 'amor_no_correspondido'), 'amor no correspondido: 3 sin vuelta');
select ok(not pg_temp.t(23, 'amor_no_correspondido') and not pg_temp.t(25, 'amor_no_correspondido'), 'amor: con vuelta o solo 2 no');
select ok(pg_temp.t(13, 'encefalograma_plano'), 'encefalograma: tres medias iguales seguidas');
select ok(not pg_temp.t(14, 'encefalograma_plano'), 'encefalograma: cortado no');

select * from finish();
rollback;
