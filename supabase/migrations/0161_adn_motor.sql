-- 0161 (v1.0.61): motor del ADN futbolístico (spec 17). Todo interno salvo la RPC de admin adn_rebuild; lectura y trofeos, en la
-- fase siguiente. Solo agregados de partidos visibles (perf_rows, badge_rows: votación cerrada y k >= 3), sin leer votos aquí y
-- sin excepción de anonimato. No mueve euros, cartas ni XP.

-- 1. Catálogo (S17 §6): 39 arquetipos, 37 activos. badge = chapa que lo sostiene.
create function public.adn_catalog_def()
returns table (id text, ord int, name text, emoji text, family text, polarity int, badge text, phrase text, enabled boolean, reason text)
language sql immutable security definer set search_path = '' as $$
  select v.id, (row_number() over ())::int, v.name, v.emoji, v.family, v.polarity, v.badge, v.phrase, v.reason is null, v.reason
    from (values
      ('adn_killer', 'El asesino del área', '🎯', 'rendimiento', 1, null, 'Vive de cara a portería.', null),
      ('adn_architect', 'El arquitecto', '📐', 'rendimiento', 1, null, 'Tiene licencia para repartir goles.', null),
      ('adn_galactic', 'El galáctico', '🌌', 'rendimiento', 1, null, 'Las notas le dan permiso para creérselo.', null),
      ('adn_specialist', 'El especialista', '🔬', 'rendimiento', 0, null, 'Una cosa, pero la hace muy bien.', null),
      ('adn_allrounder', 'El todoterreno', '🚙', 'rendimiento', 1, null, 'Siempre tiene algo que aportar.', null),
      ('adn_underrated', 'El tapado', '🫥', 'rendimiento', 1, null, 'Los números hablan aunque no salgan titulares.', null),
      ('adn_cone', 'El cono', '🚧', 'rendimiento', -1, null, 'El terreno de juego toma nota.', null),
      ('adn_savior', 'El salvador', '🛟', 'rendimiento', 1, 'salvador', 'Socorro recurrente según el vestuario.', null),
      ('adn_xfiles', 'El Expediente X', '🛸', 'chapas', -1, 'desaparecido', 'Caso abierto por el vestuario.', null),
      ('adn_shotgun', 'La escopeta humana', '🎪', 'chapas', -1, 'escopeta', 'La chapa se ha convertido en costumbre.', null),
      ('adn_dancer', 'El bailarín', '🕺', 'chapas', -1, 'dos_zurdos', 'Coreografía certificada por las rajadas.', null),
      ('adn_butter', 'El mantequillas', '🧈', 'chapas', -1, 'mantequilla', 'Advertencia en el área.', null),
      ('adn_cheese', 'El queso gruyer', '🧀', 'chapas', -1, 'coladero', 'La chapa habitual tiene agujeros.', null),
      ('adn_battery', 'El batería de móvil', '🪫', 'chapas', -1, 'fundido', 'El vestuario pide cargador.', null),
      ('adn_commentator', 'El comentarista', '🎙️', 'chapas', -1, 'turra', 'Siempre hay narración disponible.', null),
      ('adn_illusionist', 'El ilusionista', '🎩', 'chapas', 1, 'mago', 'Truco recurrente según sus compañeros.', null),
      ('adn_locomotive', 'La locomotora', '🚂', 'chapas', 1, 'pulmon', 'El esfuerzo también tiene club de fans.', null),
      ('adn_wall', 'El muro', '🧱', 'chapas', 1, 'muro', 'La chapa se repite partido tras partido.', null),
      ('adn_steelglove', 'El guante de acero', '🧤', 'chapas', 1, 'manos_hierro', 'Manos bien valoradas por el vestuario.', null),
      ('adn_roller', 'La montaña rusa', '🎢', 'comportamiento', 0, null, 'Nunca sabes qué versión va a aparecer.', null),
      ('adn_clock', 'El reloj suizo', '⌚', 'comportamiento', 0, null, 'Regularidad, para bien o para mal.', null),
      ('adn_reborn', 'El renacido', '🌅', 'comportamiento', 1, null, 'La remontada personal ya tiene nombre.', null),
      ('adn_shipwreck', 'El náufrago', '🏝️', 'comportamiento', -1, null, 'Temporada cuesta abajo.', null),
      ('adn_pyro', 'El pirómano', '🔥', 'comportamiento', -1, null, 'Estadística de tarjetas, no lectura de carácter.', null),
      ('adn_diplomat', 'El diplomático', '🤝', 'comportamiento', 1, null, 'El árbitro recibe poco trabajo de su parte.', null),
      ('adn_soldier', 'El soldado', '🪖', 'compromiso', 1, null, 'Siempre se puede contar con su presencia.', null),
      ('adn_civilservant', 'El funcionario', '🗂️', 'compromiso', -1, null, 'Convocatoria estable, notas mejorables.', null),
      ('adn_traveler', 'Willy Fog', '🧳', 'compromiso', 0, null, 'Tiene más sellos que jornadas de descanso.', 'el motivo de ausencia es privado'),
      ('adn_bench', 'El abonado al banquillo', '🪑', 'compromiso', 0, null, 'Uno de los habituales de la rotación inicial.', null),
      ('adn_guest', 'El invitado especial', '🌠', 'compromiso', 0, null, 'Cada aparición merece un anuncio.', null),
      ('adn_gladiator', 'El gladiador', '⚔️', 'personalidad', 1, null, 'No le asusta un cara a cara.', null),
      ('adn_agent', 'El agente secreto', '🕵️', 'personalidad', 1, null, 'El informe de misiones habla por sí solo.', null),
      ('adn_prophetess', 'La pitonisa', '🔮', 'personalidad', 1, null, 'Tiene un don para los pronósticos.', 'sin módulo de porra'),
      ('adn_visionary', 'El visionario', '🔭', 'personalidad', 1, null, 'Sus previsiones suelen acercarse al resultado.', null),
      ('adn_smoke', 'El vendedor de humo', '💨', 'personalidad', -1, null, 'Las previsiones propias viajan por delante de las notas.', null),
      ('adn_protagonist', 'El protagonista', '📰', 'personalidad', 0, null, 'El Rajitas siempre acaba encontrándole.', null),
      ('adn_millionaire', 'El millonario', '💰', 'personalidad', 1, null, 'Cotiza por encima del punto de partida.', null),
      ('adn_toxicasset', 'El activo tóxico', '☢️', 'personalidad', -1, null, 'Devaluación deportiva, sin contar extras.', null),
      ('adn_collector', 'El coleccionista', '🏆', 'personalidad', 1, null, 'La vitrina pide una ampliación.', null)
    ) v(id, name, emoji, family, polarity, badge, phrase, reason)
