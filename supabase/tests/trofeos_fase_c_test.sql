begin;
create extension if not exists pgtap with schema extensions;
select plan(71);

-- 0103: trofeos de Fase C, ediciones de carta, exclusión del pago de objetivos y prensa. Los congelados
-- (season_goals/settlements, season_award_results, month_award_results, legend_unlocks) se siembran a mano.
-- p1..p4 objetivos, p5..p10 Museo, p11..p13 mensuales, p13/p14 álbum, p20 Colón, p21 secretos.

-- Backfill (la migración ya corrió con el seed): ningún trofeo nuevo concedido sin ver.
select is((select count(*)::int from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
            where t.sort >= 199 and not pt.seen), 0, 'backfill: trofeos nuevos con seen = true');

update private.mission_seed set since = '-infinity';
update private.goal_state set since = '-infinity';
delete from public.matches;
delete from public.seasons;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (991, '2001/02', date '2001-08-01', date '2002-06-30'),
 (992, '2002/03', date '2002-08-01', date '2003-06-30'),
 (993, '2003/04', date '2003-08-01', date '2004-06-30');

insert into auth.users (id, email)
select ('a1030000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'fc' || n || '@rajitapp.vercel.app' from generate_series(1, 25) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b1030000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a1030000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'fc' || n, 'FC' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 25) n;
create function pg_temp.p(n int) returns uuid language sql immutable as
$$ select ('b1030000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as
$$ select ('c1030000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1030000-0000-0000-0000-' || lpad(n::text, 12, '0'),
                                                           'role', 'authenticated')::text, true) $$;
create function pg_temp.t(n int, k text) returns boolean language sql as
$$ select v.ok from public.trophy_status_v4(pg_temp.p(n)) v where v.key = k $$;

-- m1..m4 = último partido de oct-ene (991), m5 = último de 991, m6 = 992, m7 = 993. Visibles (3 papeletas, cerrados).
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at)
select pg_temp.m(i), d, 'R' || i, 900 + i, true, true, 1, 0, now() - interval '1 day'
  from (values (1, date '2001-10-20'), (2, date '2001-11-20'), (3, date '2001-12-20'), (4, date '2002-01-20'),
               (5, date '2002-05-01'), (6, date '2002-10-05'), (7, date '2003-10-05')) v(i, d);
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 7) i, generate_series(1, 3) v;

-- Catálogo y permisos.
select cmp_ok((select count(*)::int from public.trophies), '>=', 339, 'catálogo de trofeos');
select is((select count(*)::int from public.trophies where sort between 199 and 249), 51, '51 trofeos nuevos (199-249)');
select ok((select bool_and(secret and not revocable and not season) from public.trophies where sort between 199 and 249),
          'nuevos: secretos, no revocables, no de temporada');
select is((select count(*)::int from public.trophies where sort between 199 and 249 and negative), 15, '15 negativos nuevos');
select is((select count(*)::int from public.trophies where secret), 288, '288 secretos (54 + 51 + 37 + 26 + 23 + 4 + 19 + 14 + 17 + 4 + 39)');
select is((select count(*)::int from public.trophies where negative), 126, '126 negativos (75 + 15 + 13 + 9 + 3 + 11)');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v4(uuid)', 'execute'), 'authenticated no ejecuta v4');
select ok(not has_function_privilege('anon', 'public.trophy_status_v4(uuid)', 'execute'), 'anon no ejecuta v4');
select ok(not has_function_privilege('authenticated', 'public.phase_c_freeze()', 'execute'), 'phase_c_freeze interna');
select ok((select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p
            where p.oid = 'public.trophy_status_v4(uuid)'::regprocedure), 'v4 security definer y search_path vacío');
select ok(pg_get_functiondef('public.trophy_status_v4(uuid)'::regprocedure) !~* '\m(public\.ratings|award_votes|month_votes|ballots|gala_votes|private\.)',
          'v4 no lee votos, recibos ni private');
select ok(not has_table_privilege('authenticated', 'public.month_award_results', 'select')
          and not has_table_privilege('authenticated', 'public.legend_unlocks', 'select'), 'congelados sin permisos directos');
