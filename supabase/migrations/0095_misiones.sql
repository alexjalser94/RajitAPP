-- 0095 Misiones secretas (Operación RajitAPP), decidido por el dueño.
-- * Una misión por jugador (o DT) y partido en public.mission_assignments (RLS sin políticas ni grants). NO guarda
--   votos ni se relaciona con ratings/ballots: es secreto de PRODUCTO (qué misión tiene cada uno antes del cierre),
--   no de anonimato. Solo la escriben my_mission (desde 24 h antes del inicio hasta el inicio, bloqueando el partido
--   for update e insert ... on conflict do nothing) y match_missions (al desclasificar, solo a quien participó).
-- * Sorteo determinista en servidor: md5(semilla privada || jugador || partido || sal). La semilla vive en
--   private.mission_seed (sin grants, esquema no expuesto), generada al aplicar: nadie sin ella puede inferir la misión.
--   El historial que filtra el catálogo es SIEMPRE anterior a la fecha del partido (una asignación tardía sale igual).
--   Sin reroll: la fila no cambia aunque el jugador cancele y reconfirme.
-- * Cumplimiento DERIVADO (no se guarda): mission_results(p_match) con pending/completed/failed/void desde stat_rows
--   (notas, MVP/Dandy/ÑVP, chapas agregadas con k), badge_rows (0094), match_reports, market_moves_sport (delta deportivo
--   puro, nunca extras), marcador y alineación. Sin results_visible todo es 'pending' (nada sale de ahí antes del cierre).
--   No jugó en su rol o sin fila k → void (no cuenta ni paga). Métrica de informe que falta: pending hasta
--   voting_closes_at + challenge_report_grace() (3 días), después void; nunca se trata como 0.
-- * Recompensas (spec tal cual, dueño): fácil +1 €/10 XP, media +3/30, difícil +5/50, legendaria +10/100; probabilidades
--   30/45/20/5 reponderadas sobre los niveles con misiones elegibles. Importe y XP se copian en la asignación.
--   Fallo = 0 € y 0 XP. market_extras suma 'mission' (ref_id = asignación) solo completed y con results_visible.
-- * Fuera del catálogo: "Favorito de la afición" (necesita % de votos MVP, no se expone) y misiones de portero/espectador
--   (fase posterior). Trofeos de misiones (spec §9) y notificaciones: pendientes.
-- * Límites: las asignaciones de quien no abrió el sobre se materializan al ver los expedientes (match_missions); hasta
--   entonces su recompensa no entra en el mercado. Rol DT = coach_player_id del partido.

create table private.mission_seed (
  id boolean primary key default true check (id),
  seed text not null default encode(extensions.gen_random_bytes(32), 'hex')
);
insert into private.mission_seed default values;
alter table private.mission_seed enable row level security;
revoke all on private.mission_seed from public, anon, authenticated, service_role;

create table public.mission_assignments (
  id uuid not null default gen_random_uuid() unique,
  match_id uuid not null references public.matches on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  role text not null check (role in ('player', 'coach')),
  mission_key text not null,
  difficulty text not null check (difficulty in ('facil', 'media', 'dificil', 'legendaria')),
  params jsonb not null default '{}'::jsonb,
  reward numeric(4,2) not null check (reward >= 0),
  xp int not null check (xp >= 0),
  assigned_at timestamptz not null default now(),
  primary key (match_id, player_id)
);
create index mission_assignments_player on public.mission_assignments (player_id);
alter table public.mission_assignments enable row level security;
revoke all on public.mission_assignments from public, anon, authenticated;

create function public.mission_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"prob":{"facil":0.30,"media":0.45,"dificil":0.20,"legendaria":0.05},
    "reward":{"facil":1,"media":3,"dificil":5,"legendaria":10},"xp":{"facil":10,"media":30,"dificil":50,"legendaria":100},
    "window_hours":24,"no_repeat":5,"special_share":0.5,"min_history":3,"top5_min":8,"top3_min":6,"bottom3_min":6,
    "freq_badge":2,"drought":5,"absent_min":2}'::jsonb
