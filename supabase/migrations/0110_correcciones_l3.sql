-- 0110: correcciones de la revisión L3 sobre 0105-0108 (ya aplicadas en producción; no se editan).
-- A1 aqui_no_pasa: marcador público (x.ga <= 1), sin report. A2 resurreccion_divina fuera de cristobal_colon.
-- M6 my_trophies: query_canceled en el refresco de records_cache tampoco tumba los trofeos.
-- M4 player_contract: confidence/trend (y archive[].confidence) solo para el propio jugador.

create or replace function public.mission_catalog()
returns table (key text, role text, difficulty text, name text, goal text, report boolean, special boolean)
language sql immutable set search_path = '' as $$
  select * from (values
    ('no_estorbes', 'player', 'facil', 'No estorbes', 'Nota ≥ 5', false, false),
    ('hoy_no_toca', 'player', 'facil', 'Hoy no toca', 'No ser el ÑVP', false, false),
    ('buen_ciudadano', 'player', 'facil', 'Buen ciudadano', 'Sin tarjetas', true, false),
    ('algo_bien', 'player', 'facil', 'Algo habrás hecho bien', 'Al menos 1 chapa positiva', false, false),
    ('no_cono', 'player', 'facil', 'No seas un cono', 'Sin chapa Coladero', false, false),
    ('bajo_radar', 'player', 'facil', 'Bajo el radar', 'Como mucho 2 chapas negativas', false, false),
    ('espiritu_equipo', 'player', 'facil', 'Espíritu de equipo', 'Chapa Jugador de equipo', false, false),
    ('no_la_lies', 'player', 'facil', 'No la líes', 'Sin penalti cometido ni gol en propia', true, false),
    ('poquito_dignidad', 'player', 'facil', 'Un poquito de dignidad', 'Nota ≥ {t} (la de tu último partido)', false, false),
    ('respira_nariz', 'player', 'facil', 'Respira por la nariz', 'Sin chapa Fundido al minuto 2', false, false),
    ('operacion_dignidad', 'player', 'media', 'Operación dignidad', 'Nota ≥ 6 y no ser el ÑVP', false, false),
    ('abre_lata', 'player', 'media', 'Abre la lata', 'Al menos 1 gol', true, false),
    ('servicio_domicilio', 'player', 'media', 'Servicio a domicilio', 'Al menos 1 asistencia', true, false),
    ('futbolista_dia', 'player', 'media', 'Futbolista por un día', 'Nota ≥ 7', false, false),
    ('callando_bocas', 'player', 'media', 'Callando bocas', 'Nota ≥ {t} (tu media + 1)', false, false),
    ('el_protegido', 'player', 'media', 'El protegido', 'Al menos 3 chapas positivas', false, false),
    ('intocable', 'player', 'media', 'Intocable', 'Ninguna chapa negativa', false, false),
    ('la_remontada', 'player', 'media', 'La remontada', 'Nota ≥ {t} (tu última + 2)', false, false),
    ('ni_mala_palabra', 'player', 'media', 'Ni una mala palabra', 'Sin tarjetas ni chapa Mecha corta', true, false),
    ('inversor', 'player', 'media', 'Inversor inteligente', 'Variación deportiva de valor ≥ 3 €', true, false),
    ('fuera_barro', 'player', 'media', 'Fuera del barro', 'Entre las 5 mejores notas', false, false),
    ('cambio_imagen', 'player', 'media', 'Cambio de imagen', 'Más chapas positivas que negativas', false, false),
    ('doblete', 'player', 'dificil', 'Doblete o nada', 'Al menos 2 goles', true, false),
    ('camarero', 'player', 'dificil', 'El camarero', 'Al menos 2 asistencias', true, false),
    ('hombre_partido', 'player', 'dificil', 'Hombre del partido', 'Ser el MVP', false, false),
    ('elegancia', 'player', 'dificil', 'Elegancia municipal', 'Ser el Dandy', false, false),
    ('exhibicion', 'player', 'dificil', 'Exhibición', 'Nota ≥ 8', false, false),
    ('muro_berlin', 'player', 'dificil', 'Muro de Berlín', 'Al menos 3 chapas Muro infranqueable', false, false),
    ('masterclass', 'player', 'dificil', 'Masterclass', 'Al menos 5 chapas positivas y ninguna negativa', false, false),
    ('todoterreno', 'player', 'dificil', 'Todoterreno', 'Al menos 1 gol y 1 asistencia', true, false),
    ('contra_pronostico', 'player', 'dificil', 'Contra todo pronóstico', 'Entre las 3 mejores notas', false, false),
    ('noche_gloria', 'player', 'dificil', 'Noche de gloria', 'Variación deportiva de valor ≥ 5 €', true, false),
    ('el_renacido', 'player', 'dificil', 'El renacido', 'Nota ≥ 8 después de tu ÑVP', false, false),
    ('balon_oro', 'player', 'legendaria', 'Balón de Oro municipal', 'MVP y nota ≥ 9', false, false),
    ('hat_trick', 'player', 'legendaria', 'Hat-trick', 'Al menos 3 goles', true, false),
    ('amazon', 'player', 'legendaria', 'Repartidor de Amazon', 'Al menos 3 asistencias', true, false),
    ('partido_perfecto', 'player', 'legendaria', 'Partido perfecto', 'MVP sin chapas negativas ni tarjetas', true, false),
    ('mendigo_millonario', 'player', 'legendaria', 'De mendigo a millonario', 'MVP y variación deportiva ≥ 8 €', true, false),
    ('messi_rozas', 'player', 'legendaria', 'Messi de Las Rozas', 'Al menos 2 goles y 2 asistencias', true, false),
    ('partido_vida', 'player', 'legendaria', 'Partido de tu vida', 'MVP y nota > {t} (tu mejor nota)', false, false),
    ('contra_logica', 'player', 'legendaria', 'Contra la lógica', 'MVP saliendo entre los 3 de menor valor', false, false),
    ('heroe_nacional', 'player', 'legendaria', 'Héroe nacional', 'Gol, asistencia y MVP', true, false),
    ('dios_existe', 'player', 'legendaria', 'Dios existe', 'Nota media exacta de 10', false, false),
    ('se_busca_delantero', 'player', 'media', 'Se busca delantero', 'Marcar al menos 1 gol', true, true),
    ('redencion', 'player', 'media', 'Redención', 'Nota ≥ 7 después de tu ÑVP', false, true),
    ('rescate_financiero', 'player', 'media', 'Rescate financiero', 'Variación deportiva de valor positiva', true, true),
    ('calibrando_mirilla', 'player', 'dificil', 'Calibrando la mirilla', 'Marcar y sin chapa Escopeta de feria', true, true),
    ('pie_derecho', 'player', 'media', 'Operación pie derecho', 'Sin chapa Dos pies izquierdos', false, true),
    ('camarero_desaparecido', 'player', 'media', 'Camarero desaparecido', 'Al menos 1 asistencia', true, true),
    ('sal_pozo', 'player', 'media', 'Sal del pozo', 'Nota ≥ {t} (media de tus 3 últimos + 2)', false, true),
    ('hijo_prodigo', 'player', 'media', 'Hijo pródigo', 'Nota ≥ 7 a tu vuelta', false, true),
    ('primera_vez', 'player', 'dificil', 'Siempre hay una primera vez', 'Tu primer MVP', false, true),
    ('descubriendo_talento', 'player', 'dificil', 'Descubriendo el talento', 'Tu primer Dandy', false, true),
    ('no_guardiola', 'coach', 'facil', 'No eres Guardiola', 'No perder', false, false),
    ('tres_puntitos', 'coach', 'media', 'Tres puntitos', 'Ganar', false, false),
    ('ojo_clinico', 'coach', 'media', 'Ojo clínico', 'El MVP sale del 7 inicial', false, false),
    ('revolucion_banquillo', 'coach', 'media', 'Revolución desde el banquillo', 'Un suplente marca o asiste', true, false),
    ('pizarra_magica', 'coach', 'dificil', 'Pizarra mágica', 'Marcan 3 titulares distintos', true, false),
    ('autobus', 'coach', 'dificil', 'Autobús municipal', 'Ganar sin encajar', false, false),
    ('bano_tactico', 'coach', 'dificil', 'Baño táctico', 'Ganar por 3 o más', false, false),
    ('arquitecto', 'coach', 'dificil', 'El arquitecto', 'Todos los titulares con nota ≥ 6', false, false),
    ('pep_edition', 'coach', 'legendaria', 'Pep Guardiola Edition', 'Ganar por 5 o más sin encajar', false, false),
    -- 0106: portero (solo si ese día juega de portero).
    ('guantes_nuevos', 'goalkeeper', 'facil', 'Guantes nuevos', 'Sin chapa Manos de mantequilla', false, false),
    ('el_pulpo', 'goalkeeper', 'media', 'El pulpo', 'Al menos 2 chapas Pulpo', false, false),
    ('san_casillas', 'goalkeeper', 'media', 'San Casillas', 'Al menos 3 chapas Salvador', false, false),
    ('aqui_no_pasa', 'goalkeeper', 'dificil', 'Aquí no pasa nadie', 'Encajar como mucho 1 gol', false, false),
    ('especialista', 'goalkeeper', 'dificil', 'Especialista', 'Parar al menos 1 penalti', true, false),
    ('neuer_barrio', 'goalkeeper', 'dificil', 'Neuer de barrio', 'Al menos 1 asistencia', true, false),
    ('cerrado_vacaciones', 'goalkeeper', 'dificil', 'Cerrado por vacaciones', 'Tu equipo no encaja', false, false),
    ('chilavert', 'goalkeeper', 'legendaria', 'Chilavert', 'Marcar al menos 1 gol', true, false),
    ('santo_subito', 'goalkeeper', 'legendaria', 'Santo súbito', 'Ser el MVP sin encajar', false, false)
  ) v(key, role, difficulty, name, goal, report, special)
