begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0157: trophy_occ_b, cron y vitrina. 1) casos contados a mano; 2) invariante con datos pseudoaleatorios; 3) cron; 4) vitrina.
create temp table claves as select unnest(string_to_array('rey_vestuario oveja_negra agente_perfecto mortadelo filemon la_tia operacion_rescate agente_millonario agente_elegido objetivo_cumplido agente_desautorizado su_majestad portadista el_tertuliano sin_comentarios censurado viral bufon_mediatico los_elegidos album_completo noche_gloria noche_pesadilla alfombra_mia acaparador_gala triplete antitriplete hombre_palabra vendedor_humo matricula_honor repite_curso alumno_aventajado ultimo_suspiro deberes_verano palabra_honor promesas_electorales coleccionista_excusas contra_pronostico remontada_academica rehabilitado empleado_mes funcionario_fracaso cambio_turno despido_improcedente mes_perfecto mes_maldito acaparador_mensual revelacion_permanente decepcion_permanente mesias_navidad grinch propositos_ano_nuevo dos_caras_mes maximo_decimo_meridio invicto_retos saco_retos tu_padre complejo_inferioridad el_cobarde nadie_me_quiere el_pacificador la_venganza esta_pasando modo_dios forma_elegido perfeccion_forma codigo_rojo desahuciado ultimo_aliento resurreccion_divina heroe_villano ave_fenix titanic fuego_eterno edad_hielo incombustible cuesta_abajo termometro_roto humo_calculadora humo_bola humo_realista humo_promesas humo_vendedor humo_industrial humo_perfil_bajo humo_pinocho humo_mercadillo humo_discurso humo_silencio humo_resurreccion humo_personalidad humo_archivo humo_oraculo humo_bocas humo_globo prensa_momento prensa_rosa prensa_mourinho prensa_mala prensa_estrella prensa_protegido humo_bano sin_miedo_exito cobrador_frac hacienda_me_persigue john_wick mucho_ruido contrato_blindado contrato_intocable contrato_franquicia contrato_patrimonio contrato_expediente contrato_segunda contrato_resurreccion contrato_estable contrato_ascensor contrato_despacho contra_viento especialista_redencion', ' ')) key;
select is((select count(*)::int from claves c join public.trophies t using (key) where t.mode <> 'unique'), 118, '118 claves, ninguna única');
select ok(not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), f || ' sin grants')
  from unnest(array['public.trophy_occ_b(uuid)', 'public.trophies_reconcile(uuid)', 'public.trophies_sync(uuid)',
                    'public.progress_cron(text)', 'public.trophy_owned()', 'public.xp_sync()', 'public.adn_sync()', 'public.rajadas_freeze()']) f;
select ok(has_function_privilege('service_role', 'public.progress_cron(text)', 'execute'), 'el cron, para service_role');
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname in ('trophy_occ_b', 'trophies_reconcile', 'trophies_sync',
              'progress_cron', 'trophy_owned', 'trophy_history', 'trophy_exclusivity', 'trophy_showcase', 'trophy_rankings',
              'unseen_trophies', 'mark_trophies_seen', 'xp_sync', 'adn_sync', 'rajadas_freeze')), 'definer y search_path vacío');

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
  select count(*)::int from public.trophy_occ_b(pg_temp.pl(p)) o where o.trophy_key = k $$;
create function pg_temp.como(p int) returns text language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', ('a1540000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid,
                                                            'role', 'authenticated')::text, true) $$;
savepoint base;

-- 10 retos ganados = 1 obtención, 20 = 2.
do $$ begin
  perform pg_temp.partido(i, 1, 1), pg_temp.juega(i, 1), pg_temp.juega(i, 2) from generate_series(1, 20) i;
  insert into public.match_reports (match_id, player_id, goals) select pg_temp.mt(i), pg_temp.pl(1), 1 from generate_series(1, 20) i;
  insert into public.match_reports (match_id, player_id, goals) select pg_temp.mt(i), pg_temp.pl(2), 0 from generate_series(1, 20) i;
  perform pg_temp.nota(i, 1, 8), pg_temp.nota(i, 2, 5) from generate_series(1, 20) i;
  perform pg_temp.recibos();
  insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status, decided_at)
  select pg_temp.mt(i), pg_temp.pl(1), pg_temp.pl(2), 'paquetes', 1, 'accepted', now() from generate_series(1, 20) i;
end $$;
select is(pg_temp.n(1, 'maximo_decimo_meridio') || ' ' || pg_temp.n(1, 'invicto_retos') || ' ' || pg_temp.n(2, 'saco_retos'), '2 4 4',
          '20 retos ganados: 2 bloques de 10 y 4 rachas de 5');
