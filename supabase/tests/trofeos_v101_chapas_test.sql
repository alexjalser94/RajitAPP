begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

-- 0087: trofeos de chapas. 12 partidos de 2001 cerrados con 5 recibos; 19 jugadores; nota 6.
delete from public.matches;
insert into auth.users (id, email)
select ('a8750000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'ch' || n || '@rajitapp.vercel.app' from generate_series(1, 19) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8750000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a8750000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'ch' || n, 'CH' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 19) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c8750000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       1, 0, now() - interval '1 day', 'b8750000-0000-0000-0000-000000000001'
  from generate_series(1, 12) n;
insert into public.attendance (match_id, player_id, role)
select ('c8750000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8750000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid, 'played'
  from generate_series(1, 12) n, generate_series(1, 19) p;
insert into public.ballots (match_id, voter_id)
select ('c8750000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8750000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid
  from generate_series(1, 12) n, generate_series(1, 5) p;

-- (partido, jugador, chapas de una valoración, nº de valoraciones iguales).
create temp table fx (m int, p int, b text[], c int);
insert into fx values
  -- p1 30 pulmón (J1-J10 x 3); p2 29 (J10 con una sin chapa).
  (1,1,'{pulmon}',3),(2,1,'{pulmon}',3),(3,1,'{pulmon}',3),(4,1,'{pulmon}',3),(5,1,'{pulmon}',3),
  (6,1,'{pulmon}',3),(7,1,'{pulmon}',3),(8,1,'{pulmon}',3),(9,1,'{pulmon}',3),(10,1,'{pulmon}',3),
  (1,2,'{pulmon}',3),(2,2,'{pulmon}',3),(3,2,'{pulmon}',3),(4,2,'{pulmon}',3),(5,2,'{pulmon}',3),
  (6,2,'{pulmon}',3),(7,2,'{pulmon}',3),(8,2,'{pulmon}',3),(9,2,'{pulmon}',3),(10,2,'{pulmon}',2),(10,2,'{}',1),
  -- árbol: 5 distintas vs 4.
  (1,3,'{pulmon,killer,salvador}',1),(1,3,'{muro,animador}',1),(1,3,'{}',1),
  (1,4,'{pulmon,killer,salvador}',1),(1,4,'{muro,pulmon}',1),(1,4,'{}',1),
  -- jekyll: 3+3 vs 3+2.
  (1,5,'{pulmon,killer,coladero}',1),(1,5,'{salvador,desaparecido,fundido}',1),(1,5,'{}',1),
  (1,6,'{pulmon,killer,coladero}',1),(1,6,'{salvador,desaparecido}',1),(1,6,'{}',1),
  -- expediente X: 5 desaparecido vs 4; con 2 valoraciones (< k) no cuenta.
  (1,7,'{desaparecido}',5),
  (1,8,'{desaparecido}',4),(1,8,'{}',1),
  -- p19: 6 distintas en J12 con 2 valoraciones (< k): no cuenta.
  (12,19,'{pulmon,killer,salvador}',1),(12,19,'{muro,animador,coladero}',1),
  -- sospechoso: tortuga en J1-J5 vs J1-J4 y J6 (J5 sin ella).
  (1,9,'{tortuga}',3),(2,9,'{tortuga}',3),(3,9,'{tortuga}',3),(4,9,'{tortuga}',3),(5,9,'{tortuga}',3),
  (1,10,'{tortuga}',3),(2,10,'{tortuga}',3),(3,10,'{tortuga}',3),(4,10,'{tortuga}',3),(5,10,'{}',3),(6,10,'{tortuga}',3),
  -- 100 negativas (J1-J7 x 5 x 3 = 105) vs 99; igual para positivas.
  (1,14,'{coladero,fundido,tortuga}',5),(2,14,'{coladero,fundido,tortuga}',5),(3,14,'{coladero,fundido,tortuga}',5),
  (4,14,'{coladero,fundido,tortuga}',5),(5,14,'{coladero,fundido,tortuga}',5),(6,14,'{coladero,fundido,tortuga}',5),
  (7,14,'{coladero,fundido,tortuga}',5),
  (1,15,'{coladero,fundido,tortuga}',5),(2,15,'{coladero,fundido,tortuga}',5),(3,15,'{coladero,fundido,tortuga}',5),
  (4,15,'{coladero,fundido,tortuga}',5),(5,15,'{coladero,fundido,tortuga}',5),(6,15,'{coladero,fundido,tortuga}',5),
  (7,15,'{coladero,fundido,tortuga}',3),
  (1,16,'{pulmon,killer,muro}',5),(2,16,'{pulmon,killer,muro}',5),(3,16,'{pulmon,killer,muro}',5),
  (4,16,'{pulmon,killer,muro}',5),(5,16,'{pulmon,killer,muro}',5),(6,16,'{pulmon,killer,muro}',5),
  (7,16,'{pulmon,killer,muro}',5),
  (1,17,'{pulmon,killer,muro}',5),(2,17,'{pulmon,killer,muro}',5),(3,17,'{pulmon,killer,muro}',5),
  (4,17,'{pulmon,killer,muro}',5),(5,17,'{pulmon,killer,muro}',5),(6,17,'{pulmon,killer,muro}',5),
  (7,17,'{pulmon,killer,muro}',3);
-- p11 todas las chapas; p12 todas las negativas; p13 todas las positivas menos una. 3 por valoración,
-- 5 valoraciones por partido (relleno sin chapas).
insert into fx
select j / 5 + 1, q.p, coalesce(g.arr, '{}'), 1
  from (values (11, null::text, null::text), (12, 'negative', null), (13, 'positive', 'pulmon')) q(p, kind, skip)
  cross join generate_series(0, 14) j
  left join lateral (select array_agg(b.key) arr from (
          select b.key, (row_number() over (order by b.key) - 1) / 3 grp from public.badges b
           where (q.kind is null or b.kind::text = q.kind) and b.key is distinct from q.skip) b
         where b.grp = j) g on true;
-- p18: 30 de turra, inofensivo, dos_zurdos, muro y animador (J1-J12, 5 valoraciones).
insert into fx select n, 18, '{turra,inofensivo,dos_zurdos}', 3 from generate_series(1, 10) n;
insert into fx select n, 18, '{muro,animador}', 3 from generate_series(1, 10) n where n > 1;
insert into fx values (11, 18, '{muro,animador}', 3);

insert into public.ratings (match_id, target_id, kind, score, badges)
select ('c8750000-0000-0000-0000-' || lpad(fx.m::text, 12, '0'))::uuid, ('b8750000-0000-0000-0000-' || lpad(fx.p::text, 12, '0'))::uuid,
       'player', 6, fx.b
  from fx, generate_series(1, fx.c);

select set_config('request.jwt.claims', '{"sub":"a8750000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 19) p(n),
       lateral public.trophy_status_v2(('b8750000-0000-0000-0000-' || lpad(p.n::text, 12, '0'))::uuid) t;

select ok((select ok from ts where n = 1 and key = 'forrest_gump'), 'forrest: 30 pulmón');
select ok(not (select ok from ts where n = 2 and key = 'forrest_gump'), 'forrest: 29 no');
select ok((select bool_and(ok) from ts where n = 18 and key in
          ('el_encantador_de_serpientes', 'el_espantapajaros', 'pinocho', 'muralla_china', 'payaso_de_la_clase')),
          'turra, inofensivo, dos zurdos, muro y animador: 30');
select ok((select ok from ts where n = 3 and key = 'arbol_de_navidad'), 'árbol: 5 distintas');
select ok(not (select ok from ts where n = 4 and key = 'arbol_de_navidad'), 'árbol: 4 no');
select ok(not (select ok from ts where n = 19 and key = 'arbol_de_navidad'), 'árbol: 2 valoraciones (< k) no cuenta');
select ok((select ok from ts where n = 5 and key = 'jekyll_hyde'), 'jekyll: 3 y 3');
select ok(not (select ok from ts where n = 6 and key = 'jekyll_hyde'), 'jekyll: 3 y 2 no');
select ok((select ok from ts where n = 7 and key = 'expediente_x'), 'expediente: 5 desaparecido');
select ok(not (select ok from ts where n = 8 and key = 'expediente_x'), 'expediente: 4 no');
select ok((select ok from ts where n = 9 and key = 'sospechoso_habitual'), 'sospechoso: 5 seguidos');
select ok(not (select ok from ts where n = 10 and key = 'sospechoso_habitual'), 'sospechoso: cortado no');
select ok((select bool_and(ok) from ts where n = 11 and key in ('album_panini', 'el_calvario', 'el_nino_perfecto')), 'panini/calvario/niño perfecto: todas');
select ok((select ok from ts where n = 12 and key = 'el_calvario') and not (select ok from ts where n = 12 and key = 'album_panini'),
          'calvario sí, panini no con solo negativas');
select ok(not (select ok from ts where n = 13 and key = 'el_nino_perfecto'), 'niño perfecto: falta una');
select ok((select ok from ts where n = 14 and key = 'coleccionista_desgracias'), 'desgracias: 105');
select ok(not (select ok from ts where n = 15 and key = 'coleccionista_desgracias'), 'desgracias: 99 no');
select ok((select ok from ts where n = 16 and key = 'nino_mimado'), 'mimado: 105');
select ok(not (select ok from ts where n = 17 and key = 'nino_mimado'), 'mimado: 99 no');

select * from finish();
rollback;
