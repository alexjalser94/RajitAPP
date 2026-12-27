begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0171: 39 trofeos de forma, récords, mensuales y Museo. form_series y form_rust se sustituyen por stubs SOLO en esta
-- transacción; récords, meses y Museo se escriben a mano en sus tablas congeladas o de caché.

-- Catálogo.
select is((select count(*)::int from public.trophies where sort between 340 and 378 and secret and not season and not revocable
             and mode = 'unique' and scale is null and not private), 39, '39 trofeos nuevos, secretos y únicos (340-378)');
select is((select count(*)::int from public.trophies where sort between 340 and 378 and negative), 11, '11 negativos');
select is((select count(*)::int from public.trophies where negative and xp_policy <> 'UNSPORTING_ZERO'), 0, 'negativo = 0 XP');
select is((select string_agg(key, ' ' order by sort) from public.trophies where sort between 340 and 378 and not colon),
  'forma_carrusel forma_regreso_rey forma_mil_caras forma_desempolvado record_reconquista mes_aspirante mes_maldicion museo_promesa museo_finalista museo_discurso_blanco museo_cambio_bando',
  'Colón no obliga a fallar');
-- Permanente: minúsculas, sin tildes ni artículo inicial. La pareja de 0086/0107 ya se llamaba igual.
select is((select coalesce(string_agg(x.keys, '; '), '') from (
             select string_agg(t.key, ',' order by t.key) keys from public.trophies t
              group by regexp_replace(translate(lower(btrim(t.label)), 'áéíóúüñ', 'aeiouun'), '^(el|la|los|las|un|una) ', '')
             having count(*) > 1) x), 'jekyll_hyde,jekyll_libros', 'ningún nombre de trofeo repetido');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v2026(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.trophy_status_v2026(uuid)', 'execute')
      and not has_function_privilege('service_role', 'public.trophy_status_v2026(uuid)', 'execute'), 'interna, sin grants');
select ok((select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p
            where p.oid = 'public.trophy_status_v2026(uuid)'::regprocedure), 'definer y search_path vacío');
select ok(pg_get_functiondef('public.trophy_status_v2026(uuid)'::regprocedure)
            !~* '\m(ratings|award_votes|month_votes|gala_votes|\w*ballots|private\.)', 'no lee votos, recibos ni private');

-- Datos: 40 partidos en 2001/02 y 2 en 2002/03.
delete from public.matches where true;
delete from public.seasons where true;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', '2001-08-01', '2002-06-30'), (982, '2002/03', '2002-08-01', '2003-06-30');
create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b9910000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c9910000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a9910000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'v26_' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.p(n), ('a9910000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'v26_' || n, 'V26 ' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at)
select pg_temp.m(i), case when i <= 40 then date '2001-09-01' + i * 7 else date '2002-09-01' + i end, 'R' || i, i, true, true, 1, 0, now() - interval '1 day'
  from generate_series(1, 42) i;
select set_config('request.jwt.claims', '{"sub":"a9910000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('request.jwt.claim.sub', 'a9910000-0000-0000-0000-000000000001', true);

create function pg_temp.won(n int, pre text) returns text language sql as $$
  select coalesce(string_agg(replace(v.key, pre, ''), ' ' order by v.key), '') from public.trophy_status_v2026(pg_temp.p(n)) v
   where v.ok and v.key like pre || '%' $$;
select is((select count(*)::int from public.trophy_status_v2026(pg_temp.p(1))), 39, '39 claves');
select is((select string_agg(v.key, ' ' order by v.key) from public.trophy_status_v2026(pg_temp.p(1)) v),
          (select string_agg(t.key, ' ' order by t.key) from public.trophies t where t.sort between 340 and 378), 'las del catálogo');
select is(pg_temp.won(1, ''), '', 'sin datos no hay nada');
select is((select count(*)::int from public.trophy_status_v5(pg_temp.p(1)) v join public.trophies t on t.key = v.key and t.sort between 340 and 378),
          39, 'v5 las incluye');

-- 1. Forma.
create table public.t_fs (n int, i int, v numeric, score numeric, mvp boolean default false, vaya boolean default false);
create table public.t_ru (n int, i int, played boolean, misses int, pen numeric);
create or replace function public.form_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, r numeric, f numeric,
               score numeric, n int, mvp boolean, dandy boolean, vaya boolean, pos bigint, neg bigint, b numeric, pen numeric, k int, f_now numeric)
language sql stable security definer set search_path = '' as $$
  select ('b9910000-0000-0000-0000-' || lpad(t.n::text, 12, '0'))::uuid, m.id, m.played_on, m.jornada, t.i, null::numeric, t.v,
         t.score, 5, t.mvp, false, t.vaya, 0::bigint, 0::bigint, t.v, 0::numeric, case when t.v is null then 1 else 5 end, t.v
    from public.t_fs t join public.matches m on m.jornada = t.i $$;
create or replace function public.form_rust()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, season_id smallint, mo int, played boolean, misses int, pen numeric)
language sql stable security definer set search_path = '' as $$
  select ('b9910000-0000-0000-0000-' || lpad(t.n::text, 12, '0'))::uuid, m.id, m.played_on, m.jornada, (case when t.i <= 40 then 981 else 982 end)::smallint,
         t.i, t.played, t.misses, t.pen
    from public.t_ru t join public.matches m on m.jornada = t.i $$;