$$;
revoke execute on function public.mission_params() from public, anon, authenticated;

-- Catálogo (jugador y DT). report = necesita el informe del jugador (o de la alineación, en DT). special = personalizada
-- (spec §4), solo elegible con historial previo que la justifique. {t} = umbral fijado al asignar (params.t).
create function public.mission_catalog()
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
    ('pep_edition', 'coach', 'legendaria', 'Pep Guardiola Edition', 'Ganar por 5 o más sin encajar', false, false)
  ) v(key, role, difficulty, name, goal, report, special)
$$;
revoke execute on function public.mission_catalog() from public, anon, authenticated;

create function public.mission_goal(p_goal text, p_params jsonb) returns text
language sql immutable set search_path = '' as $$
  select case when p_params ? 't'
    then replace(p_goal, '{t}', replace(trim_scale(round((p_params->>'t')::numeric, 2))::text, '.', ','))
    else p_goal end
$$;
revoke execute on function public.mission_goal(text, jsonb) from public, anon, authenticated;

-- Número en [0, 1) estable por (partido, jugador, sal) con la semilla privada.
create function public.mission_hash(p_match uuid, p_player uuid, p_salt text) returns numeric
language sql stable security definer set search_path = '' as $$
  select (('x' || substr(md5(s.seed || p_player::text || p_match::text || p_salt), 1, 8))::bit(32)::bigint)::numeric / 4294967296
    from private.mission_seed s
$$;
revoke execute on function public.mission_hash(uuid, uuid, text) from public, anon, authenticated;

-- Rol con el que le corresponde misión: jugador confirmado (played, o inscripción player aprobada sin alineación)
-- o DT (inscripción coach aprobada o coach_player_id). Solo cuentas activas, completas y no pendientes.
create function public.mission_role(p_match uuid, p_player uuid) returns text
language sql stable security definer set search_path = '' as $$
  select case
    when a.role = 'played' then 'player'
    when a.role is null and exists (select 1 from public.match_signups s where s.match_id = p_match and s.player_id = p_player
                                      and s.signup_role = 'player' and s.status in ('approved', 'attended')) then 'player'
    when m.coach_player_id = p_player or exists (select 1 from public.match_signups s where s.match_id = p_match
           and s.player_id = p_player and s.signup_role = 'coach' and s.status in ('approved', 'attended')) then 'coach' end
    from public.matches m
    join public.players p on p.id = p_player and p.active and not p.pending and p.user_id is not null and p.profile_completed
    left join public.attendance a on a.match_id = m.id and a.player_id = p_player
   where m.id = p_match
$$;
revoke execute on function public.mission_role(uuid, uuid) from public, anon, authenticated;

