-- 0106 Misiones de portero (fase posterior anunciada en 0095).
-- * 9 misiones con role 'goalkeeper' en mission_catalog (la asignación sigue con role 'player': CHECK intacto).
-- * Elegible = portero (attendance.goalkeeper) en >= 2 de sus 3 últimos partidos jugados anteriores al partido.
--   Si lo es, el partido es posterior a mission_seed.gk_since y mission_hash(.., 'g') < gk_share, el sorteo usa
--   solo el catálogo de portero. Sal 'g' nueva: quien no es elegible saca exactamente lo mismo que antes ('s'/'d'/'k').
-- * Sin retroactividad: gk_since = momento de aplicar (ventana inicio - 24 h, como mission_match_ok).
-- * mission_results_calc: clave de portero => void si ese partido no fue portero. Informe que falta: pending hasta el
--   plazo y luego void (todas son de «hacer»). Lo fijado (settled_status) no se recalcula. Semilla, mission_hash y
--   my_mission no cambian. Copias de 0095 (última versión vigente) con los cambios marcados «0106».

alter table private.mission_seed add column gk_since timestamptz not null default now();

create or replace function public.mission_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"prob":{"facil":0.30,"media":0.45,"dificil":0.20,"legendaria":0.05},
    "reward":{"facil":1,"media":3,"dificil":5,"legendaria":10},"xp":{"facil":10,"media":30,"dificil":50,"legendaria":100},
    "window_hours":24,"no_repeat":5,"special_share":0.5,"min_history":3,"top5_min":8,"top3_min":6,"bottom3_min":6,
    "freq_badge":2,"drought":5,"absent_min":2,"gk_share":0.5}'::jsonb
$$;
revoke execute on function public.mission_params() from public, anon, authenticated;

-- Catálogo (jugador y DT). report = necesita el informe del jugador (o de la alineación, en DT). special = personalizada
-- (spec §4), solo elegible con historial previo que la justifique. {t} = umbral fijado al asignar (params.t).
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
revoke execute on function public.mission_catalog() from public, anon, authenticated;

-- Historial (de todos los partidos) de cada jugador para el sorteo, calculado UNA vez por llamada y pasado a
-- mission_pick. Orden siempre por fecha, hora e id del partido (nunca por cuándo se materializó).
create or replace function public.mission_ctx(p_players uuid[]) returns jsonb
language sql stable security definer set search_path = '' as $$
  with pl as (select distinct unnest(p_players) pid),
  sr as (
    select s.target_id pid, jsonb_agg(jsonb_build_object('m', s.match_id, 'd', s.played_on, 'k', m.kickoff, 's', s.avg_score,
                                                         'mvp', s.mvp, 'dandy', s.dandy, 'vaya', s.vaya_dia)) j
      from public.stat_rows() s
      join public.matches m on m.id = s.match_id and not m.cancelled
      join public.attendance a on a.match_id = s.match_id and a.player_id = s.target_id and a.role = 'played'
     where s.target_id in (select pid from pl) group by 1
  ), bd as (
    select b.target_id pid, jsonb_agg(jsonb_build_object('m', b.match_id, 'b', b.badge_key)) j
      from public.badge_rows() b
     where b.badge_key in ('escopeta', 'dos_zurdos') and b.target_id in (select pid from pl) group by 1
  ), rp as (
    select a.player_id pid, jsonb_agg(jsonb_build_object('m', m.id, 'd', m.played_on, 'k', m.kickoff,
             'rep', r.player_id is not null, 'g', coalesce(r.goals, 0), 'a', coalesce(r.assists, 0),
             'gk', a.goalkeeper)) j -- 0106
      from public.attendance a join public.matches m on m.id = a.match_id
      left join public.match_reports r on r.match_id = a.match_id and r.player_id = a.player_id
     where a.role = 'played' and m.published and m.finished and not m.cancelled and a.player_id in (select pid from pl)
     group by 1
  ), sp as (
    select x.pid, jsonb_agg(jsonb_build_object('m', x.match_id, 'd', x.played_on, 'k', x.kickoff, 'x', x.d)) j
      from (select s.player_id pid, s.match_id, s.played_on, m.kickoff, sum(s.delta) d
              from public.market_moves_sport(null) s
              join public.matches m on m.id = s.match_id
              join public.attendance a on a.match_id = s.match_id and a.player_id = s.player_id and a.role = 'played'
             where s.player_id in (select pid from pl) group by 1, 2, 3, 4) x
     group by 1
  ), ap as (
    select a.player_id pid, jsonb_agg(m.played_on) j
      from public.attendance a join public.matches m on m.id = a.match_id
     where a.role = 'played' and m.finished and not m.cancelled and a.player_id in (select pid from pl) group by 1
  )
  select jsonb_build_object('_fm', (select coalesce(jsonb_agg(m.played_on), '[]') from public.matches m
                                     where m.published and m.finished and not m.cancelled
                                       and exists (select 1 from public.attendance x where x.match_id = m.id and x.role = 'played')))
         || coalesce((select jsonb_object_agg(pl.pid, jsonb_build_object('sr', coalesce(sr.j, '[]'), 'bd', coalesce(bd.j, '[]'),
                                'rp', coalesce(rp.j, '[]'), 'sp', coalesce(sp.j, '[]'), 'pl', coalesce(ap.j, '[]')))
                        from pl left join sr on sr.pid = pl.pid left join bd on bd.pid = pl.pid left join rp on rp.pid = pl.pid
                        left join sp on sp.pid = pl.pid left join ap on ap.pid = pl.pid), '{}')