-- p1: 5 bandas repartidas en 11 partidos (no); al juntarlas en 10, sí.
insert into public.t_fs (n, i, v) select 1, i, (array[60, 50, 70, 80, 50, 50, 50, 50, 50, 50, 90])[i] from generate_series(1, 11) i;
select is(pg_temp.won(1, 'forma_'), '', '4 bandas en cada ventana de 10');
update public.t_fs set v = 90 where n = 1 and i = 10;
select is(pg_temp.won(1, 'forma_'), 'carrusel', '5 bandas en 10 partidos');
-- p2: 10 seguidos en la misma banda (45-54), con los bordes; con 9 no.
insert into public.t_fs (n, i, v) select 2, i, case when i % 2 = 0 then 45 else 54.4 end from generate_series(1, 9) i;
select is(pg_temp.won(2, 'forma_'), '', '9 en la misma banda');
insert into public.t_fs (n, i, v) values (2, 10, 50);
select is(pg_temp.won(2, 'forma_'), 'inmutable', '10 en la misma banda');
-- p3: las 11 bandas.
insert into public.t_fs (n, i, v) select 3, i, (array[0, 5, 15, 25, 35, 45, 55, 65, 75, 85, 94.4])[i] from generate_series(1, 11) i;
select is(pg_temp.won(3, 'forma_'), 'carrusel', '10 de 11 bandas (94,4 no llega a la última)');
update public.t_fs set v = 95 where n = 3 and i = 11;
select is(pg_temp.won(3, 'forma_'), 'carrusel mil_caras', 'las 11 bandas');
delete from public.t_fs where true;
-- Habitual: exige 10 notas previas; las 5 últimas no entran.
insert into public.t_fs (n, i, score) select 1, i, 5 from generate_series(1, 9) i;
insert into public.t_fs (n, i, score) select 1, i, 7 from generate_series(10, 15) i;
insert into public.t_fs (n, i, score) select 2, i, 5 from generate_series(1, 9) i;
insert into public.t_fs (n, i, score) select 2, i, 3 from generate_series(10, 14) i;
select is(pg_temp.won(1, 'forma_'), 'por_encima', 'la nota 10.ª no tiene referencia; de la 11.ª a la 15.ª, 5 veces +2');
select is(pg_temp.won(2, 'forma_'), '', 'solo 4 con referencia');
insert into public.t_fs (n, i, score) values (2, 15, 3);
select is(pg_temp.won(2, 'forma_'), 'se_busca', '5 veces -2');
delete from public.t_fs where true;
-- Regresos.
insert into public.t_ru select n, i, i = 6, case when i = 6 then 0 else i end, 0 from generate_series(1, 2) n, generate_series(1, 6) i;
insert into public.t_ru select 3, i, i = 5, case when i = 5 then 0 else i end, 0 from generate_series(1, 5) i;
insert into public.t_fs (n, i, score, mvp, vaya) values (1, 6, 8, true, false), (2, 6, 3, false, true), (3, 5, 8, true, false);
select is(pg_temp.won(1, 'forma_'), 'regreso_rey', 'MVP tras 5 ausencias');
select is(pg_temp.won(2, 'forma_'), 'regreso_cono', 'ÑVP tras 5 ausencias');
select is(pg_temp.won(3, 'forma_'), '', '4 ausencias no');
delete from public.t_ru where true;
-- Rodaje.
insert into public.t_ru values (1, 1, false, 4, 10), (1, 2, true, 0, 5), (1, 3, true, 0, 0),
  (2, 1, false, 4, 9), (2, 2, true, 0, 4), (2, 3, true, 0, 0),
  (3, 40, false, 9, 25), (3, 41, true, 0, 0);