select is((select count(*)::int from public.trophy_status_v4(pg_temp.p(1))), 93, 'v4 devuelve 42 + 51 claves');

-- Objetivos sembrados (valores congelados). p3 en 993 sin liquidar.
create function pg_temp.g(s int, n int, sl int, k text, d text, t numeric, res text, mid text, pre numeric) returns void
language sql as $$
  insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status, result, mid_state,
                                   value, pre_last_value, reward)
  values (s, pg_temp.p(n), sl, k, d, jsonb_build_object('t', t, 'cmp', '>='),
          case when sl = 5 then case when res = 'void' then 'expired' else 'signed' end else 'active' end,
          res, mid, t, pre, 0) $$;
select pg_temp.g(s, 1, 1, 'goles', 'facil', 3, 'completed', case when s = 991 then 'completado' end, case when s = 991 then 2 else 3 end),
       pg_temp.g(s, 1, 2, 'asistencias', 'media', 3, 'completed', case when s = 991 then 'completado' end, 3),
       pg_temp.g(s, 1, 3, 'partidos', 'dificil', 3, 'completed', case when s = 991 then 'completado' end, 3),
       pg_temp.g(s, 1, 4, 'goles', 'legendaria', 9, 'completed', case when s = 991 then 'en_peligro' else 'buen_camino' end, 9),
       pg_temp.g(s, 1, 5, 'mvp', 'media', 2, 'completed', 'completado', 2),
       pg_temp.g(s, 2, 1, 'goles', 'facil', 3, 'failed', 'en_peligro', 0),
       pg_temp.g(s, 2, 2, 'asistencias', 'media', 3, 'failed', 'en_peligro', 0),
       pg_temp.g(s, 2, 3, 'partidos', 'dificil', 3, 'failed', 'en_peligro', 0),
       pg_temp.g(s, 2, 4, 'goles', 'legendaria', 9, 'failed', 'en_peligro', 0),
       pg_temp.g(s, 2, 5, 'mvp', 'media', 2, 'failed', 'en_peligro', 0)
  from unnest(array[991, 992, 993]) s;
select pg_temp.g(993, 3, 1, 'goles', 'facil', 1, 'completed', 'completado', 1),
       pg_temp.g(991, 4, 1, 'chapa_turra', 'media', 0.1, 'completed', 'en_progreso', 0.2),
       pg_temp.g(991, 4, 2, 'chapa_escopeta', 'dificil', 0.1, 'completed', 'en_progreso', 0.2),
       pg_temp.g(991, 4, 3, 'chapa_fundido', 'legendaria', 0.1, 'completed', 'en_progreso', 0.2),
       pg_temp.g(991, 4, 4, 'partidos', 'facil', 3, 'completed', 'en_progreso', 3),
       pg_temp.g(991, 4, 5, 'goles', 'media', 5, 'void', null, null);
insert into public.season_goal_settlements (season_id, player_id, match_id, total, bonus, completed, valid, grade)
select s, pg_temp.p(1), case s when 991 then pg_temp.m(5) when 992 then pg_temp.m(6) else pg_temp.m(7) end,
       case when s = 991 then 20 else 0 end, 0, 5, 5, 'matricula' from unnest(array[991, 992, 993]) s
union all
select s, pg_temp.p(2), case s when 991 then pg_temp.m(5) when 992 then pg_temp.m(6) else pg_temp.m(7) end, 0, 0, 0, 5, 'expulsado'
  from unnest(array[991, 992, 993]) s
union all select 991, pg_temp.p(4), pg_temp.m(5), 0, 0, 4, 4, 'sobresaliente';