-- Sorteo: filtra el catálogo por rol e historial anterior a la fecha del partido, evita repetir las 5 últimas si hay
-- alternativas, da preferencia (special_share) a las personalizadas y elige nivel por probabilidad reponderada.
create function public.mission_pick(p_match uuid, p_player uuid, p_role text)
returns table (mission_key text, difficulty text, params jsonb)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  prm jsonb := public.mission_params();
  v_day date;
  v_conf int;
  v_recent text[];
  h record;
  rp record;
  v_esc int;
  v_dz int;
  v_res_n int;
  v_res_neg boolean;
  v_absent int;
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
begin
  select m.played_on into v_day from public.matches m where m.id = p_match;
  if v_day is null or p_role is null or p_role not in ('player', 'coach') then return; end if;

  select count(*)::int into v_conf from (
    select a.player_id from public.attendance a where a.match_id = p_match and a.role = 'played'
    union
    select s.player_id from public.match_signups s
     where s.match_id = p_match and s.signup_role = 'player' and s.status in ('approved', 'attended')
       and not exists (select 1 from public.attendance a where a.match_id = p_match and a.player_id = s.player_id)) x;

  select coalesce(array_agg(y.mission_key), '{}') into v_recent from (
    select ma.mission_key from public.mission_assignments ma join public.matches m on m.id = ma.match_id
     where ma.player_id = p_player and m.played_on < v_day
     order by m.played_on desc, m.id desc limit (prm->>'no_repeat')::int) y;

  with sr as (
    select s.match_id, s.avg_score, s.mvp, s.dandy, s.vaya_dia,
           row_number() over (order by s.played_on desc, s.match_id desc) rn
      from public.stat_rows() s
      join public.matches m on m.id = s.match_id and not m.cancelled
      join public.attendance a on a.match_id = s.match_id and a.player_id = s.target_id and a.role = 'played'
     where s.target_id = p_player and s.played_on < v_day)
  select count(*)::int n, max(sr.avg_score) filter (where sr.rn = 1) last_score,
         coalesce(bool_or(sr.vaya_dia) filter (where sr.rn = 1), false) last_vaya,
         avg(sr.avg_score) avg_all, max(sr.avg_score) best, avg(sr.avg_score) filter (where sr.rn <= 3) avg3,
         coalesce(bool_or(sr.mvp), false) ever_mvp, coalesce(bool_or(sr.dandy), false) ever_dandy,
         coalesce(array_agg(sr.match_id) filter (where sr.rn <= 5), '{}') last5
    into h from sr;

  select count(distinct b.match_id) filter (where b.badge_key = 'escopeta')::int,
         count(distinct b.match_id) filter (where b.badge_key = 'dos_zurdos')::int
    into v_esc, v_dz
    from public.badge_rows() b where b.target_id = p_player and b.match_id = any (h.last5);

  select count(r.player_id)::int n_rep, coalesce(sum(r.goals), 0)::int goals, coalesce(sum(r.assists), 0)::int assists
    into rp
    from (select a.match_id from public.attendance a join public.matches m on m.id = a.match_id
           where a.player_id = p_player and a.role = 'played' and m.published and m.finished and not m.cancelled
             and m.played_on < v_day
           order by m.played_on desc, m.id desc limit (prm->>'drought')::int) l
    left join public.match_reports r on r.match_id = l.match_id and r.player_id = p_player;

  select count(*)::int, coalesce(bool_and(z.d < 0), false) into v_res_n, v_res_neg from (
    select sum(s.delta) d from public.market_moves_sport(null) s
      join public.attendance a on a.match_id = s.match_id and a.player_id = s.player_id and a.role = 'played'
     where s.player_id = p_player and s.played_on < v_day
     group by s.match_id, s.played_on order by s.played_on desc, s.match_id desc limit 3) z;

  select count(*)::int into v_absent from public.matches m
   where m.published and m.finished and not m.cancelled and m.played_on < v_day
     and m.played_on > (select max(m2.played_on) from public.attendance a2 join public.matches m2 on m2.id = a2.match_id
                         where a2.player_id = p_player and a2.role = 'played' and m2.finished and not m2.cancelled
                           and m2.played_on < v_day)
     and exists (select 1 from public.attendance x where x.match_id = m.id and x.role = 'played');

  -- Contra la lógica: entre los 3 de menor valor previo de los confirmados (sin empates triviales).
  if p_role = 'player' and v_conf >= (prm->>'bottom3_min')::int then
    with conf as (
      select a.player_id from public.attendance a where a.match_id = p_match and a.role = 'played'
      union
      select s.player_id from public.match_signups s
       where s.match_id = p_match and s.signup_role = 'player' and s.status in ('approved', 'attended')
         and not exists (select 1 from public.attendance a where a.match_id = p_match and a.player_id = s.player_id)
    ), lg as (
      select distinct on (l.player_id) l.player_id, l.value_after from public.market_ledger(null) l
       where l.played_on < v_day order by l.player_id, l.played_on desc, l.jornada desc nulls first, l.match_id desc
    ), v as (select c.player_id, coalesce(lg.value_after, 100) val from conf c left join lg on lg.player_id = c.player_id)
    select coalesce((select count(*) filter (where v.val < mine.val) <= 2 and count(*) filter (where v.val > mine.val) >= v_conf - 3
                       from v), false)
      into v_bottom3
      from v mine where mine.player_id = p_player;
    v_bottom3 := coalesce(v_bottom3, false);
  end if;

  select coalesce(array_agg(c.key order by c.key) filter (where not c.special), '{}'),
         coalesce(array_agg(c.key order by c.key) filter (where c.special), '{}')
    into v_pool, v_spec
    from public.mission_catalog() c
   where c.role = p_role and case c.key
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
revoke execute on function public.mission_pick(uuid, uuid, text) from public, anon, authenticated;