select is(pg_temp.won(1, 'forma_'), 'desempolvado', '10 puntos recuperados jugando');
select is(pg_temp.won(2, 'forma_'), '', '9 puntos no bastan');
select is(pg_temp.won(3, 'forma_'), 'pieza_museo', '25 puntos; el cambio de temporada no desempolva');
insert into public.t_ru values (4, 1, false, 4, 10), (4, 2, false, 5, 0), (5, 1, true, 0, 0), (5, 2, false, 4, 10), (5, 3, true, 0, 5);
select is(pg_temp.won(4, 'forma_'), '', 'volver a 0 sin jugar no desempolva');
select is(pg_temp.won(5, 'forma_'), '', 'el 0 anterior a la penalización no cuenta');
delete from public.t_ru where true;
-- Ranking: p1 y p2 en cabeza empatados, p3 último, p4 fuera por ausencias.
insert into public.t_ru select n, i, n <> 4, case when n = 4 then 4 else 0 end, 0 from generate_series(1, 4) n, generate_series(1, 5) i;
insert into public.t_fs (n, i, v) select n, i, (array[80, 80, 40, 20])[n] from generate_series(1, 4) n, generate_series(1, 4) i;
select is(pg_temp.won(1, 'forma_') || pg_temp.won(2, 'forma_'), 'momentomomento', 'empate compartido; sin nota se arrastra la forma');
select is(pg_temp.won(3, 'forma_') || '/' || pg_temp.won(4, 'forma_'), 'farolillo/', 'último entre los disponibles');
delete from public.t_ru where i = 3 and n = 1;
select is(pg_temp.won(1, 'forma_'), '', 'un partido sin estar en cabeza rompe la racha');
update public.t_fs set v = 50 where true;
select is(pg_temp.won(2, 'forma_'), '', 'todos iguales: ni primero ni último');
delete from public.t_ru where true;
delete from public.t_fs where true;

-- 2. Récords (record_events a mano).
create function pg_temp.ev(k text, i int, ty text, own int[], dis int[] default '{}') returns void language sql as $$
  insert into public.record_events (key, mo, match_id, season_id, type, value, owners, displaced)
  values (k, i, pg_temp.m(i), 981, ty, i, array(select pg_temp.p(x) from unnest(own) x), array(select pg_temp.p(x) from unnest(dis) x)) $$;
delete from public.record_events where true;
delete from public.record_rows where true;
select pg_temp.ev('goles_partido', 38, 'ESTABLISHED', '{1}');
select is(pg_temp.won(1, 'record_'), '', 'establecer la primera marca no es batir');
select pg_temp.ev('goles_partido', 39, 'TIED', '{1,2}');
select is(pg_temp.won(2, 'record_'), '', 'igualar tampoco');
select pg_temp.ev('goles_partido', 40, 'SELF_IMPROVED', '{1}', '{2}');
select is(pg_temp.won(1, 'record_'), 'guinness inmejorable', 'mejora propia de un partido');
delete from public.record_events where true;
select pg_temp.ev('goles_total', 38, 'ESTABLISHED', '{1}');
select pg_temp.ev('goles_total', 39, 'SELF_IMPROVED', '{1}');
select is(pg_temp.won(1, 'record_'), '', 'subir tu propio acumulado es rutina');
select pg_temp.ev('goles_total', 41, 'BROKEN', '{2}', '{1}');
select is(pg_temp.won(2, 'record_'), 'guinness', 'arrebatar un acumulado sí');
select pg_temp.ev('goles_total', 42, 'RECAPTURED', '{1}', '{2}');
select is(pg_temp.won(1, 'record_'), 'guinness reconquista', 'recuperar lo perdido');
-- Votación abierta: aún no cuenta.
update public.matches set voting_closes_at = now() + interval '1 day' where id = pg_temp.m(42);
select is(pg_temp.won(1, 'record_'), '', 'con la votación abierta no');
update public.matches set voting_closes_at = now() - interval '1 day' where id = pg_temp.m(42);
delete from public.record_events where true;
-- Chapas, equipo y totales circulares no cuentan.
select pg_temp.ev(k, 39, 'ESTABLISHED', '{2}'), pg_temp.ev(k, 40, 'BROKEN', '{1}', '{2}')
  from unnest(array['trofeos_total', 'cartas_tipos_total', (select key from public.record_defs() where minor order by key limit 1)]) k;
