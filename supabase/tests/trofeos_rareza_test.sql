begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0154: catálogo, grados, obtenciones y my_trophies. Las reglas se sustituyen por stubs SOLO en esta transacción.

-- Catálogo.
select is((select count(*)::int from public.trophies where sort <= 339), 339, '339 trofeos clasificados');
select is((select string_agg(mode || ' ' || c, ', ' order by mode) from (select mode, count(*) c from public.trophies where sort <= 339 group by mode) x),
  'accum 86, event 68, period 108, unique 77', 'por modo');
select is((select string_agg(rarity || ' ' || c, ', ' order by rarity) from (select rarity, count(*) c from public.trophies where sort <= 339 group by rarity) x),
  'common 19, epic 75, legendary 34, rare 138, uncommon 73', 'por rareza');
select is((select count(*)::int from public.trophies where sort <= 339 and xp_policy = 'ELIGIBLE'), 184, '184 pagan XP');
select is((select count(*)::int from public.trophies where negative and xp_policy = 'ELIGIBLE'), 0, 'ningún negativo paga XP');
select is((select count(*)::int from public.trophies where sort <= 339 and private), 12, '12 privados');
select is((select count(*)::int from public.trophies where sort <= 339 and not colon), 25, 'Colón: las 25 exclusiones a mano de antes');
select throws_ok($$insert into public.trophies (key, label, emoji, descripcion, sort) values ('x153', 'X', 'x', 'x', 9999)$$, '23502', null,
  'un trofeo nuevo sin clasificar no entra');
select throws_ok($$update public.trophies set scale = 'f' where key = 'debutante'$$, '23514', null, 'un único no tiene escala');
select throws_ok($$update public.trophies set scale = null where key = 'torpe'$$, '23514', null, 'un repetible sí');
-- Nombres sin repetir (minúsculas, sin tildes ni artículo inicial). Excepción documentada: los dos «Doctor Jekyll».
select is_empty($$select 1 from public.trophies where key <> 'jekyll_libros'
  group by regexp_replace(translate(lower(label), 'áéíóúüñ', 'aeiouun'), '^(el|la|los|las) ', '') having count(*) > 1$$, 'nombres únicos');

-- Escalas, grados y XP.
select is((select count(*)::int from unnest(array['mf', 'f', 'i', 'x', 't', 'c']) s
            where cardinality(public.trophy_thresholds(s)) = 6 and (public.trophy_thresholds(s))[1] = 1
              and (select bool_and(b > a) from (select v b, lag(v) over (order by o) a
                     from unnest(public.trophy_thresholds(s)) with ordinality u(v, o)) z where a is not null)), 6, 'umbrales crecientes desde 1');
select is((select array_agg(public.trophy_grade(n, 'f') order by o) from unnest(array[0, 1, 2, 3, 4, 5, 9, 10, 19, 20, 39, 40, 41]) with ordinality u(n, o)),
  array[0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6], 'frontera de la escala f');
select is(public.trophy_grade(1, null), 0, 'un único no tiene grado');
select is((select array_agg(public.grade_xp(public.rarity_xp(r), g) order by g) from generate_series(1, 6) g), e, 'XP acumulada: ' || r)
  from (values ('common', array[25, 31, 44, 63, 88, 125]), ('uncommon', array[50, 63, 88, 125, 175, 250]),
               ('rare', array[100, 125, 175, 250, 350, 500]), ('epic', array[250, 313, 438, 625, 875, 1250]),
               ('legendary', array[500, 625, 875, 1250, 1750, 2500])) v(r, e);
select is(public.grade_xp(0, 6), 0, 'base 0, XP 0');

-- Permisos.
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('trophy_thresholds', 'trophy_grade', 'rarity_xp', 'grade_xp', 'trophy_milestones', 'trophy_grant', 'trophies_sync',
                               'trophy_status_xp', 'trophy_status_adn', 'trophy_status_rajadas', 'trophy_status_votos',
                               'trophy_occ_a', 'trophy_occ_b', 'trophy_occ_rajadas', 'trophy_occ_votos')
             and p.prosecdef and p.proconfig @> array['search_path=""']
             and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')),
  15, 'internas: definer, search_path vacío y sin grants');
