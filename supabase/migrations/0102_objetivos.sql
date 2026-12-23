-- 0102: Objetivos de temporada (OPERACIÓN RAJITAS). Decidido por el dueño:
-- * 4 objetivos automáticos (fácil, media, difícil, legendaria) por jugador y temporada + un compromiso opcional
--   (slot 5) a elegir entre 3 opciones (media, difícil, legendaria) en 7 días. Arrancan YA (2026/27) con corte al
--   aplicar la migración (private.goal_state.since, sin retroactividad, como misiones).
-- * Recompensas 3/5/10/15 €, +10 € con 5/5. Compromiso fallido: -50 % redondeado hacia arriba (F -2, M -3, D -5,
--   L -8); nunca si queda anulado; sin firmar caduca a 0 € (y no cuenta para el +10).
-- * Progreso DERIVADO (no se guarda) solo de datos visibles: form_series/badge_rows (k >= 3, votación cerrada),
--   match_reports, attendance, match_signups (solo absence_reason = 'lesion', agregado), market_moves_sport,
--   market_ledger, challenge_results, mission_results. Nunca ratings/ballots/private.* ni vivo.
-- * Liquidación idempotente (goal_settle) solo con la temporada terminada Y el museo certificado
--   (museum_certifications, 0100); perezosa desde my_goals (y desde press_generate: redefinición aparte). El pago
--   queda en season_goal_settlements colgado del ÚLTIMO partido de la temporada; market_extras (source 'goal')
--   se redefine aparte, igual que las exclusiones de récords/noticias/museo.
-- * Anonimato/privacidad: los 4 automáticos solo los ve su dueño hasta liquidar; el compromiso firmado es público
--   e inmutable; void_reason nunca sale salvo al propio jugador. Tablas con RLS sin políticas ni grants.

set local statement_timeout = 0;  -- db push: la materialización final no debe cortarse

create table private.goal_state (
  id boolean primary key default true check (id),
  since timestamptz not null default now()
);
insert into private.goal_state default values;
alter table private.goal_state enable row level security;
revoke all on private.goal_state from public, anon, authenticated, service_role;

create table public.season_goals (
  season_id smallint not null references public.seasons on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  slot smallint not null check (slot between 1 and 5),
  id uuid not null default gen_random_uuid() unique,
  template_key text,
  difficulty text check (difficulty in ('facil', 'media', 'dificil', 'legendaria')),
  params jsonb not null default '{}'::jsonb,  -- {t, cmp, planned}; slot 5 ofrecido: {options: [{key, difficulty, params, baseline}]}
  baseline jsonb,                             -- {src: prev|early|generic, played, value}
  status text not null check (status in ('active', 'offered', 'signed', 'expired')),
  result text check (result in ('completed', 'failed', 'void')),
  void_reason text check (void_reason in ('no_juega', 'lesion', 'sin_dato', 'admin')),
  reward numeric(5,2),
  value numeric,
  mid_value numeric,
  mid_state text,
  pre_last_value numeric,
  assigned_at timestamptz not null default now(),
  committed_at timestamptz,
  settled_at timestamptz,
  rules_version int not null default 1,
  primary key (season_id, player_id, slot),
  check ((slot = 5) = (status in ('offered', 'signed', 'expired'))),
  check (status not in ('active', 'signed') or (template_key is not null and difficulty is not null))
);
create index season_goals_player on public.season_goals (player_id);
alter table public.season_goals enable row level security;
revoke all on public.season_goals from public, anon, authenticated;

create table public.season_goal_settlements (
  season_id smallint not null references public.seasons on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  id uuid not null default gen_random_uuid() unique,
  match_id uuid not null references public.matches on delete cascade,  -- último partido de la temporada
  total numeric(6,2) not null,
  bonus numeric(5,2) not null default 0,
  completed int not null,
  valid int not null,
  grade text,
  revision int not null default 1,
  settled_at timestamptz not null default now(),
  primary key (season_id, player_id)
);
alter table public.season_goal_settlements enable row level security;
revoke all on public.season_goal_settlements from public, anon, authenticated;

-- Inmutabilidad: un objetivo activo o firmado no cambia de plantilla, umbral ni estado (sin recalibrar).
create function public.season_goals_immutable() returns trigger
language plpgsql set search_path = '' as $$
begin
  if old.status in ('active', 'signed') and (
       new.template_key is distinct from old.template_key or new.difficulty is distinct from old.difficulty
    or new.params is distinct from old.params or new.baseline is distinct from old.baseline
    or new.committed_at is distinct from old.committed_at or new.status is distinct from old.status) then
    raise exception 'El objetivo es inmutable.';
  end if;
  if old.status = 'expired' and new.status <> 'expired' then
    raise exception 'El objetivo es inmutable.';
  end if;
  return new;
end $$;
revoke execute on function public.season_goals_immutable() from public, anon, authenticated;
create trigger season_goals_immutable before update on public.season_goals
  for each row execute function public.season_goals_immutable();

create function public.goal_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"version":1,"reward":{"facil":3,"media":5,"dificil":10,"legendaria":15},"all_five":10,"commit_penalty":0.5,
    "commit_days":7,"mult":{"facil":1.0,"media":1.25,"dificil":1.6,"legendaria":2.2},
    "floor":{"facil":1,"media":2,"dificil":3,"legendaria":5},
    "avg_delta":{"facil":0,"media":0.5,"dificil":1.0,"legendaria":1.5},
    "avg_generic":{"facil":5,"media":6,"dificil":7,"legendaria":8},"avg_cap":9.5,
    "badge_cut":{"media":0.30,"dificil":0.40,"legendaria":0.50},"badge_min_freq":0.10,"badge_min_ratings":15,
    "sport_target":{"media":25,"dificil":50,"legendaria":100},"valor_steps":[100,150,200],
    "valor_gap":{"facil":30,"media":50,"dificil":80},
    "min_history":5,"min_played":3,"planned_default":20,"min_played_pct":0.30,"lesion_void_pct":0.50,"report_min_pct":0.50,
    "on_track":1.0,"danger":0.8,
    "generic_rate":{"goles":0.3,"asistencias":0.3,"ga":0.6,"mvp":0.1,"dandy":0.1,"partidos":0.7,"titular":0.5,
                    "retos":0.2,"misiones":0.4,"misiones_leg":0.1}}'::jsonb