$$;

-- 2. Publicaciones. Una fila por corte; lo publicado no se recalcula (salvo adn_rebuild).
create table public.adn_publications (
  id uuid primary key default gen_random_uuid(),
  season_id smallint not null references public.seasons on delete cascade,
  seq int not null,
  upto int not null, -- partidos de liga cerrados que incluye
  through_match uuid references public.matches on delete set null,
  final boolean not null default false,
  version int not null,
  silent boolean not null default false, -- reconstruido: sin trofeos ni avisos nuevos
  published_at timestamptz not null default now(),
  unique (season_id, seq)
);
create table public.adn_scores (
  publication_id uuid not null references public.adn_publications on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  archetype text not null,
  raw numeric,   -- índice de esta temporada, sin mezclar
  score numeric, -- 80/20 con el raw final de la anterior
  ok boolean,    -- requisitos; null = no evaluable (sin dato), distinto de incumplido
  obs int not null,
  ev jsonb not null, -- pruebas agregadas [{m, v, d}] congeladas en el corte
  primary key (publication_id, player_id, archetype)
);
create table public.adn_states (
  publication_id uuid not null references public.adn_publications on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  state text not null check (state in ('evaluacion', 'sin_dominante', 'consolidado', 'desactualizado')),
  primary_id text,
  secondary_id text,
  primary_score numeric,
  secondary_score numeric,
  evidence jsonb not null default '[]',
  pend_primary text,
  pend_primary_n int not null default 0,
  pend_secondary text,
  pend_secondary_n int not null default 0,
  primary key (publication_id, player_id)
);
create index adn_scores_player on public.adn_scores (player_id);
create index adn_states_player on public.adn_states (player_id);
alter table public.adn_publications enable row level security;
alter table public.adn_scores enable row level security;
alter table public.adn_states enable row level security;
revoke all on public.adn_publications, public.adn_scores, public.adn_states from public, anon, authenticated;

-- 3. Partidos de liga cerrados de una temporada, en orden (sin jornada = amistoso: no cuenta).
create function public.adn_matches(p_season smallint)
returns table (match_id uuid, played_on date, closes_at timestamptz, ord int)
language sql stable security definer set search_path = '' as $$
  select m.id, m.played_on, m.voting_closes_at, (row_number() over (order by m.played_on, m.jornada, m.id))::int
    from public.matches m join public.season_windows() s on s.id = p_season and m.played_on >= s.lo and m.played_on < s.hi
   where m.jornada is not null and m.published and m.finished and not m.cancelled and m.voting_closes_at <= now()
$$;

-- 4. Métricas (S17 §5) de los jugadores en activo con >= 5 partidos con nota entre los p_upto primeros.
-- Tasa null = sin muestra suficiente de su fuente, nunca 0. Necesita sesión de miembro (visible_match_ids).
create function public.adn_metrics(p_season smallint, p_upto int)
returns table (player_id uuid, gk boolean, np int, n numeric, mvps int, mvp numeric, nvps int, nvp numeric, poss int, posf numeric,
               sdn numeric, deltan numeric, badges jsonb,
               nr int, goals int, g numeric, assists int, a numeric, cards int, tar numeric,
               elig int, played int, asis numeric, decs int, subs int, sub numeric,
               nv int, vm numeric, nds int, dsport numeric,
               duels int, wins int, missions int, done int, humo int, mae numeric, bias numeric,
               issues int, covers int, trophies int)