select is(pg_temp.won(1, 'record_') || pg_temp.won(2, 'record_'), '', 'chapas y totales circulares fuera');
delete from public.record_events where true;
-- Tres positivos y tres negativos el mismo día; el rival pierde los seis.
select pg_temp.ev(k, 38, 'ESTABLISHED', '{2}'), pg_temp.ev(k, 39, 'BROKEN', '{1}', '{2}')
  from unnest(array['goles_partido', 'asistencias_partido', 'nota_min', 'chapas_neg']) k;
select is(pg_temp.won(1, 'record_'), 'guinness usurpador', '2 + 2 no llegan a jornada histórica');
select is(pg_temp.won(2, 'record_'), 'destronado', 'pierde 4 de golpe; con 4 a la vez no hay «fuera de los libros»');
select pg_temp.ev(k, 38, 'ESTABLISHED', '{2}'), pg_temp.ev(k, 39, 'BROKEN', '{1}', '{2}')
  from unnest(array['nota_max', 'encajados_partido']) k;
select is(pg_temp.won(1, 'record_'), 'guinness historica olvidar usurpador', 'tres de cada');
select is(pg_temp.won(2, 'record_'), 'destronado fuera_libros', 'tuvo 6 y ninguno');
delete from public.record_events where true;
-- Los de temporada se deciden todos en el último partido: no son una jornada.
select pg_temp.ev(k, 1, 'ESTABLISHED', '{2}'), pg_temp.ev(k, 40, 'BROKEN', '{1}', '{2}')
  from unnest(array['goles_temporada', 'asistencias_temporada', 'ga_temporada']) k;
select is(pg_temp.won(1, 'record_') || '/' || pg_temp.won(2, 'record_'), 'guinness usurpador/patrimonio', 'temporada: ni jornada histórica ni destronado');
delete from public.record_events where true;
-- Duración: [1, 31) = 30 partidos; [1, 30) = 29. Temporada entera: de su primer partido al último.
select pg_temp.ev('goles_partido', 1, 'ESTABLISHED', '{1}'), pg_temp.ev('goles_partido', 31, 'BROKEN', '{3}', '{1}');
select pg_temp.ev('nota_max', 1, 'ESTABLISHED', '{2}'), pg_temp.ev('nota_max', 30, 'BROKEN', '{3}', '{2}');
select pg_temp.ev('chapas_pos', 1, 'ESTABLISHED', '{4}'), pg_temp.ev('chapas_pos', 41, 'BROKEN', '{3}', '{4}');
select pg_temp.ev('chapas_neg', 2, 'ESTABLISHED', '{5}');
select is(pg_temp.won(1, 'record_') || '/' || pg_temp.won(2, 'record_'), 'patrimonio/', '30 partidos sí, 29 no');
select is(pg_temp.won(4, 'record_'), 'inamovible patrimonio', 'toda la temporada');
insert into public.matches (id, played_on, opponent, jornada, published, finished, voting_closes_at)
values (pg_temp.m(43), '2002-06-20', 'R43', 43, true, false, now() + interval '1 day');
select is(pg_temp.won(4, 'record_'), 'patrimonio', 'queda un partido sin terminar: la temporada no está cerrada');
update public.matches set finished = true where id = pg_temp.m(43);
select is(pg_temp.won(4, 'record_'), 'patrimonio', 'queda una votación abierta');
update public.matches set finished = false where id = pg_temp.m(43);
update public.matches set cancelled = true where id = pg_temp.m(43);
select is(pg_temp.won(4, 'record_'), 'inamovible patrimonio', 'el cancelado no cuenta');
delete from public.matches where id = pg_temp.m(43);
select is(pg_temp.won(5, 'record_'), 'patrimonio', 'desde el 2.º partido no es la temporada entera');
delete from public.record_events where true;
-- Destructor: 5 víctimas distintas (p6 no repite).
select pg_temp.ev((array['goles_partido', 'nota_max', 'chapas_pos', 'ga_partido', 'forma_max'])[v - 1], 37, 'ESTABLISHED', array[v]) from generate_series(2, 6) v;
select pg_temp.ev((array['goles_partido', 'nota_max', 'chapas_pos', 'ga_partido'])[v - 1], 38 + v % 2, 'BROKEN', '{1}', array[v]) from generate_series(2, 5) v;
select is(pg_temp.won(1, 'record_'), 'guinness', '4 víctimas');
select pg_temp.ev('forma_max', 40, 'BROKEN', '{1}', '{6}');
select is(pg_temp.won(1, 'record_'), 'destructor guinness', '5 víctimas');
delete from public.record_events where true;
-- 25 definiciones distintas.
create temp table defs as select key, row_number() over (order by key) i from public.record_defs()
  where grain = 'H' and not minor and section <> 'equipo' and key not in ('trofeos_total', 'cartas_tipos_total') order by key limit 25;