$$;
revoke execute on function public.goal_params() from public, anon, authenticated;

create function public.goal_since() returns timestamptz
language sql stable security definer set search_path = '' as $$
  select s.since from private.goal_state s
$$;
revoke execute on function public.goal_since() from public, anon, authenticated;

-- Mismo cuerpo que mission_hash (semilla privada de 0095), por temporada en vez de partido.
create function public.goal_hash(p_season int, p_player uuid, p_salt text) returns numeric
language sql stable security definer set search_path = '' as $$
  select (('x' || substr(md5(s.seed || p_player::text || 'season' || p_season::text || p_salt), 1, 8))::bit(32)::bigint)::numeric / 4294967296
    from private.mission_seed s
$$;
revoke execute on function public.goal_hash(int, uuid, text) from public, anon, authenticated;

-- Partidos que cuentan: publicados, terminados, no cancelados, con resultados visibles, de la temporada y desde el corte.
create function public.goal_scope(p_season int)
returns table (match_id uuid, ord int, played_on date)
language sql stable security definer set search_path = '' as $$
  select m.id, (row_number() over (order by m.played_on, m.jornada nulls last, m.id))::int, m.played_on
    from public.matches m, public.season_windows() w
   where w.id = p_season and m.published and m.finished and not m.cancelled
     and m.played_on >= w.lo and m.played_on < w.hi
     -- Con hora: un partido del mismo día anterior a la migración no cuenta (sin hora = 00:00, tampoco).
     and (m.played_on + coalesce(m.kickoff, time '00:00')) at time zone 'Europe/Madrid' >= public.goal_since()
     and public.results_visible(m.id)
$$;
revoke execute on function public.goal_scope(int) from public, anon, authenticated;

create function public.goal_last_match(p_season int) returns uuid
language sql stable security definer set search_path = '' as $$
  select s.match_id from public.goal_scope(p_season) s order by s.ord desc limit 1
$$;
revoke execute on function public.goal_last_match(int) from public, anon, authenticated;