language sql stable security definer set search_path = ''
-- todo se cruza por igualdad y las funciones se estiman en pocas filas
set enable_nestloop = off as $$
  with mt as materialized (select x.* from public.adn_matches(p_season) x where x.ord <= p_upto
  ), cut as materialized (select max(mt.played_on) d, max(mt.closes_at) at from mt
  ), pf as materialized (
    select p.player_id, p.match_id, mt.ord, p.score, p.mvp, p.vaya, p.pos,
           row_number() over (partition by p.player_id order by mt.ord) i,
           row_number() over (partition by p.player_id order by mt.ord desc) j
      from public.perf_rows() p join mt on mt.match_id = p.match_id
  ), pl as materialized (
    select p.id, p.positions, p.created_at::date since, f.*
      from public.players p
      join (select pf.player_id, count(*)::int np, avg(pf.score) n, count(*) filter (where pf.mvp)::int mvps,
                   count(*) filter (where pf.vaya)::int nvps, count(*) filter (where pf.pos > 0)::int poss, stddev_pop(pf.score) sdn,
                   -- ventanas sin solape: con menos de 6 notas no hay tendencia
                   case when count(*) >= 6 then avg(pf.score) filter (where pf.j <= 3) - avg(pf.score) filter (where pf.i <= 3) end deltan
              from pf group by pf.player_id having count(*) >= 5) f on f.player_id = p.id
     where p.active and not p.pending
  ), bd as (
    select z.target_id, jsonb_object_agg(z.badge_key, z.h) j
      from (select b.target_id, b.badge_key, count(*) h
              from public.badge_rows() b join pf on pf.match_id = b.match_id and pf.player_id = b.target_id
             where b.n > 0 group by b.target_id, b.badge_key) z
     group by z.target_id
  ), rp as (
    select r.player_id, count(*)::int nr, sum(r.goals)::int goals, sum(r.assists)::int assists,
           sum(r.yellow_cards + (r.red_card and r.yellow_cards < 2)::int)::int cards -- la doble amarilla no suma además la roja
      from public.match_reports r join mt on mt.match_id = r.match_id group by r.player_id
  ), lu as materialized (
    select ap.match_id, bool_or(ap.starter) starters from public.attendance ap join mt on mt.match_id = ap.match_id
     where ap.role = 'played' group by ap.match_id
  ), att as (
    -- Jornadas desde el alta (o antes, si consta que jugó). La que solo dirigió no era convocable como jugador.
    select pl.id, count(*)::int elig, count(ap.match_id)::int played,
           count(*) filter (where ap.match_id is not null and lu.starters)::int decs,
           count(*) filter (where not ap.starter and lu.starters)::int subs, count(*) filter (where ap.goalkeeper) gks
      from pl cross join lu join public.matches m on m.id = lu.match_id
      left join public.attendance ap on ap.match_id = lu.match_id and ap.player_id = pl.id and ap.role = 'played'
     where ap.match_id is not null or (pl.since <= m.played_on and m.coach_player_id is distinct from pl.id)
     group by pl.id
  ), vm as (
    select l.player_id, count(*)::int nv,
           (array_agg(l.value_after order by l.played_on desc, l.jornada desc nulls first, l.match_id desc))[1] vm
      from public.market_ledger(null) l join public.matches m on m.id = l.match_id
      join public.season_windows() s on s.id = p_season and m.played_on >= s.lo and m.played_on < s.hi
      join cut on l.played_on <= cut.d group by l.player_id
  ), ds as ( -- solo partidos con nota: faltar no es rendimiento
    select s.player_id, count(*)::int nds, sum(s.delta) dsport
      from public.market_moves_sport(null) s join pf on pf.match_id = s.match_id and pf.player_id = s.player_id group by s.player_id
  ), du as (
    select u.pid, count(*)::int duels, count(*) filter (where c.winner_id = u.pid)::int wins
      from public.challenge_results_core(null) c join mt on mt.match_id = c.match_id
      cross join lateral (values (c.sender_id), (c.receiver_id)) u(pid)
     where c.state in ('win', 'draw') group by u.pid
  ), mi as (
    select x.player_id, count(*)::int missions, count(*) filter (where x.settled_status = 'completed')::int done
      from public.mission_assignments x join mt on mt.match_id = x.match_id
      join public.visible_match_ids() v(id) on v.id = x.match_id -- desclasificadas
     where x.settled_status in ('completed', 'failed') group by x.player_id
  ), hu as ( -- pronóstico propio sobre la nota propia
    select h.player_id, count(*)::int humo, avg(abs(h.d_rating)) mae, -avg(h.d_rating) bias
      from public.humo_rows() h join mt on mt.match_id = h.match_id
     where h.state = 'resolved' and h.d_rating is not null group by h.player_id
  ), pr as materialized ( -- ordinarias decididas antes del cierre del corte
    select i.week_start + 7 d, n.player_ids
      from public.press_issues i join public.press_issue_items t on t.issue_id = i.id and t.ord = 1
      join public.news n on n.id = t.news_id and n.status = 'published' and n.kind <> 'adn' cross join cut
     where i.issue_type = 'ordinaria' and i.state = 'published' and i.season_id = p_season and i.week_start + 7 <= cut.at::date
  ), pc as (
    select pl.id, count(*)::int issues, count(*) filter (where pl.id = any (pr.player_ids))::int covers
      from pl cross join pr where pr.d >= pl.since or pl.id = any (pr.player_ids) group by pl.id
  ), tr as ( -- sin los de ADN ni XP (circulares) ni los privados
    select t.player_id, count(*)::int trophies
      from public.player_trophies t join public.trophies k on k.key = t.trophy_key and not k.private
      join public.season_windows() s on s.id = p_season cross join cut
     where t.trophy_key !~ '^(adn|xp)_' and t.unlocked_at >= s.lo and t.unlocked_at < s.hi and t.unlocked_at <= cut.at
     group by t.player_id
  )
  select pl.id, 'POR' = any (pl.positions) or coalesce(att.gks, 0) >= 3, pl.np, pl.n, pl.mvps, pl.mvps::numeric / pl.np,
         pl.nvps, pl.nvps::numeric / pl.np, pl.poss, pl.poss::numeric / pl.np, pl.sdn, pl.deltan, coalesce(bd.j, '{}'),
         coalesce(rp.nr, 0), rp.goals, case when rp.nr >= 5 then rp.goals::numeric / rp.nr end,
         rp.assists, case when rp.nr >= 5 then rp.assists::numeric / rp.nr end,
         rp.cards, case when rp.nr >= 5 then rp.cards::numeric / rp.nr end,
         coalesce(att.elig, 0), att.played, case when att.elig >= 5 then att.played::numeric / att.elig end,
         coalesce(att.decs, 0), att.subs, case when att.decs >= 5 then att.subs::numeric / att.decs end,
         coalesce(vm.nv, 0), vm.vm, coalesce(ds.nds, 0), ds.dsport, coalesce(du.duels, 0), du.wins, coalesce(mi.missions, 0), mi.done,
         coalesce(hu.humo, 0), hu.mae, hu.bias, coalesce(pc.issues, 0), pc.covers, coalesce(tr.trophies, 0)
    from pl
    left join bd on bd.target_id = pl.id left join rp on rp.player_id = pl.id left join att on att.id = pl.id
    left join vm on vm.player_id = pl.id left join ds on ds.player_id = pl.id left join du on du.pid = pl.id
    left join mi on mi.player_id = pl.id left join hu on hu.player_id = pl.id left join pc on pc.id = pl.id
    left join tr on tr.player_id = pl.id