$$;

create or replace function public.mission_results_calc(p_match uuid default null)
returns table (assignment_id uuid, match_id uuid, player_id uuid, role text, mission_key text, difficulty text,
               params jsonb, reward numeric, xp int, revealed boolean, state text)
language sql stable security definer set search_path = '' as $$
  with mm as materialized (
    -- Una vez por partido (results_visible no se evalúa por asignación).
    select m.id, m.cancelled, m.goals_for gf, m.goals_against ga, m.coach_player_id,
           m.finished and not m.cancelled and public.results_visible(m.id) vis,
           now() >= m.voting_closes_at + public.challenge_report_grace() due
      from public.matches m
     where (p_match is null or m.id = p_match)
       and exists (select 1 from public.mission_assignments ma where ma.match_id = m.id and ma.settled_status is null)
       -- Defensa: nunca misiones de partidos anteriores al corte (mission_match_ok en línea).
       and coalesce(m.voting_opens_at, m.played_on + time '01:00') - interval '25 hours' >= (select public.mission_since())
  ), a as materialized (
    select ma.id, ma.match_id, ma.player_id, ma.role, ma.mission_key, ma.difficulty, ma.params, ma.reward, ma.xp,
           mm.cancelled, mm.gf, mm.ga, mm.coach_player_id, mm.vis, mm.due,
           c.report, c.role = 'goalkeeper' gkm, (ma.params->>'t')::numeric t -- 0106 gkm
      from public.mission_assignments ma
      join mm on mm.id = ma.match_id
      left join public.mission_catalog() c on c.key = ma.mission_key
     where ma.settled_status is null
  ), vm as materialized (select distinct a.match_id from a where a.vis
  ), sr as materialized (
    select s.match_id, s.target_id, s.avg_score, s.mvp, s.dandy, s.vaya_dia, s.pos_badges, s.neg_badges,
           rank() over (partition by s.match_id order by s.avg_score desc) rk
      from public.stat_rows() s where exists (select 1 from vm) and s.match_id in (select vm.match_id from vm)
  ), br as materialized (
    select b.match_id, b.target_id, jsonb_object_agg(b.badge_key, b.n) bj
      from public.badge_rows() b where exists (select 1 from vm) and b.match_id in (select vm.match_id from vm) group by 1, 2
  ), rp as materialized (
    select r.match_id, r.player_id, r.goals, r.assists, r.yellow_cards + r.red_card::int cards, r.pen_committed, r.own_goals,
           r.goals_conceded, r.pen_saved -- 0106
      from public.match_reports r where r.match_id in (select vm.match_id from vm)
  ), att as materialized (
    select t.match_id, t.player_id, t.starter, t.goalkeeper from public.attendance t -- 0106 goalkeeper
     where t.role = 'played' and t.match_id in (select vm.match_id from vm)
  ), sp as materialized (
    select s.match_id, s.player_id, sum(s.delta) d from public.market_moves_sport(null) s
     where exists (select 1 from a where a.vis and a.mission_key in ('inversor', 'noche_gloria', 'mendigo_millonario', 'rescate_financiero'))
       and s.match_id in (select a.match_id from a where a.vis
                            and a.mission_key in ('inversor', 'noche_gloria', 'mendigo_millonario', 'rescate_financiero'))
     group by 1, 2
  ), ck as materialized (
    select t.match_id, t.target_id from public.target_scores(null) t
     where exists (select 1 from a where a.vis and a.role = 'coach') and t.kind = 'coach' and t.n_ratings >= public.anon_threshold()
       and t.match_id in (select a.match_id from a where a.vis and a.role = 'coach')
  ), tm as materialized (
    -- Métricas de equipo para el DT: alineación, MVP titular, suplentes y titulares que marcan, notas de titulares.
    select vm.match_id,
           bool_or(t.starter) lineup,
           bool_or(t.starter and s.mvp) mvp_starter,
           bool_or(not t.starter and (r.goals > 0 or r.assists > 0)) sub_ok,
           bool_or(not t.starter and r.player_id is null) sub_missing,
           count(*) filter (where t.starter and r.goals > 0) st_goals,
           count(*) filter (where t.starter and r.player_id is null) st_missing,
           bool_or(t.starter and s.avg_score < 6) st_low,
           bool_or(t.starter and s.target_id is null) st_nosr
      from vm join att t on t.match_id = vm.match_id
      left join sr s on s.match_id = t.match_id and s.target_id = t.player_id
      left join rp r on r.match_id = t.match_id and r.player_id = t.player_id
     group by vm.match_id
  ), x as (
    select a.*,
           exists (select 1 from att where att.match_id = a.match_id and att.player_id = a.player_id) played,
           s.target_id is not null has_sr, s.avg_score sc, s.mvp, s.dandy, s.vaya_dia vaya, s.pos_badges pos,
           s.neg_badges neg, s.rk, coalesce(b.bj, '{}'::jsonb) bj, r.player_id is not null has_rep, r.goals g,
           r.assists asi, r.cards, r.pen_committed pc, r.own_goals og, sp.d delta,
           r.goals_conceded gc, r.pen_saved ps, -- 0106
           exists (select 1 from att where att.match_id = a.match_id and att.player_id = a.player_id and att.goalkeeper) gk,
           exists (select 1 from ck where ck.match_id = a.match_id and ck.target_id = a.player_id) has_ck,
           coalesce(tm.lineup, false) lineup, tm.mvp_starter, tm.sub_ok, tm.sub_missing, tm.st_goals, tm.st_missing,
           tm.st_low, tm.st_nosr
      from a
      left join sr s on s.match_id = a.match_id and s.target_id = a.player_id
      left join br b on b.match_id = a.match_id and b.target_id = a.player_id
      left join rp r on r.match_id = a.match_id and r.player_id = a.player_id
      left join sp on sp.match_id = a.match_id and sp.player_id = a.player_id
      left join tm on tm.match_id = a.match_id
     where a.vis
  ), ev as (
    select x.id, case when x.role = 'player' and x.report and not x.has_rep then null else case x.mission_key
      when 'no_estorbes' then x.sc >= 5
      when 'hoy_no_toca' then not x.vaya
      when 'buen_ciudadano' then x.cards = 0
      when 'algo_bien' then x.pos >= 1
      when 'no_cono' then coalesce((x.bj->>'coladero')::int, 0) = 0
      when 'bajo_radar' then x.neg <= 2
      when 'espiritu_equipo' then coalesce((x.bj->>'equipo')::int, 0) >= 1
      when 'no_la_lies' then x.pc = 0 and x.og = 0
      when 'poquito_dignidad' then x.sc >= x.t
      when 'respira_nariz' then coalesce((x.bj->>'fundido')::int, 0) = 0
      when 'operacion_dignidad' then x.sc >= 6 and not x.vaya
      when 'abre_lata' then x.g >= 1
      when 'servicio_domicilio' then x.asi >= 1
      when 'futbolista_dia' then x.sc >= 7
      when 'callando_bocas' then x.sc >= x.t
      when 'el_protegido' then x.pos >= 3
      when 'intocable' then x.neg = 0
      when 'la_remontada' then x.sc >= x.t
      when 'ni_mala_palabra' then x.cards = 0 and coalesce((x.bj->>'mecha_corta')::int, 0) = 0
      when 'inversor' then x.delta >= 3
      when 'fuera_barro' then x.rk <= 5
      when 'cambio_imagen' then x.pos > x.neg
      when 'doblete' then x.g >= 2
      when 'camarero' then x.asi >= 2
      when 'hombre_partido' then x.mvp
      when 'elegancia' then x.dandy
      when 'exhibicion' then x.sc >= 8
      when 'muro_berlin' then coalesce((x.bj->>'muro')::int, 0) >= 3
      when 'masterclass' then x.pos >= 5 and x.neg = 0
      when 'todoterreno' then x.g >= 1 and x.asi >= 1
      when 'contra_pronostico' then x.rk <= 3
      when 'noche_gloria' then x.delta >= 5
      when 'el_renacido' then x.sc >= 8
      when 'balon_oro' then x.mvp and x.sc >= 9
      when 'hat_trick' then x.g >= 3
      when 'amazon' then x.asi >= 3
      when 'partido_perfecto' then x.mvp and x.neg = 0 and x.cards = 0
      when 'mendigo_millonario' then x.mvp and x.delta >= 8
      when 'messi_rozas' then x.g >= 2 and x.asi >= 2
      when 'partido_vida' then x.mvp and x.sc > x.t
      when 'contra_logica' then x.mvp
      when 'heroe_nacional' then x.g >= 1 and x.asi >= 1 and x.mvp
      when 'dios_existe' then x.sc = 10
      when 'se_busca_delantero' then x.g >= 1
      when 'redencion' then x.sc >= 7
      when 'rescate_financiero' then x.delta > 0
      when 'calibrando_mirilla' then x.g >= 1 and coalesce((x.bj->>'escopeta')::int, 0) = 0
      when 'pie_derecho' then coalesce((x.bj->>'dos_zurdos')::int, 0) = 0
      when 'camarero_desaparecido' then x.asi >= 1
      when 'sal_pozo' then x.sc >= x.t
      when 'hijo_prodigo' then x.sc >= 7
      when 'primera_vez' then x.mvp
      when 'descubriendo_talento' then x.dandy
      when 'no_guardiola' then x.gf >= x.ga
      when 'tres_puntitos' then x.gf > x.ga
      when 'ojo_clinico' then case when x.lineup then coalesce(x.mvp_starter, false) end
      when 'revolucion_banquillo' then case when not x.lineup then null when x.sub_ok then true
                                            when x.sub_missing then null else false end
      when 'pizarra_magica' then case when not x.lineup then null when x.st_goals >= 3 then true
                                      when x.st_missing > 0 then null else false end
      when 'autobus' then x.gf > x.ga and x.ga = 0
      when 'bano_tactico' then x.gf - x.ga >= 3
      when 'arquitecto' then case when not x.lineup then null when x.st_low then false
                                  when x.st_nosr then null else true end
      when 'pep_edition' then x.gf - x.ga >= 5 and x.ga = 0
      -- 0106: portero
      when 'guantes_nuevos' then coalesce((x.bj->>'mantequilla')::int, 0) = 0
      when 'el_pulpo' then coalesce((x.bj->>'pulpo')::int, 0) >= 2
      when 'san_casillas' then coalesce((x.bj->>'salvador')::int, 0) >= 3
      when 'aqui_no_pasa' then x.ga <= 1
      when 'especialista' then x.ps >= 1
      when 'neuer_barrio' then x.asi >= 1
      when 'cerrado_vacaciones' then x.ga = 0
      when 'chilavert' then x.g >= 1
      when 'santo_subito' then x.mvp and x.ga = 0
    end end ok
      from x
  )
  select a.id, a.match_id, a.player_id, a.role, a.mission_key, a.difficulty, a.params, a.reward, a.xp, a.vis,
         case
           when a.cancelled then 'void'
           when not a.vis then 'pending'
           when a.role = 'player' and not (x.played and x.has_sr) then 'void'
           when a.gkm and not x.gk then 'void' -- 0106: ese día no fue portero
           when a.role = 'coach' and (a.coach_player_id is distinct from a.player_id or not x.has_ck) then 'void'
           when ev.ok is null and a.report and not a.due then 'pending'
           -- «No hacer» sin informe pasado el plazo: fallida (decisión del dueño). «Hacer» sin informe: anulada.
           when ev.ok is null and a.role = 'player' and a.report
                and a.mission_key in ('buen_ciudadano', 'no_la_lies', 'ni_mala_palabra', 'partido_perfecto') then 'failed'
           when ev.ok is null then 'void'
           when ev.ok then 'completed'
           else 'failed' end
    from a
    left join x on x.id = a.id
    left join ev on ev.id = a.id
