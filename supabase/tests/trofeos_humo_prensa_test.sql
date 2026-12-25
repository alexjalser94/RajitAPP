begin;
create extension if not exists pgtap with schema extensions;
select plan(70);

-- 0119: trofeos del Humómetro, de El Rajitas y corrección de cartas v2. humo_rows, premios, results_visible y las series de
-- cartas se sustituyen por stubs SOLO en esta transacción; noticias, ejemplares y ruedas son filas reales.
delete from public.matches where true;
delete from public.seasons where true;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', date '2001-08-01', date '2002-06-30'),
  (982, '2002/03', date '2002-08-01', date '2003-06-30'),
  (983, '2026/27', current_date - 100, current_date + 100);
insert into auth.users (id, email)
select ('a1190000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'hp' || n || '@rajitapp.vercel.app' from generate_series(1, 54) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b1190000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a1190000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'hp' || n, 'HP' || n, '{MC}'::public.player_position[], 'x/a.png', true from generate_series(1, 54) n;
create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b1190000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c1190000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into public.matches (id, played_on, opponent, goals_for, goals_against, published, finished, voting_closes_at)
select pg_temp.m(i), date '2001-09-01' + i, 'R' || i, 1, 0, true, true, '2001-12-01' from generate_series(1, 40) i;

-- Permisos y catálogo.
select ok(not has_function_privilege(r, f, 'execute'), r || ' no ejecuta ' || f)
  from unnest(array['anon', 'authenticated']) r,
       unnest(array['public.trophy_status_humo(uuid)', 'public.trophy_status_prensa(uuid)']) f;
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']) from pg_proc p
            where p.oid in ('public.trophy_status_humo(uuid)'::regprocedure, 'public.trophy_status_prensa(uuid)'::regprocedure,
                            'public.trophy_status_v5(uuid)'::regprocedure)), 'definer y search_path vacío');
select ok((select bool_and(pg_get_functiondef(p.oid) !~* '\m(ratings|award_votes|month_votes|ballots|card_votes|card_vote_receipts|private\.)')
             from pg_proc p where p.oid in ('public.trophy_status_humo(uuid)'::regprocedure, 'public.trophy_status_prensa(uuid)'::regprocedure,
                                            'public.trophy_status_v5(uuid)'::regprocedure)), 'no leen votos, recibos ni private');
select is((select count(*)::int from public.trophies where sort between 287 and 312 and secret and not season), 26, '26 trofeos secretos (287-312)');
select is((select count(*)::int from public.trophies where sort between 287 and 312 and negative), 9, '9 negativos nuevos');
select is((select array_agg(key order by sort) from public.trophies where sort between 287 and 312 and revocable),
          array['prensa_momento', 'prensa_rosa', 'prensa_mala', 'prensa_estrella', 'prensa_protegido'], 'revocables: solo prensa');
select is((select count(*)::int from (select label from public.trophies group by label having count(*) > 1 and max(sort) >= 287) x), 0, 'ningún nombre nuevo repetido');
select is((select array_agg(k order by k) from (select key k from public.trophy_status_humo(pg_temp.p(1)) union all
                                                select key from public.trophy_status_prensa(pg_temp.p(1))) x),
          (select array_agg(key order by key) from public.trophies where sort between 287 and 312), 'las funciones devuelven las 26 claves');

-- Humómetro. d = real - pronóstico; d null = partido sin nota real.
create temp table hr (p int, o int, d numeric, e numeric default 7, eg int default 0, rg int default 1, ea int default 0, ra int default 0,
                      sid smallint default 981, state text default 'resolved', rv smallint default 1, x_ok int);
create temp table aw (o int, award public.award, p int);
create or replace function public.humo_rows(p_match uuid default null, p_player uuid default null)
returns table (match_id uuid, player_id uuid, played_on date, jornada smallint, season_id smallint, state text, exp_rating numeric,
               exp_goals int, exp_assists int, real_rating numeric, real_goals int, real_assists int, d_rating numeric, d_goals int,
               d_assists int, label text, rules_version smallint, "position" text, extras jsonb, x_n int, x_ok int, delta numeric)
language sql stable set search_path = '' as $$
  select pg_temp.m(h.o), pg_temp.p(h.p), date '2001-09-01' + h.o, null::smallint, h.sid, h.state, h.e, h.eg, h.ea, h.e + h.d, h.rg, h.ra,
         h.d, h.rg - h.eg, h.ra - h.ea, null::text, h.rv, null::text, null::jsonb, null::int, h.x_ok, null::numeric
    from pg_temp.hr h where p_player is null or pg_temp.p(h.p) = p_player $$;