$$;

-- 5. Compatibilidad (S17 §6 y §7.1). sig = [valor, entrada (60), fuerte (100)]; se promedian. ok con lógica de tres valores:
-- null = falta un dato, false = requisito incumplido.
-- shortcut: percentiles sin cohorte por posición, activarla cuando haya 6 o más por puesto.
create function public.adn_eval(p_season smallint, p_upto int)
returns table (player_id uuid, archetype text, raw numeric, ok boolean, obs int, ev jsonb)
language sql stable security definer set search_path = '' as $$
  with m as materialized (select x.* from public.adn_metrics(p_season, p_upto) x
  ), pct as (
    select z.player_id, z.k, case when count(*) over (partition by z.k) >= 6 then
             100 * (rank() over (partition by z.k order by z.x) - 1 + 0.5 * count(*) over (partition by z.k, z.x))
                 / count(*) over (partition by z.k) end p
      from (select m.player_id, v.k, v.x from m
             cross join lateral (values ('g', m.g), ('a', m.a), ('mvp', m.mvp), ('sdn', m.sdn), ('tar', m.tar), ('vm', m.vm),
                                        ('tr', m.trophies::numeric)) v(k, x)
             where v.x is not null) z
  ), q as (
    select pct.player_id, max(p) filter (where k = 'g') g, max(p) filter (where k = 'a') a, max(p) filter (where k = 'mvp') mvp,
           max(p) filter (where k = 'sdn') sdn, max(p) filter (where k = 'tar') tar, max(p) filter (where k = 'vm') vm,
           max(p) filter (where k = 'tr') tr
      from pct group by pct.player_id
  ), r as (
    select m.player_id, v.id, v.ok, v.sig, v.obs, v.ev
      from m join q on q.player_id = m.player_id
      cross join lateral (
        select jsonb_build_object('m', 'nota', 'v', round(m.n, 2), 'd', m.np) nota, jsonb_build_object('m', 'mvp', 'v', m.mvps, 'd', m.np) mvp,
               jsonb_build_object('m', 'nvp', 'v', m.nvps, 'd', m.np) nvp, jsonb_build_object('m', 'positivas', 'v', m.poss, 'd', m.np) pos,
               jsonb_build_object('m', 'goles', 'v', m.goals, 'd', m.nr) gol, jsonb_build_object('m', 'asistencias', 'v', m.assists, 'd', m.nr) asi,
               jsonb_build_object('m', 'dispersion', 'v', round(m.sdn, 2), 'd', m.np) sdn,
               jsonb_build_object('m', 'tendencia', 'v', round(m.deltan, 2), 'd', m.np) ten,
               jsonb_build_object('m', 'tarjetas', 'v', m.cards, 'd', m.nr) tar,
               jsonb_build_object('m', 'presencia', 'v', m.played, 'd', m.elig) pre) e
      cross join lateral ( -- El tapado: la mejor de sus dos ramas de apoyo
        select greatest(case when m.goals + m.assists >= 3 then 60 + 40 * (m.g + m.a - 0.30) / 0.70 end,
                        60 + 40 * (m.posf - 0.60) / 0.35) sup,
               (m.g >= 0.25)::int + (m.a >= 0.25)::int + (m.mvp >= 0.15)::int + (m.posf >= 0.60)::int full_n,
               (m.mvp >= 0.15)::int + (m.posf >= 0.60)::int part_n) t
      cross join lateral ( -- El especialista: la mejor de sus métricas comparables y su ventaja sobre la segunda
        select (array_agg(s.p order by s.p desc))[1] p1, (array_agg(s.p order by s.p desc))[2] p2,
               (array_agg(s.gate order by s.p desc))[1] gate, (array_agg(s.ev order by s.p desc))[1] ev,
               (array_agg(s.o order by s.p desc))[1] o
          from (values (q.g, m.goals >= 3 and m.g >= 0.30, e.gol, m.nr), (q.a, m.assists >= 3 and m.a >= 0.30, e.asi, m.nr),
                       (q.mvp, m.mvps >= 2 and m.mvp >= 0.20, e.mvp, m.np)) s(p, gate, ev, o) where s.p is not null) sp
      cross join lateral (values
        ('adn_killer', m.goals >= 3 and m.g >= 0.30 and q.g >= 75, array[[m.g, 0.30, 1.20], [q.g, 75, 98]], m.nr, jsonb_build_array(e.gol)),
        ('adn_architect', m.assists >= 3 and m.a >= 0.30 and q.a >= 75, array[[m.a, 0.30, 1.20], [q.a, 75, 98]], m.nr, jsonb_build_array(e.asi)),
        ('adn_galactic', m.n >= 7 and m.mvps >= 2 and m.mvp >= 0.20, array[[m.n, 7, 9.5], [m.mvp, 0.20, 0.60]], m.np, jsonb_build_array(e.nota, e.mvp)),
        ('adn_specialist', sp.gate and sp.p1 >= 85 and sp.p1 - sp.p2 >= 15, array[[sp.p1, 85, 98], [sp.p1 - sp.p2, 15, 50]],
           coalesce(sp.o, 0), jsonb_build_array(sp.ev)),
        -- sin informes suficientes solo se sabe que cumple si ya llega a dos criterios
        ('adn_allrounder', m.n >= 6.5 and case when m.g is null and t.part_n < 2 then null else coalesce(t.full_n, t.part_n) >= 2 end,
           array[[m.n, 6.5, 9], [case when m.g is null and t.part_n < 2 then null else coalesce(t.full_n, t.part_n) end, 2, 4]],
           m.np, jsonb_build_array(e.nota, e.pos)),
        ('adn_underrated', m.n >= 7 and m.mvp <= 0.10 and case when m.g is null and t.sup < 60 then null else t.sup >= 60 end,
           array[[m.n, 7, 9], [m.mvp, 0.10, 0], [t.sup, 60, 100]], m.np, jsonb_build_array(e.nota, e.mvp, e.pos)),
        ('adn_cone', m.n < 5 and m.nvps >= 2 and m.nvp >= 0.25, array[[m.n, 5, 1], [m.nvp, 0.25, 0.70]], m.np, jsonb_build_array(e.nota, e.nvp)),
        ('adn_roller', m.sdn >= 1.5 and q.sdn >= 75, array[[m.sdn, 1.5, 3], [q.sdn, 75, 98]], m.np, jsonb_build_array(e.sdn)),
        ('adn_clock', m.sdn <= 0.8 and 100 - q.sdn >= 75, array[[m.sdn, 0.8, 0], [100 - q.sdn, 75, 98]], m.np, jsonb_build_array(e.sdn)),
        ('adn_reborn', m.deltan >= 1, array[[m.deltan, 1, 4]], m.np, jsonb_build_array(e.ten)),
        ('adn_shipwreck', m.deltan <= -1, array[[m.deltan, -1, -4]], m.np, jsonb_build_array(e.ten)),
        ('adn_pyro', m.cards >= 2 and m.tar >= 0.30 and q.tar >= 75, array[[m.tar, 0.30, 1.20], [q.tar, 75, 98]], m.nr, jsonb_build_array(e.tar)),
        ('adn_diplomat', case when m.nr >= 8 then m.tar <= 0.125 end, array[[m.tar, 0.125, 0]], m.nr, jsonb_build_array(e.tar)),
        ('adn_soldier', m.asis >= 0.90, array[[m.asis, 0.90, 1]], m.elig, jsonb_build_array(e.pre)),
        ('adn_civilservant', m.asis >= 0.80 and m.n < 5, array[[m.asis, 0.80, 1], [m.n, 5, 2]], m.elig, jsonb_build_array(e.pre, e.nota)),
        ('adn_bench', m.sub >= 0.60 and m.subs >= 3, array[[m.sub, 0.60, 0.95]], m.decs, jsonb_build_array(jsonb_build_object('m', 'suplencias', 'v', m.subs, 'd', m.decs))),
        ('adn_guest', case when m.elig >= 10 then m.asis <= 0.50 end, array[[m.asis, 0.50, 0.15]], m.elig, jsonb_build_array(e.pre)),
        ('adn_gladiator', case when m.duels >= 5 then m.wins >= 3 and m.wins >= 0.65 * m.duels end, array[[m.wins::numeric / nullif(m.duels, 0), 0.65, 1]],
           m.duels, jsonb_build_array(jsonb_build_object('m', 'retos', 'v', m.wins, 'd', m.duels))),
        ('adn_agent', case when m.missions >= 5 then m.done >= 3 and m.done >= 0.65 * m.missions end, array[[m.done::numeric / nullif(m.missions, 0), 0.65, 1]],
           m.missions, jsonb_build_array(jsonb_build_object('m', 'misiones', 'v', m.done, 'd', m.missions))),
        ('adn_visionary', case when m.humo >= 5 then m.mae <= 1 end, array[[m.mae, 1, 0]], m.humo, jsonb_build_array(jsonb_build_object('m', 'humo_error', 'v', round(m.mae, 2), 'd', m.humo))),
        ('adn_smoke', case when m.humo >= 5 then m.bias >= 1.5 end, array[[m.bias, 1.5, 4]], m.humo, jsonb_build_array(jsonb_build_object('m', 'humo_sesgo', 'v', round(m.bias, 2), 'd', m.humo))),
        ('adn_protagonist', case when m.issues >= 5 then m.covers >= 3 and m.covers >= 0.50 * m.issues end, array[[m.covers::numeric / nullif(m.issues, 0), 0.50, 0.90]],
           m.issues, jsonb_build_array(jsonb_build_object('m', 'portadas', 'v', m.covers, 'd', m.issues))),
        ('adn_millionaire', m.vm >= 120 and q.vm >= 75, array[[m.vm, 120, 250], [q.vm, 75, 98]], m.nv, jsonb_build_array(jsonb_build_object('m', 'valor', 'v', m.vm, 'd', m.nv))),
        ('adn_toxicasset', case when m.nds >= 5 then m.dsport <= -10 and m.dsport <= -m.nds end, array[[m.dsport / nullif(m.nds, 0), -1, -5]],
           m.nds, jsonb_build_array(jsonb_build_object('m', 'valor_deportivo', 'v', m.dsport, 'd', m.nds))),
        ('adn_collector', m.trophies >= 10 and q.tr >= 75, array[[m.trophies, 10, 40], [q.tr, 75, 98]], m.trophies,
           jsonb_build_array(jsonb_build_object('m', 'trofeos', 'v', m.trophies, 'd', null)))
      ) v(id, ok, sig, obs, ev)
    union all
    -- Chapas (§5.3): jornadas con la chapa, no asignaciones. Las de manos, solo a porteros.
    select m.player_id, c.id, b.h >= 3 and b.h >= 0.50 * m.np and (m.gk or c.badge not in ('mantequilla', 'manos_hierro')),
           array[[b.h::numeric / m.np, 0.50, 0.90]], m.np, jsonb_build_array(jsonb_build_object('m', 'chapa:' || c.badge, 'v', b.h, 'd', m.np))
      from m join public.adn_catalog_def() c on c.badge is not null
      cross join lateral (select coalesce((m.badges->>c.badge)::int, 0) h) b
  )
  select r.player_id, r.id, s.raw, case when s.raw is null and r.ok then null else r.ok end, r.obs, r.ev
    from r join public.adn_catalog_def() c on c.id = r.id and c.enabled
    cross join lateral (select case when bool_and(r.sig[i][1] is not null) then
                                 avg(least(100, greatest(0, 60 + 40 * (r.sig[i][1] - r.sig[i][2]) / (r.sig[i][3] - r.sig[i][2])))) end raw
                          from generate_subscripts(r.sig, 1) i) s