$$;

create or replace function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_ok text[];
  v_meta constant text[] := array['caza_tesoros', 'cristobal_colon', 'el_antiheroe'];
  v_meta_ok text[] := '{}';
  v_n int;
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  -- 0107: caché de records_book (trofeos de récords). Un fallo no tumba el resto de trofeos.
  begin
    perform public.records_cache_refresh();
  exception when others or query_canceled then
    raise warning 'my_trophies records_cache_refresh: % %', sqlstate, sqlerrm;
  end;
  select coalesce(array_agg(distinct ts.key), '{}') into v_ok
    from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
         lateral public.trophy_status(v_me, yr.y) ts
   where ts.ok;
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v2(v_me) v where v.ok), '{}');
  -- 0107: v5 = v4 (0103) + A8.
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v5(v_me) v where v.ok), '{}');
  v_ok := v_ok || coalesce((select array_agg(distinct h.trophy_key) from public.honorary_trophies h
                             where h.player_id = v_me), '{}');
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   using public.trophies t
   where pt.player_id = v_me and t.key = pt.trophy_key and t.revocable
     and not (pt.trophy_key = any (v_ok)) and not (pt.trophy_key = any (v_meta));
  -- Meta: se calculan sobre los demás trofeos ya concedidos.
  select count(*) into v_n from public.player_trophies pt
   where pt.player_id = v_me and not (pt.trophy_key = any (v_meta));
  if v_n >= 25 then v_meta_ok := array['caza_tesoros']; end if;
  if (select count(*) from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
       where pt.player_id = v_me and t.negative) >= 10 then
    v_meta_ok := v_meta_ok || array['el_antiheroe'];
  end if;
  if not exists (select 1 from public.trophies t
                  -- Sin negativos ni el_antiheroe (meta de negativos): decisión del dueño.
                  -- 0103: tampoco los que exigen un premio negativo (dos_caras_mes, amado_odiado, renacimiento, cambio_turno).
                  -- 0107: tampoco los 5 de récords (revocables) ni perfeccion_forma.
                  where not t.honorary and not t.negative
                    and t.key not in ('cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes', 'amado_odiado', 'renacimiento', 'cambio_turno',
                                      'hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros',
                                      'perfeccion_forma')
                    and not (t.key = any (v_meta_ok))
                    and not exists (select 1 from public.player_trophies pt
                                     where pt.player_id = v_me and pt.trophy_key = t.key
                                       and not (pt.trophy_key = any (v_meta)))) then
    v_meta_ok := v_meta_ok || array['cristobal_colon'];
  end if;
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_meta_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   where pt.player_id = v_me and pt.trophy_key = any (v_meta) and not (pt.trophy_key = any (v_meta_ok));
  return query
  -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
  -- Secreto no conseguido: sin key real, nombre, emoji ni regla.
  select case when t.secret and pt.unlocked_at is null then 'secreto_' || t.sort else t.key end,
         case when t.secret and pt.unlocked_at is null then 'Trofeo secreto' else t.label end,
         case when t.secret and pt.unlocked_at is null then '❓' else t.emoji end,
         case when t.secret and pt.unlocked_at is null then '' else t.descripcion end,
         case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                    where r.target_id = v_me and r.avg_score < 0)
              then null else pt.unlocked_at end
    from public.trophies t
    left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
   order by t.sort;