create or replace function public.match_award_winners(p_match uuid, p_live boolean)
returns table (match_id uuid, award public.award, target_id uuid) language sql stable set search_path = '' as $$
  select pg_temp.m(a.o), a.award, pg_temp.p(a.p) from pg_temp.aw a where pg_temp.m(a.o) = p_match and not p_live $$;
create or replace function public.results_visible(p_match uuid) returns boolean
language sql stable set search_path = '' as $$ select p_match <> pg_temp.m(34) $$;

insert into hr (p, o, d)
select s.p, u.o, u.d from (values
  (2, array[0.3]), (5, array[0.5, 0.5, null, 0.5, 0.5, 0.5]), (6, array[0.5, 0.5, 0.5, 0.5, 0.6, 0.5]), (7, array[-5]),
  (8, array[-4.9, -2, -2, -2, -2]), (9, array[-2, -2, -2, -2, -1.9, -2]), (10, array_fill(-3::numeric, array[5])),
  (11, array_fill(-3::numeric, array[9])), (12, array_fill(-3::numeric, array[10]) || 9::numeric), (13, array_fill(-3::numeric, array[10])),
  (14, array[3, 0, 3, 0, 3, 0, 3, 0, 3]), (15, array[3, 3, 3, 3, 2.9]), (18, array[-2, -2, -2, 0.5]), (19, array[-2, -2, -1.9, 0.5]),
  (20, array[-3, null, 3]), (21, array[-3, 1, 3]), (22, array[-1, -1, -1, -1, -1, 0.25]), (23, array[-1, -1, -1, -1, 0.25]),
  (24, array_fill(1::numeric, array[25])), (25, array_fill(1::numeric, array[24])), (26, array_fill(0.7, array[10])),
  (27, array_fill(0.7, array[9])), (28, array_fill(0.75, array[10])), (29, array_fill(0.7, array[10]))) s(p, a),
  lateral unnest(s.a::numeric[]) with ordinality u(d, o);
update hr set sid = 982 where p = 13 and o > 5;
update hr set sid = 983 where p = 29;
insert into hr (p, o, d, e, eg, rg, ea, ra) values
  (1, 1, 0.25, 7, 1, 1, 0, 0), (1, 2, null, 7, 1, 1, 0, 0),
  (3, 1, -0.25, 7, 1, 1, 0, 0), (3, 2, 0, 7, 0, 0, 2, 2), (3, 3, 0.25, 7, 0, 0, 0, 0),
  (4, 1, 0, 7, 1, 1, 0, 0), (4, 2, 0, 7, 0, 0, 0, 0), (4, 3, 0, 7, 0, 0, 0, 1),
  (16, 1, 1, 7, 3, 0, 2, 0),
  (17, 1, 1, 7, 2, 0, 1, 0), (17, 2, 1, 7, 3, 1, 2, 1), (17, 3, 1, 7, 3, null, 2, null),
  (30, 30, 1, 4.5, 0, 1, 0, 0), (31, 31, 1, 5, 0, 1, 0, 0),
  (32, 32, -1, 7, 0, 1, 0, 0), (33, 33, -1, 7, 0, 1, 0, 0), (34, 34, -1, 7, 0, 1, 0, 0), (35, 35, -1, 7, 0, 1, 0, 0);
-- v2 (0123): cuentan las 2 categorías elegidas, no goles y asistencias (null si no se eligieron).
insert into hr (p, o, d, eg, rg, ea, ra, rv, x_ok) values
  (51, 1, 0.25, null, null, null, null, 2, 2), (52, 1, 0, 1, 1, null, null, 2, 1), (53, 1, 0.26, 1, 1, 0, 0, 2, 2),
  (54, 1, 0, null, null, null, null, 2, 2), (54, 2, 0, null, null, null, null, 2, 2), (54, 3, 0, 0, 0, 0, 0, 1, null);
insert into aw values (30, 'mvp', 30), (31, 'mvp', 31), (32, 'vaya_dia', 32), (33, 'vaya_dia', 33), (34, 'vaya_dia', 34), (35, 'mvp', 35);
insert into public.match_expectations (match_id, player_id, rating, goals, assists, mvp)
select pg_temp.m(n), pg_temp.p(n), 7, 0, 0, case when n <> 33 then true end from generate_series(32, 35) n;