$$;

-- 6. Estabilidad (S17 §8) de un puesto en un corte ya puntuado. stale = falta el dato del vigente: se mantiene sin contar como cambio.
-- shortcut: un empate exacto entre dos aspirantes lo decide el orden del catálogo, no la cobertura de la fuente; revisar si llega a pasar.
create function public.adn_pick(p_pub uuid, p_prev uuid, p_player uuid, p_current text, p_pend text, p_pend_n int, p_not_family text,
                                out id text, out score numeric, out pend text, out pend_n int, out stale boolean)
language plpgsql stable security definer set search_path = '' as $$
declare c record; l record; v_n int;
begin
  pend_n := 0; stale := false;
  select s.score, s.ok into c from public.adn_scores s where s.publication_id = p_pub and s.player_id = p_player and s.archetype = p_current;
  if p_current is not null and c.ok is null then
    id := p_current; pend := p_pend; pend_n := coalesce(p_pend_n, 0); stale := true;
    return;
  end if;
  select s.archetype, s.score, s.obs into l
    from public.adn_scores s join public.adn_catalog_def() d on d.id = s.archetype
   where s.publication_id = p_pub and s.player_id = p_player and s.ok and s.score >= 60 and d.family is distinct from p_not_family
   order by s.score desc, (s.archetype = p_current) desc nulls last, d.ord limit 1;
  if p_current is null or not c.ok or c.score < 60 then -- primera identidad o requisito perdido: ya
    id := l.archetype; score := l.score;
    return;
  end if;
  id := p_current; score := c.score;
  if l.archetype is distinct from p_current and l.score - c.score >= 10 then
    v_n := case when p_pend = l.archetype then p_pend_n else 0 end
           + (l.obs > coalesce((select s.obs from public.adn_scores s where s.publication_id = p_prev and s.player_id = p_player
                                   and s.archetype = l.archetype), 0))::int; -- sin observación nueva no confirma
    if v_n >= 2 then id := l.archetype; score := l.score;
    elsif v_n = 1 then pend := l.archetype; pend_n := 1;
    end if;
  end if;
