begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0155: trophy_occ_a. 1) casos contados a mano; 2) invariante con datos pseudoaleatorios: ok de trophy_status* <=> alguna obtención.

create temp table claves as select unnest(string_to_array('racha_7 rajado constante bocas rompepiernas nirafa torpe sergio_ramos nueve_mm pillo francotirador puskas rogerio_ceni hermanos_otra_madre impecable mala_epoca queso_suizo punteria_feria sturridge dali terminator oliver_y_benji tieso cerilla flan mal_dia capucha_al_bus hat_trick la_manita el_cartero cristiano_ronaldo mesut_ozil hombre_orquesta paquete_con_suerte doble_personalidad el_mesias se_busca_delantero el_pueblo_ha_hablado persona_non_grata montana_rusa flor_de_un_dia guatemala_guatepeor el_resucitado el_incomprendido arbol_de_navidad jekyll_hyde expediente_x forrest_gump el_encantador_de_serpientes el_espantapajaros pinocho muralla_china payaso_de_la_clase sospechoso_habitual coleccionista_desgracias nino_mimado gary_neville el_experimento mano_de_dios vestuario_contigo haz_las_maletas jugador_de_temporada hijo_prodigo mejor_desde_grada eterno_suplente casillas cajero_automatico el_7_1 neuer_mercadillo san_iker ciudadano_ejemplar servicio_comunitario seis_seis_seis numero_bestia neo el_innombrable santisima_trinidad circulo_de_la_vida encefalograma_plano', ' ')) key;
select is((select count(*)::int from claves c join public.trophies t using (key) where t.mode in ('event', 'accum')), 79, '79 claves del catálogo, todas de suceso o acumulación');
select is((select count(*)::int from claves c join public.trophies t using (key)
            where t.mode = 'event' and position('''' || c.key || ''', 3' in pg_get_functiondef('public.trophy_occ_a(uuid)'::regprocedure)) > 0), 0,
  'ningún trofeo de suceso va por bloques');
select ok(not has_function_privilege('authenticated', 'public.trophy_occ_a(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.trophy_occ_a(uuid)', 'execute'), 'interna, sin grants');
select ok((select prosecdef and proconfig @> array['search_path=""'] from pg_proc where oid = 'public.trophy_occ_a(uuid)'::regprocedure), 'definer y search_path vacío');

delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', '2001-01-01', '2002-06-30'), (982, '2002/03', '2002-07-01', '2003-06-30');

-- p1..p12: jugadores con cuenta. mt(i): partido i. h(): azar reproducible en [0, 1).
create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1540000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.mt(i int) returns uuid language sql immutable as $$ select ('c1540000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.h(t text) returns float8 language sql immutable as $$ select ('x' || substr(md5(t), 1, 7))::bit(28)::int / 268435456.0 $$;
insert into auth.users (id, email) select ('a1540000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x154' || i || '@rajitapp.vercel.app' from generate_series(1, 12) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.pl(i), ('a1540000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x154_' || i, 'X154 ' || i, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 12) i;
select set_config('request.jwt.claims', '{"sub":"a1540000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Partido i (día i desde el 1-1-2001) terminado y con votación cerrada.
create function pg_temp.partido(i int, gf int default 1, ga int default 1, liga boolean default true) returns void language sql as $$
  insert into public.matches (id, opponent, played_on, jornada, goals_for, goals_against, voting_closes_at, published, finished)
  values (pg_temp.mt(i), 'Rival', date '2001-01-01' + i, case when liga then i end, gf, ga, now() - interval '1 day', true, true) $$;
-- 3 recibos por partido: siempre después de las alineaciones, que se cierran con votos.
create function pg_temp.recibos() returns void language sql as $$
  insert into public.ballots (match_id, voter_id) select m.id, pg_temp.pl(v) from public.matches m, generate_series(1, 3) v $$;
create function pg_temp.juega(i int, p int, gk boolean default false, tit boolean default true) returns void language sql as $$
  insert into public.attendance (match_id, player_id, role, starter, goalkeeper) values (pg_temp.mt(i), pg_temp.pl(p), 'played', tit, gk) $$;
-- Tres notas iguales a p, con las mismas chapas.
create function pg_temp.nota(i int, p int, s numeric, b text[] default '{}') returns void language sql as $$
  insert into public.ratings (match_id, target_id, kind, score, badges) select pg_temp.mt(i), pg_temp.pl(p), 'player', s, b from generate_series(1, 3) $$;
create function pg_temp.premio(i int, p int, a public.award) returns void language sql as $$
  insert into public.award_votes (match_id, award, target_id) values (pg_temp.mt(i), a, pg_temp.pl(p)) $$;
create function pg_temp.n(p int, k text) returns int language sql as $$
  select count(*)::int from public.trophy_occ_a(pg_temp.pl(p)) o where o.trophy_key = k $$;
-- Partidos (número) en los que se fechan las obtenciones.
create function pg_temp.en(p int, k text) returns text language sql as $$
  select string_agg((o.effective_on - date '2001-01-01')::text, ' ' order by o.effective_on, o.occ_key) from public.trophy_occ_a(pg_temp.pl(p)) o where o.trophy_key = k $$;

savepoint base;

-- Constante: 4/5/6/9/10/15/20 seguidos.
do $$ begin perform pg_temp.partido(i), pg_temp.juega(i, 1) from generate_series(1, 20) i; end $$;
create temp table cons (n int, got int);
do $$ declare v int; begin
  foreach v in array array[20, 15, 10, 9, 6, 5, 4] loop
    delete from public.matches where played_on > date '2001-01-01' + v;
    insert into cons values (v, pg_temp.n(1, 'constante'));
  end loop;
end $$;
select is((select string_agg(n || ':' || got, ' ' order by n) from cons), '4:0 5:1 6:1 9:1 10:2 15:3 20:4', 'Constante: bloques de 5 sin solape');
rollback to base;

-- 9 seguidos + ausencia + 1: el resto se pierde. La falta la juega p2.
do $$ begin
  perform pg_temp.partido(i), pg_temp.juega(i, 2) from generate_series(1, 11) i;
  perform pg_temp.juega(i, 1) from generate_series(1, 11) i where i <> 10;
end $$;
select is(pg_temp.en(1, 'constante'), '5', '9 + ausencia + 1 = una, en la J5');
select is(pg_temp.en(2, 'constante'), '5 10', 'el compañero, dos');
select is((select string_agg(occ_key, ' ' order by occ_key) from public.trophy_occ_a(pg_temp.pl(2)) where trophy_key = 'constante'), 'b1 b2', 'claves de bloque');
select is((select string_agg(distinct season_id::text, ' ') from public.trophy_occ_a(pg_temp.pl(2))), '981', 'temporada del partido');
select is(pg_temp.n(1, 'jugador_de_temporada'), 0, 'una falta no son tres');
rollback to base;

-- Informes: un suceso, una obtención. Rectificar anula; anular no borra.
do $$ begin
  perform pg_temp.partido(i, 6, 1), pg_temp.juega(i, 1), pg_temp.juega(i, 2), pg_temp.juega(i, 3) from generate_series(1, 7) i;
  insert into public.match_reports (match_id, player_id, goals, pen_scored, assists, red_card, red_reason) values
    (pg_temp.mt(1), pg_temp.pl(1), 5, 2, 1, true, 'hablar'), (pg_temp.mt(2), pg_temp.pl(1), 3, 0, 0, false, null),
    (pg_temp.mt(3), pg_temp.pl(1), 1, 0, 0, false, null), (pg_temp.mt(4), pg_temp.pl(1), 1, 0, 0, false, null),
    (pg_temp.mt(5), pg_temp.pl(1), 1, 0, 0, false, null), (pg_temp.mt(6), pg_temp.pl(1), 1, 0, 0, false, null);
  insert into public.match_assists (match_id, assister_id, scorer_id, n, counted) values
    (pg_temp.mt(1), pg_temp.pl(2), pg_temp.pl(1), 5, 5), (pg_temp.mt(1), pg_temp.pl(1), pg_temp.pl(2), 1, 1), (pg_temp.mt(2), pg_temp.pl(2), pg_temp.pl(1), 4, 4),
    (pg_temp.mt(3), pg_temp.pl(2), pg_temp.pl(1), 12, 12), (pg_temp.mt(4), pg_temp.pl(2), pg_temp.pl(3), 9, 0);
end $$;
select is((select string_agg(occ_key, ' ' order by occ_key) from public.trophy_occ_a(pg_temp.pl(1)) where trophy_key = 'nueve_mm'),
  pg_temp.mt(1) || ':1 ' || pg_temp.mt(1) || ':2', 'dos penaltis en un partido = dos');
select is(pg_temp.en(1, 'hat_trick') || '|' || pg_temp.en(1, 'la_manita'), '1 2|1', 'hat-trick y manita: uno por partido');
select is(pg_temp.en(1, 'cristiano_ronaldo'), '5', 'marcar en 6 seguidos = un bloque');
select is(pg_temp.en(1, 'santisima_trinidad') || pg_temp.en(1, 'bocas') || coalesce(pg_temp.en(1, 'rompepiernas'), '-'), '11-', 'gol, asistencia y roja; motivo de la roja');
select is(pg_temp.en(2, 'hermanos_otra_madre'), '3 3', '21 asistencias a un compañero = dos bloques, ambos en el partido que cruza 10 y 20');
select is(pg_temp.en(1, 'circulo_de_la_vida') || pg_temp.en(2, 'circulo_de_la_vida'), '11', 'asistencias cruzadas: los dos');
do $$ begin perform public.trophies_sync(pg_temp.pl(1)); end $$;
select is((select mode || grade || ':' || n from public.my_trophies(2001) where key = 'nueve_mm'), 'event1:2', 'my_trophies cuenta las dos');
update public.match_reports set pen_scored = 1 where match_id = pg_temp.mt(1) and player_id = pg_temp.pl(1);
do $$ begin perform public.trophies_sync(pg_temp.pl(1)); end $$;
select is((select count(*) || '/' || count(*) filter (where voided_at is null) from public.trophy_occurrences where player_id = pg_temp.pl(1) and trophy_key = 'nueve_mm'), '2/1',
  'de 2 a 1: una anulada, ninguna borrada');
create temp table foto as select * from public.trophy_occurrences;
do $$ begin perform public.trophies_sync(pg_temp.pl(1)); end $$;
select is_empty($$(select * from foto except select * from public.trophy_occurrences) union all (select * from public.trophy_occurrences except select * from foto)$$, 'sincronizar otra vez no cambia nada');
update public.matches set finished = false where id = pg_temp.mt(1);
update public.matches set cancelled = true where id = pg_temp.mt(1);
select is(coalesce(pg_temp.en(1, 'nueve_mm'), '-') || pg_temp.en(1, 'hat_trick') || coalesce(pg_temp.en(1, 'circulo_de_la_vida'), '-'), '-2-', 'partido cancelado: fuera');
rollback to base;

-- 30 goles en el año: Pitichi sigue siendo uno (genérico de 0154).
do $$ begin
  perform pg_temp.partido(1, 30, 0), pg_temp.juega(1, 1);
  insert into public.match_reports (match_id, player_id, goals) values (pg_temp.mt(1), pg_temp.pl(1), 30);
  perform public.trophies_sync(pg_temp.pl(1));
end $$;
select is((select string_agg(occ_key, ' ') from public.trophy_occurrences where player_id = pg_temp.pl(1) and trophy_key = 'pitichi' and voided_at is null), 'y2001', 'Pitichi: uno al año');
rollback to base;

-- Restos por compañero: 9 a uno y 9 a otro no son un bloque.
do $$ begin
  perform pg_temp.partido(1, 18, 0), pg_temp.juega(1, 1), pg_temp.juega(1, 2), pg_temp.juega(1, 3);
  insert into public.match_assists (match_id, assister_id, scorer_id, n, counted) values
    (pg_temp.mt(1), pg_temp.pl(1), pg_temp.pl(2), 9, 9), (pg_temp.mt(1), pg_temp.pl(1), pg_temp.pl(3), 9, 9);
end $$;
select is(pg_temp.n(1, 'hermanos_otra_madre'), 0, 'los restos no se mezclan entre compañeros');
rollback to base;

-- Votos recibidos. p1: 9 9 9 | 4 4 4 9(MVP) | 2 | 9 | -2(ÑVP). p2 pone el resto de notas.
do $$ declare s numeric[] := array[9, 9, 9, 4, 4, 4, 9, 2, 9, -2]; begin
  perform pg_temp.partido(i), pg_temp.juega(i, 1), pg_temp.juega(i, 2), pg_temp.nota(i, 1, s[i], array['coladero', 'desaparecido', 'mago']), pg_temp.nota(i, 2, 6)
     from generate_series(1, 10) i;
  perform pg_temp.premio(7, 1, 'mvp'), pg_temp.premio(10, 1, 'vaya_dia'), pg_temp.premio(9, 1, 'mvp');
  perform pg_temp.recibos();
end $$;
select is(pg_temp.en(1, 'racha_7'), '3', 'tres de 7 o más');
select is(pg_temp.en(1, 'encefalograma_plano'), '3 6', 'misma nota: tramo de nueves y tramo de cuatros');
select is(pg_temp.en(2, 'encefalograma_plano'), '3 6 9', 'diez iguales = tres bloques');
select is(pg_temp.en(1, 'mala_epoca'), '6', 'cinco medias bajas = un bloque de 3');
select is(pg_temp.en(1, 'flor_de_un_dia'), '7', 'MVP tras tres malas');
select is(pg_temp.en(1, 'el_resucitado'), '9', 'de menos de 3 a más de 8, en el segundo');
select is(pg_temp.en(1, 'montana_rusa'), '10', 'MVP y ÑVP seguidos');
select is(pg_temp.en(1, 'rajado') || pg_temp.en(1, 'el_innombrable') || pg_temp.en(1, 'numero_bestia'), '101010', 'media negativa');
select is(pg_temp.en(1, 'queso_suizo'), '10', '30 chapas justas');
select is(pg_temp.en(1, 'sospechoso_habitual'), '5 5 10 10', 'misma chapa negativa: un bloque por chapa y tramo');
select is(pg_temp.n(1, 'impecable'), 0, 'sin dieces');
-- Con dos recibos los resultados dejan de ser visibles.
delete from public.ballots where match_id = pg_temp.mt(10) and voter_id = pg_temp.pl(3);
select is(coalesce(pg_temp.en(1, 'rajado'), '-') || coalesce(pg_temp.en(1, 'queso_suizo'), '-'), '--', 'por debajo del umbral, nada');
rollback to base;

-- Faltas, grada, DT y portería.
do $$ begin
  perform pg_temp.partido(i, 0, 5), pg_temp.juega(i, 2), pg_temp.nota(i, 2, 4), pg_temp.nota(i, 3, 4), pg_temp.nota(i, 4, 4) from generate_series(1, 10) i;
  perform pg_temp.juega(i, 1) from unnest(array[1, 8]) i;
  perform pg_temp.nota(8, 1, 1), pg_temp.premio(8, 1, 'vaya_dia');
  insert into public.match_signups (match_id, player_id, status, signup_role) select pg_temp.mt(i), pg_temp.pl(1), 'attended', 'spectator' from generate_series(5, 7) i;
  update public.matches set coach_player_id = pg_temp.pl(5) where played_on <= date '2001-01-01' + 10;
  perform pg_temp.partido(i, 5, 0), pg_temp.juega(i, 6, true) from generate_series(11, 17) i;
  update public.matches set coach_player_id = pg_temp.pl(5) where id = pg_temp.mt(11);
  perform pg_temp.recibos();
end $$;
select is(pg_temp.en(1, 'jugador_de_temporada'), '4 7 11 14 17', 'faltar a 6 = dos bloques; a 9, tres');
select is(pg_temp.en(1, 'hijo_prodigo'), '8', 'vuelve tras 6 faltas');
select is(pg_temp.en(1, 'mejor_desde_grada'), '8', 'ÑVP tras tres jornadas en la grada');
select is(pg_temp.en(5, 'gary_neville'), '5 10', 'diez derrotas seguidas = dos');
select is(pg_temp.n(5, 'el_experimento') || '|' || pg_temp.en(5, 'mano_de_dios') || '|' || pg_temp.n(5, 'haz_las_maletas'), '10|11|10', 'goleadas y vestuario hundido');
select is(pg_temp.en(6, 'casillas'), '13 16', 'siete porterías a cero = dos bloques de 3');
rollback to base;

-- Las tres que el azar de abajo no produce: 6,66 de media (16 notas), un 10 con una negativa y vestuario entero por encima de 7.
do $$ begin
  perform pg_temp.partido(1, 2, 1), pg_temp.juega(1, 1), pg_temp.juega(1, 2), pg_temp.juega(1, 3);
  perform pg_temp.partido(2, 2, 1), pg_temp.juega(2, 1), pg_temp.juega(2, 2), pg_temp.juega(2, 3);
  update public.matches set coach_player_id = pg_temp.pl(5) where id in (pg_temp.mt(1), pg_temp.mt(2));
  insert into public.ratings (match_id, target_id, kind, score)
  select pg_temp.mt(1), pg_temp.pl(1), 'player'::public.rating_kind, case when i <= 11 then 6.5 else 7 end from generate_series(1, 16) i
  union all select pg_temp.mt(1), pg_temp.pl(2), 'player', s from unnest(array[10, 5, -1]) s;
  perform pg_temp.nota(1, 3, 8), pg_temp.nota(2, 1, 8), pg_temp.nota(2, 2, 7.5), pg_temp.nota(2, 3, 9);
  perform pg_temp.recibos();
end $$;
select is(pg_temp.en(1, 'seis_seis_seis') || pg_temp.en(2, 'el_incomprendido') || pg_temp.en(5, 'vestuario_contigo'), '112', '6,66, incomprendido y vestuario');
select ok((select bool_and(v.ok) from (values (1, 'seis_seis_seis'), (2, 'el_incomprendido'), (5, 'vestuario_contigo')) x(p, k),
             lateral public.trophy_status_v2(pg_temp.pl(x.p)) v where v.key = x.k), 'y trophy_status_v2 coincide');
rollback to base;

-- Constante es por año natural: 3 + 3 partidos a caballo de dos años no son 5 seguidos.
do $$ begin perform pg_temp.partido(i, 1, 1), pg_temp.juega(i, 1), pg_temp.nota(i, 1, 8) from generate_series(362, 367) i; perform pg_temp.recibos(); end $$;
select is(pg_temp.n(1, 'constante') || '|' || pg_temp.en(1, 'racha_7'), '0|364 367', 'constante y racha de 7 no cruzan el año, como hoy');
rollback to base;

-- 2. Datos pseudoaleatorios: 80 partidos en dos temporadas y tres años naturales, con fechas repetidas y partidos cancelados,
-- sin terminar o sin umbral. El jugador i tiene su propio carácter para que salgan también las rachas largas.
insert into public.matches (id, opponent, played_on, jornada, goals_for, goals_against, coach_player_id, voting_closes_at, published, finished, cancelled)
select pg_temp.mt(i), 'Rival', date '2001-06-01' + (i / 2) * 15, case when i % 5 <> 0 then i end,
       floor(pg_temp.h('gf' || i) ^ 2 * 9), case when i between 20 and 27 then 0 else floor(pg_temp.h('ga' || i) ^ 2 * 12) end,
       case when i % 3 <> 0 then pg_temp.pl(10 + i % 2) end,
       now() - interval '1 day' + case when i % 19 = 0 then interval '9 days' else interval '0' end,
       i % 23 <> 0, i % 13 <> 0, i % 13 = 0 and i % 2 = 0
  from generate_series(1, 80) i;
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select pg_temp.mt(i), pg_temp.pl(p), 'played', p <> 7 and pg_temp.h('s' || i || p) > 0.3 and i % 11 <> 0, p = 9 or (p = 8 and i % 4 = 0)
  from generate_series(1, 80) i, generate_series(1, 12) p
 where pg_temp.h('a' || i || p) < case when p in (1, 7, 9) then 0.97 when p = 6 then 0.2 else 0.75 end;
insert into public.match_signups (match_id, player_id, status, signup_role)
select pg_temp.mt(i), pg_temp.pl(p), 'attended', 'spectator' from generate_series(1, 80) i, generate_series(1, 12) p
 where not exists (select 1 from public.attendance a where a.match_id = pg_temp.mt(i) and a.player_id = pg_temp.pl(p)) and i % 13 <> 0 and pg_temp.h('e' || i || p) < 0.9;
insert into public.match_reports (match_id, player_id, goals, assists, own_goals, yellow_cards, red_card, red_reason, pen_committed, pen_missed, pen_scored, pen_won, fk_goals, bicycle_goals, goals_conceded)
select a.match_id, a.player_id, pk + fk + bi + floor(pg_temp.h('g' || s) ^ 2 * case when a.player_id = pg_temp.pl(2) then 7 when a.player_id in (pg_temp.pl(1), pg_temp.pl(7)) then 1 else 3 end)
         + (a.player_id = pg_temp.pl(2))::int,
       floor(pg_temp.h('as' || s) ^ 2 * 5) + (a.player_id = pg_temp.pl(2))::int, (pg_temp.h('og' || s) > 0.93)::int, (pg_temp.h('y' || s) > 0.8 and a.player_id <> pg_temp.pl(1))::int, red,
       case when red then (array['hablar', 'patada', 'otra'])[1 + floor(pg_temp.h('rr' || s) * 3)::int] end,
       floor(pg_temp.h('pc' || s) ^ 6 * 3), floor(pg_temp.h('pm' || s) ^ 6 * 3), pk, floor(pg_temp.h('pw' || s) ^ 6 * 3), fk, bi,
       case when a.goalkeeper then floor(pg_temp.h('gc' || s) ^ 2 * 13) else 0 end
  from (select a.*, a.match_id::text || a.player_id s from public.attendance a) a
  cross join lateral (select (pg_temp.h('pk' || s) > 0.9)::int + (pg_temp.h('pk' || s) > 0.97)::int pk, (pg_temp.h('fk' || s) > 0.95)::int fk,
                             (pg_temp.h('bi' || s) > 0.97)::int bi, pg_temp.h('red' || s) > 0.9 and a.player_id <> pg_temp.pl(1) red) x
 where pg_temp.h('rep' || s) < 0.95;
insert into public.match_assists (match_id, assister_id, scorer_id, n, counted)
select a.match_id, a.player_id, b.player_id, 2, floor(pg_temp.h('c' || a.match_id || a.player_id || b.player_id) * 3)
  from public.attendance a join public.attendance b on b.match_id = a.match_id and b.player_id <> a.player_id
 where pg_temp.h('ma' || a.match_id || a.player_id || b.player_id) < 0.12;
-- Una nota común por jugador y partido la mitad de las veces; extremos frecuentes; p3 siempre 6 y p4 con dientes de sierra.
insert into public.ratings (match_id, target_id, kind, score, badges)
select a.match_id, a.player_id, 'player', case when a.player_id = pg_temp.pl(3) then 6 when pg_temp.h('k' || s) < 0.5 then base.v
         else least(10, greatest(-2, base.v + floor(pg_temp.h('d' || s || r) * 12) - 6)) end,
       array(select b.key from (select b.key, pg_temp.h('b' || s || r || b.key) o from public.badges b
                                 where (a.player_id not in (pg_temp.pl(1), pg_temp.pl(3), pg_temp.pl(7)) or
                                        b.key = any (case a.player_id when pg_temp.pl(1) then array['pulmon', 'muro', 'animador', 'salvador', 'manos_hierro', 'mago', 'arquitecto']
                                                                      when pg_temp.pl(3) then array['coladero', 'escopeta', 'desaparecido', 'fundido', 'mecha_corta', 'mantequilla']
                                                                      else array['turra', 'inofensivo', 'dos_zurdos'] end))) b order by b.o limit 3)
  from (select a.*, a.match_id::text || a.player_id s from public.attendance a) a
  cross join generate_series(1, 6) r
  cross join lateral (select (array[-2, -2, 0, 2, 4, 4.5, 6, 7, 8, 9, 10, 10])[1 + floor(pg_temp.h('v' || s) * 12)::int] v) base
 where r <= 3 or pg_temp.h('nr' || s || r) < 0.5;
insert into public.award_votes (match_id, award, target_id)
select a.match_id, w.a::public.award, a.player_id
  from public.attendance a cross join (values ('mvp'), ('dandy'), ('vaya_dia')) w(a) cross join generate_series(1, 2) i
 where pg_temp.h('aw' || w.a || a.match_id || a.player_id || i) < 0.4;
insert into public.ballots (match_id, voter_id)
select m.id, pg_temp.pl(v) from public.matches m, generate_series(1, 6) v where not m.cancelled and (v < 3 or pg_temp.h('b' || m.id) > 0.05);

create temp table oks as
  select p, ts.key from generate_series(1, 12) p, generate_series(2001, 2004) y, lateral public.trophy_status(pg_temp.pl(p), y) ts where ts.ok
  union select p, v.key from generate_series(1, 12) p, lateral public.trophy_status_v2(pg_temp.pl(p)) v where v.ok;
delete from oks where key not in (select key from claves);
create temp table occ as select * from public.trophy_occ_a(null);
select is_empty($$select p, key from oks except select right(player_id::text, 12)::int, trophy_key from occ$$, 'conseguido => alguna obtención');
select is_empty($$select right(player_id::text, 12)::int, trophy_key from occ except select p, key from oks$$, 'obtención => conseguido');
select cmp_ok((select count(distinct key)::int from oks), '>=', 65, 'los datos ejercitan la mayoría de las reglas');
select is_empty($$select 1 from occ group by player_id, trophy_key, occ_key having count(*) > 1$$, 'sin claves repetidas');
select is_empty($$select 1 from occ where match_id is null or season_id is null or effective_on is null$$, 'todas con partido, temporada y fecha');
select is_empty($$select 1 from occ o join public.trophies t on t.key = o.trophy_key
                   where t.mode is distinct from case when o.occ_key like 'b%' and length(o.occ_key) < 8 then 'accum' else 'event' end$$, 'bloques en acumulados, partidos en sucesos');
select is_empty($$(select * from occ except select o.* from generate_series(1, 12) p, lateral public.trophy_occ_a(pg_temp.pl(p)) o)
        union all (select o.* from generate_series(1, 12) p, lateral public.trophy_occ_a(pg_temp.pl(p)) o except select * from occ)$$, 'todos a la vez = uno a uno');

-- Nadie pierde ni gana trofeos al sincronizar.
-- my_trophies va primero: rellena la caché de récords de la que salen algunos trofeos.
create temp table mios as select key, unlocked_at from public.my_trophies(2001);
do $$ begin perform public.trophy_grant(pg_temp.pl(p)) from generate_series(1, 3) p; end $$;
create temp table antes as select player_id, trophy_key, unlocked_at from public.player_trophies;
do $$ begin perform public.trophies_sync(pg_temp.pl(p)) from generate_series(1, 3) p; end $$;
select is_empty($$(select * from antes except select player_id, trophy_key, unlocked_at from public.player_trophies)
        union all (select player_id, trophy_key, unlocked_at from public.player_trophies except select * from antes)$$, 'player_trophies, idéntico');
select is_empty($$(select * from mios except select key, unlocked_at from public.my_trophies(2001))
        union all (select key, unlocked_at from public.my_trophies(2001) except select * from mios)$$, 'my_trophies: mismas claves y fechas');
select is_empty($$select 1 from public.trophy_occurrences where voided_at is null and occ_key = 'legacy' and trophy_key in (select key from claves)$$, 'ninguna de las 79 queda en legacy');

select * from finish();
rollback;