select is((select string_agg(replace(h.key, 'humo_', ''), ' ' order by h.key) from public.trophy_status_humo(pg_temp.p(x.p)) h where h.ok), x.k, x.d)
  from (values
  (1, 'bola calculadora primera', 'p1: error 0,25 con goles y asistencias'),
  (51, 'bola calculadora primera', 'p51: v2 con las 2 categorías'),
  (52, 'calculadora primera', 'p52: v2 con 1 de 2'),
  (53, 'primera', 'p53: v2 con las 2 pero error 0,26'),
  (54, 'bola calculadora nostradamus primera', 'p54: 2 de v2 y 1 de v1'),
  (2, 'primera', 'p2: error 0,3 no es calculadora'),
  (3, 'bola calculadora nostradamus primera', 'p3: tres bolas'),
  (4, 'bola calculadora primera', 'p4: dos bolas no son Nostradamus'),
  (5, 'primera realista', 'p5: 5 seguidos; sin nota real no corta'),
  (6, 'primera', 'p6: 4 seguidos y corte'),
  (7, 'primera promesas', 'p7: -5'),
  (8, 'primera vendedor', 'p8: -4,9 no es promesa; 5 seguidos de -2'),
  (9, 'primera', 'p9: 4 seguidos de -2 y corte'),
  (10, 'mercadillo pinocho primera vendedor', 'p10: 5 de -3'),
  (11, 'mercadillo pinocho primera vendedor', 'p11: 9 no bastan para industrial'),
  (12, 'industrial mercadillo personalidad pinocho primera vendedor', 'p12: industrial en algún momento'),
  (13, 'mercadillo pinocho primera vendedor', 'p13: industrial no suma temporadas'),
  (14, 'calculadora perfil_bajo primera', 'p14: 5 de +3 no seguidos'),
  (15, 'mercadillo primera', 'p15: 4 de +3 no son perfil bajo'),
  (16, 'discurso primera silencio', 'p16: anuncia 3 goles y 2 asistencias'),
  (17, 'primera', 'p17: por debajo, cumplido o sin informe'),
  (18, 'primera resurreccion', 'p18: 3 de -2 y acierto'),
  (19, 'primera', 'p19: -1,9 no cuenta'),
  (20, 'personalidad primera', 'p20: -3 y +3; sin nota real no corta'),
  (21, 'primera', 'p21: -3 y +3 no consecutivos'),
  (22, 'calculadora globo primera', 'p22: 5 de -1 y acierto'),
  (23, 'calculadora primera', 'p23: 4 de -1 no bastan'),
  (24, 'archivo primera', 'p24: 25 resueltos'),
  (25, 'primera', 'p25: 24 resueltos'),
  (26, 'oraculo primera', 'p26: temporada terminada, 0,7 en 10'),
  (27, 'primera', 'p27: oráculo exige 10'),
  (28, 'primera', 'p28: 0,75 no es inferior a 0,75'),
  (29, 'primera', 'p29: temporada sin terminar'),
  (30, 'bocas primera', 'p30: pronóstico 4,5 y MVP'),
  (31, 'primera', 'p31: pronóstico 5 y MVP'),
  (32, 'bano primera', 'p32: MVP pronosticado y ÑVP'),
  (33, 'primera', 'p33: MVP sin declarar y ÑVP'),
  (34, 'primera', 'p34: resultados no visibles'),
  (35, 'primera', 'p35: MVP pronosticado y conseguido'),
  (36, null, 'p36: sin pronósticos')) x(p, k, d) order by x.p;

-- El Rajitas.
create function pg_temp.pr(n int) returns text language sql as $$
  select string_agg(replace(v.key, 'prensa_', ''), ' ' order by v.key) from public.trophy_status_prensa(pg_temp.p(n)) v where v.ok $$;
create function pg_temp.n(k text) returns uuid language sql as $$ select id from public.news where event_key = 'hp:' || k $$;
-- Números 1-8: el 2 omitido; portada de p37 en 1, 3 y 4; de p38 en 5, 7 y 8 (segunda noticia en el 6).
insert into public.press_issues (issue_type, week_start, serial, state)
select 'ordinaria', date '2001-09-03' + 7 * i, case when i <> 2 then 100 + i end, case when i = 2 then 'omitted' else 'published' end
  from generate_series(1, 8) i;