-- Museo: revelados salvo el Balón de Oro de 993 (gala pendiente).
insert into public.season_award_results (season_id, award_key, source, winner_ids, shame, revealed_at) values
 (991, 'balon_oro', 'auto', array[pg_temp.p(5), pg_temp.p(7)], false, now()),
 (991, 'bota_oro', 'auto', array[pg_temp.p(5), pg_temp.p(9)], false, now()),
 (991, 'rey_mvp', 'auto', array[pg_temp.p(5)], false, now()),
 (991, 'los_7_magnificos', 'auto', array[pg_temp.p(5)], false, now()),
 (991, 'balon_plomo', 'auto', array[pg_temp.p(6), pg_temp.p(10)], true, now()),
 (991, 'cono_oro', 'auto', array[pg_temp.p(10)], true, now()),
 (991, 'wallapop', 'auto', array[pg_temp.p(10)], true, now()),
 (992, 'balon_oro', 'auto', array[pg_temp.p(6)], false, now()),
 (992, 'balon_plomo', 'auto', array[pg_temp.p(7)], true, now()),
 (992, 'bota_oro', 'auto', array[pg_temp.p(9)], false, now()),
 (993, 'balon_oro', 'auto', array[pg_temp.p(8)], false, null),
 (993, 'bota_oro', 'auto', array[pg_temp.p(9)], false, now());
insert into public.legend_unlocks (player_id, legend_key, shame, match_id, played_on) values
 (pg_temp.p(5), 'leyenda_club', false, pg_temp.m(2), date '2001-11-20'),
 (pg_temp.p(10), 'cono_honorifico', true, pg_temp.m(2), date '2001-11-20');

-- Mensuales congelados.
create function pg_temp.aw(k text, ids int[]) returns jsonb language sql as $$
  select jsonb_build_object('key', k, 'value', 1, 'holders',
           (select jsonb_agg(jsonb_build_object('player_id', pg_temp.p(i))) from unnest(ids) i)) $$;
insert into public.month_award_results (month, awards, last_match) values
 (date '2001-10-01', jsonb_build_array(pg_temp.aw('mejor_puntuacion', '{11}'), pg_temp.aw('paquete', '{12}')), pg_temp.m(1)),
 (date '2001-11-01', jsonb_build_array(pg_temp.aw('mejor_puntuacion', '{11,12}')), pg_temp.m(2)),
 (date '2001-12-01', jsonb_build_array(pg_temp.aw('mejor_puntuacion', '{11}'), pg_temp.aw('bota', '{11}'),
                                       pg_temp.aw('camarero', '{11}'), pg_temp.aw('paquete', '{13}')), pg_temp.m(3)),
 (date '2002-01-01', jsonb_build_array(pg_temp.aw('revelacion', '{12}'), pg_temp.aw('paquete', '{11}')), pg_temp.m(4));

-- Stub: 7 misiones cumplidas de p1, 6 de p2 (agente_007).
create or replace function public.mission_results(p_match uuid default null)
returns table (assignment_id uuid, match_id uuid, player_id uuid, role text, mission_key text, difficulty text,
               params jsonb, reward numeric, xp int, revealed boolean, state text)
language sql stable set search_path = '' as $$
  select gen_random_uuid(), pg_temp.m(g), pg_temp.p(x), 'player', 'k', 'facil', '{}'::jsonb, 0::numeric, 0, true, 'completed'
    from (select 1 x, g from generate_series(1, 7) g union all select 2, g from generate_series(1, 6) g) v
$$;

-- Ediciones de carta (función real, sesión de miembro).
select pg_temp.as_user(1);
create temp table ed as select * from public.card_editions_from('[]'::jsonb);
select ok(exists (select 1 from ed where player_id = pg_temp.p(5) and edition = 'balon_oro' and match_id = pg_temp.m(5)),
          'edición Balón de Oro: ganador revelado, ancla último partido de la temporada');
select ok(not exists (select 1 from ed where edition = 'balon_oro' and player_id = pg_temp.p(8)), 'Balón de Oro sin revelar: sin edición');
select is((select count(*)::int from ed where edition = 'balon_oro'), 3, 'Balón de Oro solo para ganadores (p5, p7, p6)');
select ok(exists (select 1 from ed where player_id = pg_temp.p(5) and edition = 'tots'), 'TOTS de Los 7 Magníficos');
select ok(exists (select 1 from ed where player_id = pg_temp.p(11) and edition = 'potm' and match_id = pg_temp.m(1)), 'POTM, ancla del mes');
select ok(exists (select 1 from ed where player_id = pg_temp.p(12) and edition = 'wotm' and match_id = pg_temp.m(1)), 'WOTM');
select ok(exists (select 1 from ed where player_id = pg_temp.p(5) and edition = 'leyenda')
          and not exists (select 1 from ed where player_id = pg_temp.p(10) and edition = 'leyenda'), 'Leyenda solo de fama');