delete from public.challenges where match_id in (select pg_temp.mt(i) from generate_series(11, 20) i);
select is(pg_temp.n(1, 'maximo_decimo_meridio'), 1, '10 retos ganados = 1');

-- Mes congelado = una obtención; Museo sin revelar = 0.
insert into public.month_award_results (month, awards)
values ('2001-12-01', jsonb_build_array(jsonb_build_object('key', 'mejor_puntuacion', 'holders', jsonb_build_array(jsonb_build_object('player_id', pg_temp.pl(1))))));
select is(pg_temp.n(1, 'mesias_navidad'), 1, 'mes congelado = una obtención');
insert into public.museum_certifications (season_id) values (981);
insert into public.season_award_results (season_id, award_key, source, winner_ids, shame)
select 981, k, 'auto', array[pg_temp.pl(1)], false from unnest(array['balon_oro', 'bota_oro', 'rey_mvp']) k;
select is(pg_temp.n(1, 'triplete') + pg_temp.n(1, 'noche_gloria'), 0, 'Museo sin revelar = 0');
update public.season_award_results set revealed_at = now() where season_id = 981;
select is(pg_temp.n(1, 'triplete') || ' ' || pg_temp.n(1, 'noche_gloria'), '1 1', 'revelado = una por temporada');

-- Sincronizar dos veces no cambia nada y fija trophies_at.
select public.trophies_sync(pg_temp.pl(1));
create temp table foto as select * from public.trophy_occurrences;
select public.trophies_sync(pg_temp.pl(1));
select set_eq('select * from public.trophy_occurrences', 'select * from foto', 'idempotente');
select ok((select trophies_at is not null from public.player_progress where player_id = pg_temp.pl(1)), 'trophies_sync fija trophies_at');
rollback to base;

-- -- 2. Datos pseudoaleatorios: 80 partidos en dos temporadas y tres años naturales, con fechas repetidas y partidos cancelados,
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

-- Módulos pseudoaleatorios.
insert into public.match_expectations (match_id, player_id, rating, goals, assists, rules_version)
select pg_temp.mt(i), pg_temp.pl(p), case when p in (2, 3) then 10 when p = 4 then -2 else floor(pg_temp.h('x' || i || p) * 12) - 2 end,
       floor(pg_temp.h('xg' || i || p) * 5), floor(pg_temp.h('xa' || i || p) * 4), 1
  from generate_series(1, 80) i, generate_series(1, 12) p where pg_temp.h('xx' || i || p) < 0.8;
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status, decided_at)
select pg_temp.mt(i), pg_temp.pl(p), pg_temp.pl(p % 12 + 1), (array['paquetes', 'killers', 'camareros', 'egos', 'conos', 'lenadores', 'popularidad'])[1 + (i + p) % 7],
       case when p < 4 then 20 else 5 end, case when p = 5 or pg_temp.h('cs' || i || p) > 0.85 then 'rejected' else 'accepted' end, now() + i * interval '1 second'
  from generate_series(1, 80) i, generate_series(1, 11, 2) p;
update private.mission_seed set since = '1990-01-01' where since is not null;
insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, reward, xp, params, settled_status, settled_at)
select a.match_id, a.player_id, 'player', 'm' || floor(pg_temp.h('mk' || s) * 12),
       (array['facil', 'media', 'dificil', 'legendaria'])[case when a.player_id = pg_temp.pl(1) then 4 else 1 + floor(pg_temp.h('md' || s) * 4)::int end],
       10, 10, jsonb_build_object('_k', case when pg_temp.h('mr' || s) < 0.3 then 2 else 0 end, '_sk', case when pg_temp.h('ms' || s) < 0.3 then 'redencion' else 'x' end),
       case when pg_temp.h('mc' || s) < case a.player_id when pg_temp.pl(1) then 0.95 when pg_temp.pl(2) then 0.08 else 0.5 end then 'completed' else 'failed' end, now()
  from (select a.*, a.match_id::text || a.player_id s from public.attendance a) a where public.results_visible(a.match_id);
