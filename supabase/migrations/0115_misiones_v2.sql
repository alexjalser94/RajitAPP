-- 0115: Misiones secretas v2 (fase 1). Motor adaptativo detrás de un corte sin retroactividad.
-- * private.mission_seed.v2_since: v2 solo si la ventana del partido (inicio - 24 h) es >= v2_since. Lo anterior sigue v1
--   entera (mission_pick_v1 / mission_results_calc_v1, mismo código). Las filas v2 llevan params->>'_v' = '2'.
-- * Sin firmas nuevas en lo existente: mission_pick y mission_results_calc son despachadores con la firma de siempre.
-- * Metadatos privados en params con prefijo '_' (_p probabilidad, _conf, _k, _relax, _why, _sk, _fam, _h). Ninguna RPC
--   los devuelve tal cual (mission_json solo usa mission_goal, que ignora '_'; my_mission expone _h al dueño redondeado).
-- * Chapas C/N sin lecturas nuevas de ratings: C = badge_rows().n, N = target_scores(null).n_ratings (previo al filtro).
-- * Solo datos anteriores al partido: historial con played_on < día, tasa con settled_at < inicio y clasificación con
--   fetched_at < inicio (congelada en mission_match_context). Rival no casado o poco fiable => k = 0.
-- * Lo fijado no se recalcula (sin correcciones Fallida<->Cumplida). Recompensas y market_extras sin cambios.

alter table private.mission_seed add column v2_since timestamptz not null default now();

create function public.mission_v2(p_match uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select coalesce(m.voting_opens_at, m.played_on + time '01:00') - interval '25 hours' >= s.v2_since
                     from public.matches m cross join private.mission_seed s where m.id = p_match), false)
$$;
revoke execute on function public.mission_v2(uuid) from public, anon, authenticated;

-- Clasificación de liga (snapshot del cron sync-calendario, service role).
create table public.league_standings (
  id uuid primary key default gen_random_uuid(),
  fetched_at timestamptz not null default now(),
  rows jsonb not null check (jsonb_typeof(rows) = 'array')
);
create index league_standings_fetched on public.league_standings (fetched_at);
alter table public.league_standings enable row level security;
revoke all on public.league_standings from public, anon, authenticated;

create function public.league_standings_save(p_rows jsonb) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    raise exception 'clasificación vacía o inválida' using errcode = '22023';
  end if;
  if exists (select 1 from jsonb_array_elements(p_rows) e
              where jsonb_typeof(e) <> 'object' or jsonb_typeof(e->'pos') <> 'number' or (e->>'pos')::numeric < 1
                 or (e->>'pos')::numeric <> trunc((e->>'pos')::numeric)
                 or jsonb_typeof(e->'name') <> 'string' or btrim(e->>'name') = ''
                 or jsonb_typeof(e->'pj') <> 'number' or (e->>'pj')::numeric < 0
                 or (e->>'pj')::numeric <> trunc((e->>'pj')::numeric)
                 or jsonb_typeof(e->'isUs') <> 'boolean') then
    raise exception 'fila de clasificación inválida' using errcode = '22023';
  end if;
  if (select count(*) filter (where (e->>'isUs')::boolean) from jsonb_array_elements(p_rows) e) <> 1
     or (select count(distinct (e->>'pos')::int) <> count(*) from jsonb_array_elements(p_rows) e) then
    raise exception 'clasificación sin un único equipo propio o con puestos repetidos' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtext('league_standings_save'));
  if (select s.rows from public.league_standings s order by s.fetched_at desc limit 1) is not distinct from p_rows then
    return;
  end if;
  insert into public.league_standings (rows) values (p_rows);
end $$;
revoke execute on function public.league_standings_save(jsonb) from public, anon, authenticated;
grant execute on function public.league_standings_save(jsonb) to service_role;

-- Snapshot congelado del rival por partido (común a todos los jugadores).
create table public.mission_match_context (
  match_id uuid primary key references public.matches on delete cascade,
  standings_id uuid references public.league_standings on delete set null,
  n smallint,
  rival_pos smallint,
  own_pos smallint,
  k smallint not null default 0 check (k between -2 and 2),
  reliable boolean not null,
  created_at timestamptz not null default now()
);
alter table public.mission_match_context enable row level security;
revoke all on public.mission_match_context from public, anon, authenticated;

create or replace function public.mission_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"prob":{"facil":0.30,"media":0.45,"dificil":0.20,"legendaria":0.05},
    "reward":{"facil":1,"media":3,"dificil":5,"legendaria":10},"xp":{"facil":10,"media":30,"dificil":50,"legendaria":100},
    "window_hours":24,"no_repeat":5,"special_share":0.5,"min_history":3,"top5_min":8,"top3_min":6,"bottom3_min":6,
    "freq_badge":2,"drought":5,"absent_min":2,"gk_share":0.5,
    "v2":{"bands":[[0,[55,35,9,1]],[0.25,[45,40,13,2]],[0.40,[30,45,20,5]],[0.65,[15,45,32,8]],[0.80,[8,32,45,15]]],
      "base":[30,45,20,5],"adapt_window":10,"adapt_min":5,"n_recent":10,"n_prev":20,"w_recent":0.7,"pseudo":5,"min_ind":3,
      "role_min_obs":10,"role_min_players":3,"role_window":30,
      "bounds":{"facil":[0.70,0.95],"media":[0.40,0.70],"dificil":[0.15,0.40],"legendaria":[0.05,0.15]},
      "odds_base":0.85,"p_clamp":[0.001,0.999],"rival_min_pj":3,"standings_max_age_days":14,"badge_min_n":3,
      "badge_step_bp":500,"sem_window":5,"defect_min":3,"defect_mult":1.5,"habitual_min":5,
      "novelty":{"never":2,"old":1.5,"mid":1,"relax":0.5},
      "fam_w":{"hard":{"goles":0.7,"asistencias":0.7,"defensa":1.4,"resistencia":1.3,"superacion":1.3,"porteria":0.7},
               "easy":{"goles":1.3,"asistencias":1.3,"porteria":1.3}}}}'::jsonb
$$;
revoke execute on function public.mission_params() from public, anon, authenticated;