select ok(exists (select 1 from ed where player_id = pg_temp.p(1) and edition = 'agente_007')
          and not exists (select 1 from ed where player_id = pg_temp.p(2) and edition = 'agente_007'), 'Agente 007: 7.ª misión');
select ok((select public.card_params()->'editions' @> '["potm","wotm","tots","wots","leyenda","futuras","balon_oro","agente_007"]'::jsonb),
          'card_params con las 8 ediciones nuevas');

-- Pago de objetivos: valor real, fuera de subidas/caídas de récords.
select ok(exists (select 1 from public.market_extras(null) e where e.source = 'goal' and e.player_id = pg_temp.p(1)
                   and e.match_id = pg_temp.m(5) and e.delta = 20), 'market_extras: source goal en el último partido');
select is((select (x->>'value')::numeric from jsonb_array_elements(public.records_book()) x
            where x->>'key' = 'mercado_max' and x->'holders' @> jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)))),
          120::numeric, 'mercado_max con el valor real (100 + 10 + 20)');
select ok(not exists (select 1 from jsonb_array_elements(public.records_book()) x
                       where x->>'key' = 'mercado_subida' and x->'holders' @> jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1)))),
          'mercado_subida sin el pago de objetivos');
select ok(pg_get_functiondef('public.museum_compute(int)'::regprocedure) ~ 'season_goal_payments' and pg_get_functiondef('public.goal_paid(date,date)'::regprocedure) ~ 'season_goal_settlements', 'Museo: el_diamante/wallapop restan objetivos');
select ok(pg_get_functiondef('public.press_generate()'::regprocedure) ~ 'goal_extras', 'noticias de mercado sin objetivos');
select ok(pg_get_functiondef('public.press_generate()'::regprocedure) ~ 'museum_gala_status\(s\.id\) = ''finished''',
          'noticia de gala solo con la gala terminada');

-- Álbum: stub de ediciones (p13 todas las positivas de temporada en 991; p14 le falta una).
create or replace function public.card_editions_from(p_series jsonb)
returns table (player_id uuid, edition text, match_id uuid, played_on date, jornada smallint)
language sql stable set search_path = '' as $$
  select pg_temp.p(13), e, pg_temp.m(1), date '2001-10-20', null::smallint
    from unnest(array['mvp','dandy','modo_dios','on_fire','winter','redencion','heroe','potm','tots','futuras','balon_oro']) e
  union all
  select pg_temp.p(14), e, pg_temp.m(1), date '2001-10-20', null::smallint
    from unnest(array['mvp','dandy','modo_dios','on_fire','winter','redencion','heroe','potm','tots','futuras']) e
$$;
select ok(pg_temp.t(13, 'album_completo') and not pg_temp.t(14, 'album_completo'), 'álbum completo: las 11 en una temporada');

-- Objetivos.
select ok(pg_temp.t(1, 'primer_paso') and not pg_temp.t(2, 'primer_paso'), 'primer paso');
select ok(not pg_temp.t(3, 'primer_paso'), 'temporada sin liquidar: no concede');
select ok(pg_temp.t(1, 'hombre_palabra') and not pg_temp.t(4, 'hombre_palabra'), 'hombre de palabra (caducado no)');
select ok(pg_temp.t(2, 'vendedor_humo') and not pg_temp.t(1, 'vendedor_humo'), 'vendedor de humo');
select ok(pg_temp.t(1, 'matricula_honor') and not pg_temp.t(4, 'matricula_honor'), 'matrícula de honor (4/5 no)');
set local session_replication_role = replica; -- el objetivo firmado es inmutable
update public.season_goals set difficulty = 'trivial' where player_id = pg_temp.p(1) and slot = 1;
select ok(not pg_temp.t(1, 'matricula_honor') and not pg_temp.t(1, 'perfeccionista'), 'un objetivo trivial: ni matrícula ni perfeccionista');
update public.season_goals set difficulty = 'facil' where player_id = pg_temp.p(1) and slot = 1;
set local session_replication_role = origin;
select ok(pg_temp.t(2, 'repite_curso') and not pg_temp.t(1, 'repite_curso'), 'repite curso');
select ok(pg_temp.t(1, 'obj_legendario') and pg_temp.t(1, 'contra_pronostico') and not pg_temp.t(4, 'contra_pronostico'),
          'legendario y contra todo pronóstico');