end $$;

create or replace function public.player_contract(p_player uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_pid uuid := coalesce(p_player, public.me());
  v_sid smallint;
  v_label text;
  v_st public.contract_state;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.players p where p.id = v_pid and p.active and not p.pending) then return null; end if;
  select cs.id, cs.label into v_sid, v_label from public.current_season() cs;
  select * into v_st from public.contract_state c where c.season_id = v_sid and c.player_id = v_pid;
  return jsonb_build_object(
    'season', case when v_sid is not null then jsonb_build_object('id', v_sid, 'label', v_label) end,
    'issued', (select jsonb_build_object('jornada', m.jornada, 'played_on', m.played_on)
                 from public.contract_events e join public.matches m on m.id = e.match_id
                where e.season_id = v_sid and e.player_id = v_pid and e.event_type = 'emitido' and e.voided_at is null
                order by m.played_on limit 1),
    'updated', (select jsonb_build_object('jornada', m.jornada, 'played_on', m.played_on)
                  from public.matches m where m.id = v_st.match_id),
    'clause_multiplier', (public.contract_params()->>'clause_mult')::numeric,
    'value_at_update', v_st.value,
    'confidence', case when v_pid = v_me then round(v_st.confidence)::int end,
    'trend', case when v_pid = v_me then v_st.trend end,
    'role', v_st.role,
    'status', v_st.status,
    'lifetime', exists (select 1 from public.legend_unlocks l where l.player_id = v_pid and not l.shame),
    'goals', (select jsonb_build_object('completed', g.completed, 'valid', g.valid)
                from public.season_goal_settlements g where g.season_id = v_sid and g.player_id = v_pid),
    'components', case when v_pid = v_me then v_st.components end,
    'history', coalesce((select jsonb_agg(jsonb_build_object('type', e.event_type, 'jornada', m.jornada,
                                                             'played_on', coalesce(m.played_on, e.effective_on),
                                                             'old_role', e.old_role, 'new_role', e.new_role,
                                                             'old_status', e.old_status, 'new_status', e.new_status,
                                                             'ref', e.ref)
                                          order by coalesce(m.played_on, e.effective_on), e.created_at, e.event_key)
                           from public.contract_events e left join public.matches m on m.id = e.match_id
                          where e.season_id = v_sid and e.player_id = v_pid and e.voided_at is null
                            and e.event_type <> 'archivado'), '[]'::jsonb),
    'archive', coalesce((select jsonb_agg(jsonb_build_object('season', e.season_id, 'label', s.label,
                                                             'role', e.snapshot->>'role', 'status', e.snapshot->>'status',
                                                             'confidence', case when v_pid = v_me then round((e.snapshot->>'confianza')::numeric)::int end,
                                                             'value', (e.snapshot->>'valor')::numeric,
                                                             'clause', (e.snapshot->>'clausula')::numeric)
                                          order by s.starts_on desc)
                           from public.contract_events e join public.seasons s on s.id = e.season_id
                          where e.player_id = v_pid and e.event_type = 'archivado' and e.voided_at is null), '[]'::jsonb)
  );
end $$;