select pg_temp.ev(key, 1, 'ESTABLISHED', '{}'), pg_temp.ev(key, (i + 1)::int, 'BROKEN', '{1}') from defs where i < 25;
select ok(pg_temp.won(1, 'record_') !~ 'historia_viva', '24 definiciones');
select pg_temp.ev(key, 1, 'ESTABLISHED', '{}'), pg_temp.ev(key, 26, 'BROKEN', '{1}') from defs where i = 25;
select ok(pg_temp.won(1, 'record_') ~ 'historia_viva', '25 definiciones');
delete from public.record_events where true;

-- 3. Mensuales. p1 gana sep, oct y el último (jun); p2 es paquete el último y segundo tres seguidos.
delete from public.month_award_results where true;
create function pg_temp.mes(d date, jdm int, paq int, seg int) returns void language sql as $$
  insert into public.month_award_results (month, awards, top3, last_match)
  select d, jsonb_build_array(jsonb_build_object('key', 'mejor_puntuacion', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(jdm), 'display_name', 'x'))),
                              jsonb_build_object('key', 'paquete', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(paq), 'display_name', 'x')))),
         jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(jdm), 'rank', 1), jsonb_build_object('player_id', pg_temp.p(seg), 'rank', 2)),
         (select m.id from public.matches m where date_trunc('month', m.played_on) = d order by m.played_on desc limit 1) $$;
select pg_temp.mes(('2001-09-01'::date + make_interval(months => i))::date, case when i < 5 then 1 else 3 end, 4, case when i in (0, 1, 3) then 2 else 5 end)
  from generate_series(0, 8) i;
select is(pg_temp.won(1, 'mes_') || pg_temp.won(3, 'mes_'), '', 'con junio sin congelar, mayo no es el último mes');
select pg_temp.mes('2002-06-01', 1, 2, 5);
select is(pg_temp.won(1, 'mes_'), 'ano_vida ultimo_baile', '6 de 10 meses y el último');
select is(pg_temp.won(2, 'mes_'), 'vacaciones', 'segundo 3 veces, pero no seguidas');
select is(pg_temp.won(5, 'mes_'), 'aspirante maldicion', '7 podios sin ganar');
update public.month_award_results set top3 = replace(top3::text, pg_temp.p(5)::text, pg_temp.p(6)::text)::jsonb where month >= '2002-03-01';
select is(pg_temp.won(5, 'mes_') || '/' || pg_temp.won(6, 'mes_'), '/maldicion', '2 y 4 podios: ninguno es aspirante');
-- Cinco de diez es la mitad; cuatro no.
update public.month_award_results set awards = replace(awards::text, pg_temp.p(1)::text, pg_temp.p(6)::text)::jsonb where month in ('2001-09-01', '2002-06-01');
select is(pg_temp.won(1, 'mes_'), '', '4 de 10');
update public.month_award_results set awards = replace(awards::text, pg_temp.p(6)::text, pg_temp.p(1)::text)::jsonb where month = '2001-09-01';
select is(pg_temp.won(1, 'mes_'), 'ano_vida', '5 de 10');
-- p6, segundo de marzo a junio y ganador de junio. Abril se queda sin premio, luego sin congelar y luego sin partidos.
select is(pg_temp.won(6, 'mes_'), 'maldicion ultimo_baile', '4 meses seguidos');
insert into public.matches (id, played_on, opponent, jornada, published, finished, voting_closes_at)
values (pg_temp.m(43), '2002-06-20', 'R43', 43, true, false, now() + interval '1 day');
select is(pg_temp.won(6, 'mes_'), 'maldicion', 'con un partido pendiente no hay último mes');
delete from public.matches where id = pg_temp.m(43);
update public.month_award_results set awards = '[]', top3 = '[]' where month = '2002-04-01';
select is(pg_temp.won(6, 'mes_'), 'ultimo_baile', 'un mes congelado sin premio rompe la racha');
delete from public.month_award_results where month = '2002-04-01';
select is(pg_temp.won(6, 'mes_'), '', 'un mes con partidos sin congelar también');
update public.matches set played_on = '2002-03-31' where played_on >= '2002-04-01' and played_on < '2002-05-01';
select is(pg_temp.won(6, 'mes_'), 'maldicion ultimo_baile', 'un mes sin partidos ni suma ni rompe');
-- Un partido en abril, congelado sin premio: no era competible (spec 10). Con dos, sí.
update public.matches set played_on = '2002-04-10' where id = (select id from public.matches where played_on = '2002-03-31' order by id limit 1);
insert into public.month_award_results (month) values ('2002-04-01');
select is(pg_temp.won(6, 'mes_'), 'maldicion ultimo_baile', 'un mes de un solo partido ni suma ni rompe');
update public.matches set played_on = '2002-04-17' where id = (select id from public.matches where played_on = '2002-03-31' order by id limit 1);
select is(pg_temp.won(6, 'mes_'), 'ultimo_baile', 'con dos partidos rompe');

