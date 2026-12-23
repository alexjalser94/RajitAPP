begin;
create extension if not exists pgtap with schema extensions;
update private.mission_seed set since = '-infinity'; -- tests: partidos de prueba anteriores al corte
select plan(66);

-- 0097: trofeos de Fase B. Las fuentes (affinity_pairs, card_series, card_editions, mission_results, season_over)
-- se sustituyen por stubs SOLO en esta transacción para probar las reglas de trophy_status_v3 de forma aislada.
delete from public.matches;
insert into auth.users (id, email)
select ('a9700000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'fb' || n || '@rajitapp.vercel.app' from generate_series(1, 30) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9700000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a9700000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'fb' || n, 'FB' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 30) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c9700000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       1, 0, now() - interval '1 day', 'b9700000-0000-0000-0000-000000000001'
  from generate_series(1, 20) n;
insert into public.attendance (match_id, player_id, role, goalkeeper)
values ('c9700000-0000-0000-0000-000000000014', 'b9700000-0000-0000-0000-000000000001', 'played', true);

create function pg_temp.p(n int) returns uuid language sql immutable as
$$ select ('b9700000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as
$$ select ('c9700000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.t(n int, k text) returns boolean language sql as
$$ select v.ok from public.trophy_status_v3(pg_temp.p(n)) v where v.key = k $$;

-- Catálogo y permisos.
select is((select count(*)::int from public.trophies where sort between 157 and 198), 42, '42 trofeos nuevos (157-198)');
select ok((select bool_and(secret) from public.trophies where sort between 157 and 198), 'todos secretos');
select is((select count(*)::int from public.trophies where sort between 157 and 198 and negative), 14, '14 negativos');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v3(uuid)', 'execute'), 'authenticated no ejecuta v3');
select ok(not has_function_privilege('anon', 'public.trophy_status_v3(uuid)', 'execute'), 'anon no ejecuta v3');
select ok((select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p
            where p.oid = 'public.trophy_status_v3(uuid)'::regprocedure), 'v3 security definer y search_path vacío');
select ok(pg_get_functiondef('public.trophy_status_v3(uuid)'::regprocedure) !~* '\m(public\.ratings|award_votes|month_votes|ballots|private\.)',
          'v3 no lee votos, recibos ni private');
select is((select count(*)::int from public.trophy_status_v3(pg_temp.p(1))), 42, 'v3 devuelve las 42 claves');

-- Stubs.
create or replace function public.season_over() returns boolean language sql stable set search_path = '' as
$$ select coalesce(nullif(current_setting('test.so', true), ''), 'f')::boolean $$;
create or replace function public.affinity_pairs() returns table (a uuid, b uuid, n int, assists int, idx int)
language sql stable set search_path = '' as $$
  select pg_temp.p(x), pg_temp.p(y), n, 0, i from (values
    (1,2,10,100), (1,3,6,100), (1,6,6,80), (1,7,6,80), (1,8,6,80), (2,3,6,15), (4,5,10,10), (4,6,6,80), (5,6,6,80),
    (2,9,6,30), (3,9,6,30), (4,9,6,30), (5,9,6,30), (7,9,6,30), (2,10,6,30), (3,10,6,30), (4,10,6,30), (7,10,6,30),
    (8,9,3,0)) v(x, y, n, i)
$$;
create or replace function public.card_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, overall numeric,
               attrs jsonb, estimated text[], gk boolean, f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
language sql stable set search_path = '' as $$
  select pg_temp.p(x), pg_temp.m(o), null::date, null::smallint, o, ov, null::jsonb, null::text[], false,
         null::numeric, null::numeric, false, false, false
    from (values (1,1,38), (1,2,86), (1,3,99), (1,4,70), (2,1,45), (2,2,60), (3,1,80), (3,2,72)) v(x, o, ov)
$$;
create or replace function public.card_editions_from(p_series jsonb)
returns table (player_id uuid, edition text, match_id uuid, played_on date, jornada smallint)
language sql stable set search_path = '' as $$
  select pg_temp.p(1), e, pg_temp.m(1), null::date, null::smallint from unnest(array['mvp', 'nvp', 'dandy', 'heroe', 'winter']) e
  union all select pg_temp.p(2), 'mvp', pg_temp.m(g), null, null from generate_series(1, 15) g
$$;
create or replace function public.mission_results(p_match uuid default null)
returns table (assignment_id uuid, match_id uuid, player_id uuid, role text, mission_key text, difficulty text,
               params jsonb, reward numeric, xp int, revealed boolean, state text)
language sql stable set search_path = '' as $$
  select gen_random_uuid(), pg_temp.m(g), pg_temp.p(x), r, 'k', d, '{}'::jsonb,
         case d when 'facil' then 1 when 'media' then 3 when 'dificil' then 5 else 10 end,
         case d when 'facil' then 10 when 'media' then 30 when 'dificil' then 50 else 100 end, rv, s
    from (values
      -- p1: 5 fallos, rescate con 3 legendarias, fácil/media/difícil, anulada, DT y portero; una sin desclasificar.
      (1,1,'player','facil','failed',true), (1,2,'player','facil','failed',true), (1,3,'player','facil','failed',true),
      (1,4,'player','facil','failed',true), (1,5,'player','facil','failed',true),
      (1,6,'player','legendaria','completed',true), (1,7,'player','legendaria','completed',true),
      (1,8,'player','legendaria','completed',true), (1,9,'player','facil','completed',true),
      (1,10,'player','media','completed',true), (1,11,'player','dificil','completed',true),
      (1,12,'player','facil','void',true), (1,13,'coach','legendaria','completed',true),
      (1,14,'player','legendaria','completed',true), (1,15,'player','facil','completed',false)
      union all select 2, g, 'player', 'facil', 'failed', true from generate_series(1, 20) g
      union all select 3, g, 'player', 'facil', 'completed', true from generate_series(1, 15) g) v(x, g, r, d, s, rv)
$$;

-- Prensa.
insert into public.news (event_key, kind, player_ids, status)
select 'fb:p1:' || g, 'portada', array[pg_temp.p(1)], 'published' from generate_series(1, 5) g
union all select 'fb:p1:h', 'portada', array[pg_temp.p(1)], 'hidden'
union all select 'fb:p2:' || g, 'portada', array[pg_temp.p(2)], 'published' from generate_series(1, 4) g
union all select 'fb:p2:v', 'portada', array[pg_temp.p(2)], 'void'
union all select 'fb:v1', 'mercado', array[pg_temp.p(1)], 'published'
union all select 'fb:v2', 'mercado', array[pg_temp.p(1)], 'published'
union all select 'fb:v3', 'mercado', array[pg_temp.p(2)], 'published';
insert into public.news_reactions (news_id, player_id, emoji)
select (select id from public.news where event_key = 'fb:v1'), pg_temp.p(g), case when g <= 15 then 'haha' else 'like' end
  from generate_series(1, 20) g
union all select (select id from public.news where event_key = 'fb:v2'), pg_temp.p(g), 'haha' from generate_series(1, 15) g
union all select (select id from public.news where event_key = 'fb:v3'), pg_temp.p(g), 'haha' from generate_series(1, 19) g;
insert into public.press_interviews (match_id, player_id, question_key, status, answer, deadline)
select pg_temp.m(g), pg_temp.p(1), 'mvp', 'answered', 'Sí', now() + g * interval '1 hour' from generate_series(1, 10) g
union all select pg_temp.m(g), pg_temp.p(2), 'mvp', 'declined', null, now() + g * interval '1 hour' from generate_series(1, 5) g
union all select pg_temp.m(g), pg_temp.p(3), 'mvp', case when g = 5 then 'pending' else 'expired' end, null,
                 now() - (10 - g) * interval '1 hour' from generate_series(1, 5) g
union all select pg_temp.m(g), pg_temp.p(4), 'mvp', case when g = 3 then 'answered' else 'expired' end,
                 case when g = 3 then 'x' end, now() - (10 - g) * interval '1 hour' from generate_series(1, 6) g;

-- Afinidades.
select ok(pg_temp.t(1, 'romeo_julieta') and pg_temp.t(2, 'romeo_julieta'), 'Romeo y Julieta: 100 con 10 juntos');
select ok(not pg_temp.t(3, 'romeo_julieta'), 'Romeo: 100 con 6 juntos no');
select ok(pg_temp.t(4, 'tom_jerry'), 'Tom y Jerry: 10 con 10 juntos');
select ok(not pg_temp.t(2, 'tom_jerry'), 'Tom y Jerry: 15 no');
select ok(pg_temp.t(1, 'relaciones_publicas'), 'relaciones públicas: 5 por encima de 75');
select ok(not pg_temp.t(6, 'relaciones_publicas'), 'relaciones públicas: 3 no');
select ok(pg_temp.t(9, 'el_solitario'), 'solitario: 5 evaluables por debajo de 40 (ignora < min_pairs)');
select ok(not pg_temp.t(10, 'el_solitario'), 'solitario: 4 evaluables no');
select ok(pg_temp.t(1, 'triangulo_amoroso'), 'triángulo: >90 con dos que se llevan < 20');
select ok(not pg_temp.t(6, 'triangulo_amoroso'), 'triángulo: no');
select ok(pg_temp.t(6, 'el_mediador'), 'mediador: >75 con los dos de la mayor rivalidad');
select ok(not pg_temp.t(1, 'el_mediador'), 'mediador: no');
select ok(not pg_temp.t(1, 'rey_vestuario') and not pg_temp.t(9, 'oveja_negra'), 'rey/oveja solo con la temporada acabada');

-- Cartas.
select ok(pg_temp.t(1, 'panini') and not pg_temp.t(2, 'panini'), 'Panini: 5 tipos distintos');
select ok(pg_temp.t(2, 'coleccionista_compulsivo') and not pg_temp.t(1, 'coleccionista_compulsivo'), 'coleccionista: 15 ediciones');
select ok(pg_temp.t(1, 'carton_a_galactico') and not pg_temp.t(2, 'carton_a_galactico'), 'de cartón a galáctico');
select ok(pg_temp.t(3, 'nino_de_oro') and not pg_temp.t(2, 'nino_de_oro'), 'niño de oro: 75+');
select ok(pg_temp.t(1, 'carta_galactica') and not pg_temp.t(3, 'carta_galactica'), 'galáctico: 95+');
select ok(pg_temp.t(1, 'hombre_perfecto') and not pg_temp.t(3, 'hombre_perfecto'), 'hombre perfecto: 99');
select ok(pg_temp.t(2, 'madera_futbolista') and not pg_temp.t(1, 'madera_futbolista'), 'madera: 40-49');
select ok(pg_temp.t(1, 'reciclable') and not pg_temp.t(2, 'reciclable'), 'reciclable: < 40');
select ok(pg_temp.t(1, 'promesa_incumplida') and not pg_temp.t(3, 'promesa_incumplida'), 'promesa incumplida: -20 desde el máximo');
select ok(pg_temp.t(1, 'otra_epoca') and not pg_temp.t(3, 'otra_epoca'), 'otra época: -10 desde el máximo');
select ok(not pg_temp.t(4, 'nino_de_oro') and not pg_temp.t(4, 'promesa_incumplida'), 'sin carta no concede');

-- Misiones.
select ok(pg_temp.t(1, 'licencia_para_jugar') and not pg_temp.t(2, 'licencia_para_jugar'), 'licencia: primera cumplida');
select ok(pg_temp.t(1, 'agente_007') and not pg_temp.t(4, 'agente_007'), '007: 7 cumplidas (8, sin la no desclasificada)');
select ok(pg_temp.t(1, 'ethan_hunt') and pg_temp.t(1, 'mision_imposible'), 'Ethan Hunt y Misión imposible: 5 legendarias');
select ok(not pg_temp.t(3, 'ethan_hunt') and not pg_temp.t(3, 'infiltrado'), 'sin legendarias; 15 < 25');
select ok(pg_temp.t(1, 'agente_perfecto'), 'agente perfecto: 6 seguidas');
select ok(pg_temp.t(1, 'mortadelo') and pg_temp.t(2, 'mortadelo') and not pg_temp.t(3, 'mortadelo'), 'Mortadelo: 5 fallos seguidos');
select ok(pg_temp.t(2, 'filemon') and not pg_temp.t(1, 'filemon'), 'Filemón: 10 fáciles fallidas');
select ok(pg_temp.t(2, 'la_tia') and not pg_temp.t(1, 'la_tia'), 'La T.I.A.: 20 fallidas');
select ok(pg_temp.t(1, 'agente_expediente') and not pg_temp.t(3, 'agente_expediente'), 'expedientes: todos los niveles');
select ok(pg_temp.t(1, 'operacion_rescate') and not pg_temp.t(2, 'operacion_rescate'), 'rescate tras 5 fallos');
select ok(pg_temp.t(1, 'agente_millonario') and not pg_temp.t(3, 'agente_millonario'), 'millonario: 50 € (no 15)');
select ok(pg_temp.t(1, 'agente_elegido') and not pg_temp.t(3, 'agente_elegido'), 'elegido: 3 legendarias seguidas');
select ok(pg_temp.t(1, 'agente_todoterreno') and not pg_temp.t(3, 'agente_todoterreno'), 'todoterreno: campo, portero y DT');
select ok(not pg_temp.t(3, 'objetivo_cumplido') and not pg_temp.t(2, 'agente_desautorizado') and not pg_temp.t(1, 'su_majestad'),
          'trofeos de final de temporada esperan al cierre');

-- Prensa.
select ok(pg_temp.t(1, 'portadista') and not pg_temp.t(2, 'portadista'), 'portadista: 5 publicadas (oculta/anulada no)');
select ok(pg_temp.t(1, 'viral') and not pg_temp.t(2, 'viral'), 'viral: 20 reacciones (19 no)');
select ok(pg_temp.t(1, 'bufon_mediatico') and not pg_temp.t(2, 'bufon_mediatico'), 'bufón: 30 risas');
select ok(pg_temp.t(1, 'el_tertuliano') and not pg_temp.t(2, 'el_tertuliano'), 'tertuliano: 10 respondidas');
select ok(pg_temp.t(2, 'sin_comentarios') and not pg_temp.t(1, 'sin_comentarios'), 'sin comentarios: 5 declinadas');
select ok(pg_temp.t(3, 'censurado') and not pg_temp.t(4, 'censurado'), 'censurado: 5 caducadas seguidas (cortado no)');

-- Fin de temporada.
select set_config('test.so', 't', true);
select ok(pg_temp.t(1, 'rey_vestuario') and pg_temp.t(9, 'oveja_negra'), 'rey y oveja con la temporada acabada');
select ok(not pg_temp.t(9, 'rey_vestuario') and not pg_temp.t(1, 'oveja_negra'), 'rey/oveja al revés no');
select ok(pg_temp.t(3, 'objetivo_cumplido') and not pg_temp.t(1, 'objetivo_cumplido'), 'objetivo cumplido: 100 % de 15 (13 válidas no)');
select ok(pg_temp.t(2, 'agente_desautorizado') and not pg_temp.t(3, 'agente_desautorizado'), 'desautorizado: 0 % de 20');
select ok(pg_temp.t(1, 'su_majestad') and not pg_temp.t(3, 'su_majestad'), 'su majestad: 1.º en XP');
select set_config('test.so', 'f', true);

-- my_trophies: concede, enmascara y revoca.
grant execute on function pg_temp.p(int), pg_temp.m(int) to authenticated;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9700000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'romeo_julieta'), null, 'my_trophies concede Romeo');
select set_config('request.jwt.claims', '{"sub":"a9700000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is((select row(label, emoji, descripcion, unlocked_at)::text from public.my_trophies(2001) where key = 'secreto_157'),
          row('Trofeo secreto', '❓', '', null::timestamptz)::text, 'secreto no conseguido enmascarado');
select is((select count(*)::int from public.my_trophies(2001) where key = 'romeo_julieta'), 0, 'la key del secreto no se filtra');
reset role;

create or replace function public.affinity_pairs() returns table (a uuid, b uuid, n int, assists int, idx int)
language sql stable set search_path = '' as $$ select pg_temp.p(1), pg_temp.p(2), 10, 0, 50 $$;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9700000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*)::int from public.my_trophies(2001) where key = 'romeo_julieta'), 0, 'Romeo revocable: se retira');
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'panini'), null, 'Panini sigue');
reset role;

-- cristobal_colon: quien tenía todos los anteriores lo pierde hasta conseguir los nuevos.
update public.trophies set revocable = false;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(12), t.key from public.trophies t
 where not t.honorary and t.sort < 157 and t.key not in ('caza_tesoros', 'el_antiheroe');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9700000-0000-0000-0000-000000000012","role":"authenticated"}', true);
select is((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'Colón se retira sin los nuevos');
reset role;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(12), t.key from public.trophies t where t.sort between 157 and 198 or t.sort >= 199 and not t.negative;
set local role authenticated;
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'Colón vuelve con los nuevos');
reset role;
select is((select count(*)::int from public.player_trophies where player_id = pg_temp.p(12) and trophy_key = 'cristobal_colon'),
          1, 'Colón sin duplicar');
-- Sin ningún negativo también se consigue (decisión del dueño: los negativos no cuentan).
delete from public.player_trophies pt using public.trophies t
 where pt.player_id = pg_temp.p(12) and t.key = pt.trophy_key and t.negative;
set local role authenticated;
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'Colón sin trofeos negativos');
reset role;

select * from finish();
rollback;