select ok(pg_temp.t(1, 'alumno_aventajado') and not pg_temp.t(4, 'alumno_aventajado'), 'alumno aventajado');
select ok(pg_temp.t(1, 'ultimo_suspiro') and not pg_temp.t(4, 'ultimo_suspiro'), 'último suspiro (count con pre_last < t)');
select ok(pg_temp.t(2, 'deberes_verano') and pg_temp.t(2, 'coleccionista_excusas'), 'deberes de verano y 15 fallidos');
select ok(pg_temp.t(1, 'palabra_honor') and pg_temp.t(2, 'promesas_electorales') and not pg_temp.t(2, 'palabra_honor'),
          '3 compromisos seguidos');
select ok(pg_temp.t(1, 'currante') and pg_temp.t(1, 'perfeccionista') and not pg_temp.t(4, 'currante'), 'currante y perfeccionista');
select ok(pg_temp.t(4, 'remontada_academica') and pg_temp.t(4, 'rehabilitado') and not pg_temp.t(1, 'remontada_academica'),
          'remontada académica y rehabilitado');

-- Museo (solo revelados).
select ok(pg_temp.t(5, 'triplete') and not pg_temp.t(9, 'triplete'), 'triplete');
select ok(pg_temp.t(5, 'primera_alfombra') and pg_temp.t(5, 'noche_gloria') and not pg_temp.t(9, 'noche_gloria'),
          'alfombra y noche de gloria (los 7 magníficos no cuentan)');
select ok(not pg_temp.t(8, 'primera_alfombra'), 'premio sin revelar: no adelanta al ganador');
select ok(pg_temp.t(10, 'antitriplete') and pg_temp.t(10, 'noche_pesadilla'), 'antitriplete y pesadilla');
select ok(pg_temp.t(6, 'renacimiento') and pg_temp.t(7, 'decadencia') and not pg_temp.t(7, 'renacimiento'), 'renacimiento y decadencia');
select ok(pg_temp.t(9, 'dinastia') and not pg_temp.t(5, 'dinastia'), 'dinastía: 3 temporadas seguidas');
select ok(pg_temp.t(5, 'los_elegidos') and not pg_temp.t(9, 'los_elegidos'), 'los elegidos');
select ok(pg_temp.t(5, 'icono_club') and not pg_temp.t(10, 'icono_club'), 'icono del club: solo leyenda de fama');

-- Mensuales.
select ok(pg_temp.t(11, 'trimestre_perfecto') and pg_temp.t(11, 'dueno_calendario') and not pg_temp.t(12, 'trimestre_perfecto'),
          'jugador del mes seguidos');
select ok(pg_temp.t(11, 'mesias_navidad') and pg_temp.t(13, 'grinch') and not pg_temp.t(13, 'mesias_navidad'), 'diciembre');
select ok(pg_temp.t(11, 'mes_perfecto') and not pg_temp.t(12, 'mes_perfecto'), 'mes perfecto');
select ok(pg_temp.t(12, 'cambio_turno') and pg_temp.t(11, 'despido_improcedente') and not pg_temp.t(11, 'cambio_turno'),
          'cambio de turno y despido');
select ok(pg_temp.t(12, 'propositos_ano_nuevo') and pg_temp.t(12, 'dos_caras_mes') and not pg_temp.t(13, 'dos_caras_mes'),
          'propósitos y dos caras');
select ok(pg_temp.t(13, 'primer_mes_verguenza') and not pg_temp.t(13, 'primer_mes_gloria'), 'primer mes de vergüenza');

