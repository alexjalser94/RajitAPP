begin;
create extension if not exists pgtap with schema extensions;
select plan(21);

-- 0087: trofeos de entrenador (DT). 23 partidos de 2001.
-- DT p8: J1-J7 (W1-0, W1-0, W2-1, D0-0, W6-1, W3-0, L0-5), titulares p1-p7 y p12 suplente.
-- DT p9: J8-J12 (4 derrotas y empate). DT p10: J13-J18 (W1-0, W1-0, W2-0, W2-0, L0-4, W4-0),
-- titulares p1-p6 (p6 suplente J15-J16) y p13 (titular J13-J16, suplente J17-J18). DT p11: J19-J23 (5 derrotas).
delete from public.matches;
insert into auth.users (id, email)
select ('a8730000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'dt' || n || '@rajitapp.vercel.app' from generate_series(1, 13) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8730000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a8730000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'dt' || n, 'DT' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 13) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against,
                            coach_player_id, voting_closes_at, created_by)
select ('c8730000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, date '2001-01-01' + v.m, 'R' || v.m, 900 + v.m, true, true,
       v.gf, v.ga, ('b8730000-0000-0000-0000-' || lpad(v.c::text, 12, '0'))::uuid, now() - interval '1 day',
       'b8730000-0000-0000-0000-000000000001'
  from (values (1,8,1,0), (2,8,1,0), (3,8,2,1), (4,8,0,0), (5,8,6,1), (6,8,3,0), (7,8,0,5),
               (8,9,0,1), (9,9,0,1), (10,9,0,1), (11,9,0,1), (12,9,0,0),
               (13,10,1,0), (14,10,1,0), (15,10,2,0), (16,10,2,0), (17,10,0,4), (18,10,4,0),
               (19,11,0,1), (20,11,0,1), (21,11,0,1), (22,11,0,1), (23,11,0,1)) v(m, c, gf, ga);
-- (partido, jugador, titular)
insert into public.attendance (match_id, player_id, role, starter)
select ('c8730000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8730000-0000-0000-0000-' || lpad(v.p::text, 12, '0'))::uuid, 'played', v.s
  from (select m, p, true s from generate_series(1, 7) m, generate_series(1, 7) p
        union all select m, 12, false from generate_series(1, 7) m
        union all select m, p, not (p = 6 and m in (15, 16)) from generate_series(13, 18) m, generate_series(1, 6) p
        union all select m, 13, m <= 16 from generate_series(13, 18) m
        union all select m, p, false from (values (8), (19)) x(m), generate_series(1, 3) p) v(m, p, s);
-- Votos (votación cerrada, 3 recibos): J6 p1-p3 con 8; J13 p1-p2 con 8 y p3 con 7; J19 p1-p3 con 4; J8 solo p1-p2 con 4.
insert into public.ballots (match_id, voter_id)
select ('c8730000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8730000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid
  from (values (6), (13), (19), (8)) x(n), generate_series(1, 3) p;
insert into public.ratings (match_id, target_id, kind, score)
select ('c8730000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8730000-0000-0000-0000-' || lpad(v.p::text, 12, '0'))::uuid, 'player', v.s
  from (values (6,1,8), (6,2,8), (6,3,8), (13,1,8), (13,2,8), (13,3,7),
               (19,1,4), (19,2,4), (19,3,4), (8,1,4), (8,2,4)) v(m, p, s), generate_series(1, 3);

select set_config('request.jwt.claims', '{"sub":"a8730000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 13) p(n),
       lateral public.trophy_status_v2(('b8730000-0000-0000-0000-' || lpad(p.n::text, 12, '0'))::uuid) t;

select ok((select ok from ts where n = 8 and key = 'el_cholo'), 'Cholo: 3 victorias por un gol');
select ok(not (select ok from ts where n = 10 and key = 'el_cholo'), 'Cholo: 2 victorias por un gol no');
select ok((select ok from ts where n = 8 and key = 'ancelotti'), 'Ancelotti: 5 victorias sin perder (el empate no corta)');
select ok(not (select ok from ts where n = 10 and key = 'ancelotti'), 'Ancelotti: 4 victorias y derrota no');
select ok((select ok from ts where n = 11 and key = 'gary_neville'), 'Gary Neville: 5 derrotas seguidas');
select ok(not (select ok from ts where n = 9 and key = 'gary_neville'), 'Gary Neville: 4 derrotas no');
select ok((select ok from ts where n = 8 and key = 'el_experimento'), 'experimento: perder por 5');
select ok(not (select ok from ts where n = 10 and key = 'el_experimento'), 'experimento: perder por 4 no');
select ok((select ok from ts where n = 8 and key = 'mano_de_dios'), 'mano de Dios: ganar por 5');
select ok(not (select ok from ts where n = 10 and key = 'mano_de_dios'), 'mano de Dios: ganar por 4 no');
select ok((select ok from ts where n = 1 and key = 'el_enchufado'), 'enchufado: 7 veces titular con p8');
select ok(not (select ok from ts where n = 13 and key = 'el_enchufado'), 'enchufado: 4 veces titular no');
select ok((select ok from ts where n = 12 and key = 'veto_presidencial'), 'veto: 7 veces suplente con p8');
select ok(not (select ok from ts where n = 13 and key = 'veto_presidencial'), 'veto: 2 veces suplente no');
select ok((select ok from ts where n = 8 and key = 'amiguismo_institucional'), 'amiguismo: mismo siete en 7 partidos');
select ok(not (select ok from ts where n = 10 and key = 'amiguismo_institucional'), 'amiguismo: mismo siete solo 2 veces (o 6 titulares) no');
select ok((select ok from ts where n = 8 and key = 'vestuario_contigo'), 'vestuario: victoria con todos > 7');
select ok(not (select ok from ts where n = 10 and key = 'vestuario_contigo'), 'vestuario: un 7 no');
select ok((select ok from ts where n = 11 and key = 'haz_las_maletas'), 'maletas: derrota con todos < 5');
select ok(not (select ok from ts where n = 9 and key = 'haz_las_maletas'), 'maletas: solo 2 medias visibles no');
select ok(not exists (select 1 from ts where n = 1 and key in ('el_cholo', 'ancelotti', 'mano_de_dios') and ok),
  'un jugador sin partidos de DT no gana trofeos de DT');

select * from finish();
rollback;