insert into public.news (id, event_key, kind, match_id, player_ids, params, status)
select ('d1550000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x155_' || i, (array['portada', 'reto', 'mercado', 'mision'])[1 + i % 4],
       pg_temp.mt(1 + i % 80), array[pg_temp.pl(1 + i % 3), pg_temp.pl(4 + i % 9)],
       jsonb_build_object('awards', jsonb_build_object('mvp', jsonb_build_object('id', pg_temp.pl(1)), 'vaya_dia', jsonb_build_object('id', pg_temp.pl(2))),
                          'up', jsonb_build_object('id', pg_temp.pl(1)), 'down', jsonb_build_object('id', pg_temp.pl(2))), 'published'
  from generate_series(1, 120) i;
insert into public.news_reactions (news_id, player_id, emoji)
select n.id, pg_temp.pl(p), case when p < 9 then 'haha' else 'fire' end from public.news n, generate_series(1, 12) p where n.event_key like 'x155\_%';
insert into public.press_interviews (match_id, player_id, question_key, deadline, status, answer)
select pg_temp.mt(i), pg_temp.pl(p), 'mvp', now() - interval '1 day',
       case p when 1 then 'answered' when 2 then 'declined' when 3 then 'expired' else 'pending' end, case when p = 1 then 'sí' end
  from generate_series(1, 30) i, generate_series(1, 4) p;
insert into public.press_coach_questions (match_id, player_id, slot, tone, deadline, status, answer)
select pg_temp.mt(i), pg_temp.pl(10), 1, 'win', now(), 'answered', 'sí' from generate_series(1, 12) i;
insert into public.press_issues (id, issue_type, season_id, week_start, serial, state)
select ('e1550000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'ordinaria', 981, date '2001-06-04' + i * 7, i, 'published'
  from generate_series(1, 12) i;
insert into public.press_issue_items (issue_id, news_id, ord)
select ('e1550000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, ('d1550000-0000-0000-0000-' || lpad((i * 3)::text, 12, '0'))::uuid, 1
  from generate_series(1, 12) i;
insert into public.month_award_results (month, awards)
select (date '2001-06-01' + make_interval(months => i))::date,
       (select jsonb_agg(jsonb_build_object('key', k, 'holders', jsonb_build_array(jsonb_build_object('player_id',
                 pg_temp.pl(case when k in ('mejor_puntuacion', 'bota', 'camarero', 'revelacion') then 1 + (i / 7) % 2
                                 when k in ('paquete', 'cono', 'iman', 'decepcion') then 2 - (i / 7) % 2 else 1 end)))))
          from unnest(array['mejor_puntuacion', 'paquete', 'bota', 'camarero', 'cono', 'iman', 'revelacion', 'decepcion', 'rey', 'dandy']) k)
  from generate_series(0, 17) i;
insert into public.museum_certifications (season_id) values (981), (982);
insert into public.season_award_results (season_id, award_key, source, winner_ids, shame, revealed_at)
select s, k, 'auto', array[pg_temp.pl(case when shame then 2 else 1 end)], shame, now()
  from (values (981), (982)) x(s),
       (select k, false shame from unnest(array['balon_oro', 'bota_oro', 'rey_mvp', 'los_7_magnificos', 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j']) k
        union all select k, true from unnest(array['balon_plomo', 'cono_oro', 'wallapop']) k) y;
insert into public.season_goals (season_id, player_id, slot, status, template_key, difficulty, result, mid_state, pre_last_value, params)
select s, pg_temp.pl(p), slot, case when slot = 5 then 'signed' else 'active' end, case when slot < 4 then 'chapa_x' else 'x' end,
       case when p = 1 then 'legendaria' else 'media' end, case when p in (2, 3) then 'failed' else 'completed' end,
       case when p = 1 and slot = 1 then 'en_peligro' when p = 4 then 'completado' else 'x' end, 0, '{"t": 1}'
  from (values (981), (982)) x(s), generate_series(1, 4) p, generate_series(1, 5) slot;
insert into public.season_goal_settlements (season_id, player_id, match_id, total, completed, valid, grade)
select s, pg_temp.pl(p), pg_temp.mt(80), 0, case when p in (2, 3) then 0 else 5 end, 5, case when p in (1, 4) then 'matricula' end
  from (values (981), (982)) x(s), generate_series(1, 4) p;
insert into public.contract_events (event_key, season_id, player_id, event_type, match_id, new_role, new_status, rules_version)
select 'x155_' || p || '_' || i, 981, pg_temp.pl(p),
       (array['emitido', 'rol', 'estado', 'rehabilitado', 'rehabilitado', 'estado', 'rol', 'rol', 'rol'])[i], pg_temp.mt(i),
       (array['franquicia', 'patrimonio', null, null, null, null, 'a', 'b', 'c'])[i],
       case i when 3 then 'transferible' when 6 then 'intocable' end, 1
  from generate_series(1, 2) p, generate_series(1, 9) i;
insert into public.contract_offers (season_id, player_id, offer_type, components, rules_version, expires_at, status)
values (981, pg_temp.pl(1), 'blindado', '{}', 1, now(), 'accepted');

-- Sin estadísticas de lo recién insertado, el invariante elige planes de más de 6 minutos.
analyze;
-- 2. Invariante: para cada clave, ok de su trophy_status <=> alguna obtención. Los 5 de estado actual van por concesión.
create temp table oks as
select distinct pg_temp.pl(p) pid, v.key from generate_series(1, 12) p cross join lateral (
  select * from public.trophy_status_v4(pg_temp.pl(p)) union all select * from public.trophy_status_a8(pg_temp.pl(p))
  union all select * from public.trophy_status_humo(pg_temp.pl(p)) union all select * from public.trophy_status_prensa(pg_temp.pl(p))
  union all select * from public.trophy_status_extra(pg_temp.pl(p))) v
 where v.ok and v.key in (select key from claves)
   and v.key not in ('rey_vestuario', 'oveja_negra', 'su_majestad', 'objetivo_cumplido', 'agente_desautorizado');
create temp table occ as select * from public.trophy_occ_b(null);
select is_empty($$select pid, key from oks except select player_id, trophy_key from occ$$, 'todo ok tiene obtención');
select is_empty($$select player_id, trophy_key from occ except select pid, key from oks$$, 'ninguna obtención sin ok');
select ok((select count(distinct trophy_key) from occ) >= 60, 'la muestra ejercita al menos 60 claves');
select diag('claves ejercitadas: ' || count(distinct trophy_key)) from occ;
select diag('sin ejercitar: ' || coalesce(string_agg(key, ' '), '-')) from claves where key not in (select trophy_key from occ);
select is_empty($$select player_id, trophy_key, occ_key from occ group by 1, 2, 3 having count(*) > 1$$, 'claves de obtención únicas');
select is_empty($$(select * from occ except select o.* from generate_series(1, 12) p, lateral public.trophy_occ_b(pg_temp.pl(p)) o)
                  union all (select o.* from generate_series(1, 12) p, lateral public.trophy_occ_b(pg_temp.pl(p)) o except select * from occ)$$,
                'de una pasada = uno a uno');

-- 3. Cron: una cosa por llamada, reanudable, y un fallo no para al resto.
select throws_ok($$select public.progress_cron('nada')$$, '22023', 'paso desconocido', 'paso desconocido');
select ok(not public.progress_cron(s), s || ': rama vacía') from unnest(array['rajadas', 'adn', 'xp']) s;
-- El cron actúa como el primer admin activo: aquí solo el ficticio p1 (el resto queda inactivo hasta el rollback).
update public.players set is_admin = true where id = pg_temp.pl(1);
update public.players set active = false where id not in (select pg_temp.pl(i) from generate_series(1, 6) i);
create temp table cron_n as select count(*)::int n from public.players where active and not pending;
delete from public.player_progress where player_id is not null;
select set_config('request.jwt.claims', '', true);
create temp table pasos (n int, quedan boolean);
do $$ declare i int := 0; q boolean := true; begin
  while q and i < 30 loop i := i + 1; q := public.progress_cron('trofeos'); insert into pasos values (i, q); end loop;
end $$;
select ok((select count(*) from pasos) between 2 * n and 2 * n + 2, 'dos tandas por jugador (más la huella de 0175 y el libro de récords)') from cron_n;
select is((select count(*)::int from public.player_progress where trophies_at is not null), n, 'todos con trophies_at') from cron_n;
select ok(not public.progress_cron('trofeos'), 'ya hecho por hoy');
-- Un jugador que falla queda marcado y sigue con el siguiente.
update public.player_progress set trophies_at = now() - interval '2 days', grant_at = now() - interval '3 days' where player_id is not null;
create function pg_temp.boom() returns trigger language plpgsql as $$ begin
  if new.player_id = pg_temp.pl(1) then raise exception 'boom'; end if; return new; end $$;
create trigger x155_boom before insert or update on public.player_trophies for each row execute function pg_temp.boom();
create trigger x155_boom before insert or update on public.trophy_occurrences for each row execute function pg_temp.boom();
delete from public.player_trophies where player_id = pg_temp.pl(1);
do $$ declare i int := 0; begin while public.progress_cron('trofeos') and i < 30 loop i := i + 1; end loop; end $$;
select is((select count(*)::int from public.player_progress where trophies_at >= date_trunc('day', now())), n, 'con un fallo, todos marcados') from cron_n;
drop trigger x155_boom on public.player_trophies;
drop trigger x155_boom on public.trophy_occurrences;
update public.players set active = true where id is not null;

-- 4. Vitrina.
-- El cron deja el claim.sub del admin, que manda sobre request.jwt.claims: sin esto como() no cambia de usuario.
select set_config('request.jwt.claim.sub', '', true);
select pg_temp.como(1);
do $$ declare i int; begin for i in 1..12 loop perform public.trophies_sync(pg_temp.pl(i)); end loop; end $$;
insert into public.player_trophies (player_id, trophy_key)
select pg_temp.pl(2), key from public.trophies where private on conflict do nothing;
select is((select count(*)::int from public.trophies where private), 16, '16 privados');
select is((select count(*)::int from public.trophy_showcase(pg_temp.pl(2)) s join public.trophies t using (key) where t.private), 0,
          'ajeno: ningún privado');
select is_empty($$select 1 from public.trophy_showcase(pg_temp.pl(2))
                   where key in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe')$$, 'ajeno: sin las metas (0162)');
select is((select count(*)::int from public.trophy_showcase(pg_temp.pl(2)) s join public.trophies t using (key) where t.secret and s.descripcion <> ''), 0,
          'ajeno: secretos sin descripción');
select pg_temp.como(2);
select is((select count(*)::int from public.trophy_showcase(pg_temp.pl(2)) s join public.trophies t using (key) where t.private), 16,
          'el propio ve los 16');
select pg_temp.como(1);
select is_empty($$select 1 from public.trophy_exclusivity() x join public.trophies t using (key) where t.private and x.pct is not null$$,
                'privados sin porcentaje');
-- La fila sin porcentaje sale para todos, la tenga alguien o no: no delata nada.
select is((select count(*)::int from public.trophy_exclusivity()
            where key in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe') and grade is null and pct is null), 3,
          'ajeno: metas con la misma fila fija');
select is_empty($$select 1 from public.trophy_exclusivity()
                   where key in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe') and (grade is not null or pct is not null)$$,
                'ajeno: metas sin titulares');
select is_empty($$select 1 from (select pct, lag(pct) over (partition by key order by grade) p from public.trophy_exclusivity()) z
                   where pct > p$$, 'exclusividad monótona');
select ok((select count(*) > 0 from public.trophy_exclusivity() where pct > 0), 'hay porcentajes');
select ok((select count(*) > 0 and bool_and(n >= 1) from public.trophy_history((select trophy_key from public.trophy_milestones()
            where player_id = pg_temp.pl(1) limit 1))), 'histórico propio');
select is((select count(*)::int from public.trophy_rankings()), 12, 'ranking de las 12 cuentas');
select is((select families from public.trophy_rankings() where player_id = pg_temp.pl(2)),
          (select count(*)::int from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
            where pt.player_id = pg_temp.pl(2) and not t.private), 'sin contar privados');
select is((select count(*)::int from public.trophy_rankings(981::smallint)), 12, 'ranking de temporada');
-- Sobre: marcar visto y volver a avisar al subir de grado.
select public.mark_trophies_seen(array(select key from public.unseen_trophies()));
select is_empty('select 1 from public.unseen_trophies()', 'todo visto');
delete from public.trophy_occurrences where player_id = pg_temp.pl(1) and trophy_key = 'torpe';
insert into public.player_trophies (player_id, trophy_key, seen, seen_grade) values (pg_temp.pl(1), 'torpe', true, 1)
on conflict (player_id, trophy_key) do update set seen = true, seen_grade = 1;
insert into public.trophy_occurrences (player_id, trophy_key, occ_key)
select pg_temp.pl(1), 'torpe', 'x' || i from generate_series(1, 3) i;
select ok((select grade = 2 and rarity = 'common' and evolved from public.unseen_trophies() where key = 'torpe'), 'ascenso de grado avisa');
update public.player_trophies set seen = false, seen_grade = default where player_id = pg_temp.pl(1) and trophy_key = 'torpe';
select ok((select grade = 2 and not evolved from public.unseen_trophies() where key = 'torpe'), 'primer desbloqueo ya en Bronce: nuevo, no evolucionado (0168)');
select public.mark_trophies_seen(array['torpe']);
select is_empty($$select 1 from public.unseen_trophies() where key = 'torpe'$$, 'y se marca');
update public.players set active = false where id not in (select pg_temp.pl(i) from generate_series(1, 4) i);
select ok((select count(*) > 0 and bool_and(pct is null) from public.trophy_exclusivity()), 'con 4 elegibles, sin porcentaje');
set local role authenticated;
select throws_ok($$select public.progress_cron('trofeos')$$, '42501', null, 'authenticated no ejecuta el cron');
reset role;

select * from finish();
rollback;