-- my_trophies: concede, enmascara.
select set_config('request.jwt.claims', '{}', true);
grant execute on function pg_temp.p(int), pg_temp.m(int) to authenticated;
set local role authenticated;
select pg_temp.as_user(5);
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'triplete'), null, 'my_trophies concede el triplete');
select pg_temp.as_user(21);
select is((select row(label, emoji, descripcion, unlocked_at)::text from public.my_trophies(2001) where key = 'secreto_199'),
          row('Trofeo secreto', '❓', '', null::timestamptz)::text, 'secreto nuevo enmascarado');
select is((select count(*)::int from public.my_trophies(2001) where key = 'los_elegidos'), 0, 'la key del secreto no se filtra');
reset role;

-- cristobal_colon: sin los nuevos se retira; con los nuevos positivos (sin negativos) vuelve.
update public.trophies set revocable = false;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(20), t.key from public.trophies t
 where not t.honorary and not t.negative and t.sort < 199 and t.key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe');
set local role authenticated;
select pg_temp.as_user(20);
select is((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'Colón se retira sin los nuevos');
reset role;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.p(20), t.key from public.trophies t where t.sort >= 199 and not t.negative;
set local role authenticated;
select pg_temp.as_user(20);
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null,
            'Colón vuelve con los nuevos positivos (ignora negativos)');
reset role;

-- Revisión L3 (M2): premios negativos no cuentan para acaparador/coleccionista/estatuillas/dinastía, y los que
-- exigen un premio negativo no cuentan para Colón.
insert into public.month_award_results (month, awards, last_match) values
 (date '2002-02-01', jsonb_build_array(pg_temp.aw('paquete', '{22}'), pg_temp.aw('cono', '{22}'), pg_temp.aw('crack', '{22}'),
                                       pg_temp.aw('iman', '{22}'), pg_temp.aw('mecha', '{22}'),
                                       pg_temp.aw('bota', '{23}'), pg_temp.aw('camarero', '{23}'), pg_temp.aw('rey', '{23}'),
                                       pg_temp.aw('dandy', '{23}'), pg_temp.aw('regular', '{23}')), pg_temp.m(4));
select ok(not pg_temp.t(22, 'acaparador_mensual'), 'acaparador mensual: 5 premios negativos no cuentan');
select ok(pg_temp.t(23, 'acaparador_mensual'), 'acaparador mensual: 5 premios positivos');
select ok(pg_get_functiondef('public.trophy_status_v4(uuid)'::regprocedure) ~ 'not sa\.shame\) >= 10 estatuillas'
          and pg_get_functiondef('public.trophy_status_v4(uuid)'::regprocedure) ~ 'not a\.grp and not a\.shame\) dinastia',
          'estatuillas y dinastía ignoran premios de la vergüenza');
select ok((select bool_and(not colon) from public.trophies where key in ('dos_caras_mes', 'amado_odiado', 'renacimiento', 'cambio_turno')),
          'Colón excluye los trofeos que exigen un premio negativo');

-- Revisión L3 (A1): un statement_timeout dentro de press_generate no deja la home sin respuesta.
update public.press_state set last_run = '-infinity' where id;
set local role authenticated;
select pg_temp.as_user(3);
set local statement_timeout = '50ms';
select lives_ok('select public.press_feed(20, 0)', 'press_feed responde aunque press_generate supere statement_timeout');
reset statement_timeout;
reset role;
select ok((select last_run > now() - interval '1 minute' from public.press_state), 'press_generate fijó last_run (no reintenta en bucle)');


-- Precalentado de 0103 (el DO corre con la BD vacía en db reset; aquí se reproduce su cuerpo con admin y partidos):
-- press_generate como admin salta el TTL, no falla y deja last_run al día.
update public.press_state set last_run = '-infinity' where id;
update public.players set is_admin = true where id = pg_temp.p(1);
select set_config('request.jwt.claims', json_build_object('sub', p.user_id, 'role', 'authenticated')::text, true)
  from public.players p where p.id = pg_temp.p(1);
select lives_ok('select public.press_generate()', 'precalentado: press_generate de admin no falla');
select set_config('request.jwt.claims', '{}', true);
select ok((select last_run > now() - interval '1 minute' from public.press_state), 'precalentado: press_state.last_run al día');

select * from finish();
rollback;