-- Estado derivado de cada asignación. revealed = partido terminado con results_visible (antes, todo 'pending').
create function public.mission_results(p_match uuid default null)
returns table (assignment_id uuid, match_id uuid, player_id uuid, role text, mission_key text, difficulty text,
               params jsonb, reward numeric, xp int, revealed boolean, state text)
language sql stable security definer set search_path = '' as $$
  with a as materialized (
    select ma.id, ma.match_id, ma.player_id, ma.role, ma.mission_key, ma.difficulty, ma.params, ma.reward, ma.xp,
           m.cancelled, m.goals_for gf, m.goals_against ga, m.coach_player_id,
           m.finished and not m.cancelled and public.results_visible(m.id) vis,
           now() >= m.voting_closes_at + public.challenge_report_grace() due,
           c.report, (ma.params->>'t')::numeric t
      from public.mission_assignments ma
      join public.matches m on m.id = ma.match_id
      left join public.mission_catalog() c on c.key = ma.mission_key
     where p_match is null or ma.match_id = p_match
  ), vm as materialized (select distinct a.match_id from a where a.vis
  ), sr as materialized (
    select s.match_id, s.target_id, s.avg_score, s.mvp, s.dandy, s.vaya_dia, s.pos_badges, s.neg_badges,
           rank() over (partition by s.match_id order by s.avg_score desc) rk
      from public.stat_rows() s where s.match_id in (select vm.match_id from vm)
  ), br as materialized (
    select b.match_id, b.target_id, jsonb_object_agg(b.badge_key, b.n) bj
      from public.badge_rows() b where b.match_id in (select vm.match_id from vm) group by 1, 2
  ), rp as materialized (
    select r.match_id, r.player_id, r.goals, r.assists, r.yellow_cards + r.red_card::int cards, r.pen_committed, r.own_goals
      from public.match_reports r where r.match_id in (select vm.match_id from vm)
  ), att as materialized (
    select t.match_id, t.player_id, t.starter from public.attendance t
     where t.role = 'played' and t.match_id in (select vm.match_id from vm)
  ), sp as materialized (
    select s.match_id, s.player_id, sum(s.delta) d from public.market_moves_sport(null) s
     where s.match_id in (select a.match_id from a where a.vis
                            and a.mission_key in ('inversor', 'noche_gloria', 'mendigo_millonario', 'rescate_financiero'))
     group by 1, 2
  ), ck as materialized (
    select t.match_id, t.target_id from public.target_scores(null) t
     where t.kind = 'coach' and t.n_ratings >= public.anon_threshold()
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
    end end ok
      from x
  )
  select a.id, a.match_id, a.player_id, a.role, a.mission_key, a.difficulty, a.params, a.reward, a.xp, a.vis,
         case
           when a.cancelled then 'void'
           when not a.vis then 'pending'
           when a.role = 'player' and not (x.played and x.has_sr) then 'void'
           when a.role = 'coach' and (a.coach_player_id is distinct from a.player_id or not x.has_ck) then 'void'
           when ev.ok is null and a.report and not a.due then 'pending'
           when ev.ok is null then 'void'
           when ev.ok then 'completed'
           else 'failed' end
    from a
    left join x on x.id = a.id
    left join ev on ev.id = a.id
$$;
revoke execute on function public.mission_results(uuid) from public, anon, authenticated;

