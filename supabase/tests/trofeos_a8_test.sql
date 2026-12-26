begin;
create extension if not exists pgtap with schema extensions;
select plan(77);

-- 0107: trofeos A8 (retos, forma, récords). challenge_results, form_series y records_book se sustituyen por stubs
-- SOLO en esta transacción; los rechazos salen de challenges reales.

-- Backfill (la migración ya corrió con el seed): ningún trofeo nuevo concedido sin ver.
select is((select count(*)::int from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
            where t.sort >= 250 and not pt.seen), 0, 'backfill: trofeos nuevos con seen = true');

delete from public.matches;
delete from public.seasons;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (981, '2001/02', date '2001-08-01', date '2002-06-30');
insert into auth.users (id, email)
select ('a1070000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'a8' || n || '@rajitapp.vercel.app' from generate_series(1, 8) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b1070000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a1070000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'a8' || n, 'A8' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 8) n;
create function pg_temp.p(n int) returns uuid language sql immutable as
$$ select ('b1070000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as
$$ select ('c1070000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.t(n int, k text) returns boolean language sql as
$$ select v.ok from public.trophy_status_a8(pg_temp.p(n)) v where v.key = k $$;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at)
select pg_temp.m(i), date '2001-09-01' + i, 'R' || i, 900 + i, true, true, 1, 0, now() - interval '1 day'
  from generate_series(1, 30) i;
-- Rechazos: p8 -> p7 en 10 partidos.
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status)
select pg_temp.m(i), pg_temp.p(8), pg_temp.p(7), 'paquetes', 1, 'rejected' from generate_series(1, 10) i;

-- Catálogo y permisos.
select is((select count(*)::int from public.trophies), 339, 'catálogo de 339 trofeos');
select is((select count(*)::int from public.trophies where sort between 250 and 286), 37, '37 trofeos nuevos (250-286)');
select ok((select bool_and(secret and not season) from public.trophies where sort between 250 and 286), 'todos secretos');
select is((select count(*)::int from public.trophies where sort between 250 and 286 and negative), 13, '13 negativos nuevos');
select is((select array_agg(key order by sort) from public.trophies where sort between 250 and 286 and revocable),
          array['hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros'], 'solo récords revocables');
select is((select count(*)::int from public.trophies where secret), 195, '195 secretos (105 + 37 + 26 + 23 + 4)');
select is((select count(*)::int from public.trophies where negative), 115, '115 negativos (90 + 13 + 9 + 3)');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_a8(uuid)', 'execute'), 'authenticated no ejecuta a8');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v5(uuid)', 'execute'), 'authenticated no ejecuta v5');
select ok(not has_function_privilege('anon', 'public.trophy_status_v5(uuid)', 'execute'), 'anon no ejecuta v5');
select ok(not has_function_privilege('authenticated', 'public.records_cache_refresh()', 'execute'), 'authenticated no refresca caché');
select ok(not has_table_privilege('authenticated', 'public.records_cache', 'select'), 'authenticated no lee el caché');
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']) from pg_proc p
            where p.oid in ('public.trophy_status_a8(uuid)'::regprocedure, 'public.trophy_status_v5(uuid)'::regprocedure,
                            'public.records_cache_refresh()'::regprocedure)), 'definer y search_path vacío');
select ok(pg_get_functiondef('public.trophy_status_a8(uuid)'::regprocedure) !~* '\m(public\.ratings|award_votes|month_votes|ballots|private\.)',
          'a8 no lee votos, recibos ni private');
select is((select count(*)::int from public.trophy_status_a8(pg_temp.p(1))), 37, 'a8 devuelve las 37 claves');
select is((select count(*)::int from public.trophy_status_v5(pg_temp.p(1))),
          (select count(*)::int from public.trophy_status_v4(pg_temp.p(1))) + 63, 'v5 = v4 + 37 + 26');