-- Plantillas v2 (claves nuevas, distintas de mission_catalog). cond: AND de condiciones; el valor es el nombre del
-- parámetro (umbral) o la chapa. grid: parámetros fijos; las de chapa añaden bp (puntos básicos) según el habitual.
-- Goal: {pct} = bp/100, {ej10} = máximo con 10 votantes (suelo), {ej10c} = mínimo con 10 votantes (techo).
create function public.mission_templates()
returns table (key text, role text, family text, semantic text, sens numeric, cond jsonb, grid jsonb, name text, goal text)
language sql immutable set search_path = '' as $$
  select * from (values
    ('nota_min', 'player', 'valoraciones', 'nota', 1.0, '{"score_ge":"t"}'::jsonb,
     '[{"t":5},{"t":5.5},{"t":6},{"t":6.5},{"t":7},{"t":7.5},{"t":8},{"t":8.5},{"t":9},{"t":9.5}]'::jsonb,
     'Nota mínima', 'Nota de al menos {t}'),
    ('no_nvp', 'player', 'valoraciones', 'no_nvp', 0.5, '{"not_vaya":true}', '[{}]', 'Hoy no toca', 'No ser el ÑVP'),
    ('mvp', 'player', 'premios', 'mvp', 1.0, '{"mvp":true}', '[{}]', 'Hombre del partido', 'Ser el MVP'),
    ('dandy', 'player', 'premios', 'dandy', 0.5, '{"dandy":true}', '[{}]', 'Elegancia municipal', 'Ser el Dandy'),
    ('goles_min', 'player', 'goles', 'goles', 1.0, '{"goals_ge":"g"}', '[{"g":1},{"g":2},{"g":3}]',
     'Olfato de gol', 'Marcar al menos {g} gol(es)'),
    ('asis_min', 'player', 'asistencias', 'asistencias', 1.0, '{"assists_ge":"a"}', '[{"a":1},{"a":2},{"a":3}]',
     'Servicio a domicilio', 'Dar al menos {a} asistencia(s)'),
    ('gol_y_asis', 'player', 'colectivo', 'gol_y_asis', 1.0, '{"goals_ge":"g","assists_ge":"a"}', '[{"g":1,"a":1}]',
     'Todoterreno', 'Al menos {g} gol y {a} asistencia'),
    ('sin_tarjetas', 'player', 'disciplina', 'tarjetas', 0.0, '{"cards_eq0":true}', '[{}]', 'Buen ciudadano', 'Sin tarjetas'),
    ('sin_lios', 'player', 'disciplina', 'sin_lios', 0.0, '{"no_pen_og":true}', '[{}]',
     'No la líes', 'Sin penalti cometido ni gol en propia'),
    ('delta_min', 'player', 'mercado', 'mercado', 1.0, '{"delta_ge":"x"}', '[{"x":1},{"x":3},{"x":5},{"x":8}]',
     'Inversor inteligente', 'Variación deportiva de valor de al menos {x} €'),
    ('corrige_escopeta', 'player', 'correccion', 'corrige:escopeta', 1.0, '{"badge_le":"escopeta"}', '[{}]',
     'Calibrando la mirilla', 'Chapa Escopeta de feria como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_mecha_corta', 'player', 'correccion', 'corrige:mecha_corta', 1.0, '{"badge_le":"mecha_corta"}', '[{}]',
     'Respira hondo', 'Chapa Mecha corta como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_coladero', 'player', 'correccion', 'corrige:coladero', 1.0, '{"badge_le":"coladero"}', '[{}]',
     'Cierra la puerta', 'Chapa Coladero como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_fundido', 'player', 'correccion', 'corrige:fundido', 1.0, '{"badge_le":"fundido"}', '[{}]',
     'Respira por la nariz', 'Chapa Fundido como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_dos_zurdos', 'player', 'correccion', 'corrige:dos_zurdos', 1.0, '{"badge_le":"dos_zurdos"}', '[{}]',
     'Operación pie derecho', 'Chapa Dos pies izquierdos como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_desaparecido', 'player', 'correccion', 'corrige:desaparecido', 1.0, '{"badge_le":"desaparecido"}', '[{}]',
     'Aparece', 'Chapa Desaparecido como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('refuerza_muro', 'player', 'defensa', 'refuerza:muro', 1.0, '{"badge_ge":"muro"}', '[{}]',
     'Muro de Berlín', 'Chapa Muro infranqueable al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('refuerza_pulmon', 'player', 'resistencia', 'refuerza:pulmon', 1.0, '{"badge_ge":"pulmon"}', '[{}]',
     'Pulmón de acero', 'Chapa Pulmón infinito al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('refuerza_equipo', 'player', 'chapas_pos', 'refuerza:equipo', 1.0, '{"badge_ge":"equipo"}', '[{}]',
     'Espíritu de equipo', 'Chapa Jugador de equipo al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('refuerza_mago', 'player', 'chapas_pos', 'refuerza:mago', 1.0, '{"badge_ge":"mago"}', '[{}]',
     'Magia', 'Chapa Mago del balón al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('mirilla', 'player', 'correccion', 'corrige:escopeta', 1.0, '{"badge_le":"escopeta","goals_ge":"g"}', '[{"g":1}]',
     'Mirilla ajustada', 'Marcar y chapa Escopeta de feria como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('impulsos', 'player', 'disciplina', 'corrige:mecha_corta', 1.0, '{"badge_le":"mecha_corta","cards_eq0":true}', '[{}]',
     'Control de impulsos', 'Sin tarjetas y chapa Mecha corta como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('gk_encaja', 'goalkeeper', 'porteria', 'encaja', 1.0, '{"ga_le":"g"}', '[{"g":0},{"g":1},{"g":2}]',
     'Candado', 'Encajar como mucho {g} gol(es)'),
    ('gk_pulpo', 'goalkeeper', 'porteria', 'refuerza:pulpo', 1.0, '{"badge_ge":"pulpo"}', '[{}]',
     'El pulpo', 'Chapa Pulpo al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('gk_salvador', 'goalkeeper', 'porteria', 'refuerza:salvador', 1.0, '{"badge_ge":"salvador"}', '[{}]',
     'San Casillas', 'Chapa Salvador al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('gk_mantequilla', 'goalkeeper', 'correccion', 'corrige:mantequilla', 1.0, '{"badge_le":"mantequilla"}', '[{}]',
     'Guantes nuevos', 'Chapa Manos de mantequilla como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('dt_no_perder', 'coach', 'direccion', 'no_perder', 1.0, '{"not_lose":true}', '[{}]', 'No eres Guardiola', 'No perder'),
    ('dt_ganar', 'coach', 'direccion', 'ganar', 1.0, '{"win":true}', '[{}]', 'Tres puntitos', 'Ganar'),
    ('dt_margen', 'coach', 'direccion', 'margen', 1.0, '{"margin_ge":"d"}', '[{"d":2},{"d":3},{"d":5}]',
     'Baño táctico', 'Ganar por al menos {d} goles'),
    ('dt_autobus', 'coach', 'direccion', 'autobus', 1.0, '{"win":true,"clean":true}', '[{}]', 'Autobús municipal', 'Ganar sin encajar')
  ) v(key, role, family, semantic, sens, cond, grid, name, goal)
$$;
revoke execute on function public.mission_templates() from public, anon, authenticated;

-- Predicado único (estimación e evaluación). AND de tres valores: false si alguna condición falla; si no, NULL si falta
-- cualquier dato requerido (nunca ausencia = 0).
-- Chapas en enteros: negativa c*10000 <= bp*n, positiva c*10000 >= bp*n; n < badge_min_n => NULL.
create function public.mission_check(p_cond jsonb, p_params jsonb, p_f jsonb) returns boolean
language sql immutable set search_path = '' as $$
  select case when count(*) = 0 then null when bool_or(z.v is false) then false
              when bool_or(z.v is null) then null else true end
    from (select case e.key
      when 'score_ge' then (p_f->>'s')::numeric >= (p_params->>(e.value#>>'{}'))::numeric
      when 'not_vaya' then case when p_f ? 's' then not coalesce((p_f->>'vaya')::boolean, false) end
      when 'mvp' then case when p_f ? 's' then coalesce((p_f->>'mvp')::boolean, false) end
      when 'dandy' then case when p_f ? 's' then coalesce((p_f->>'dandy')::boolean, false) end
      when 'goals_ge' then case when (p_f->>'rep')::boolean then (p_f->>'g')::int >= (p_params->>(e.value#>>'{}'))::int end
      when 'assists_ge' then case when (p_f->>'rep')::boolean then (p_f->>'a')::int >= (p_params->>(e.value#>>'{}'))::int end
      when 'cards_eq0' then case when (p_f->>'rep')::boolean then (p_f->>'cards')::int = 0 end
      when 'no_pen_og' then case when (p_f->>'rep')::boolean then (p_f->>'pen')::int = 0 and (p_f->>'og')::int = 0 end
      when 'delta_ge' then (p_f->>'d')::numeric >= (p_params->>(e.value#>>'{}'))::numeric
      when 'badge_le' then case when (p_f->>'n')::int >= (public.mission_params()->'v2'->>'badge_min_n')::int
        then coalesce((p_f->'b'->>(e.value#>>'{}'))::bigint, 0) * 10000 <= (p_params->>'bp')::bigint * (p_f->>'n')::bigint end
      when 'badge_ge' then case when (p_f->>'n')::int >= (public.mission_params()->'v2'->>'badge_min_n')::int
        then coalesce((p_f->'b'->>(e.value#>>'{}'))::bigint, 0) * 10000 >= (p_params->>'bp')::bigint * (p_f->>'n')::bigint end
      when 'ga_le' then (p_f->>'ga')::int <= (p_params->>(e.value#>>'{}'))::int
      when 'not_lose' then (p_f->>'gf')::int >= (p_f->>'ga')::int
      when 'win' then (p_f->>'gf')::int > (p_f->>'ga')::int
      when 'margin_ge' then (p_f->>'gf')::int - (p_f->>'ga')::int >= (p_params->>(e.value#>>'{}'))::int
      when 'clean' then (p_f->>'ga')::int = 0
    end v from jsonb_each(p_cond) e) z
$$;
revoke execute on function public.mission_check(jsonb, jsonb, jsonb) from public, anon, authenticated;

-- Filas de rasgos por (partido, jugador, clase): misma fuente para historial y para el partido evaluado.
-- rclass: field / gk (attendance.goalkeeper) / coach (coach_player_id). Ratings solo de partidos con results_visible.
create function public.mission_feature_rows(p_players uuid[], p_matches uuid[] default null)
returns table (match_id uuid, player_id uuid, played_on date, kickoff time, rclass text, f jsonb)
language sql stable security definer set search_path = '' as $$
  with mt as materialized (
    select m.id, m.played_on, m.kickoff, m.goals_for gf, m.goals_against ga, m.coach_player_id
      from public.matches m
     where m.published and m.finished and not m.cancelled and (p_matches is null or m.id = any (p_matches))
  ), vm as materialized (select mt.id from mt where public.results_visible(mt.id)
  ), pr as materialized (
    select a.match_id, a.player_id, case when a.goalkeeper then 'gk' else 'field' end rc
      from public.attendance a join mt on mt.id = a.match_id
     where a.role = 'played' and a.player_id = any (p_players)
    union all
    select mt.id, mt.coach_player_id, 'coach' from mt where mt.coach_player_id = any (p_players)
  ), sr as materialized (
    select s.match_id, s.target_id, s.avg_score, s.mvp, s.dandy, s.vaya_dia from public.stat_rows() s
     where s.match_id in (select vm.id from vm)
  ), br as materialized (
    select b.match_id, b.target_id, jsonb_object_agg(b.badge_key, b.n) bj from public.badge_rows() b
     where b.match_id in (select vm.id from vm) group by 1, 2
  ), ts as materialized (
    select t.match_id, t.target_id, t.kind::text kind, t.n_ratings from public.target_scores(null) t
     where t.match_id in (select vm.id from vm)
  ), rp as materialized (
    select r.match_id, r.player_id, r.goals, r.assists, r.yellow_cards + r.red_card::int cards, r.pen_committed, r.own_goals
      from public.match_reports r where r.match_id in (select mt.id from mt)
  ), sp as materialized (
    select s.match_id, s.player_id, sum(s.delta) d from public.market_moves_sport(null) s
     where s.match_id in (select mt.id from mt) and s.player_id = any (p_players) group by 1, 2
  )
  select pr.match_id, pr.player_id, mt.played_on, mt.kickoff, pr.rc,
         jsonb_strip_nulls(case when pr.rc = 'coach' then jsonb_build_object(
           'gf', mt.gf, 'ga', mt.ga, 'n', tc.n_ratings, 'ck', coalesce(tc.n_ratings >= public.anon_threshold(), false))
         else jsonb_build_object(
           's', sr.avg_score, 'mvp', sr.mvp, 'dandy', sr.dandy, 'vaya', sr.vaya_dia,
           'n', tp.n_ratings, 'b', case when tp.n_ratings is not null then coalesce(br.bj, '{}'::jsonb) end,
           'rep', rp.player_id is not null, 'g', rp.goals, 'a', rp.assists, 'cards', rp.cards, 'pen', rp.pen_committed,
           'og', rp.own_goals, 'd', sp.d, 'gf', mt.gf, 'ga', mt.ga) end)
    from pr join mt on mt.id = pr.match_id
    left join sr on sr.match_id = pr.match_id and sr.target_id = pr.player_id and pr.rc <> 'coach'
    left join br on br.match_id = pr.match_id and br.target_id = pr.player_id and pr.rc <> 'coach'
    left join ts tp on tp.match_id = pr.match_id and tp.target_id = pr.player_id and tp.kind = 'player'
    left join ts tc on tc.match_id = pr.match_id and tc.target_id = pr.player_id and tc.kind = 'coach'
    left join rp on rp.match_id = pr.match_id and rp.player_id = pr.player_id
    left join sp on sp.match_id = pr.match_id and sp.player_id = pr.player_id
$$;
revoke execute on function public.mission_feature_rows(uuid[], uuid[]) from public, anon, authenticated;

-- Contexto de rasgos en jsonb (lo que recibe mission_pick_v2): jugadores activos con cuenta.
create function public.mission_v2_ctx() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('m', r.match_id, 'p', r.player_id, 'd', r.played_on, 'k', r.kickoff,
                                               'rc', r.rclass, 'f', r.f)), '[]')
    from public.mission_feature_rows(array(select p.id from public.players p
                                            where p.active and not p.pending and p.user_id is not null and p.profile_completed)) r
$$;
revoke execute on function public.mission_v2_ctx() from public, anon, authenticated;

-- Rival (cálculo puro, sin guardar): última clasificación anterior al inicio y no más vieja que standings_max_age_days.
create function public.mission_rival_calc(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v2 jsonb := public.mission_params()->'v2';
  v_kick timestamptz;
  v_opp text;
  v_sid uuid;
  v_rows jsonb;
  v_n int; v_minpj int; v_r int; v_rn int; v_o int;
  v_rel boolean;
  v_k int := 0;
  q numeric;
begin
  select coalesce(m.voting_opens_at - interval '1 hour', m.played_on + coalesce(m.kickoff, time '00:00')), m.opponent
    into v_kick, v_opp from public.matches m where m.id = p_match;
  if not found then return null; end if;
  select s.id, s.rows into v_sid, v_rows from public.league_standings s
   where s.fetched_at < v_kick
     and s.fetched_at >= v_kick - make_interval(days => (v2->>'standings_max_age_days')::int)
   order by s.fetched_at desc limit 1;
  if v_sid is not null then
    select count(*), min((e->>'pj')::int),
           max((e->>'pos')::int) filter (where upper(btrim(e->>'name')) = upper(btrim(v_opp)) and not (e->>'isUs')::boolean),
           count(*) filter (where upper(btrim(e->>'name')) = upper(btrim(v_opp)) and not (e->>'isUs')::boolean),
           max((e->>'pos')::int) filter (where (e->>'isUs')::boolean)
      into v_n, v_minpj, v_r, v_rn, v_o from jsonb_array_elements(v_rows) e;
  end if;
  v_rel := coalesce(v_rn = 1 and v_o is not null and v_minpj >= (v2->>'rival_min_pj')::int and v_n >= 2, false);
  if v_rel then
    q := (v_r - 0.5) / v_n;
    v_k := case when q < 0.2 then 2 when q < 0.4 then 1 when q < 0.6 then 0 when q < 0.8 then -1 else -2 end;
  end if;
  return jsonb_build_object('standings_id', v_sid, 'k', v_k, 'reliable', v_rel,
                            'rival_pos', case when v_rn = 1 then v_r end, 'own_pos', v_o, 'n', v_n);
end $$;
revoke execute on function public.mission_rival_calc(uuid) from public, anon, authenticated;

-- Rival congelado: la primera vez se guarda en mission_match_context y después siempre devuelve lo guardado.
create function public.mission_rival_ctx(p_match uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v jsonb;
begin
  if not exists (select 1 from public.mission_match_context c where c.match_id = p_match) then
    v := public.mission_rival_calc(p_match);
    if v is null then return null; end if;
    insert into public.mission_match_context (match_id, standings_id, n, rival_pos, own_pos, k, reliable)
    values (p_match, (v->>'standings_id')::uuid, (v->>'n')::smallint, (v->>'rival_pos')::smallint,
            (v->>'own_pos')::smallint, (v->>'k')::smallint, (v->>'reliable')::boolean)
    on conflict (match_id) do nothing;
  end if;
  select jsonb_build_object('k', c.k, 'reliable', c.reliable, 'rival_pos', c.rival_pos, 'own_pos', c.own_pos, 'n', c.n)
    into v from public.mission_match_context c where c.match_id = p_match;
  return v;
end $$;
revoke execute on function public.mission_rival_ctx(uuid) from public, anon, authenticated;

-- Ajuste por rival en odds: p_c = odds(clamp(p))·odds_base^(k·sens).
create function public.mission_rival_adjust(p numeric, p_k int, p_sens numeric) returns numeric
language sql immutable set search_path = '' as $$
  select o.odds / (1 + o.odds)
    from (select least(greatest(p, (v2->'p_clamp'->>0)::numeric), (v2->'p_clamp'->>1)::numeric) cp, v2
            from (select public.mission_params()->'v2' v2) x) c
    cross join lateral (select c.cp / (1 - c.cp) * power((c.v2->>'odds_base')::numeric, p_k * p_sens) odds) o
$$;
revoke execute on function public.mission_rival_adjust(numeric, int, numeric) from public, anon, authenticated;

-- Pesos de nivel (facil, media, dificil, legendaria) de la tasa adaptativa: últimas adapt_window fijadas
-- (cumplida/fallida, anuladas fuera) con settled_at anterior al inicio; con menos de adapt_min, base.
create function public.mission_band(p_player uuid, p_match uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  with v2 as (select public.mission_params()->'v2' v),
  z as (
    select count(*) n, count(*) filter (where a.settled_status = 'completed') c
      from (select a.settled_status from public.mission_assignments a
             where a.player_id = p_player and a.match_id <> p_match and a.settled_status in ('completed', 'failed')
               and a.settled_at < (select coalesce(m.voting_opens_at - interval '1 hour', m.played_on + coalesce(m.kickoff, time '00:00'))
                                     from public.matches m where m.id = p_match)
             order by a.settled_at desc limit (select (v->>'adapt_window')::int from v2)) a
  )
  select coalesce((select b->1 from jsonb_array_elements(v2.v->'bands') b
                    where z.n >= (v2.v->>'adapt_min')::int and (b->>0)::numeric <= z.c::numeric / z.n
                    order by (b->>0)::numeric desc limit 1), v2.v->'base')
    from v2, z
$$;
revoke execute on function public.mission_band(uuid, uuid) from public, anon, authenticated;

-- Pesos renormalizados (en %) solo entre los niveles presentes.
create function public.mission_level_weights(p_band jsonb, p_present text[]) returns jsonb
language sql immutable set search_path = '' as $$
  select coalesce(jsonb_object_agg(t.lvl, round(100 * t.w / t.tot, 2)), '{}')
    from (select l.lvl, l.w, sum(l.w) over () tot
            from (select (array['facil', 'media', 'dificil', 'legendaria'])[i] lvl, (p_band->>(i - 1))::numeric w
                    from generate_series(1, 4) i) l
           where l.lvl = any (p_present) and l.w > 0) t
$$;
revoke execute on function public.mission_level_weights(jsonb, text[]) from public, anon, authenticated;

-- Sorteo v2 (§8.3). p_ctx = array de filas de rasgos (mission_v2_ctx); p_rival = {k, reliable}.
create function public.mission_pick_v2(p_match uuid, p_player uuid, p_role text, p_ctx jsonb, p_rival jsonb)
returns table (mission_key text, difficulty text, params jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  prm jsonb := public.mission_params();
  v2 jsonb := prm->'v2';
  v_day date;
  v_kick timestamptz;
  v_rc text := 'field';
  v_trole text := 'player';
  v_k int := case when coalesce((p_rival->>'reliable')::boolean, false) then coalesce((p_rival->>'k')::int, 0) else 0 end;
  v_band jsonb;
  v_n int; v_c int;
  v_last text[]; v_lastfam text; v_all text[];
  v_cand jsonb; v_pool jsonb;
  v_relax int; v_w int;
  v_lvl text; v_fam text; v_key text;
  v_row jsonb;
begin
  select m.played_on, coalesce(m.voting_opens_at - interval '1 hour', m.played_on + coalesce(m.kickoff, time '00:00'))
    into v_day, v_kick from public.matches m where m.id = p_match;
  if not found then return; end if;
  if p_role = 'coach' then
    v_rc := 'coach'; v_trole := 'coach';
  elsif (select count(*) filter (where x.rc = 'gk') >= 2
           from (select r->>'rc' rc from jsonb_array_elements(coalesce(p_ctx, '[]')) r
                  where r->>'p' = p_player::text and r->>'rc' in ('gk', 'field') and (r->>'d')::date < v_day
                  order by r->>'d' desc, r->>'k' desc nulls last, r->>'m' desc limit 3) x)
        and coalesce((select coalesce(m.voting_opens_at, m.played_on + time '01:00') - interval '25 hours' >= s.gk_since
                        from public.matches m cross join private.mission_seed s where m.id = p_match), false)
        and public.mission_hash(p_match, p_player, 'g') < (prm->>'gk_share')::numeric then
    v_rc := 'gk'; v_trole := 'goalkeeper'; -- regla de portero de 0106
  end if;

  v_band := public.mission_band(p_player, p_match);

  -- Participaciones válidas previas (no anuladas), más recientes primero; v1 usa su clave como semántica.
  select coalesce(array_agg(z.sk order by z.rn), '{}'), (array_agg(z.fam order by z.rn))[1] into v_last, v_lastfam
    from (select coalesce(a.params->>'_sk', a.mission_key) sk, a.params->>'_fam' fam,
                 row_number() over (order by m.played_on desc, m.kickoff desc nulls last, m.id desc) rn
            from public.mission_assignments a join public.matches m on m.id = a.match_id
           where a.player_id = p_player and a.match_id <> p_match and m.played_on < v_day
             and a.settled_status is distinct from 'void') z
   where z.rn <= 10;
  select coalesce(array_agg(distinct coalesce(a.params->>'_sk', a.mission_key)), '{}') into v_all
    from public.mission_assignments a join public.matches m on m.id = a.match_id
   where a.player_id = p_player and a.match_id <> p_match and m.played_on < v_day;

  -- Candidatos estimados en una sola consulta de conjunto.
  with rws as (
    select r->>'p' p, (r->>'d')::date d, r->>'k' k, r->>'m' m, r->'f' f
      from jsonb_array_elements(coalesce(p_ctx, '[]')) r
     where r->>'rc' = v_rc and (r->>'d')::date < v_day
  ), rk as (select rws.*, row_number() over (partition by rws.p order by rws.d desc, rws.k desc nulls last, rws.m desc) rn from rws
  ), own as materialized (
    select rk.rn, rk.f from rk where rk.p = p_player::text and rk.rn <= (v2->>'n_recent')::int + (v2->>'n_prev')::int
  ), oth as materialized (
    select rk.p, rk.f from rk where rk.p <> p_player::text and rk.rn <= (v2->>'role_window')::int
  ), tp as (select t.* from public.mission_templates() t where t.role = v_trole
  ), bk as (
    select t.key, coalesce(t.cond->>'badge_le', t.cond->>'badge_ge') bkey, t.cond ? 'badge_le' neg,
           h.h, h.hn, h.app
      from tp t
      cross join lateral (
        select avg(coalesce((o.f->'b'->>coalesce(t.cond->>'badge_le', t.cond->>'badge_ge'))::numeric, 0) / (o.f->>'n')::numeric)
                 filter (where (o.f->>'n')::int >= (v2->>'badge_min_n')::int) h,
               count(*) filter (where (o.f->>'n')::int >= (v2->>'badge_min_n')::int) hn,
               count(*) filter (where coalesce((o.f->'b'->>coalesce(t.cond->>'badge_le', t.cond->>'badge_ge'))::int, 0) > 0) app
          from own o where o.rn <= (v2->>'n_recent')::int) h
     where t.cond ? 'badge_le' or t.cond ? 'badge_ge'
  ), cand as (
    select t.key, t.family, t.semantic, t.sens, t.cond, g.value prm, null::numeric h, null::bigint hn, 0::bigint app
      from tp t cross join jsonb_array_elements(t.grid) g
     where not (t.cond ? 'badge_le' or t.cond ? 'badge_ge')
    union all
    select t.key, t.family, t.semantic, t.sens, t.cond, g.value || jsonb_build_object('bp', z.bp), bk.h, bk.hn, bk.app
      from tp t join bk on bk.key = t.key cross join jsonb_array_elements(t.grid) g
      cross join lateral (
        -- Negativas: solo con presencia habitual (>= defect_min de las recientes); umbral nunca por encima del habitual.
        select distinct (floor(bk.h * (1 - r) * 10000 / (v2->>'badge_step_bp')::int) * (v2->>'badge_step_bp')::int)::int bp
          from unnest(array[0, 0.2, 0.35, 0.5]::numeric[]) r
         where bk.neg and bk.app >= (v2->>'defect_min')::int and bk.h > 0
        union
        select 0 where bk.neg and bk.app >= (v2->>'defect_min')::int and bk.h > 0
        union
        select distinct least(10000, ceil((bk.h + r) * 10000 / (v2->>'badge_step_bp')::int) * (v2->>'badge_step_bp')::int)::int
          from unnest(array[0.05, 0.10, 0.20]::numeric[]) r
         where not bk.neg and bk.hn > 0) z
  ), est as (
    select c.*, o.p_rec, o.n_rec, o.p_prev, o.n_prev, ro.p_rol, ro.obs, ro.np
      from cand c
      cross join lateral (
        select avg(q.ok::int) filter (where q.rn <= (v2->>'n_recent')::int) p_rec,
               count(q.ok) filter (where q.rn <= (v2->>'n_recent')::int) n_rec,
               avg(q.ok::int) filter (where q.rn > (v2->>'n_recent')::int) p_prev,
               count(q.ok) filter (where q.rn > (v2->>'n_recent')::int) n_prev
          from (select o.rn, public.mission_check(c.cond, c.prm, o.f) ok from own o) q) o
      cross join lateral (
        select avg(q.ok::int) p_rol, count(q.ok) obs, count(distinct q.p) filter (where q.ok is not null) np
          from (select o.p, public.mission_check(c.cond, c.prm, o.f) ok from oth o) q) ro
  ), ps as (
    select e.*, e.n_rec + e.n_prev n,
           case when e.n_rec > 0 and e.n_prev > 0
                  then (v2->>'w_recent')::numeric * e.p_rec + (1 - (v2->>'w_recent')::numeric) * e.p_prev
                else coalesce(e.p_rec, e.p_prev) end p_ind,
           e.obs >= (v2->>'role_min_obs')::int and e.np >= (v2->>'role_min_players')::int rol_ok
      from est e
  ), sv as (
    select ps.*,
           case when ps.rol_ok and ps.n > 0
                  then (ps.n * ps.p_ind + (v2->>'pseudo')::numeric * ps.p_rol) / (ps.n + (v2->>'pseudo')::numeric)
                when ps.rol_ok then ps.p_rol
                when ps.n >= (v2->>'min_ind')::int then ps.p_ind end p_s,
           case when ps.rol_ok and ps.n > 0 then 'mixta' when ps.rol_ok then 'rol'
                when ps.n >= (v2->>'min_ind')::int then 'baja' end conf
      from ps
  ), pc as (
    select sv.*, public.mission_rival_adjust(sv.p_s, v_k, sv.sens) p from sv where sv.p_s is not null
  ), cl as (
    select pc.*, (select l.key from jsonb_each(v2->'bounds') l
                   where pc.p >= (l.value->>0)::numeric
                     and (pc.p < (l.value->>1)::numeric or (l.key = 'facil' and pc.p <= (l.value->>1)::numeric))) lvl
      from pc
  )
  select coalesce(jsonb_agg(jsonb_build_object('key', cl.key, 'fam', cl.family, 'sk', cl.semantic, 'prm', cl.prm,
                    'p', cl.p, 'conf', cl.conf, 'lvl', cl.lvl, 'app', cl.app,
                    'h', case when cl.hn >= (v2->>'habitual_min')::int then (round(cl.h * 20) * 5)::int end)), '[]')
    into v_cand
    from cl
   where cl.lvl is not null and not (cl.prm ? 'bp' and (cl.prm->>'bp')::int = 0 and cl.lvl <> 'legendaria');

  -- Variedad con relajación progresiva (traza en _relax).
  for i in 0..4 loop
    v_relax := i; -- la variable del for no sobrevive al bucle
    v_w := case v_relax when 0 then (v2->>'sem_window')::int when 1 then (v2->>'sem_window')::int when 2 then 3
                         when 3 then 1 else 0 end;
    select coalesce(jsonb_agg(c), '[]') into v_pool from jsonb_array_elements(v_cand) c
     where not (c->>'sk' = any (v_last[1:v_w]))
       and (v_relax > 0 or v_lastfam is null or c->>'fam' is distinct from v_lastfam);
    exit when jsonb_array_length(v_pool) > 0;
  end loop;

  if jsonb_array_length(v_pool) = 0 then
    -- Incorporación: catálogo provisional fácil, sin historial suficiente.
    return query
    select t.key, 'facil'::text,
           (case when t.key = 'nota_min' then '{"t":5}'::jsonb else '{}'::jsonb end)
           || jsonb_build_object('_v', 2, '_conf', 'catalogo', '_why', 'incorporacion', '_k', v_k, '_relax', 0,
                                 '_sk', t.semantic, '_fam', t.family)
      from public.mission_templates() t
     where t.key = any (case when p_role = 'coach' then array['dt_no_perder'] else array['no_nvp', 'sin_tarjetas', 'nota_min'] end)
     order by t.key
     offset floor(public.mission_hash(p_match, p_player, 'T2')
                  * case when p_role = 'coach' then 1 else 3 end)::int limit 1;
    return;
  end if;

  -- Nivel: pesos adaptativos de los niveles representados, renormalizados.
  select z.lvl into v_lvl from (
    select l.lvl, sum(l.w) over (order by l.i) cum, sum(l.w) over () tot
      from (select i, (array['facil', 'media', 'dificil', 'legendaria'])[i] lvl,
                   (public.mission_level_weights(v_band, array(select distinct c->>'lvl' from jsonb_array_elements(v_pool) c))
                      ->>(array['facil', 'media', 'dificil', 'legendaria'])[i])::numeric w
              from generate_series(1, 4) i) l
     where l.w > 0) z
   where z.cum > public.mission_hash(p_match, p_player, 'L2') * z.tot order by z.cum limit 1;
  if v_lvl is null then
    select c->>'lvl' into v_lvl from jsonb_array_elements(v_pool) c order by c->>'lvl' limit 1;
  end if;

  -- Familia ponderada según el rival.
  select z.fam into v_fam from (
    select f.fam, sum(f.w) over (order by f.fam) cum, sum(f.w) over () tot
      from (select distinct c->>'fam' fam,
                   coalesce((v2->'fam_w'->(case when v_k > 0 then 'hard' when v_k < 0 then 'easy' end)->>(c->>'fam'))::numeric, 1) w
              from jsonb_array_elements(v_pool) c where c->>'lvl' = v_lvl) f) z
   where z.cum > public.mission_hash(p_match, p_player, 'F2') * z.tot order by z.cum limit 1;

  -- Plantilla ponderada por novedad x defecto.
  select z.key into v_key from (
    select t.key, sum(t.w) over (order by t.key) cum, sum(t.w) over () tot
      from (select c->>'key' key,
                   max(case when c->>'sk' = any (v_last[1:(v2->>'sem_window')::int]) then (v2->'novelty'->>'relax')::numeric
                            when not (c->>'sk' = any (v_all)) then (v2->'novelty'->>'never')::numeric
                            when not (c->>'sk' = any (v_last)) then (v2->'novelty'->>'old')::numeric
                            else (v2->'novelty'->>'mid')::numeric end
                       * case when c->>'sk' like 'corrige:%' and (c->>'app')::int >= (v2->>'defect_min')::int
                              then (v2->>'defect_mult')::numeric else 1 end) w
              from jsonb_array_elements(v_pool) c where c->>'lvl' = v_lvl and c->>'fam' = v_fam group by 1) t) z
   where z.cum > public.mission_hash(p_match, p_player, 'T2') * z.tot order by z.cum limit 1;

  -- Umbral: el de probabilidad más cercana al centro del nivel.
  select c into v_row from jsonb_array_elements(v_pool) c
   where c->>'lvl' = v_lvl and c->>'key' = v_key
   order by abs((c->>'p')::numeric - ((v2->'bounds'->v_lvl->>0)::numeric + (v2->'bounds'->v_lvl->>1)::numeric) / 2), c->>'prm'
   limit 1;

  return query select v_key, v_lvl,
    (v_row->'prm') || jsonb_strip_nulls(jsonb_build_object('_v', 2, '_p', round((v_row->>'p')::numeric, 4),
      '_conf', v_row->>'conf', '_k', v_k, '_relax', v_relax, '_why', 'normal', '_sk', v_row->>'sk', '_fam', v_fam,
      '_h', v_row->'h'));
end $$;
revoke execute on function public.mission_pick_v2(uuid, uuid, text, jsonb, jsonb) from public, anon, authenticated;

-- Despachadores con la firma de siempre (el rename conserva grants/revokes de v1).
alter function public.mission_pick(uuid, uuid, text, jsonb) rename to mission_pick_v1;
create function public.mission_pick(p_match uuid, p_player uuid, p_role text, p_ctx jsonb default null)
returns table (mission_key text, difficulty text, params jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.mission_v2(p_match) then
    return query select * from public.mission_pick_v2(p_match, p_player, p_role,
      coalesce(p_ctx->'_v2', public.mission_v2_ctx()),
      coalesce(p_ctx->'_rv'->(p_match::text),
               (select jsonb_build_object('k', c.k, 'reliable', c.reliable) from public.mission_match_context c
                 where c.match_id = p_match),
               public.mission_rival_calc(p_match)));
  else
    return query select * from public.mission_pick_v1(p_match, p_player, p_role, p_ctx);
  end if;
end $$;
revoke execute on function public.mission_pick(uuid, uuid, text, jsonb) from public, anon, authenticated;

alter function public.mission_results_calc(uuid) rename to mission_results_calc_v1;
create function public.mission_results_calc(p_match uuid default null)
returns table (assignment_id uuid, match_id uuid, player_id uuid, role text, mission_key text, difficulty text,
               params jsonb, reward numeric, xp int, revealed boolean, state text)
language sql stable security definer set search_path = '' as $$
  select r.* from public.mission_results_calc_v1(p_match) r where not (r.params ? '_v')
  union all
  (with mm as materialized (
    select m.id, m.cancelled, m.coach_player_id,
           m.finished and not m.cancelled and public.results_visible(m.id) vis,
           now() >= m.voting_closes_at + public.challenge_report_grace() due
      from public.matches m
     where (p_match is null or m.id = p_match)
       and exists (select 1 from public.mission_assignments ma where ma.match_id = m.id and ma.settled_status is null
                     and ma.params ? '_v')
       and coalesce(m.voting_opens_at, m.played_on + time '01:00') - interval '25 hours' >= (select public.mission_since())
  ), a as materialized (
    select ma.id, ma.match_id, ma.player_id, ma.role, ma.mission_key, ma.difficulty, ma.params, ma.reward, ma.xp,
           mm.cancelled, mm.coach_player_id, mm.vis, mm.due, t.cond, t.role = 'goalkeeper' gkm
      from public.mission_assignments ma
      join mm on mm.id = ma.match_id
      left join public.mission_templates() t on t.key = ma.mission_key
     where ma.settled_status is null and ma.params ? '_v'
  ), fr as materialized (
    select * from public.mission_feature_rows(array(select distinct a.player_id from a where a.vis),
                                              array(select distinct a.match_id from a where a.vis))
  )
  select a.id, a.match_id, a.player_id, a.role, a.mission_key, a.difficulty, a.params, a.reward, a.xp, a.vis,
         case
           when a.cancelled then 'void'
           when not a.vis then 'pending'
           when a.role = 'player' and not coalesce(fp.f ? 's', false) then 'void' -- no jugó o sin nota
           when a.gkm and fp.rclass is distinct from 'gk' then 'void' -- ese día no fue portero
           when a.role = 'coach' and (a.coach_player_id is distinct from a.player_id
                                      or not coalesce((fc.f->>'ck')::boolean, false)) then 'void'
           when e.ok is null and a.due is not true then 'pending'
           -- Como v1: «no hacer» sin informe pasado el plazo, fallida; «hacer» sin informe, anulada.
           when e.ok is null and a.role = 'player' and a.cond ?| array['cards_eq0', 'no_pen_og']
                and not coalesce((fp.f->>'rep')::boolean, false) then 'failed'
           when e.ok is null then 'void'
           when e.ok then 'completed'
           else 'failed' end
    from a
    left join fr fp on fp.match_id = a.match_id and fp.player_id = a.player_id and fp.rclass in ('field', 'gk')
    left join fr fc on fc.match_id = a.match_id and fc.player_id = a.player_id and fc.rclass = 'coach'
    cross join lateral (select case when a.vis then public.mission_check(a.cond, a.params,
                                     case when a.role = 'coach' then fc.f else fp.f end) end ok) e)
$$;
revoke execute on function public.mission_results_calc(uuid) from public, anon, authenticated;

-- 0115: placeholders v2 ({g},{a},{x},{d},{pct},{ej10},{ej10c}); {t} igual que 0095. Las claves '_' nunca se usan.
create or replace function public.mission_goal(p_goal text, p_params jsonb) returns text
language sql immutable set search_path = '' as $$
  select replace(replace(replace(replace(replace(replace(replace(replace(p_goal,
           '{t}', coalesce(n.f->>'t', '{t}')), '{g}', coalesce(n.f->>'g', '{g}')), '{a}', coalesce(n.f->>'a', '{a}')),
           '{x}', coalesce(n.f->>'x', '{x}')), '{d}', coalesce(n.f->>'d', '{d}')), '{pct}', coalesce(n.f->>'pct', '{pct}')),
           '{ej10c}', coalesce(n.f->>'ej10c', '{ej10c}')), '{ej10}', coalesce(n.f->>'ej10', '{ej10}'))
    from (select coalesce(jsonb_object_agg(k, replace(trim_scale(round(v, 2))::text, '.', ',')), '{}'::jsonb) f
            from (select e.key k, (e.value#>>'{}')::numeric v from jsonb_each(coalesce(p_params, '{}'::jsonb)) e
                   where e.key in ('t', 'g', 'a', 'x', 'd') and jsonb_typeof(e.value) = 'number'
                  union all
                  select x.k, x.v from jsonb_each(coalesce(p_params, '{}'::jsonb)) e
                   cross join lateral (values ('pct', (e.value#>>'{}')::numeric / 100),
                                              ('ej10', floor((e.value#>>'{}')::numeric / 1000)),
                                              ('ej10c', ceil((e.value#>>'{}')::numeric / 1000))) x(k, v)
                   where e.key = 'bp' and jsonb_typeof(e.value) = 'number') q) n
$$;
revoke execute on function public.mission_goal(text, jsonb) from public, anon, authenticated;

-- 0115: nombre/objetivo de mission_templates() para filas v2.
create or replace function public.mission_json(p_key text, p_difficulty text, p_params jsonb, p_reward numeric, p_xp int,
                                               p_role text, p_state text) returns jsonb
language sql immutable set search_path = '' as $$
  select jsonb_build_object('key', p_key, 'name', coalesce(t.name, c.name, p_key),
           'goal', public.mission_goal(coalesce(t.goal, c.goal, ''), p_params), 'difficulty', p_difficulty,
           'reward', p_reward, 'xp', p_xp, 'role', p_role, 'state', p_state)
    from (select 1) o
    left join public.mission_catalog() c on c.key = p_key and not coalesce(p_params ? '_v', false)
    left join public.mission_templates() t on t.key = p_key and coalesce(p_params ? '_v', false)
$$;
revoke execute on function public.mission_json(text, text, jsonb, numeric, int, text, text) from public, anon, authenticated;

-- 0115: congela el rival antes de asignar (v2) y añade rival y habitual (solo dueño) a la salida.
create or replace function public.my_mission(p_match uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches%rowtype;
  v_a public.mission_assignments%rowtype;
  v_role text;
  v_kick timestamptz;
  v_out jsonb;
  prm jsonb := public.mission_params();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not public.mission_match_ok(p_match) then return null; end if;
  select * into v_a from public.mission_assignments where match_id = p_match and player_id = v_me;
  if not found then
    select * into v_m from public.matches where id = p_match and published;
    if not found or v_m.cancelled or v_m.finished or v_m.voting_opens_at is null then return null; end if;
    v_kick := v_m.voting_opens_at - interval '1 hour';
    if now() < v_kick - make_interval(hours => (prm->>'window_hours')::int) or now() >= v_kick then return null; end if;
    if public.mission_role(p_match, v_me) is null then return null; end if;
    -- Serializa con el resto de operaciones del partido y revalida tras el bloqueo.
    select * into v_m from public.matches where id = p_match for update;
    if v_m.cancelled or v_m.finished or now() >= v_m.voting_opens_at - interval '1 hour' then return null; end if;
    v_role := public.mission_role(p_match, v_me);
    if v_role is null then return null; end if;
    if public.mission_v2(p_match) then perform public.mission_rival_ctx(p_match); end if; -- 0115
    insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp)
    select p_match, v_me, v_role, k.mission_key, k.difficulty, k.params,
           (prm->'reward'->>k.difficulty)::numeric, (prm->'xp'->>k.difficulty)::int
      from public.mission_pick(p_match, v_me, v_role) k
    on conflict do nothing;
    select * into v_a from public.mission_assignments where match_id = p_match and player_id = v_me;
    if not found then return null; end if;
  end if;
  v_out := public.mission_json(v_a.mission_key, v_a.difficulty, v_a.params, v_a.reward, v_a.xp, v_a.role,
    coalesce((select r.state from public.mission_results(p_match) r where r.player_id = v_me and r.revealed), 'pending'));
  if v_a.params ? '_v' then
    v_out := v_out || jsonb_build_object(
      'rival', (select jsonb_build_object('pos', c.rival_pos, 'reliable', c.reliable,
                         'level', case when c.reliable then case c.k when 2 then 'muy_dificil' when 1 then 'dificil'
                                    when 0 then 'igualado' when -1 then 'asequible' else 'muy_asequible' end end)
                  from public.mission_match_context c where c.match_id = p_match),
      'habitual', v_a.params->'_h'); -- % redondeado a 5, solo con >= habitual_min partidos y solo al dueño
  end if;
  return v_out;
end $$;

-- 0115: igual que 0095; si hay partidos v2 añade las filas de rasgos (_v2) y el rival congelado por partido (_rv).
create or replace function public.mission_materialize(p_match uuid default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  prm jsonb := public.mission_params();
  v_ms uuid[];
  v_ctx jsonb;
  v_rv jsonb := '{}';
  v_id uuid;
begin
  select coalesce(array_agg(m.id order by m.played_on, m.kickoff nulls last, m.id), '{}') into v_ms
    from public.matches m
   where m.published and m.finished and not m.cancelled and (p_match is null or m.id = p_match)
     and public.mission_match_ok(m.id)
     and exists (select 1 from public.players p
                   left join public.attendance a on a.match_id = m.id and a.player_id = p.id
                  where p.active and not p.pending and p.user_id is not null and p.profile_completed
                    and (a.role = 'played' or p.id = m.coach_player_id)
                    and not exists (select 1 from public.mission_assignments ma where ma.match_id = m.id and ma.player_id = p.id))
     and public.results_visible(m.id);
  if cardinality(v_ms) = 0 then return; end if;
  perform pg_advisory_xact_lock(hashtext('mission_materialize'));
  v_ctx := public.mission_ctx(array(select p.id from public.players p
                                     where p.active and not p.pending and p.user_id is not null and p.profile_completed))
           || jsonb_build_object('_mm', public.mission_match_ctx(v_ms));
  foreach v_id in array v_ms loop
    if public.mission_v2(v_id) then
      v_rv := v_rv || jsonb_build_object(v_id::text, public.mission_rival_ctx(v_id));
    end if;
  end loop;
  if v_rv <> '{}'::jsonb then
    v_ctx := v_ctx || jsonb_build_object('_v2', public.mission_v2_ctx(), '_rv', v_rv);
  end if;
  foreach v_id in array v_ms loop
    insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp)
    select v_id, c.pid, c.role, k.mission_key, k.difficulty, k.params,
           (prm->'reward'->>k.difficulty)::numeric, (prm->'xp'->>k.difficulty)::int
      from (select p.id pid, case when a.role = 'played' then 'player' else 'coach' end role
              from public.players p
              join public.matches m on m.id = v_id
              left join public.attendance a on a.match_id = v_id and a.player_id = p.id
             where p.active and not p.pending and p.user_id is not null and p.profile_completed
               and (a.role = 'played' or p.id = m.coach_player_id)
               and not exists (select 1 from public.mission_assignments ma where ma.match_id = v_id and ma.player_id = p.id)) c
      cross join lateral public.mission_pick(v_id, c.pid, c.role, v_ctx) k
    on conflict do nothing;
  end loop;
end $$;
revoke execute on function public.mission_materialize(uuid) from public, anon, authenticated;