-- market_extras (misma firma): retos de 0090 sin cambios + misiones cumplidas y desclasificadas.
create or replace function public.market_extras(p_year int)
returns table (player_id uuid, match_id uuid, source text, ref_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select v.pid, r.match_id, 'challenge', r.challenge_id, v.d
    from public.challenge_results(null) r
    join public.matches m on m.id = r.match_id
    cross join lateral (values (r.winner_id, r.stake),
                               (case when r.winner_id = r.sender_id then r.receiver_id else r.sender_id end, -r.stake)) v(pid, d)
   where r.state = 'win' and m.finished and public.results_visible(m.id)
     and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  select r.player_id, r.match_id, 'mission', r.assignment_id, r.reward
    from public.mission_results(null) r
    join public.matches m on m.id = r.match_id
   where r.state = 'completed' and r.revealed and r.reward > 0 and m.finished and not m.cancelled
     and public.results_visible(m.id)
     and (p_year is null or extract(year from m.played_on) = p_year)
$$;
revoke execute on function public.market_extras(int) from public, anon, authenticated;

-- JSON público de una asignación (solo se usa con la propia o ya desclasificada).
create function public.mission_json(p_key text, p_difficulty text, p_params jsonb, p_reward numeric, p_xp int,
                                    p_role text, p_state text) returns jsonb
language sql immutable set search_path = '' as $$
  select jsonb_build_object('key', p_key, 'name', coalesce(c.name, p_key),
           'goal', public.mission_goal(coalesce(c.goal, ''), p_params), 'difficulty', p_difficulty,
           'reward', p_reward, 'xp', p_xp, 'role', p_role, 'state', p_state)
    from (select 1) o left join public.mission_catalog() c on c.key = p_key
$$;
revoke execute on function public.mission_json(text, text, jsonb, numeric, int, text, text) from public, anon, authenticated;

-- Mi misión del partido (solo la propia). Asigna una vez dentro de la ventana; luego siempre devuelve la misma.
create function public.my_mission(p_match uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches%rowtype;
  v_a public.mission_assignments%rowtype;
  v_role text;
  v_kick timestamptz;
  prm jsonb := public.mission_params();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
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
    insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp)
    select p_match, v_me, v_role, k.mission_key, k.difficulty, k.params,
           (prm->'reward'->>k.difficulty)::numeric, (prm->'xp'->>k.difficulty)::int
      from public.mission_pick(p_match, v_me, v_role) k
    on conflict do nothing;
    select * into v_a from public.mission_assignments where match_id = p_match and player_id = v_me;
    if not found then return null; end if;
  end if;
  return public.mission_json(v_a.mission_key, v_a.difficulty, v_a.params, v_a.reward, v_a.xp, v_a.role,
    coalesce((select r.state from public.mission_results(p_match) r where r.player_id = v_me and r.revealed), 'pending'));
end $$;

-- Expedientes desclasificados: solo con el partido terminado y results_visible. Materializa la misión de quien
-- participó (jugó, o fue el DT) y aún no la tenía; nadie más recibe misión.
create function public.match_missions(p_match uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_m public.matches%rowtype;
  prm jsonb := public.mission_params();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_m from public.matches where id = p_match and published;
  if not found or v_m.cancelled or not v_m.finished or not public.results_visible(p_match) then return null; end if;
  insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp)
  select p_match, c.pid, c.role, k.mission_key, k.difficulty, k.params,
         (prm->'reward'->>k.difficulty)::numeric, (prm->'xp'->>k.difficulty)::int
    from (select p.id pid, case when a.role = 'played' then 'player' else 'coach' end role
            from public.players p
            left join public.attendance a on a.match_id = p_match and a.player_id = p.id
           where p.active and not p.pending and p.user_id is not null and p.profile_completed
             and (a.role = 'played' or p.id = v_m.coach_player_id)
             and not exists (select 1 from public.mission_assignments ma where ma.match_id = p_match and ma.player_id = p.id)) c
    cross join lateral public.mission_pick(p_match, c.pid, c.role) k
  on conflict do nothing;
  return (select coalesce(jsonb_agg(public.mission_json(r.mission_key, r.difficulty, r.params, r.reward, r.xp, r.role, r.state)
                                    || jsonb_build_object('player_id', r.player_id, 'display_name', p.display_name)
                                    order by p.display_name, r.player_id), '[]'::jsonb)
            from public.mission_results(p_match) r join public.players p on p.id = r.player_id
           where r.revealed);
end $$;

-- Perfil de agente: solo misiones desclasificadas (también las propias). Anuladas fuera de rachas y porcentajes.
create function public.mission_profile(p_player uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_pid uuid := coalesce(p_player, public.me());
  v_rows jsonb;
  v record;
  v_run int := 0;
  v_best int := 0;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_rows := (select coalesce(jsonb_agg(public.mission_json(r.mission_key, r.difficulty, r.params, r.reward, r.xp, r.role, r.state)
                 || jsonb_build_object('match_id', m.id, 'jornada', m.jornada, 'played_on', m.played_on, 'opponent', m.opponent)
                 order by m.played_on desc, m.jornada desc nulls first, m.id desc), '[]'::jsonb)
               from public.mission_results(null) r join public.matches m on m.id = r.match_id
              where r.player_id = v_pid and r.revealed);
  for v in select x->>'state' st from jsonb_array_elements(v_rows) with ordinality t(x, i)
            where x->>'state' in ('completed', 'failed') order by i desc loop
    v_run := case when v.st = 'completed' then v_run + 1 else 0 end;
    v_best := greatest(v_best, v_run);
  end loop;
  return (
    with r as (select x->>'state' st, x->>'difficulty' df, (x->>'xp')::int xp, (x->>'reward')::numeric rw
                 from jsonb_array_elements(v_rows) x)
    select jsonb_build_object(
      'valid', count(*) filter (where st in ('completed', 'failed')),
      'completed', count(*) filter (where st = 'completed'),
      'xp', coalesce(sum(xp) filter (where st = 'completed'), 0),
      'value', coalesce(sum(rw) filter (where st = 'completed'), 0),
      'streak', v_run, 'best_streak', v_best,
      'by_difficulty', (select jsonb_object_agg(d, jsonb_build_object(
          'completed', (select count(*) from r r2 where r2.df = d and r2.st = 'completed'),
          'valid', (select count(*) from r r2 where r2.df = d and r2.st in ('completed', 'failed'))))
          from unnest(array['facil', 'media', 'dificil', 'legendaria']) d),
      'history', v_rows)
      from r);
end $$;

-- Ranking de XP de la temporada (única, 0078). Desempate: más legendarias, mayor % de éxito; empate compartido.
create function public.mission_ranking()
returns table (pos int, player_id uuid, xp int, completed int, valid int, legendary int, success numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
    with g as (
      select r.player_id, coalesce(sum(r.xp) filter (where r.state = 'completed'), 0)::int xp,
             (count(*) filter (where r.state = 'completed'))::int completed,
             (count(*) filter (where r.state in ('completed', 'failed')))::int valid,
             (count(*) filter (where r.state = 'completed' and r.difficulty = 'legendaria'))::int legendary
        from public.mission_results(null) r
        join public.players p on p.id = r.player_id and p.active and not p.pending
       where r.revealed
       group by r.player_id)
    select (rank() over (order by g.xp desc, g.legendary desc, round(100.0 * g.completed / g.valid) desc))::int,
           g.player_id, g.xp, g.completed, g.valid, g.legendary, round(100.0 * g.completed / g.valid)
      from g where g.valid > 0
     order by 1, g.player_id;
end $$;

revoke execute on function public.my_mission(uuid), public.match_missions(uuid), public.mission_profile(uuid),
  public.mission_ranking() from public, anon;
grant execute on function public.my_mission(uuid), public.match_missions(uuid), public.mission_profile(uuid),
  public.mission_ranking() to authenticated;