-- Stubs.
create or replace function public.challenge_results(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable set search_path = '' as $$
  -- p1 gana a p2 en m1..m10 (10 modalidades, 5 €) y en m16 (la 11.ª); empatan m11..m15.
  select gen_random_uuid(), pg_temp.m(i), pg_temp.p(1), pg_temp.p(2),
         (array['paquetes', 'killers', 'camareros', 'egos', 'conos', 'millonarios', 'protagonistas', 'lenadores',
                'popularidad', 'desgraciados'])[i], 5::numeric, 'win', pg_temp.p(1), null::numeric, null::numeric
    from generate_series(1, 10) i
  union all select gen_random_uuid(), pg_temp.m(16), pg_temp.p(1), pg_temp.p(2), 'mago', 5, 'win', pg_temp.p(1), null, null
  union all select gen_random_uuid(), pg_temp.m(i), pg_temp.p(2), pg_temp.p(1), 'paquetes', 1, 'draw', null, null, null
    from generate_series(11, 15) i
  -- p4 gana a p3 en m1..m3; p3 se venga en m4.
  union all select gen_random_uuid(), pg_temp.m(i), pg_temp.p(3), pg_temp.p(4), 'egos', 1, 'win',
                   case when i = 4 then pg_temp.p(3) else pg_temp.p(4) end, null, null
    from generate_series(1, 4) i
  -- p5: solo nulos y pendientes (no cuentan).
  union all select gen_random_uuid(), pg_temp.m(1), pg_temp.p(5), pg_temp.p(6), 'egos', 1, 'void', null, null, null
  union all select gen_random_uuid(), pg_temp.m(2), pg_temp.p(5), pg_temp.p(6), 'egos', 1, 'pending_result', null, null, null
$$;
create or replace function public.form_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, r numeric, f numeric,
               score numeric, n int, mvp boolean, dandy boolean, vaya boolean, pos bigint, neg bigint,
               b numeric, pen numeric, k int, f_now numeric)
language sql stable set search_path = '' as $$
  select pg_temp.p(x), pg_temp.m(o::int), date '2001-09-01' + o::int, null::smallint, o::int, null::numeric, v, null::numeric, 0,
         false, false, false, 0::bigint, 0::bigint,
         v, 0::numeric, 5, v
    from (select x, o, v from (values
            -- p1: 10..60 (5 subidas), 100 (resurrección en 6 partidos)
            (1, array[10, 20, 30, 40, 50, 60, 99.6]::numeric[]),
            -- p2: 90 x10 (fuego eterno), 4 (héroe a villano), 30 (subida >= 25 en la misma temporada)
            (2, array[90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 4, 30]::numeric[]),
            -- p3: 70 x20 (incombustible), 75 en el 21 (mejor versión)
            (3, array_fill(70::numeric, array[20]) || array[75::numeric]),
            -- p4: 34..30, 20 x5 (titanic y cuesta abajo sin edad de hielo)
            (4, array[34, 33, 32, 31, 30, 20, 20, 20, 20, 20]::numeric[]),
            -- p5: forma nula y luego 20 x10 (edad de hielo)
            (5, array[null, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20]::numeric[])) s(x, a),
          lateral unnest(s.a) with ordinality u(v, o)) z
$$;
create or replace function public.records_book() returns jsonb language sql stable set search_path = '' as $$
  select coalesce(nullif(current_setting('test.rb', true), ''), '[]')::jsonb
$$;
create function pg_temp.rb(j jsonb) returns void language sql as $$
  select set_config('test.rb', j::text, true);
  update public.records_cache set at = '-infinity';
  select public.records_cache_refresh();
$$;
select pg_temp.rb(jsonb_build_array(
  jsonb_build_object('key', 'goles_partido', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)))),
  jsonb_build_object('key', 'nota_max', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)))),
  jsonb_build_object('key', 'goles_total', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)))),
  jsonb_build_object('key', 'mvp_total', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)),
                                                                       jsonb_build_object('player_id', pg_temp.p(2)))),
  jsonb_build_object('key', 'racha_goles', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)))),
  jsonb_build_object('key', 'nota_min', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)),
                                                                      jsonb_build_object('player_id', pg_temp.p(2)))),
  jsonb_build_object('key', 'chapas_neg', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)),
                                                                        jsonb_build_object('player_id', pg_temp.p(2)))),
  jsonb_build_object('key', 'nvp_total', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)),
                                                                       jsonb_build_object('player_id', pg_temp.p(2)))),
  jsonb_build_object('key', 'racha_nvp', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(2)))),
  jsonb_build_object('key', 'mercado_min', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(2)))),
  jsonb_build_object('key', 'victoria_max', 'holders', jsonb_build_array(jsonb_build_object('player_id', null,
                                                                                            'match_id', pg_temp.m(1))))));