-- 4. Museo.
insert into public.seasons (id, label, starts_on, ends_on) overriding system value
select 982 + i, (2002 + i) || '/' || lpad(((3 + i) % 100)::text, 2, '0'), make_date(2002 + i, 8, 1), make_date(2003 + i, 6, 30) from generate_series(1, 4) i;
create function pg_temp.pr(s int, k text, w int[], nom int[] default '{}', src text default 'auto', sh boolean default false, at timestamptz default now())
returns void language sql as $$
  insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, shame, revealed_at)
  values (s, k, src, array(select pg_temp.p(x) from unnest(w) x), array(select pg_temp.p(x) from unnest(nom) x), sh, at) $$;
-- Sin revelar no cuenta nada.
select pg_temp.pr(981, 'los_7_jinetes', '{1}', sh => true, at => null), pg_temp.pr(982, 'los_7_magnificos', '{1}', at => null);
select is(pg_temp.won(1, 'museo_'), '', 'antes de revelar, nada');
update public.season_award_results set revealed_at = now() where true;
select is(pg_temp.won(1, 'museo_'), 'apocalipsis cambio_bando', 'jinete y magnífico al año siguiente');
delete from public.season_award_results where true;
-- p1: 5 nominaciones al Oro; p2 las gana todas.
select pg_temp.pr(980 + i, 'balon_oro', '{2}', '{1,2}') from generate_series(1, 4) i;
select is(pg_temp.won(1, 'museo_'), '', '4 nominaciones');
select pg_temp.pr(985, 'balon_oro', '{2}', '{1,2}');
select is(pg_temp.won(1, 'museo_') || '/' || pg_temp.won(2, 'museo_'), 'promesa/', '5 nominaciones; al ganador no le cuentan');
select pg_temp.pr(986, 'balon_oro', '{1}', '{1,2}');
select is(pg_temp.won(1, 'museo_'), '', 'quien gana uno deja de ser promesa');
select pg_temp.pr(981, 'k' || i, '{3}', '{1,3}') from generate_series(1, 5) i;
select is(pg_temp.won(1, 'museo_'), 'finalista', '10 nominaciones no ganadas');
delete from public.season_award_results where true;
-- Votados.
select pg_temp.pr(981, 'rey_del_humo', '{1}', src => 'vote', sh => true), pg_temp.pr(981, 'var_humano', '{1}', src => 'vote', sh => true),
       pg_temp.pr(982, 'excusas', '{1}', src => 'vote', sh => true), pg_temp.pr(981, 'balon_plomo', '{1}', sh => true),
       pg_temp.pr(982, 'infravalorado', '{1}', src => 'vote'), pg_temp.pr(981, 'balon_oro', '{1}');