insert into public.news (event_key, kind, player_ids)
select 'hp:i' || x.i || '-' || x.ord, 'objetivo', array[pg_temp.p(x.p)]
  from (values (1, 1, 37), (3, 1, 37), (4, 1, 37), (5, 1, 38), (6, 1, 39), (6, 2, 38), (7, 1, 38), (8, 1, 38)) x(i, ord, p);
insert into public.press_issue_items (issue_id, news_id, ord)
select i.id, n.id, split_part(n.event_key, '-', 2)::int from public.news n
  join public.press_issues i on i.week_start = date '2001-09-03' + 7 * substr(split_part(n.event_key, '-', 1), 5)::int
 where n.event_key like 'hp:i%';
select is(pg_temp.pr(37), 'momento', 'momento: 3 portadas seguidas con un número omitido en medio');
select is(pg_temp.pr(38), null, 'momento: la segunda noticia del 6 corta la racha');
update public.news set status = 'void' where event_key = 'hp:i6-1';
select is(pg_temp.pr(38), 'momento', 'momento: anulada la portada del 6, cuenta la noticia que la sustituye');

insert into public.news (event_key, kind, player_ids)
select 'hp:r' || i, 'reto', case when i = 10 then array[pg_temp.p(40)] else array[pg_temp.p(40), pg_temp.p(41)] end from generate_series(1, 10) i;
select is(pg_temp.pr(40), 'rosa', 'prensa rosa con 10 retos');
select is(pg_temp.pr(41), null, 'sin prensa rosa con 9');

-- Estrella: temporada 981 terminada, p42 y p43 empatan a 2 y p44 tiene 1 (y 3 en la temporada actual, que no cuenta).
insert into public.news (event_key, kind, match_id, player_ids) values
  ('hp:e1', 'objetivo', pg_temp.m(1), array[pg_temp.p(42), pg_temp.p(43)]), ('hp:e2', 'objetivo', pg_temp.m(2), array[pg_temp.p(42), pg_temp.p(43)]),
  ('hp:e3', 'objetivo', pg_temp.m(3), array[pg_temp.p(44)]);
insert into public.news (event_key, kind, player_ids) select 'hp:e4' || i, 'objetivo', array[pg_temp.p(44)] from generate_series(1, 3) i;
select is(array[pg_temp.pr(42), pg_temp.pr(43), pg_temp.pr(44)], array['estrella', 'estrella', null], 'estrella: empate compartido, solo temporadas terminadas');

-- Tono: 10 noticias, buenas para p45 y malas para p46.
insert into public.news (event_key, kind, player_ids, params)
select 'hp:t' || i, x.kind, array[pg_temp.p(45), pg_temp.p(46)], x.q from generate_series(1, 10) i cross join lateral (
  select case when i <= 5 then 'portada' when i <= 7 then 'mercado' when i = 8 then 'gala' else 'mensual' end kind,
         case when i <= 5 then jsonb_build_object('awards', jsonb_build_object(case when i <= 3 then 'mvp' else 'dandy' end,
                                 jsonb_build_object('id', pg_temp.p(45)), 'vaya_dia', jsonb_build_object('id', pg_temp.p(46))))
              when i <= 7 then jsonb_build_object('up', jsonb_build_object('id', pg_temp.p(45)), 'down', jsonb_build_object('id', pg_temp.p(46)))
              when i = 8 then jsonb_build_object('awards', jsonb_build_object('balon_oro', jsonb_build_array(pg_temp.p(45)),
                                                                              'balon_plomo', jsonb_build_array(pg_temp.p(46))))
              else jsonb_build_object('awards', jsonb_build_array(
                     jsonb_build_object('key', 'mejor_puntuacion', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(45)))),
                     jsonb_build_object('key', 'paquete', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(46)))))) end q) x;
select is(array[pg_temp.pr(45), pg_temp.pr(46)], array['protegido', 'mala'], '10 positivas y 10 negativas');

-- Mourinho: p47 responde en 5 partidos; p48 en 4 (dos respuestas en uno) y rechaza el quinto.
insert into public.press_coach_questions (match_id, player_id, slot, tone, status, deadline)
select pg_temp.m(i), pg_temp.p(47), 1, 'win', 'answered', now() from generate_series(1, 5) i union all
select pg_temp.m(i), pg_temp.p(48), 1, 'win', case when i = 15 then 'declined' else 'answered' end, now() from generate_series(11, 15) i union all
select pg_temp.m(11), pg_temp.p(48), 2, 'win', 'answered', now();
select is(array[pg_temp.pr(47), pg_temp.pr(48)], array['mourinho', null], 'Mourinho: 5 ruedas de partidos distintos');