-- Catálogo (nombres en lib/goals.ts). kind: count (suma >= t), fixed (suma >= t fijo), avg (media final >= t),
-- zero (suma <= 0, solo si el historial lo tuvo), reduce (frecuencia de chapa <= t), valor (máx. valor >= t),
-- nonneg (suma >= 0). per_match: como mucho 1 por partido (t > P = imposible). report: depende de informes.
create function public.goal_catalog()
returns table (key text, family text, metric text, kind text, diffs text[], commit_only boolean, report boolean, per_match boolean)
language sql immutable security definer set search_path = '' as $$
  select * from (values
    ('goles', 'goles', 'goles', 'count', '{facil,media,dificil,legendaria}'::text[], false, false, false),
    ('asistencias', 'asistencias', 'asistencias', 'count', '{facil,media,dificil,legendaria}', false, false, false),
    ('ga', 'ga', 'ga', 'count', '{media,dificil,legendaria}', false, false, false),
    ('mvp', 'mvp', 'mvp', 'count', '{media,dificil,legendaria}', false, false, true),
    ('dandy', 'dandy', 'dandy', 'count', '{media,dificil,legendaria}', false, false, true),
    ('nota_media', 'nota_media', 'nota_media', 'avg', '{facil,media,dificil,legendaria}', false, false, false),
    ('partidos', 'partidos', 'partidos', 'count', '{facil,media}', false, false, true),
    ('titular', 'titular', 'titular', 'count', '{media,dificil}', true, false, true),
    ('sin_roja', 'sin_roja', 'rojas', 'zero', '{facil,media}', false, true, false),
    ('sin_propia', 'sin_propia', 'propia', 'zero', '{media}', false, true, false),
    ('chapa_dos_zurdos', 'chapa', 'chapa_dos_zurdos', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_escopeta', 'chapa', 'chapa_escopeta', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_desaparecido', 'chapa', 'chapa_desaparecido', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_coladero', 'chapa', 'chapa_coladero', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_fundido', 'chapa', 'chapa_fundido', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_turra', 'chapa', 'chapa_turra', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_mecha_corta', 'chapa', 'chapa_mecha_corta', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_mantequilla', 'chapa', 'chapa_mantequilla', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_inofensivo', 'chapa', 'chapa_inofensivo', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('chapa_vaya_dia_chapa', 'chapa', 'chapa_vaya_dia_chapa', 'reduce', '{media,dificil,legendaria}', false, false, false),
    ('delta_sport', 'mercado', 'delta_sport', 'fixed', '{media,dificil,legendaria}', false, false, false),
    ('sin_quiebra', 'mercado', 'delta_sport', 'nonneg', '{facil}', false, false, false),
    ('valor', 'valor', 'valor', 'valor', '{facil,media,dificil,legendaria}', false, false, false),
    ('retos', 'retos', 'retos', 'count', '{dificil}', false, false, true),
    ('misiones', 'misiones', 'misiones', 'count', '{media,dificil}', false, false, true),
    ('misiones_leg', 'misiones', 'misiones_leg', 'count', '{legendaria}', false, false, true)
  ) v(key, family, metric, kind, diffs, commit_only, report, per_match)
$$;
revoke execute on function public.goal_catalog() from public, anon, authenticated;

-- Métricas de unos jugadores en unos partidos (p_matches EN ORDEN), una fila por corte: cut = c agrega solo los c
-- primeros partidos (goal_settle pide final, mitad y penúltimo en UNA pasada). Siempre: _played, _eligible (partidos
-- desde su alta), _lesion (faltas por lesión), _reports. El resto solo si se piden (p_metrics null = todas): cada
-- fuente cara se evalúa una vez y solo si alguna métrica pedida la necesita (filtro de parámetro = One-Time Filter).
create function public.goal_metrics_at(p_matches uuid[], p_players uuid[], p_metrics text[], p_cuts int[])
returns table (player_id uuid, metric text, cut int, value numeric)
language sql stable security definer set search_path = '' as $$
  with mo as materialized (
    select u.id match_id, u.ord::int ord from unnest(p_matches) with ordinality u(id, ord)
  ), cut as materialized (
    select distinct c from unnest(p_cuts) c
  ), att as materialized (
    select a.player_id, a.match_id, mo.ord, a.starter, r.goals, r.assists, r.red_card, r.own_goals, r.match_id is not null has_rep
      from public.attendance a
      join mo on mo.match_id = a.match_id
      left join public.match_reports r on r.match_id = a.match_id and r.player_id = a.player_id
     where a.role = 'played' and a.player_id = any(p_players)
  ), fs as materialized (
    select f.player_id, f.match_id, mo.ord, f.score, f.n, f.mvp, f.dandy
      from public.form_series() f
      join mo on mo.match_id = f.match_id
     where (p_metrics is null or p_metrics && array['mvp', 'dandy', 'nota_media']
            or exists (select 1 from unnest(p_metrics) x where x like 'chapa\_%'))
       and f.player_id = any(p_players)
  ), br as materialized (
    select b.target_id player_id, fs.ord, b.badge_key, sum(b.n)::numeric n
      from public.badge_rows() b
      join fs on fs.match_id = b.match_id and fs.player_id = b.target_id
     where (p_metrics is null or exists (select 1 from unnest(p_metrics) x where x like 'chapa\_%'))
     group by 1, 2, 3
  ), chap as (
    select substr(c.metric, 7) badge_key, c.metric from public.goal_catalog() c where c.kind = 'reduce'
  ), ev (player_id, metric, ord, x) as materialized (  -- sumas por partido de las fuentes caras (una vez)
    select s.player_id, 'delta_sport', mo.ord, s.delta
      from public.market_moves_sport(null) s join mo on mo.match_id = s.match_id
     where (p_metrics is null or 'delta_sport' = any(p_metrics)) and s.player_id = any(p_players)
    union all
    select r.winner_id, 'retos', mo.ord, 1
      from public.challenge_results(null) r join mo on mo.match_id = r.match_id
     where (p_metrics is null or 'retos' = any(p_metrics)) and r.state = 'win' and r.winner_id = any(p_players)
    union all
    select r.player_id, v.k, mo.ord, 1
      from public.mission_results(null) r join mo on mo.match_id = r.match_id
      cross join lateral (values ('misiones'), ('misiones_leg')) v(k)
     where (p_metrics is null or p_metrics && array['misiones', 'misiones_leg'])
       and r.revealed and r.state = 'completed' and r.player_id = any(p_players)
       and (v.k = 'misiones' or r.difficulty = 'legendaria')
  ), val as materialized (
    select l.player_id, mo.ord, l.value_after
      from public.market_ledger(null) l join mo on mo.match_id = l.match_id
     where (p_metrics is null or 'valor' = any(p_metrics)) and l.player_id = any(p_players)
  ), pm as materialized (  -- por jugador y partido: elegible (desde su alta) y falta por lesión
    select p.id player_id, mo.ord, m.played_on >= pl.created_at::date elig,
           exists (select 1 from public.match_signups s
                    where s.player_id = p.id and s.match_id = mo.match_id and s.absence_reason = 'lesion') les
      from unnest(p_players) p(id) join public.players pl on pl.id = p.id
      cross join mo join public.matches m on m.id = mo.match_id
  )
  select p.id, k.k, cut.c,
         case k.k when '_played' then (select count(*) from att where att.player_id = p.id and att.ord <= cut.c)
                  when '_reports' then (select count(*) from att where att.player_id = p.id and att.ord <= cut.c and att.has_rep)
                  when '_eligible' then (select count(*) from pm where pm.player_id = p.id and pm.ord <= cut.c and pm.elig)
                  else (select count(*) from pm where pm.player_id = p.id and pm.ord <= cut.c and pm.les) end::numeric
    from unnest(p_players) p(id) cross join cut
    cross join (values ('_played'), ('_eligible'), ('_lesion'), ('_reports')) k(k)
  union all
  select att.player_id, v.k, cut.c, sum(v.x)
    from att join cut on att.ord <= cut.c
    cross join lateral (values ('partidos', 1), ('titular', coalesce(att.starter, false)::int),
                               ('goles', coalesce(att.goals, 0)), ('asistencias', coalesce(att.assists, 0)),
                               ('ga', coalesce(att.goals, 0) + coalesce(att.assists, 0)),
                               ('rojas', coalesce(att.red_card::int, 0)), ('propia', coalesce(att.own_goals, 0))) v(k, x)
   where v.k in ('partidos', 'titular') or att.has_rep
   group by 1, 2, 3
  union all
  select fs.player_id, v.k, fs.c, v.x
    from (select fs.player_id, cut.c, count(*) filter (where fs.mvp) mvp, count(*) filter (where fs.dandy) dandy,
                 avg(fs.score) avg_score, sum(fs.n) n
            from fs join cut on fs.ord <= cut.c group by 1, 2) fs
    cross join lateral (values ('mvp', fs.mvp::numeric), ('dandy', fs.dandy::numeric),
                               ('nota_media', round(fs.avg_score, 2)), ('_ratings', fs.n::numeric)) v(k, x)
  union all
  select t.player_id, chap.metric, t.c,
         round(coalesce((select sum(br.n) from br where br.player_id = t.player_id and br.badge_key = chap.badge_key
                           and br.ord <= t.c), 0) / t.n, 4)
    from (select fs.player_id, cut.c, sum(fs.n)::numeric n from fs join cut on fs.ord <= cut.c
           group by 1, 2 having sum(fs.n) > 0) t
    cross join chap
  union all
  select ev.player_id, ev.metric, cut.c, sum(ev.x) from ev join cut on ev.ord <= cut.c group by 1, 2, 3
  union all
  select val.player_id, 'valor', cut.c, max(val.value_after) from val join cut on val.ord <= cut.c group by 1, 3
$$;
revoke execute on function public.goal_metrics_at(uuid[], uuid[], text[], int[]) from public, anon, authenticated;

-- Todos los partidos de p_matches (un solo corte).
create function public.goal_metrics(p_matches uuid[], p_players uuid[], p_metrics text[] default null)
returns table (player_id uuid, metric text, value numeric)
language sql stable security definer set search_path = '' as $$
  select g.player_id, g.metric, g.value
    from public.goal_metrics_at(p_matches, p_players, p_metrics, array[coalesce(cardinality(p_matches), 0)]) g
$$;
revoke execute on function public.goal_metrics(uuid[], uuid[], text[]) from public, anon, authenticated;

-- Crea los objetivos de la temporada (solo la vigente y sin certificar) de quien aún no los tiene y caduca los
-- compromisos sin firmar. Determinista por la semilla privada. Baseline: temporada anterior; en la primera, los
-- partidos de esta anteriores al corte; < min_history jugados = genérico.
create function public.goal_materialize(p_season int) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  prm jsonb := public.goal_params();
  v_since timestamptz := public.goal_since();
  v_w record;
  v_pl uuid[];
  v_base uuid[];
  v_cand jsonb;
  v_pid uuid;
  v_used text[];
  v_diffs text[] := array['facil', 'media', 'dificil', 'legendaria'];
  v_d text;
  v_i int;
  v_n int;
  v_c record;
  v_opts jsonb;
begin
  update public.season_goals g set status = 'expired'
   where g.season_id = p_season and g.slot = 5 and g.status = 'offered'
     and now() >= g.assigned_at + make_interval(days => (prm->>'commit_days')::int);
  if exists (select 1 from public.museum_certifications c where c.season_id = p_season) then return; end if;
  select x.lo, x.hi, x.prev into v_w
    from (select sw.id, sw.lo, sw.hi, lag(sw.id) over (order by sw.starts_on) prev from public.season_windows() sw) x
   where x.id = p_season;
  if not found or current_date < v_w.lo or current_date >= v_w.hi then return; end if;

  select coalesce(array_agg(p.id), '{}') into v_pl from public.players p
   where p.active and not p.pending and p.user_id is not null and p.profile_completed
     and not exists (select 1 from public.season_goals g where g.season_id = p_season and g.player_id = p.id);
  if cardinality(v_pl) = 0 then return; end if;
  perform pg_advisory_xact_lock(hashtext('goals:' || p_season));
  select coalesce(array_agg(p.id), '{}') into v_pl from public.players p
   where p.id = any(v_pl)
     and not exists (select 1 from public.season_goals g where g.season_id = p_season and g.player_id = p.id);
  if cardinality(v_pl) = 0 then return; end if;

  select coalesce(array_agg(m.id), '{}') into v_base
    from public.matches m, public.season_windows() sw
   where sw.id = coalesce(v_w.prev, p_season) and m.published and m.finished and not m.cancelled
     and m.played_on >= sw.lo and m.played_on < sw.hi
     and (v_w.prev is not null or m.played_on < v_since::date)
     and public.results_visible(m.id);

  -- planned (pp): partidos por jugar del calendario. Si el calendario aún está incompleto (menos que la temporada
  -- anterior, o que planned_default en la primera), se usa ese total menos los ya pasados antes del corte/alta;
  -- min_played se exige sobre el calendario REAL (sin partidos por jugar no hay objetivos).
  with fb as (
    select coalesce((select count(*)::int from public.matches m, public.season_windows() sw
                      where sw.id = v_w.prev and not m.cancelled and m.played_on >= sw.lo and m.played_on < sw.hi),
                    (prm->>'planned_default')::int) n
  ), pl as (
    select x.id, greatest(x.pp, fb.n - x.before) pp from fb, (
      select p.id,
             (select count(*) from public.matches m
               where not m.cancelled and m.played_on >= v_w.lo and m.played_on < v_w.hi
                 and m.played_on >= greatest(v_since, p.created_at)::date)::int pp,
             (select count(*) from public.matches m
               where not m.cancelled and m.played_on >= v_w.lo and m.played_on < v_w.hi
                 and m.played_on < greatest(v_since, p.created_at)::date)::int before
        from public.players p where p.id = any(v_pl)) x
     where x.pp >= (prm->>'min_played')::int
  ), b as materialized (
    -- Sin 'valor' (el objetivo de valor usa el valor actual de led): una sola pasada de market_ledger.
    select * from public.goal_metrics(v_base, array(select pl.id from pl),
                                      array(select distinct c.metric from public.goal_catalog() c where c.metric <> 'valor'))
  ), led as materialized (
    -- ponytail: valor actual al materializar (no al corte); la primera prensa tras la migración materializa a todos.
    select distinct on (l.player_id) l.player_id, l.value_after
      from public.market_ledger(null) l
     where l.player_id in (select pl.id from pl)
     order by l.player_id, l.played_on desc, l.jornada desc nulls last, l.match_id desc
  ), v as (
    select pl.id, pl.pp,
           coalesce((select b.value from b where b.player_id = pl.id and b.metric = '_played'), 0) played,
           coalesce((select b.value from b where b.player_id = pl.id and b.metric = '_ratings'), 0) ratings,
           coalesce((select led.value_after from led where led.player_id = pl.id), 100) cur
      from pl
  ), cand as (
    select v.id player_id, v.pp, v.cur, c.key, c.family, c.kind, c.commit_only, c.per_match, d.diff,
           v.played >= (prm->>'min_history')::int hist, bm.value bval, v.ratings, v.played,
           case c.kind
             when 'count' then greatest((prm->'floor'->>d.diff)::numeric,
               ceil(case when v.played >= (prm->>'min_history')::int then coalesce(bm.value, 0) / v.played
                         else (prm->'generic_rate'->>c.key)::numeric end
                    * v.pp * (prm->'mult'->>d.diff)::numeric))
             when 'fixed' then (prm->'sport_target'->>d.diff)::numeric
             when 'avg' then case when v.played >= (prm->>'min_history')::int and bm.value is not null
                                  then least((prm->>'avg_cap')::numeric, round(bm.value + (prm->'avg_delta'->>d.diff)::numeric, 1))
                                  else (prm->'avg_generic'->>d.diff)::numeric end
             when 'zero' then 0
             when 'nonneg' then 0
             when 'reduce' then case when v.ratings >= (prm->>'badge_min_ratings')::numeric
                                      and bm.value >= (prm->>'badge_min_freq')::numeric
                                     then round(bm.value * (1 - (prm->'badge_cut'->>d.diff)::numeric), 4) end
             when 'valor' then (select min(s.x::numeric) from jsonb_array_elements_text(prm->'valor_steps') s(x)
                                 where s.x::numeric > v.cur + 10)
           end t
      from v
      cross join public.goal_catalog() c
      cross join unnest(c.diffs) d(diff)
      left join b bm on bm.player_id = v.id and bm.metric = c.metric
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'player_id', c.player_id, 'key', c.key, 'family', c.family, 'diff', c.diff, 'commit_only', c.commit_only,
           'params', jsonb_build_object('t', c.t, 'cmp', case when c.kind in ('zero', 'reduce') then '<=' else '>=' end,
                                        'planned', c.pp),
           'baseline', jsonb_build_object('src', case when not c.hist then 'generic' when v_w.prev is null then 'early' else 'prev' end,
                                          'played', c.played, 'value', c.bval))), '[]'::jsonb)
    into v_cand
    from cand c
   where c.t is not null
     and case c.kind
           when 'count' then c.t > 0 and (not c.per_match or c.t <= c.pp)
           when 'fixed' then true
           when 'avg' then c.t > 0
           when 'zero' then c.hist and coalesce(c.bval, 0) > 0
           when 'nonneg' then true
           when 'reduce' then c.t > 0
           when 'valor' then c.diff = case when c.t - c.cur <= (prm->'valor_gap'->>'facil')::numeric then 'facil'
                                           when c.t - c.cur <= (prm->'valor_gap'->>'media')::numeric then 'media'
                                           when c.t - c.cur <= (prm->'valor_gap'->>'dificil')::numeric then 'dificil'
                                           else 'legendaria' end
         end;

  for v_pid in select distinct (e->>'player_id')::uuid from jsonb_array_elements(v_cand) e loop
    v_used := '{}';
    for v_i in 1..4 loop
      v_d := v_diffs[v_i];
      select count(*) into v_n from jsonb_to_recordset(v_cand) k(player_id uuid, family text, diff text, commit_only boolean)
       where k.player_id = v_pid and k.diff = v_d and not k.commit_only and k.family <> all(v_used);
      continue when v_n = 0;
      select k.* into v_c
        from jsonb_to_recordset(v_cand) k(player_id uuid, key text, family text, diff text, commit_only boolean, params jsonb, baseline jsonb)
       where k.player_id = v_pid and k.diff = v_d and not k.commit_only and k.family <> all(v_used)
       order by k.key offset floor(public.goal_hash(p_season, v_pid, 'slot' || v_i) * v_n)::int limit 1;
      insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, baseline, status)
      values (p_season, v_pid, v_i, v_c.key, v_d, v_c.params, v_c.baseline, 'active')
      on conflict do nothing;
      v_used := v_used || v_c.family;
    end loop;
    v_opts := '[]'::jsonb;
    foreach v_d in array array['media', 'dificil', 'legendaria'] loop
      select count(*) into v_n from jsonb_to_recordset(v_cand) k(player_id uuid, family text, diff text)
       where k.player_id = v_pid and k.diff = v_d and k.family <> all(v_used);
      continue when v_n = 0;
      select k.* into v_c
        from jsonb_to_recordset(v_cand) k(player_id uuid, key text, family text, diff text, params jsonb, baseline jsonb)
       where k.player_id = v_pid and k.diff = v_d and k.family <> all(v_used)
       order by k.key offset floor(public.goal_hash(p_season, v_pid, 'commit' || v_d) * v_n)::int limit 1;
      v_opts := v_opts || jsonb_build_array(jsonb_build_object('key', v_c.key, 'difficulty', v_d,
                                                               'params', v_c.params, 'baseline', v_c.baseline));
      v_used := v_used || v_c.family;
    end loop;
    if jsonb_array_length(v_opts) > 0 then
      insert into public.season_goals (season_id, player_id, slot, params, status)
      values (p_season, v_pid, 5, jsonb_build_object('options', v_opts), 'offered')
      on conflict do nothing;
    end if;
  end loop;