$$;
revoke execute on function public.mission_ctx(uuid[]) from public, anon, authenticated;

-- Sorteo: filtra el catálogo por rol e historial anterior a la fecha del partido, evita repetir las 5 últimas si hay
-- alternativas, da preferencia (special_share) a las personalizadas y elige nivel por probabilidad reponderada.
-- p_ctx = mission_ctx(...) || {"_mm": mission_match_ctx(...)}; si es null se calcula para este jugador y partido.
create or replace function public.mission_pick(p_match uuid, p_player uuid, p_role text, p_ctx jsonb default null)
returns table (mission_key text, difficulty text, params jsonb)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  prm jsonb := public.mission_params();
  v_day date;
  v_pc jsonb;
  v_mm jsonb;
  v_conf int;
  v_recent text[];
  h record;
  rp record;
  v_esc int;
  v_dz int;
  v_res_n int;
  v_res_neg boolean;
  v_absent int;
  v_last date;
  v_mine numeric;
  v_bottom3 boolean := false;
  v_pool text[];
  v_spec text[];
  v_tmp text[];
  v_tot numeric;
  v_u numeric;
  v_acc numeric := 0;
  d text;
  v_diff text;
  v_cands text[];
  v_key text;
  v_t numeric;
  v_gk boolean := false;