-- Retos.
select ok(pg_temp.t(1, 'gladiador') and pg_temp.t(1, 'espartaco'), 'p1 gladiador y espartaco');
select ok(pg_temp.t(1, 'maximo_decimo_meridio'), 'p1 10 victorias');
select ok(pg_temp.t(1, 'invicto_retos'), 'p1 invicto (5 seguidas)');
select ok(pg_temp.t(1, 'tu_padre') and pg_temp.t(1, 'paternidad_confirmada'), 'p1 tu padre y paternidad');
select ok(pg_temp.t(1, 'el_pacificador'), 'p1 pacificador (5 empates)');
select ok(pg_temp.t(1, 'el_atracador'), 'p1 atracador (+50)');
select ok(pg_temp.t(1, 'coleccionista_retos'), 'p1 coleccionista (11 modalidades: >= 10)');
select ok(not pg_temp.t(4, 'coleccionista_retos'), 'p4 una sola modalidad: sin coleccionista');
select is((select descripcion from public.trophies where key = 'coleccionista_retos'), 'Ganar retos en 10 modalidades distintas.', 'texto del coleccionista');
select ok(not pg_temp.t(1, 'la_venganza'), 'p1 sin venganza');
select ok(not pg_temp.t(1, 'saco_retos') and not pg_temp.t(1, 'la_ruina'), 'p1 sin negativos de retos');
select ok(pg_temp.t(2, 'gladiador') and not pg_temp.t(2, 'espartaco'), 'p2 disputa sin ganar');
select ok(pg_temp.t(2, 'saco_retos'), 'p2 saco de boxeo (5 seguidas)');
select ok(pg_temp.t(2, 'complejo_inferioridad'), 'p2 complejo (5 ante p1)');
select ok(pg_temp.t(2, 'la_ruina'), 'p2 la ruina (-50)');
select ok(pg_temp.t(3, 'la_venganza'), 'p3 venganza tras 3 derrotas');
select ok(pg_temp.t(3, 'espartaco') and not pg_temp.t(3, 'tu_padre'), 'p3 espartaco sin tu padre');
select ok(not pg_temp.t(3, 'saco_retos'), 'p3: 3 derrotas no son saco');
select ok(pg_temp.t(4, 'tu_padre') and not pg_temp.t(4, 'la_venganza'), 'p4 tu padre (3 a p3) sin venganza');
select ok(not pg_temp.t(5, 'gladiador'), 'nulos y pendientes no cuentan');
select ok(pg_temp.t(7, 'el_cobarde') and not pg_temp.t(7, 'nadie_me_quiere'), 'p7 cobarde (10 rechazos dados)');
select ok(pg_temp.t(8, 'nadie_me_quiere') and not pg_temp.t(8, 'el_cobarde'), 'p8 nadie me quiere (10 recibidos)');

-- Forma.
select ok(pg_temp.t(1, 'esta_pasando') and pg_temp.t(1, 'modo_dios') and pg_temp.t(1, 'forma_elegido'), 'p1 75/85/95');
select ok(pg_temp.t(1, 'perfeccion_forma'), 'p1 perfección (99,6 redondea a 100)');
select ok(pg_temp.t(1, 'codigo_rojo') and pg_temp.t(1, 'desahuciado') and not pg_temp.t(1, 'ultimo_aliento'), 'p1 <25 y <15 pero no <5');
select ok(pg_temp.t(1, 'resurreccion_divina'), 'p1 resurrección divina');
select ok(pg_temp.t(1, 'ave_fenix'), 'p1 ave fénix (5 subidas)');
select ok(not pg_temp.t(1, 'termometro_roto'), 'p1 solo sube: sin termómetro');
select ok(pg_temp.t(2, 'fuego_eterno'), 'p2 fuego eterno');
select ok(pg_temp.t(2, 'heroe_villano') and pg_temp.t(2, 'ultimo_aliento'), 'p2 héroe a villano y último aliento');
select ok(pg_temp.t(2, 'termometro_roto'), 'p2 termómetro roto');
select ok(not pg_temp.t(2, 'perfeccion_forma') and not pg_temp.t(2, 'forma_elegido'), 'p2 sin 95');
select ok(not pg_temp.t(2, 'titanic'), 'p2 una caída no es titanic');
select ok(pg_temp.t(3, 'incombustible'), 'p3 incombustible');
select ok(pg_temp.t(3, 'mi_mejor_version'), 'p3 mejor versión tras 20');
select ok(pg_temp.t(3, 'esta_pasando'), 'p3 alcanza 75');
select ok(not pg_temp.t(1, 'mi_mejor_version'), 'p1 nuevo máximo antes de 20: no cuenta');
select ok(pg_temp.t(4, 'titanic') and pg_temp.t(4, 'cuesta_abajo'), 'p4 titanic y cuesta abajo');
select ok(not pg_temp.t(4, 'edad_hielo'), 'p4 solo 5 bajo 25: sin edad de hielo');
select ok(pg_temp.t(5, 'edad_hielo'), 'p5 edad de hielo (forma nula no corta)');
select ok(not pg_temp.t(5, 'incombustible') and not pg_temp.t(5, 'ave_fenix'), 'p5 sin positivos');
select ok(not pg_temp.t(6, 'codigo_rojo') and not pg_temp.t(6, 'esta_pasando'), 'sin forma: nada');