end $$;
revoke execute on function public.goal_materialize(int) from public, anon, authenticated;

-- Progreso provisional (nunca 'completed' antes de liquidar). Tras liquidar: state = result.
create function public.goal_progress(p_season int, p_player uuid)
returns table (slot int, value numeric, target numeric, projection numeric, state text)
language plpgsql stable security definer set search_path = '' as $$
declare
  prm jsonb := public.goal_params();
  v_scope uuid[];
  v_rest int;
begin
  if exists (select 1 from public.season_goals g where g.season_id = p_season and g.player_id = p_player and g.settled_at is not null) then
    return query select g.slot::int, g.value, (g.params->>'t')::numeric, g.value, g.result
                   from public.season_goals g
                  where g.season_id = p_season and g.player_id = p_player and g.status in ('active', 'signed');
    return;
  end if;
  select coalesce(array_agg(s.match_id), '{}') into v_scope from public.goal_scope(p_season) s;
  select count(*)::int - cardinality(v_scope) into v_rest
    from public.matches m, public.season_windows() w, public.players p
   where w.id = p_season and p.id = p_player and not m.cancelled and m.played_on >= w.lo and m.played_on < w.hi
     and m.played_on >= greatest(public.goal_since(), p.created_at)::date;
  v_rest := greatest(v_rest, 0);
  return query
  with m as materialized (
    select * from public.goal_metrics(v_scope, array[p_player],
      array(select c.metric from public.season_goals g join public.goal_catalog() c on c.key = g.template_key
             where g.season_id = p_season and g.player_id = p_player and g.status in ('active', 'signed')))
  ), e as (
    select g.slot::int sl, c.kind, (g.params->>'t')::numeric t, coalesce(g.params->>'cmp', '>=') cmp,
           case when c.kind in ('count', 'fixed', 'zero', 'nonneg') then coalesce(mv.value, 0) else mv.value end val,
           coalesce((select x.value from m x where x.metric = '_played'), 0) played,
           coalesce((select x.value from m x where x.metric = '_eligible'), 0) elig
      from public.season_goals g
      join public.goal_catalog() c on c.key = g.template_key
      left join m mv on mv.metric = c.metric
     where g.season_id = p_season and g.player_id = p_player and g.status in ('active', 'signed')
  ), pj as (
    select e.*, case when e.kind in ('count', 'fixed', 'nonneg') and e.elig > 0
                     then round(e.val + e.val / e.elig * v_rest, 2) else e.val end proj,
           case when e.cmp = '<=' then e.val <= e.t else e.val >= e.t end meets
      from e
  )
  select pj.sl, pj.val, pj.t, pj.proj,
         case when pj.played = 0 or pj.val is null then 'sin_empezar'
              when pj.meets and pj.kind in ('count', 'fixed', 'valor') then 'completado'
              when pj.meets then 'completado_prov'
              when pj.kind = 'zero' then 'fallido'
              when pj.kind in ('count', 'fixed') and v_rest = 0 then 'fallido'
              when pj.cmp = '<=' then case when pj.val > pj.t / (prm->>'danger')::numeric then 'en_peligro' else 'en_progreso' end
              when pj.proj >= pj.t * (prm->>'on_track')::numeric then 'buen_camino'
              when pj.proj < pj.t * (prm->>'danger')::numeric then 'en_peligro'
              else 'en_progreso' end
    from pj;