end $$;

-- 7. Publica el siguiente corte de la temporada, si toca: cada 3 partidos de liga y uno final. true = ha publicado.
-- Quien llama tiene el bloqueo asesor 'adn'; unique (season_id, seq) es la segunda barrera.
create function public.adn_publish(p_season smallint, p_silent boolean) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_version constant int := 1; -- subirla al cambiar reglas o anclas: con otra versión no se mezcla el histórico
  v_n int; v_last int; v_seq int; v_upto int; v_over boolean; v_pub uuid; v_prior uuid;
  v_player uuid; v_family text; v_state text; v_ev jsonb; prev record; a record; b record;
begin
  select count(*) into v_n from public.adn_matches(p_season);
  select coalesce(max(p.upto), 0), coalesce(max(p.seq), 0) into v_last, v_seq from public.adn_publications p where p.season_id = p_season;
  if v_n < v_last or v_n = 0 then return false; end if; -- un partido retirado no deshace lo publicado
  -- season_over(), para cualquier temporada: la anterior también se cierra si el cron llegó tarde.
  v_over := not exists (select 1 from public.matches m join public.season_windows() s on s.id = p_season and m.played_on >= s.lo and m.played_on < s.hi
                         where not m.cancelled and (not m.finished or m.played_on > current_date or coalesce(m.voting_closes_at > now(), false)));
  if v_n < v_last + 3 and not (v_over and v_n > v_last) then
    if v_over then -- el último corte ya lo cubre todo: es el final, sin repetirlo
      update public.adn_publications p set final = true where p.season_id = p_season and p.seq = v_seq and not p.final;
    end if;
    return false;
  end if;
  v_upto := least(v_last + 3, v_n);
  insert into public.adn_publications (season_id, seq, upto, through_match, final, version, silent)
  select p_season, v_seq + 1, v_upto, x.match_id, v_over and v_upto = v_n, v_version, p_silent from public.adn_matches(p_season) x where x.ord = v_upto
  on conflict (season_id, seq) do nothing returning id into v_pub;
  if v_pub is null then return false; end if;
  update public.adn_publications p set final = false where p.season_id = p_season and p.id <> v_pub and p.final;

  -- 80/20 con el bruto (sin mezclar) del corte final de la temporada inmediatamente anterior.
  select p.id into v_prior from public.adn_publications p
   where p.final and p.version = v_version
     and p.season_id = (select w.id from public.season_windows() w
                         where w.starts_on < (select s.starts_on from public.seasons s where s.id = p_season) order by w.starts_on desc limit 1);
  insert into public.adn_scores (publication_id, player_id, archetype, raw, score, ok, obs, ev)
  select v_pub, e.player_id, e.archetype, e.raw, case when o.raw is null then e.raw else 0.8 * e.raw + 0.2 * o.raw end, e.ok, e.obs, e.ev
    from public.adn_eval(p_season, v_upto) e
    left join public.adn_scores o on o.publication_id = v_prior and o.player_id = e.player_id and o.archetype = e.archetype;

  for v_player in select p.id from public.players p where p.active and not p.pending order by p.id loop
    select s.* into prev from public.adn_states s join public.adn_publications p on p.id = s.publication_id
     where s.player_id = v_player and p.season_id = p_season order by p.seq desc limit 1;
    select * into a from public.adn_pick(v_pub, prev.publication_id, v_player, prev.primary_id, prev.pend_primary, prev.pend_primary_n, null);
    select d.family into v_family from public.adn_catalog_def() d where d.id = a.id;
    -- Sin principal no hay secundario; si el nuevo principal es de su familia, se reelige.
    select * into b from public.adn_pick(v_pub, prev.publication_id, v_player,
      (select d.id from public.adn_catalog_def() d where d.id = prev.secondary_id and d.family <> v_family),
      prev.pend_secondary, prev.pend_secondary_n, v_family) x where a.id is not null;
    v_state := case when a.stale then 'desactualizado' when a.id is not null then 'consolidado'
                    when exists (select 1 from public.adn_scores s where s.publication_id = v_pub and s.player_id = v_player) then 'sin_dominante'
                    else 'evaluacion' end;
    if a.stale then v_ev := prev.evidence;
    else -- hasta 3 pruebas sin repetir métrica, alternando principal y secundario
      select coalesce(jsonb_agg(y.e || jsonb_build_object('a', y.archetype) order by y.i, y.sec), '[]') into v_ev
        from (select z.* from (select t.e, t.i, s.archetype, s.archetype = b.id sec, row_number() over (partition by t.e->>'m' order by t.i, s.archetype = b.id) dup
                                 from public.adn_scores s cross join lateral jsonb_array_elements(s.ev) with ordinality t(e, i)
                                where s.publication_id = v_pub and s.player_id = v_player and s.archetype in (a.id, b.id)) z
               where z.dup = 1 order by z.i, z.sec limit 3) y;
    end if;
    insert into public.adn_states (publication_id, player_id, state, primary_id, secondary_id, primary_score, secondary_score, evidence,
                                   pend_primary, pend_primary_n, pend_secondary, pend_secondary_n)
    values (v_pub, v_player, v_state, a.id, b.id, case when a.stale then prev.primary_score else a.score end,
            case when b.stale then prev.secondary_score else b.score end, v_ev, a.pend, a.pend_n, b.pend, coalesce(b.pend_n, 0));
  end loop;
  return true;