begin
  select m.played_on into v_day from public.matches m where m.id = p_match;
  if v_day is null or p_role is null or p_role not in ('player', 'coach') then return; end if;
  if p_ctx is null then
    p_ctx := public.mission_ctx(array[p_player]) || jsonb_build_object('_mm', public.mission_match_ctx(array[p_match]));
  end if;
  v_pc := coalesce(p_ctx->(p_player::text), '{}');
  v_mm := coalesce(p_ctx->'_mm'->(p_match::text), '{}');
  v_conf := coalesce((v_mm->>'conf')::int, 0);

  select coalesce(array_agg(y.mission_key), '{}') into v_recent from (
    select ma.mission_key from public.mission_assignments ma join public.matches m on m.id = ma.match_id
     where ma.player_id = p_player and m.played_on < v_day
     order by m.played_on desc, m.kickoff desc nulls last, m.id desc limit (prm->>'no_repeat')::int) y;

  with sr as (
    select t.m, t.s, t.mvp, t.dandy, t.vaya, row_number() over (order by t.d desc, t.k desc nulls last, t.m desc) rn
      from jsonb_to_recordset(coalesce(v_pc->'sr', '[]'))
           t(m uuid, d date, k time, s numeric, mvp boolean, dandy boolean, vaya boolean)
     where t.d < v_day)
  select count(*)::int n, max(sr.s) filter (where sr.rn = 1) last_score,
         coalesce(bool_or(sr.vaya) filter (where sr.rn = 1), false) last_vaya,
         avg(sr.s) avg_all, max(sr.s) best, avg(sr.s) filter (where sr.rn <= 3) avg3,
         coalesce(bool_or(sr.mvp), false) ever_mvp, coalesce(bool_or(sr.dandy), false) ever_dandy,
         coalesce(array_agg(sr.m) filter (where sr.rn <= 5), '{}') last5
    into h from sr;

  select count(distinct b.m) filter (where b.b = 'escopeta')::int, count(distinct b.m) filter (where b.b = 'dos_zurdos')::int
    into v_esc, v_dz
    from jsonb_to_recordset(coalesce(v_pc->'bd', '[]')) b(m uuid, b text) where b.m = any (h.last5);

  select count(*) filter (where l.rep)::int n_rep, coalesce(sum(l.g), 0)::int goals, coalesce(sum(l.a), 0)::int assists
    into rp
    from (select * from jsonb_to_recordset(coalesce(v_pc->'rp', '[]')) t(m uuid, d date, k time, rep boolean, g int, a int)
           where t.d < v_day order by t.d desc, t.k desc nulls last, t.m desc limit (prm->>'drought')::int) l;

  select count(*)::int, coalesce(bool_and(z.x < 0), false) into v_res_n, v_res_neg from (
    select t.x from jsonb_to_recordset(coalesce(v_pc->'sp', '[]')) t(m uuid, d date, k time, x numeric)
     where t.d < v_day order by t.d desc, t.k desc nulls last, t.m desc limit 3) z;

  select max((x #>> '{}')::date) into v_last from jsonb_array_elements(coalesce(v_pc->'pl', '[]')) x where (x #>> '{}')::date < v_day;
  select count(*)::int into v_absent from jsonb_array_elements(coalesce(p_ctx->'_fm', '[]')) x
   where (x #>> '{}')::date < v_day and (x #>> '{}')::date > v_last;

  -- Contra la lógica: entre los 3 de menor valor previo de los confirmados (sin empates triviales).
  v_mine := (v_mm->'vals'->>(p_player::text))::numeric;
  if p_role = 'player' and v_conf >= (prm->>'bottom3_min')::int and v_mine is not null then
    select count(*) filter (where e.value::numeric < v_mine) <= 2 and count(*) filter (where e.value::numeric > v_mine) >= v_conf - 3
      into v_bottom3 from jsonb_each_text(v_mm->'vals') e;
    v_bottom3 := coalesce(v_bottom3, false);
  end if;

  -- 0106: portero en >= 2 de sus 3 últimos partidos, partido posterior a gk_since y sal 'g' => catálogo de portero.
  if p_role = 'player' then
    select count(*) filter (where l.gk) >= 2 into v_gk
      from (select t.gk from jsonb_to_recordset(coalesce(v_pc->'rp', '[]')) t(m uuid, d date, k time, gk boolean)
             where t.d < v_day order by t.d desc, t.k desc nulls last, t.m desc limit 3) l;
    v_gk := v_gk
      and coalesce((select coalesce(m.voting_opens_at, m.played_on + time '01:00') - interval '25 hours' >= s.gk_since
                      from public.matches m cross join private.mission_seed s where m.id = p_match), false)
      and public.mission_hash(p_match, p_player, 'g') < (prm->>'gk_share')::numeric;
  end if;

  select coalesce(array_agg(c.key order by c.key) filter (where not c.special), '{}'),
         coalesce(array_agg(c.key order by c.key) filter (where c.special), '{}')
    into v_pool, v_spec
    from public.mission_catalog() c
   where c.role = case when v_gk then 'goalkeeper' else p_role end and case c.key
     when 'poquito_dignidad' then h.last_score is not null
     when 'callando_bocas' then h.n >= (prm->>'min_history')::int and h.avg_all + 1 <= 10
     when 'la_remontada' then h.last_score + 2 <= 10
     when 'fuera_barro' then v_conf >= (prm->>'top5_min')::int
     when 'contra_pronostico' then v_conf >= (prm->>'top3_min')::int
     when 'el_renacido' then h.last_vaya
     when 'partido_vida' then h.n >= (prm->>'min_history')::int and h.best < 10
     when 'contra_logica' then v_bottom3
     when 'se_busca_delantero' then rp.n_rep >= (prm->>'drought')::int and rp.goals = 0
     when 'redencion' then h.last_vaya
     when 'rescate_financiero' then v_res_n >= 3 and v_res_neg
     when 'calibrando_mirilla' then h.n >= (prm->>'min_history')::int and v_esc >= (prm->>'freq_badge')::int
     when 'pie_derecho' then h.n >= (prm->>'min_history')::int and v_dz >= (prm->>'freq_badge')::int
     when 'camarero_desaparecido' then rp.n_rep >= (prm->>'drought')::int and rp.assists = 0
     when 'sal_pozo' then h.n >= 3 and h.avg3 < 5 and h.avg3 + 2 <= 10
     when 'hijo_prodigo' then h.n >= 1 and v_absent >= (prm->>'absent_min')::int
     when 'primera_vez' then h.n >= 5 and not h.ever_mvp
     when 'descubriendo_talento' then h.n >= 5 and not h.ever_dandy
     else not c.special end;

  v_tmp := array(select k from unnest(v_pool) k where k <> all (v_recent) order by k);
  if cardinality(v_tmp) > 0 then v_pool := v_tmp; end if;
  v_spec := array(select k from unnest(v_spec) k where k <> all (v_recent) order by k);
  if cardinality(v_spec) > 0 and public.mission_hash(p_match, p_player, 's') < (prm->>'special_share')::numeric then
    v_pool := v_spec;
  end if;
  if cardinality(v_pool) = 0 then return; end if;

  select sum((prm->'prob'->>z.dd)::numeric) into v_tot
    from (select distinct c.difficulty dd from public.mission_catalog() c where c.key = any (v_pool)) z;
  v_u := public.mission_hash(p_match, p_player, 'd') * v_tot;
  foreach d in array array['facil', 'media', 'dificil', 'legendaria'] loop
    continue when not exists (select 1 from public.mission_catalog() c where c.key = any (v_pool) and c.difficulty = d);
    v_acc := v_acc + (prm->'prob'->>d)::numeric;
    v_diff := d;
    exit when v_u < v_acc;
  end loop;
  v_cands := array(select c.key from public.mission_catalog() c where c.key = any (v_pool) and c.difficulty = v_diff order by c.key);
  v_key := v_cands[1 + floor(public.mission_hash(p_match, p_player, 'k') * cardinality(v_cands))::int];
  v_t := case v_key when 'poquito_dignidad' then h.last_score when 'callando_bocas' then round(h.avg_all + 1, 2)
                    when 'la_remontada' then h.last_score + 2 when 'partido_vida' then h.best
                    when 'sal_pozo' then round(h.avg3 + 2, 2) end;
  return query select v_key, v_diff, case when v_t is null then '{}'::jsonb else jsonb_build_object('t', v_t) end;
end $$;
revoke execute on function public.mission_pick(uuid, uuid, text, jsonb) from public, anon, authenticated;

-- Estado derivado de las asignaciones AÚN NO FIJADAS (settled_status null). revealed = partido terminado con
-- results_visible (antes, todo 'pending'). Interna: la consumen mission_results y mission_settle.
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
      when 'aqui_no_pasa' then x.ga <= 1 -- A1: marcador público (goals_conceded es NOT NULL DEFAULT 0)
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
revoke execute on function public.mission_results_calc(uuid) from public, anon, authenticated;