end $$;
revoke execute on function public.goal_progress(int, uuid) from public, anon, authenticated;

-- Liquidación idempotente. Solo con museo certificado y temporada terminada (mismo criterio que certify_season).
-- p_force = recalcular (admin, goal_resettle). Borra el pago de la temporada ANTES de medir: la recompensa no
-- cuenta para sí misma (valor/sin_quiebra).
create function public.goal_settle(p_season int, p_force boolean default false) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  prm jsonb := public.goal_params();
  v_w record;
  v_last uuid;
  v_all uuid[];
  v_mid uuid[];
  v_pl uuid[];
  v_metrics text[];
  v_cnt int;
  v_rev int;
  v_n int;
begin
  if p_force and not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not public.is_member() then return 0; end if;
  if not exists (select 1 from public.museum_certifications c where c.season_id = p_season) then return 0; end if;
  select * into v_w from public.season_window(p_season);
  if not found or v_w.d_to = 'infinity'::date or v_w.d_to >= current_date or v_w.ends_on >= current_date or exists (
       select 1 from public.matches m
        where not m.cancelled and m.played_on between v_w.d_from and v_w.d_to
          and (not m.finished or m.voting_closes_at > now())) then
    return 0;
  end if;
  if not p_force and exists (select 1 from public.season_goal_settlements s where s.season_id = p_season) then return 0; end if;
  perform pg_advisory_xact_lock(hashtext('goal_settle:' || p_season));
  if not p_force and exists (select 1 from public.season_goal_settlements s where s.season_id = p_season) then return 0; end if;
  if not exists (select 1 from public.season_goals g where g.season_id = p_season) then return 0; end if;

  select coalesce(max(s.revision), 0) + 1 into v_rev from public.season_goal_settlements s where s.season_id = p_season;
  update public.season_goals g set status = 'expired' where g.season_id = p_season and g.status = 'offered';
  delete from public.season_goal_settlements s where s.season_id = p_season;
  update public.season_goals g
     set result = null, reward = null, settled_at = null,
         void_reason = case when g.void_reason = 'admin' then 'admin' end
   where g.season_id = p_season;

  v_last := public.goal_last_match(p_season);
  select coalesce(array_agg(s.match_id order by s.ord), '{}') into v_all from public.goal_scope(p_season) s;
  v_cnt := cardinality(v_all);
  v_mid := coalesce(v_all[1:v_cnt / 2], '{}');
  select array_agg(distinct g.player_id) into v_pl from public.season_goals g where g.season_id = p_season;
  select coalesce(array_agg(distinct c.metric), '{}') into v_metrics
    from public.season_goals g join public.goal_catalog() c on c.key = g.template_key
   where g.season_id = p_season and g.status in ('active', 'signed');

  -- UNA pasada: final (v_cnt), mitad (v_cnt / 2) y penúltimo (v_cnt - 1).
  with mx as materialized (select * from public.goal_metrics_at(v_all, v_pl, v_metrics, array[v_cnt, v_cnt / 2, v_cnt - 1])),
  ma as (select * from mx where mx.cut = v_cnt),
  mi as (select * from mx where mx.cut = v_cnt / 2),
  mp as (select * from mx where mx.cut = v_cnt - 1),
  e as (
    select g.player_id, g.slot, g.status, g.void_reason, c.kind, c.report,
           (g.params->>'t')::numeric t, coalesce(g.params->>'cmp', '>=') cmp,
           case when c.kind in ('count', 'fixed', 'zero', 'nonneg') then coalesce(a.value, 0) else a.value end val,
           case when c.kind in ('count', 'fixed', 'zero', 'nonneg') then coalesce(i.value, 0) else i.value end mid,
           case when c.kind in ('count', 'fixed', 'zero', 'nonneg') then coalesce(p.value, 0) else p.value end pre,
           coalesce((select x.value from ma x where x.player_id = g.player_id and x.metric = '_played'), 0) played,
           coalesce((select x.value from ma x where x.player_id = g.player_id and x.metric = '_eligible'), 0) elig,
           coalesce((select x.value from ma x where x.player_id = g.player_id and x.metric = '_lesion'), 0) lesion,
           coalesce((select x.value from ma x where x.player_id = g.player_id and x.metric = '_reports'), 0) reports
      from public.season_goals g
      left join public.goal_catalog() c on c.key = g.template_key
      left join ma a on a.player_id = g.player_id and a.metric = c.metric
      left join mi i on i.player_id = g.player_id and i.metric = c.metric
      left join mp p on p.player_id = g.player_id and p.metric = c.metric
     where g.season_id = p_season
  ), r as (
    select e.*,
           case when e.status = 'expired' then null
                when e.void_reason = 'admin' then 'admin'
                when e.elig > 0 and e.lesion >= (prm->>'lesion_void_pct')::numeric * e.elig then 'lesion'
                when e.played < (prm->>'min_played')::int or e.played < (prm->>'min_played_pct')::numeric * e.elig then 'no_juega'
                when e.report and e.reports < (prm->>'report_min_pct')::numeric * e.played then 'sin_dato'
                when e.val is null then 'sin_dato'
           end vr,
           case when e.cmp = '<=' then e.val <= e.t else e.val >= e.t end meets,
           case when e.mid is null then null
                when (e.cmp = '<=' and e.mid <= e.t) or (e.cmp <> '<=' and e.mid >= e.t) then 'completado'
                when e.cmp = '<=' then case when e.mid > e.t / (prm->>'danger')::numeric then 'en_peligro' else 'en_progreso' end
                when e.kind in ('count', 'fixed') and cardinality(v_mid) > 0
                     then case when e.mid * v_cnt / cardinality(v_mid) >= e.t * (prm->>'on_track')::numeric then 'buen_camino'
                               when e.mid * v_cnt / cardinality(v_mid) < e.t * (prm->>'danger')::numeric then 'en_peligro'
                               else 'en_progreso' end
                when e.mid < e.t * (prm->>'danger')::numeric then 'en_peligro'
                else 'en_progreso' end mst
      from e
  )
  update public.season_goals g
     set value = r.val, mid_value = r.mid, pre_last_value = r.pre, mid_state = r.mst,
         void_reason = r.vr,
         result = case when r.status = 'expired' or r.vr is not null then 'void'
                       when r.meets then 'completed' else 'failed' end,
         settled_at = now()
    from r
   where g.season_id = p_season and g.player_id = r.player_id and g.slot = r.slot;

  update public.season_goals g
     set reward = case g.result
                    when 'completed' then (prm->'reward'->>g.difficulty)::numeric
                    when 'failed' then case when g.slot = 5
                                            then -ceil((prm->'reward'->>g.difficulty)::numeric * (prm->>'commit_penalty')::numeric)
                                            else 0 end
                    else 0 end
   where g.season_id = p_season;

  if v_last is null then return 0; end if;  -- sin partidos que cuenten: todo anulado, nada que pagar
  insert into public.season_goal_settlements (season_id, player_id, match_id, total, bonus, completed, valid, grade, revision)
  select p_season, x.player_id, v_last, x.s + x.b, x.b, x.c, x.v,
         case when x.v = 0 then null
              when x.c = 5 then 'matricula' when x.c = 4 then 'sobresaliente' when x.c = 3 then 'progresa'
              when x.c >= 1 then 'necesita' when x.failed_commit then 'expulsado' else 'repite' end,
         v_rev
    from (select g.player_id, sum(g.reward) s,
                 count(*) filter (where g.result = 'completed')::int c,
                 count(*) filter (where g.result <> 'void')::int v,
                 bool_or(g.slot = 5 and g.result = 'failed') failed_commit,
                 case when count(*) filter (where g.result = 'completed') = 5 then (prm->>'all_five')::numeric else 0 end b
            from public.season_goals g where g.season_id = p_season group by 1) x;
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke execute on function public.goal_settle(int, boolean) from public, anon, authenticated;