select is(pg_temp.won(1, 'museo_'), 'humo', 'dos de la vergüenza por gala, 4 votados e Infravalorado de otro año');
select pg_temp.pr(981, 'excusas', '{1}', src => 'vote', sh => true), pg_temp.pr(982, 'balon_oro', '{1}'), pg_temp.pr(982, 'sacrificado', '{1}', src => 'vote');
select is(pg_temp.won(1, 'museo_'), 'academia humo reivindicacion sentencia', 'votados');
delete from public.season_award_results where true;
-- Discursos.
select pg_temp.pr(981, 'k' || i, '{1,2}', at => now() - interval '8 days') from generate_series(1, 10) i;
select pg_temp.pr(982, 'los_7_magnificos', '{3}', at => now() - interval '8 days'), pg_temp.pr(982, 'k' || i, '{3}', at => now() - interval '6 days') from generate_series(1, 1) i;
insert into public.gala_speeches (season_id, award_key, player_id, body, hidden)
select 981, 'k' || i, pg_temp.p(1), 'gracias', i = 10 from generate_series(1, 10) i;
select is(pg_temp.won(1, 'museo_'), '', 'el discurso oculto no cuenta como publicado ni como silencio');
update public.gala_speeches set hidden = false where true;
select is(pg_temp.won(1, 'museo_') || '/' || pg_temp.won(2, 'museo_'), 'discurso/discurso_blanco', '10 discursos y 10 silencios');
update public.season_award_results set revealed_at = now() - interval '6 days' where true;
select is(pg_temp.won(2, 'museo_'), '', 'aún en plazo');
-- Galería.
insert into public.legend_unlocks (player_id, legend_key, shame) select pg_temp.p(4), 'l' || i, false from generate_series(1, 4) i;
select is(pg_temp.won(4, 'museo_'), '', '4 distinciones');
insert into public.legend_unlocks (player_id, legend_key, shame) values (pg_temp.p(4), 'l5', true);
select is(pg_temp.won(4, 'museo_'), 'casa', '5 distinciones');

-- 5. De punta a punta: se concede, no se retira y se enmascara.
select public.trophy_grant(pg_temp.p(4));
select ok(exists (select 1 from public.player_trophies where player_id = pg_temp.p(4) and trophy_key = 'museo_casa' and not seen), 'concedido');
select public.trophies_reconcile(pg_temp.p(4));
select is((select count(*)::int from public.trophy_occurrences where player_id = pg_temp.p(4) and trophy_key = 'museo_casa' and occ_key = 'u'), 1, 'una obtención');
delete from public.legend_unlocks where player_id = pg_temp.p(4);
select public.trophy_grant(pg_temp.p(4));
select ok(exists (select 1 from public.player_trophies where player_id = pg_temp.p(4) and trophy_key = 'museo_casa'), 'no revocable');
select is((select count(*)::int from public.my_trophies(2001) where key = 'museo_casa'), 0, 'la clave del secreto no se filtra');
select is((select label || descripcion from public.my_trophies(2001) where key = 'secreto_370'), 'Trofeo secreto', 'enmascarado');

-- 6. Backfill: se ejecuta el bloque real de la migración.
create function pg_temp.backfill() returns void language plpgsql as $$
declare v text;
begin
  select s into strict v from supabase_migrations.schema_migrations g, unnest(g.statements) s where g.version = '0171' and s ~ 'do \$\$';
  execute v;
end $$;
create function pg_temp.xp_lock() returns boolean language sql as $$
  select exists (select 1 from pg_locks l, (select hashtextextended('xp_sync', 0) k) h
                  where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 1
                    and ((l.classid::bigint << 32) | l.objid::bigint) = h.k) $$;
update public.players set is_admin = false where is_admin;
select throws_like('select pg_temp.backfill()', '0171: hay jugadores con cuenta%', 'con cuentas y sin admin elegible, falla');
select ok(not pg_temp.xp_lock(), 'cerrojo de XP libre');
update public.players set is_admin = true where id = pg_temp.p(1);
select lives_ok('select pg_temp.backfill()', 'con admin elegible, se ejecuta');
select ok(pg_temp.xp_lock(), 'el backfill retiene el cerrojo de XP');
update public.players set user_id = null where user_id is not null;
select lives_ok('select pg_temp.backfill()', 'sin ninguna cuenta, sale sin error');

select * from finish();
rollback;