-- Backfill: se ejecuta el bloque real de la migración con estos datos.
do $$ declare v text; begin
  select s into strict v from supabase_migrations.schema_migrations g, unnest(g.statements) s where g.version = '0119' and s ~ 'do \$\$';
  execute v;
end $$;
select ok((select bool_and(seen) from public.player_trophies where player_id = pg_temp.p(32)), 'backfill con seen = true');
select is((select count(*)::int from public.player_trophies where player_id = pg_temp.p(32)), 2, 'backfill concede lo cumplido');

-- my_trophies: enmascarado y revocación al anular una noticia.
update public.news set status = 'void' where event_key in ('hp:i3-1', 'hp:t1');
select is(array[pg_temp.pr(37), pg_temp.pr(45), pg_temp.pr(46)], array[null, null, null]::text[], 'una noticia anulada deja de contar');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1190000-0000-0000-0000-000000000037","role":"authenticated"}', true);
select is((select label || descripcion from public.my_trophies(2001) where key = 'secreto_287'), 'Trofeo secreto', 'secreto_287 enmascarado');
reset role;
select is((select count(*)::int from public.player_trophies where player_id = pg_temp.p(37) and trophy_key = 'prensa_momento'), 0, 'momento revocado');

-- Cartas: con v2 activa, un máximo v1 alto y una base v2 baja no son «Promesa incumplida».
create or replace function public.card_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord integer, overall numeric, attrs jsonb, estimated text[],
               gk boolean, f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
language sql stable set search_path = '' as $$
  select pg_temp.p(x.p), pg_temp.m(x.o), date '2001-09-01' + x.o, null::smallint, x.o, x.v, '{}'::jsonb, '{}'::text[], false, null::numeric,
         null::numeric, false, false, false from (values (49, 1, 30::numeric), (49, 2, 90), (49, 3, 60), (50, 1, 30), (50, 2, 90), (50, 3, 60)) x(p, o, v) $$;
create or replace function public.card_v2_rows()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord integer, family text, pos text, attrs jsonb, a numeric,
               d numeric, m numeric, note numeric, h numeric, h_provisional boolean, breakdown jsonb)
language sql stable set search_path = '' as $$
  select pg_temp.p(x.p), null::uuid, null::date, null::smallint, x.o, null::text, null::text, '{}'::jsonb, null::numeric, null::numeric, x.v,
         null::numeric, null::numeric, false, '{}'::jsonb from (values (49, 3, 60::numeric), (50, 1, 30), (50, 2, 90), (50, 3, 60)) x(p, o, v) $$;
create function pg_temp.ca(n int) returns text language sql as $$
  select string_agg(v.key, ' ' order by v.key) from public.trophy_status_v5(pg_temp.p(n)) v
   where v.ok and v.key in ('promesa_incumplida', 'otra_epoca', 'carton_a_galactico') $$;
delete from public.card_campaigns where true;
select is(pg_temp.ca(49), 'carton_a_galactico otra_epoca promesa_incumplida', 'sin v2 activa mandan las reglas de siempre');
insert into public.card_campaigns (kind, status, published_at) values ('initial', 'published', now());
select is(pg_temp.ca(49), null, 'con v2 activa no se comparan escalas');
select is(pg_temp.ca(50), 'carton_a_galactico otra_epoca promesa_incumplida', 'la serie v2 sí los concede');
select is((select count(*)::int from public.trophy_status_v5(pg_temp.p(50))),
          (select count(distinct key)::int from public.trophy_status_v5(pg_temp.p(50))), 'v5 sin claves duplicadas con v2 activa');

-- cristobal_colon no exige los 4 del Humómetro que obligan a pronosticar mal.
update public.trophies set revocable = false where revocable;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(36), t.key from public.trophies t
 where not t.honorary and not t.negative
   and t.key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes', 'amado_odiado', 'renacimiento',
                     'cambio_turno', 'hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros', 'perfeccion_forma',
                     'humo_resurreccion', 'humo_personalidad', 'humo_globo', 'humo_perfil_bajo', 'humo_archivo');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1190000-0000-0000-0000-000000000036","role":"authenticated"}', true);
select is((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'sin Colón si falta un positivo del Humómetro');
reset role;
insert into public.player_trophies (player_id, trophy_key) values (pg_temp.p(36), 'humo_archivo');
set local role authenticated;
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'Colón sin los 4 excluidos ni negativos');
reset role;

select * from finish();
rollback;