select ok(has_function_privilege('authenticated', 'public.my_trophies(int)', 'execute')
          and not has_function_privilege('anon', 'public.my_trophies(int)', 'execute'), 'my_trophies solo para miembros');
select ok(not exists (select 1 from unnest(array['public.trophy_occurrences', 'public.player_progress']) t,
                                    unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete']) a
                       where has_table_privilege(r, t, a)), 'tablas sin grants');
select is((select count(*)::int from pg_class where oid in ('public.trophy_occurrences'::regclass, 'public.player_progress'::regclass) and relrowsecurity),
  2, 'RLS activa');

-- Datos: p1 miembro; una temporada que contiene hoy.
delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (981, '2001/02', current_date - 300, current_date - 1);
insert into auth.users (id, email) values ('a1530000-0000-0000-0000-000000000001', 'x1531@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
values ('b1530000-0000-0000-0000-000000000001', 'a1530000-0000-0000-0000-000000000001', 'x1531', 'X1531', '{MC}'::public.player_position[], 'x/a.png', true);
insert into public.matches (id, opponent, played_on, voting_closes_at, published)
values ('c1530000-0000-0000-0000-000000000001', 'Rival', current_date, now() - interval '1 hour', true);
create function pg_temp.p() returns uuid language sql immutable as $$ select 'b1530000-0000-0000-0000-000000000001'::uuid $$;
create function pg_temp.y() returns int language sql stable as $$ select extract(year from current_date)::int $$;

-- src: 's1' trophy_status, 's2' v2; o = trophy_occ_a.
create table public.t153_ok (src text, key text);
create table public.t153_occ (key text, occ text, on_ date);
create or replace function public.trophy_status(p_player uuid, p_year int) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select t.key, true from public.t153_ok t where t.src = 's1' $$;
create or replace function public.trophy_status_v2(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select t.key, true from public.t153_ok t where t.src = 's2' $$;
create or replace function public.trophy_status_v5(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select null::text, false where false $$;
create or replace function public.trophy_status_extra(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select null::text, false where false $$;
create or replace function public.trophy_status_xp(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select t.key, true from public.t153_ok t where t.src = 'xp' $$;
create or replace function public.trophy_occ_a(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select p_player, t.key, t.occ, null::uuid, null::smallint, t.on_ from public.t153_occ t $$;
-- Obtenciones vigentes en texto: 'clave:occ ...'.
create function pg_temp.occ(k text) returns text language sql as $$
  select string_agg(o.occ_key, ' ' order by o.occ_key) from public.trophy_occurrences o
   where o.player_id = pg_temp.p() and o.trophy_key = k and o.voided_at is null $$;

select throws_ok($$select public.trophy_grant(pg_temp.p())$$, '42501', null, 'sin sesión de miembro no concede ni retira');
select set_config('request.jwt.claims', '{"sub":"a1530000-0000-0000-0000-000000000001","role":"authenticated"}', true);

insert into public.t153_ok values ('s1', 'debutante'), ('s1', 'fijo_5'), ('s1', 'goat'), ('s1', 'torpe'),
  ('s2', 'nuevo_messi'), ('s2', 'el_cholo'), ('xp', 'constante');
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
select is(pg_temp.occ('debutante'), 'u', 'único');
select is(pg_temp.occ('fijo_5'), 'y' || pg_temp.y(), 'año natural');
select is(pg_temp.occ('goat'), 's981', 'final de temporada');
select is(pg_temp.occ('nuevo_messi') || pg_temp.occ('el_cholo'), 's981s981', 'v2: temporada actual');
select is(pg_temp.occ('torpe'), 'legacy', 'poseído sin obtención conocida');
select is(pg_temp.occ('constante'), 'legacy', 'los ganchos de estado conceden');
create temp table foto as select * from public.trophy_occurrences;
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
select is_empty($$(select * from foto except select * from public.trophy_occurrences) union all
                  (select * from public.trophy_occurrences except select * from foto)$$, 'sincronizar dos veces no cambia filas');

-- Llegan obtenciones reales: legacy se anula; un hito por umbral, en orden de fecha.
insert into public.t153_occ select 'torpe', 'm' || i, current_date - 10 + i from generate_series(1, 5) i;
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
select is(pg_temp.occ('torpe'), 'm1 m2 m3 m4 m5', 'legacy sustituido');
select is((select string_agg(grade || ':' || n || ':' || (effective_on - current_date), ' ' order by grade) from public.trophy_milestones() where trophy_key = 'torpe' and player_id = pg_temp.p()),
  '1:1:-9 2:3:-7 3:5:-5', 'hitos de Madera, Bronce y Plata');
select is((select grade || ':' || n from public.trophy_milestones() where trophy_key = 'debutante' and player_id = pg_temp.p()), '0:1', 'hito de un único');
-- Rectificar: se anula sin borrar y se restituye la misma fila.
delete from public.t153_occ where occ = 'm5';
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
select is(pg_temp.occ('torpe'), 'm1 m2 m3 m4', 'obtención anulada');
select is((select count(*)::int from public.trophy_occurrences where player_id = pg_temp.p() and trophy_key = 'torpe'), 6, 'anular no borra');
insert into public.t153_occ values ('torpe', 'm5', current_date - 5);
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
select is(pg_temp.occ('torpe'), 'm1 m2 m3 m4 m5', 'restituida');
select is((select count(*)::int from public.trophy_occurrences where player_id = pg_temp.p() and trophy_key = 'torpe'), 6, 'sin filas nuevas');

-- my_trophies.
create temp table mt as select * from public.my_trophies(2001);
select is((select count(*)::int from mt), (select count(*)::int from public.trophies), 'una fila por trofeo');
select is((select row(rarity, mode, grade, n, next_at)::text from mt where key = 'torpe'), '(common,event,3,5,10)', 'grado, recuento y próximo umbral');
select is((select row(rarity, mode, grade, n, next_at)::text from mt where key = 'debutante'), '(common,unique,0,1,)', 'único: sin grado');
select is((select row(grade, n, next_at)::text from mt where key = 'pillo'), '(0,0,)', 'bloqueado: nada de progreso');
select is((select count(*)::int from mt where unlocked_at is null and (grade <> 0 or n <> 0 or next_at is not null)), 0, 'ningún bloqueado enseña progreso');
select is((select count(*)::int from mt where key like 'secreto\_%' and mode is not null), 0, 'secreto bloqueado: tampoco el modo');
delete from public.trophy_occurrences where player_id = pg_temp.p();
select is((select row(grade, n, next_at)::text from public.my_trophies(2001) where key = 'torpe'), '(1,1,3)', 'sin sincronizar: Madera');

-- Temporada nueva: lo anterior no se anula; solo se repiten las reglas que miran la temporada actual.
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (982, '2002/03', current_date, current_date + 200);
delete from public.t153_ok where key = 'fijo_5';
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
select is(pg_temp.occ('nuevo_messi'), 's981 s982', 'mercado: segunda temporada, segunda obtención');
select is(pg_temp.occ('el_cholo') || pg_temp.occ('goat'), 's981s981', 'acumulados de siempre: no se regalan al empezar temporada');
select is(pg_temp.occ('fijo_5'), 'legacy', 'año anulado: queda el desbloqueo no revocable');
delete from public.t153_ok where src = 's2';
do $$ begin perform public.trophies_sync(pg_temp.p()); end $$;
select is(pg_temp.occ('nuevo_messi'), 's981', 'la actual se anula, la pasada no');

select * from finish();
rollback;