end $$;

-- 8. Gancho del cron. Un corte por llamada (la API corta a los 8 s); si hay atraso, el resto en las siguientes.
create or replace function public.adn_sync() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_season smallint;
begin
  -- Sin sesión de miembro las fuentes salen vacías y se publicaría un corte en blanco.
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('adn', 0)) then return; end if;
  for v_season in
    select w.id from public.season_windows() w
     where w.id = (select c.id from public.current_season() c)
        or (exists (select 1 from public.adn_publications p where p.season_id = w.id)
            and not exists (select 1 from public.adn_publications p where p.season_id = w.id and p.final))
     order by w.starts_on
  loop
    if public.adn_publish(v_season, false) then return; end if;
  end loop;
end $$;

-- 9. Corrección de datos: rehace todos los cortes de una temporada en silencio. Devuelve cuántos.
-- shortcut: todos en una llamada (unos 0,6 s por corte): si pasa de los 8 s de la API se deshace entera; lanzarla entonces desde SQL.
create function public.adn_rebuild(p_season smallint) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare v_n int := 0;
begin
  if not public.is_admin() then raise exception 'solo admin' using errcode = '42501'; end if;
  if not exists (select 1 from public.seasons s where s.id = p_season) then raise exception 'temporada desconocida' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('adn', 0));
  delete from public.adn_publications p where p.season_id = p_season;
  while public.adn_publish(p_season, true) loop v_n := v_n + 1; end loop;
  return v_n;
end $$;

revoke all on function public.adn_catalog_def(), public.adn_matches(smallint), public.adn_metrics(smallint, int), public.adn_eval(smallint, int),
  public.adn_pick(uuid, uuid, uuid, text, text, int, text), public.adn_publish(smallint, boolean), public.adn_sync(), public.adn_rebuild(smallint)
  from public, anon, authenticated;
grant execute on function public.adn_rebuild(smallint) to authenticated;

-- 10. Cortes ya cumplidos de la temporada en curso, en silencio. Sin handler a propósito: si falla, se deshace entera.
-- Sin admin activo no hay sesión posible: los hará el cron.
set local statement_timeout = 0;
do $$
declare v_admin uuid;
begin
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  perform public.adn_rebuild(c.id) from public.current_season() c;
end $$;
