begin;
create extension if not exists pgtap with schema extensions;
select plan(27);

-- 0087: trofeos de rendimiento (informes). 12 partidos de 2001, todos juegan todos.
delete from public.matches;
insert into auth.users (id, email)
select ('a8710000-0000-0000-0000-00000000000' || n)::uuid, 'rd' || n || '@rajitapp.vercel.app' from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8710000-0000-0000-0000-00000000000' || n)::uuid, ('a8710000-0000-0000-0000-00000000000' || n)::uuid,
       'rd' || n, 'RD' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 7) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c8710000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       20, 5, now() - interval '1 day', 'b8710000-0000-0000-0000-000000000001'
  from generate_series(1, 12) n;
insert into public.attendance (match_id, player_id, role)
select ('c8710000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8710000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 12) n, generate_series(1, 7) p;
-- (partido, jugador, goles, asistencias, en propia). Informe que falta = 0.
insert into public.match_reports (match_id, player_id, goals, assists, own_goals)
select ('c8710000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8710000-0000-0000-0000-00000000000' || v.p)::uuid, v.g, v.a, v.og
  from (values
    (1,1,5,0,0), (2,1,1,0,0), (3,1,1,0,0), (4,1,1,0,0), (5,1,1,0,0), (6,1,0,3,0), (7,1,1,0,1),
    (1,2,1,1,0), (2,2,1,1,0), (3,2,1,1,0), (4,2,1,1,0), (5,2,0,1,0), (6,2,1,0,0),
    (1,3,0,1,0), (2,3,0,1,0), (3,3,0,1,0), (4,3,0,1,0), (5,3,0,1,0), (6,3,0,1,0), (7,3,0,1,0), (8,3,0,1,0), (9,3,0,1,0), (10,3,0,1,0),
    (1,4,0,1,0), (10,4,10,0,0),
    (1,5,2,0,0), (2,5,2,0,0), (3,5,2,0,0), (4,5,2,0,0), (5,5,2,0,0),
    (1,6,4,0,0), (2,6,0,0,1),
    (1,7,0,1,0), (2,7,0,1,0), (3,7,0,1,0), (4,7,0,1,0), (5,7,0,1,0), (6,7,0,1,0), (7,7,0,1,0), (8,7,0,1,0), (9,7,0,1,0)
  ) v(m, p, g, a, og);
-- Votos (votación cerrada, 3 recibos): J1 MVP p1 y ÑVP p2; J2 MVP p5 y ÑVP p3.
insert into public.ballots (match_id, voter_id)
select ('c8710000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8710000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 2) n, generate_series(1, 3) p;
insert into public.ratings (match_id, target_id, kind, score)
select ('c8710000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8710000-0000-0000-0000-00000000000' || v.p)::uuid, 'player', v.s
  from (values (1,1,9), (1,2,3), (2,5,9), (2,3,3)) v(m, p, s), generate_series(1, 3);
insert into public.award_votes (match_id, award, target_id)
select ('c8710000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, v.aw::public.award, ('b8710000-0000-0000-0000-00000000000' || v.p)::uuid
  from (values (1,'mvp',1), (1,'vaya_dia',2), (2,'mvp',5), (2,'vaya_dia',3)) v(m, aw, p), generate_series(1, 3);

select set_config('request.jwt.claims', '{"sub":"a8710000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 7) p(n),
       lateral public.trophy_status_v2(('b8710000-0000-0000-0000-00000000000' || p.n)::uuid) t;

select ok((select ok from ts where n = 1 and key = 'hat_trick'), 'hat-trick: 5 goles');
select ok(not (select ok from ts where n = 2 and key = 'hat_trick'), 'hat-trick: 1 gol no');
select ok((select ok from ts where n = 4 and key = 'la_manita'), 'manita: 10 goles');
select ok(not (select ok from ts where n = 6 and key = 'la_manita'), 'manita: 4 goles no');
select ok((select ok from ts where n = 1 and key = 'el_cartero'), 'cartero: 3 asistencias');
select ok(not (select ok from ts where n = 3 and key = 'el_cartero'), 'cartero: 1 asistencia no');
select ok((select ok from ts where n = 1 and key = 'cristiano_ronaldo'), 'Cristiano: 5 seguidos marcando');
select ok(not (select ok from ts where n = 2 and key = 'cristiano_ronaldo'), 'Cristiano: 4 seguidos no');
select ok((select ok from ts where n = 2 and key = 'mesut_ozil'), 'Özil: 5 seguidos asistiendo');
select ok(not (select ok from ts where n = 1 and key = 'mesut_ozil'), 'Özil: sin racha no');
select ok((select ok from ts where n = 2 and key = 'hombre_orquesta'), 'hombre orquesta: 4 seguidos marcando y asistiendo');
select ok(not (select ok from ts where n = 3 and key = 'hombre_orquesta'), 'hombre orquesta: solo asistir no');
select ok((select ok from ts where n = 2 and key = 'paquete_con_suerte'), 'paquete con suerte: gol y ÑVP');
select ok(not (select ok from ts where n = 3 and key = 'paquete_con_suerte'), 'paquete con suerte: ÑVP sin gol no');
select ok((select ok from ts where n = 1 and key = 'doble_personalidad'), 'doble personalidad: gol y en propia');
select ok(not (select ok from ts where n = 6 and key = 'doble_personalidad'), 'doble personalidad: en propia sin gol no');
select ok((select ok from ts where n = 1 and key = 'el_mesias'), 'mesías: 3+ goles y MVP');
select ok(not (select ok from ts where n = 5 and key = 'el_mesias'), 'mesías: MVP con 2 goles no');
select ok((select ok from ts where n = 3 and key = 'se_busca_delantero'), 'se busca delantero: 12 sin marcar');
select ok(not (select ok from ts where n = 4 and key = 'se_busca_delantero'), 'se busca delantero: 9 sin marcar no');
select ok((select ok from ts where n = 5 and key = 'el_balon_es_mio'), 'balón es mío: 10 goles sin asistir');
select ok(not (select ok from ts where n = 4 and key = 'el_balon_es_mio'), 'balón es mío: 10 goles con 1 asistencia no');
select ok((select ok from ts where n = 3 and key = 'ong_futbolistica'), 'ONG: 10 asistencias sin marcar');
select ok(not (select ok from ts where n = 7 and key = 'ong_futbolistica'), 'ONG: 9 asistencias no');
select ok(not exists (select 1 from ts where n = 1 and key in ('ancelotti', 'el_bitcoin', 'club_27') and ok),
  'familias de otras tandas siguen en false');
select is((select count(*)::int from ts where n = 1), 85, 'devuelve las 85 keys de reglas');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v2(uuid)', 'execute'), 'v2 interna');

select * from finish();
rollback;