-- Pago por (jugador, último partido). Barata: lee la tabla (sin recursión con market_ledger).
create function public.goal_extras()
returns table (player_id uuid, match_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select s.player_id, s.match_id, s.total from public.season_goal_settlements s where s.total <> 0
$$;
revoke execute on function public.goal_extras() from public, anon, authenticated;

create function public.goal_slot_json(g public.season_goals, p_value numeric, p_projection numeric, p_state text, p_own boolean)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('slot', g.slot, 'key', g.template_key, 'difficulty', g.difficulty,
           't', (g.params->>'t')::numeric, 'cmp', g.params->>'cmp', 'value', p_value, 'projection', p_projection,
           'state', p_state, 'result', g.result, 'reward', g.reward)
         || case when p_own then jsonb_build_object('void_reason', g.void_reason, 'baseline', g.baseline) else '{}'::jsonb end
$$;
revoke execute on function public.goal_slot_json(public.season_goals, numeric, numeric, text, boolean) from public, anon, authenticated;

-- RPC: objetivos propios. Materializa (temporada vigente) y liquida si toca.
create function public.my_goals(p_season int default null) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  prm jsonb := public.goal_params();
  v_me uuid := public.me();
  v_s int;
  v_offer public.season_goals%rowtype;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_s := coalesce(p_season, (select cs.id from public.current_season() cs));
  if v_s is null then return null; end if;
  perform public.goal_materialize(v_s);
  perform public.goal_settle(v_s);
  select * into v_offer from public.season_goals g
   where g.season_id = v_s and g.player_id = v_me and g.slot = 5 and g.status = 'offered';
  return jsonb_build_object(
    'season_id', v_s,
    'season', (select w.label from public.season_windows() w where w.id = v_s),
    'since', public.goal_since(),
    'planned', (select max((g.params->>'planned')::int) from public.season_goals g
                 where g.season_id = v_s and g.player_id = v_me and g.status in ('active', 'signed')),
    'played', (select count(*)::int from public.goal_scope(v_s) s
                 join public.attendance a on a.match_id = s.match_id and a.player_id = v_me and a.role = 'played'),
    'slots', coalesce((select jsonb_agg(public.goal_slot_json(g, p.value, p.projection, p.state, true) order by g.slot)
                         from public.season_goals g
                         left join public.goal_progress(v_s, v_me) p on p.slot = g.slot
                        where g.season_id = v_s and g.player_id = v_me and g.status in ('active', 'signed')), '[]'::jsonb),
    'expired', exists (select 1 from public.season_goals g
                        where g.season_id = v_s and g.player_id = v_me and g.slot = 5 and g.status = 'expired'),
    'offer', case when v_offer.slot is null then null
                  else jsonb_build_object(
                    'options', (select jsonb_agg(o - 'baseline') from jsonb_array_elements(v_offer.params->'options') o),
                    'deadline', v_offer.assigned_at + make_interval(days => (prm->>'commit_days')::int)) end,
    'settlement', (select jsonb_build_object('total', s.total, 'bonus', s.bonus, 'grade', s.grade,
                                             'completed', s.completed, 'valid', s.valid)
                     from public.season_goal_settlements s where s.season_id = v_s and s.player_id = v_me));
end $$;
revoke execute on function public.my_goals(int) from public, anon, authenticated;
grant execute on function public.my_goals(int) to authenticated;

create function public.goal_commit(p_option int) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  prm jsonb := public.goal_params();
  v_me uuid := public.me();
  v_s int;
  v_g public.season_goals%rowtype;
  v_o jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_s := (select cs.id from public.current_season() cs);
  select * into v_g from public.season_goals g
   where g.season_id = v_s and g.player_id = v_me and g.slot = 5 for update;
  if not found then raise exception 'No tienes compromiso disponible.'; end if;
  if v_g.status = 'signed' then raise exception 'Ya has firmado tu compromiso.'; end if;
  if v_g.status = 'expired' or now() >= v_g.assigned_at + make_interval(days => (prm->>'commit_days')::int)
     or exists (select 1 from public.museum_certifications c where c.season_id = v_s) then
    raise exception 'El plazo para elegir tu compromiso ha terminado.';
  end if;
  if p_option is null or p_option < 1 or p_option > jsonb_array_length(v_g.params->'options') then
    raise exception 'Opción no válida.';
  end if;
  v_o := v_g.params->'options'->(p_option - 1);
  update public.season_goals g
     set status = 'signed', template_key = v_o->>'key', difficulty = v_o->>'difficulty',
         params = v_o->'params', baseline = v_o->'baseline', committed_at = now()
   where g.season_id = v_s and g.player_id = v_me and g.slot = 5;
  return jsonb_build_object('key', v_o->>'key', 'difficulty', v_o->>'difficulty', 't', (v_o->'params'->>'t')::numeric,
                            'cmp', v_o->'params'->>'cmp');
end $$;
revoke execute on function public.goal_commit(int) from public, anon, authenticated;
grant execute on function public.goal_commit(int) to authenticated;

-- Público (miembros): compromiso firmado de la temporada vigente y boletines de temporadas liquidadas
-- (los 5 con resultado y nota; anulado sin motivo). Nunca los automáticos antes de liquidar.
create function public.player_goal_commitment(p_player uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_s int;
  v_cur jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_s := (select cs.id from public.current_season() cs);
  if exists (select 1 from public.season_goals g
              where g.season_id = v_s and g.player_id = p_player and g.slot = 5 and g.status = 'signed') then
    select public.goal_slot_json(g, p.value, p.projection, p.state, false) || jsonb_build_object('committed_at', g.committed_at)
      into v_cur
      from public.season_goals g
      left join public.goal_progress(v_s, p_player) p on p.slot = 5
     where g.season_id = v_s and g.player_id = p_player and g.slot = 5;
  end if;
  return jsonb_build_object(
    'current', v_cur,
    'history', coalesce((
      select jsonb_agg(jsonb_build_object(
               'season_id', s.season_id, 'season', w.label, 'grade', s.grade, 'total', s.total, 'bonus', s.bonus,
               'completed', s.completed, 'valid', s.valid,
               'goals', (select jsonb_agg(public.goal_slot_json(g, g.value, g.value, g.result, false) order by g.slot)
                           from public.season_goals g
                          where g.season_id = s.season_id and g.player_id = s.player_id and g.status in ('active', 'signed')))
             order by w.starts_on desc)
        from public.season_goal_settlements s
        join public.season_windows() w on w.id = s.season_id
       where s.player_id = p_player), '[]'::jsonb));
end $$;
revoke execute on function public.player_goal_commitment(uuid) from public, anon, authenticated;
grant execute on function public.player_goal_commitment(uuid) to authenticated;

-- Admin: anular (o quitar la anulación de) un objetivo; se aplica en la (re)liquidación.
create function public.goal_admin_void(p_season int, p_player uuid, p_slot int, p_void boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  update public.season_goals g
     set void_reason = case when p_void then 'admin' when g.void_reason = 'admin' then null else g.void_reason end
   where g.season_id = p_season and g.player_id = p_player and g.slot = p_slot;
  if not found then raise exception 'Ese objetivo no existe.'; end if;
end $$;
revoke execute on function public.goal_admin_void(int, uuid, int, boolean) from public, anon, authenticated;
grant execute on function public.goal_admin_void(int, uuid, int, boolean) to authenticated;

create function public.goal_resettle(p_season int) returns int
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  return public.goal_settle(p_season, true);
end $$;
revoke execute on function public.goal_resettle(int) from public, anon, authenticated;
grant execute on function public.goal_resettle(int) to authenticated;

-- M2: materializa YA los objetivos de la temporada vigente (sin ventaja de quien entre más tarde). goal_metrics y
-- results_visible exigen miembro: se actúa como el primer admin activo SOLO en esta transacción (sin jugadores, nada).
do $$
declare v_uid uuid := (select p.user_id from public.players p
                        where p.active and p.is_admin and p.profile_completed and p.user_id is not null
                        order by p.created_at limit 1);
begin
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform public.goal_materialize(cs.id) from public.current_season() cs;
  perform set_config('request.jwt.claims', '', true);
end $$;