-- Récords (desde el caché).
select ok(pg_temp.t(1, 'hombre_record') and not pg_temp.t(1, 'dueno_historia'), 'p1 hombre récord (8), no dueño');
select ok(pg_temp.t(1, 'orgullo_libros'), 'p1 orgullo (5 positivos)');
select ok(not pg_temp.t(1, 'verguenza_libros'), 'p1 3 negativos: sin vergüenza');
select ok(pg_temp.t(1, 'jekyll_libros'), 'p1 jekyll (3 y 3)');
select ok(pg_temp.t(2, 'verguenza_libros') and pg_temp.t(2, 'hombre_record'), 'p2 vergüenza (5 negativos) y hombre récord');
select ok(not pg_temp.t(2, 'orgullo_libros') and not pg_temp.t(2, 'jekyll_libros'), 'p2 sin orgullo ni jekyll');
select ok(not pg_temp.t(3, 'hombre_record'), 'récord de equipo no cuenta');
select ok((select bool_and(not ok) from public.trophy_status_a8(pg_temp.p(6))), 'p6 sin trofeos A8');

-- Caché: no recalcula dentro del TTL.
select set_config('test.rb', '[]', true);
select public.records_cache_refresh();
select ok(pg_temp.t(1, 'hombre_record'), 'caché vigente: no recalcula');

-- my_trophies: concede y revoca récords (TTL caducado), retos/forma no se revocan.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1070000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*)::int from public.my_trophies(2001)), 339, 'my_trophies devuelve 339 filas');
reset role;
set local role authenticated;
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'hombre_record'), null, 'p1 consigue hombre récord');
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'gladiador'), null, 'p1 consigue gladiador');
select is((select count(*)::int from public.my_trophies(2001) where key = 'dueno_historia'), 0, 'secreto no conseguido sin key');
reset role;
select pg_temp.rb('[]');
create or replace function public.challenge_results(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable set search_path = '' as $$ select null::uuid, null::uuid, null::uuid, null::uuid, null, null::numeric, null, null::uuid, null::numeric, null::numeric where false $$;
set local role authenticated;
select is((select unlocked_at from public.my_trophies(2001) where key = 'secreto_282'), null, 'hombre récord revocado al perder los récords');
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'gladiador'), null, 'gladiador no se revoca');
reset role;
select is((select count(*)::int from public.player_trophies where player_id = pg_temp.p(1) and trophy_key = 'orgullo_libros'), 0,
          'orgullo revocado');

-- cristobal_colon: no exige récords ni perfeccion_forma (ni negativos).
update public.trophies set revocable = false;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(6), t.key from public.trophies t
 where not t.honorary and not t.negative
   and t.key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes', 'amado_odiado', 'renacimiento',
                     'cambio_turno', 'hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros',
                     'perfeccion_forma', 'incombustible');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1070000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'sin Colón sin un A8 positivo');
reset role;
insert into public.player_trophies (player_id, trophy_key) values (pg_temp.p(6), 'incombustible');
set local role authenticated;
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null,
            'Colón sin récords, perfección ni negativos');
reset role;

select * from finish();
rollback;
