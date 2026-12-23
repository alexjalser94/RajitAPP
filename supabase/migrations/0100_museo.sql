-- 0100: Museo del club. Premios automáticos de temporada (25 claves: 23 premios + Los 7 Magníficos/Jinetes),
-- certificación por el admin (congela el palmarés) y Galería de leyendas. Valor DERIVADO de datos visibles
-- (global_score/perf_rows/stat_rows/target_scores con k >= 3 y votación cerrada, match_reports, attendance,
-- matches, market_ledger). Nunca ratings/award_votes/month_votes/ballots/private.*. Sin excepción de anonimato.
-- Depende de 0098 (seasons, season_windows) y 0099 (global_score): todas las referencias a temporadas pasan por
-- season_window(); global_score solo se usa en museum_compute (CTE gs/pv).

create table public.museum_certifications (
  season_id smallint primary key references public.seasons on delete cascade,
  certified_at timestamptz not null default now(),
  certified_by uuid references public.players on delete set null
);
alter table public.museum_certifications enable row level security;
revoke all on public.museum_certifications from public, anon, authenticated;

-- winner_ids '{}' = desierto. metric = valor público del ganador (null en source 'vote': nunca recuentos).
-- shame = premio de la vergüenza (lo fija quien inserta: museum_params o gala_params).
create table public.season_award_results (
  season_id smallint not null references public.seasons on delete cascade,
  award_key text not null,
  source text not null check (source in ('auto', 'vote')),
  winner_ids uuid[] not null default '{}',
  nominee_ids uuid[] not null default '{}',
  metric numeric,
  sort int not null default 0,
  shame boolean not null default false,
  revealed_at timestamptz,
  primary key (season_id, award_key),
  check (source = 'auto' or metric is null)
);
alter table public.season_award_results enable row level security;
revoke all on public.season_award_results from public, anon, authenticated;

create function public.museum_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"version":1,"min_pct":0.5,"min_matches":5,"podium":3,"group":7,"max_shared":3,"max_nominees":5,"dt_min":3,
    "regular_note":6,"cards":{"yellow":1,"red":3},"badge_awards":[],
    "fame":["balon_oro","balon_plata","balon_bronce","bota_oro","guante_seda","rey_mvp","dandy_oro","el_diamante","el_regular",
            "el_incondicional","fair_play","pizarra_oro","iman_oro","revelacion","los_7_magnificos"],
    "shame":["balon_plomo","balon_madera","balon_carton","cono_oro","wallapop","ruleta_rusa","iman_mierda","pizarra_carton",
             "fraude_anual","los_7_jinetes"],
    "sort":["balon_bronce","balon_plata","bota_oro","guante_seda","rey_mvp","dandy_oro","el_diamante","el_regular","el_incondicional",
            "fair_play","pizarra_oro","iman_oro","revelacion","balon_carton","balon_madera","cono_oro","wallapop","ruleta_rusa",
            "iman_mierda","pizarra_carton","fraude_anual","los_7_magnificos","los_7_jinetes","balon_plomo","balon_oro"],
    "legends":{"leyenda_club":100,"bicentenario":200,"centenario_gol":100,"maestro_pase":100,"elegido_eterno":25,"dandy_legendario":25,
      "leyenda_banquillo":25,"dinastia_oro":3,"patrimonio_club":5,"inmortal":10,"cono_honorifico":25,"patrimonio_fracaso":3,
      "antifutbolista":250,"agente_doble":10,"enemigo_penalti":10,"carnicero":10,"maldicion_eterna":10},
    "legend_shame":["cono_honorifico","patrimonio_fracaso","antifutbolista","agente_doble","enemigo_penalti","carnicero","maldicion_eterna"]}'::jsonb
$$;
revoke execute on function public.museum_params() from public, anon, authenticated;

-- ÚNICO punto que lee las temporadas de 0098. Rango [d_from, d_to] inclusivo (la primera empieza en -infinity y la
-- última acaba en infinity, como season_windows); team_matches/last_match = partidos publicados, terminados, no
-- cancelados y con results_visible del rango; prev_season = temporada anterior (null en la primera).
create function public.season_window(p_season int)
returns table (d_from date, d_to date, last_match uuid, team_matches int, label text, ends_on date, prev_season smallint)
language sql stable security definer set search_path = '' as $$
  with sw as materialized (
    select x.id, x.label, x.ends_on, x.lo, x.hi, lag(x.id) over (order by x.starts_on) prev
      from public.season_windows() x
  ), w as (select * from sw where sw.id = p_season),
  tm as (
    select m.id, m.played_on, m.jornada from public.matches m, w
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
       and m.played_on >= w.lo and m.played_on < w.hi
  )
  select w.lo, case when w.hi = 'infinity'::date then 'infinity'::date else w.hi - 1 end,
         (select tm.id from tm order by tm.played_on desc, tm.jornada desc nulls first, tm.id desc limit 1),
         (select count(*)::int from tm), w.label, w.ends_on, w.prev
    from w
$$;
revoke execute on function public.season_window(int) from public, anon, authenticated;

-- Ganadores y nominados de los 25 premios automáticos. Nominados ordenados por player_id (nunca por métrica).
create function public.museum_compute(p_season int)
returns table (award_key text, winner_ids uuid[], nominee_ids uuid[], metric numeric)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.museum_params() p),
  w as materialized (select * from public.season_window(p_season)),
  ok as materialized (select pl.id from public.players pl where pl.active and not pl.pending and pl.user_id is not null),
  gs as materialized (
    select g.player_id, g.matches, g.n, g.p, g.c, g.s
      from w cross join prm cross join lateral public.global_score(w.d_from, w.d_to) g
      join ok on ok.id = g.player_id
     where g.matches >= greatest((prm.p->>'min_matches')::int, ceil((prm.p->>'min_pct')::numeric * w.team_matches))
  ),
  pv as materialized (  -- temporada anterior con su propia elegibilidad (vacío en la primera)
    select g.player_id, g.n
      from w cross join prm cross join lateral public.season_window(w.prev_season) pw
      cross join lateral public.global_score(pw.d_from, pw.d_to) g
     where g.matches >= greatest((prm.p->>'min_matches')::int, ceil((prm.p->>'min_pct')::numeric * pw.team_matches))
  ),
  kk as (select least((prm.p->>'podium')::int, count(gs.player_id)::int / 2) k, least((prm.p->>'group')::int, count(gs.player_id)::int / 2) g
           from prm left join gs on true group by prm.p),
  fame as (select gs.player_id, gs.s, rank() over (order by gs.s desc, gs.n desc, gs.p desc, gs.c desc) rk from gs),
  shame as (
    select gs.player_id, gs.s, rank() over (order by gs.s, gs.n, gs.p, gs.c) rk from gs
     where gs.player_id not in (select f.player_id from fame f, kk where f.rk <= kk.k)
  ),
  mag as (select f.player_id, f.rk from fame f, kk where f.rk <= kk.g),
  jin as (
    select x.player_id from (
      select gs.player_id, rank() over (order by gs.s, gs.n, gs.p, gs.c) rk from gs
       where gs.player_id not in (select mag.player_id from mag)) x, kk
     where x.rk <= kk.g
  ),
  tmw as materialized (
    select m.id, m.played_on from public.matches m, w
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
       and m.played_on between w.d_from and w.d_to
  ),
  sr as materialized (select s.* from public.stat_rows() s join tmw on tmw.id = s.match_id join ok on ok.id = s.target_id),
  rep as materialized (select r.* from public.match_reports r join tmw on tmw.id = r.match_id join ok on ok.id = r.player_id),
  pr as materialized (select x.* from public.perf_rows() x join tmw on tmw.id = x.match_id),
  pj as materialized (
    select a.player_id, count(*)::int pj, min(tmw.played_on) first_on
      from public.attendance a join tmw on tmw.id = a.match_id
     where a.role = 'played' group by a.player_id
  ),
  ml as materialized (
    select distinct on (l.player_id) l.player_id, l.value_after
      from public.market_ledger(null) l, w
     where l.played_on <= w.d_to
     order by l.player_id, l.played_on desc, l.jornada desc nulls first, l.match_id desc
  ),
  ge as materialized (  -- objetivos de temporada pagados hasta el cierre (gancho de 0099, real desde 0103): fuera
    select g.player_id, sum(g.delta) d from w cross join lateral public.goal_paid(null, w.d_to) g group by g.player_id
  ),
  dt as materialized (
    select t.target_id, avg(t.avg_score) av, count(*)::int nm
      from public.target_scores(null) t join tmw on tmw.id = t.match_id join ok on ok.id = t.target_id
     where t.kind = 'coach' and t.n_ratings >= public.anon_threshold()
     group by t.target_id having count(*) >= (select (prm.p->>'dt_min')::int from prm)
  ),
  -- (clave, jugador, orden: mayor gana, desempate: mayor gana, valor público)
  cnt (k, pid, x, tb, v) as (
    select 'bota_oro', rep.player_id, sum(rep.goals)::numeric, 0::numeric, sum(rep.goals)::numeric
      from rep group by rep.player_id having sum(rep.goals) > 0
    union all
    select 'guante_seda', rep.player_id, sum(rep.assists), 0, sum(rep.assists)
      from rep group by rep.player_id having sum(rep.assists) > 0
    union all
    select 'rey_mvp', sr.target_id, count(*) filter (where sr.mvp), 0, count(*) filter (where sr.mvp)
      from sr group by sr.target_id having count(*) filter (where sr.mvp) > 0
    union all
    select 'dandy_oro', sr.target_id, count(*) filter (where sr.dandy), 0, count(*) filter (where sr.dandy)
      from sr group by sr.target_id having count(*) filter (where sr.dandy) > 0
    union all
    select 'cono_oro', sr.target_id, count(*) filter (where sr.vaya_dia), 0, count(*) filter (where sr.vaya_dia)
      from sr group by sr.target_id having count(*) filter (where sr.vaya_dia) > 0
    union all
    select 'iman_oro', sr.target_id, sum(sr.pos_badges), 0, sum(sr.pos_badges)
      from sr group by sr.target_id having sum(sr.pos_badges) > 0
    union all
    select 'iman_mierda', sr.target_id, sum(sr.neg_badges), 0, sum(sr.neg_badges)
      from sr group by sr.target_id having sum(sr.neg_badges) > 0
    union all
    select 'el_regular', gs.player_id, round(100.0 * count(*) filter (where pr.score >= (prm.p->>'regular_note')::numeric) / count(*), 2),
           count(*), round(100.0 * count(*) filter (where pr.score >= (prm.p->>'regular_note')::numeric) / count(*), 2)
      from gs join pr on pr.player_id = gs.player_id cross join prm
     group by gs.player_id, prm.p having count(*) filter (where pr.score >= (prm.p->>'regular_note')::numeric) > 0
    union all
    select 'el_incondicional', gs.player_id, round(100.0 * pj.pj / d.n, 2), pj.pj, round(100.0 * pj.pj / d.n, 2)
      from gs join pj on pj.player_id = gs.player_id
      cross join lateral (select count(*) n from tmw where tmw.played_on >= pj.first_on) d
    union all
    select 'fair_play', gs.player_id, -sum(c.pts), count(*), sum(c.pts)
      from gs join rep on rep.player_id = gs.player_id cross join prm
      cross join lateral (select rep.yellow_cards * (prm.p#>>'{cards,yellow}')::numeric
                                 + rep.red_card::int * (prm.p#>>'{cards,red}')::numeric pts) c
     group by gs.player_id, prm.p having count(*) >= (prm.p->>'min_matches')::int
    union all
    select 'ruleta_rusa', gs.player_id, sum(c.pts), count(*), sum(c.pts)
      from gs join rep on rep.player_id = gs.player_id cross join prm
      cross join lateral (select rep.yellow_cards * (prm.p#>>'{cards,yellow}')::numeric
                                 + rep.red_card::int * (prm.p#>>'{cards,red}')::numeric pts) c
     group by gs.player_id, prm.p having count(*) >= (prm.p->>'min_matches')::int and sum(c.pts) > 0
    union all
    -- ponytail: restar lo pagado es aproximado si el ledger tocó el suelo de 0 €.
    select 'el_diamante', gs.player_id, v.x, 0, v.x
      from gs left join ml on ml.player_id = gs.player_id left join ge on ge.player_id = gs.player_id
      cross join lateral (select coalesce(ml.value_after, 100) - coalesce(ge.d, 0) x) v
    union all
    select 'wallapop', gs.player_id, -v.x, 0, v.x
      from gs left join ml on ml.player_id = gs.player_id left join ge on ge.player_id = gs.player_id
      cross join lateral (select coalesce(ml.value_after, 100) - coalesce(ge.d, 0) x) v
    union all
    select 'pizarra_oro', dt.target_id, dt.av, dt.nm, round(dt.av, 2) from dt
    union all
    select 'pizarra_carton', dt.target_id, -dt.av, dt.nm, round(dt.av, 2) from dt
     where dt.av < (select max(d2.av) from dt d2)
    union all
    select 'revelacion', gs.player_id, gs.n - pv.n, 0, round(gs.n - pv.n, 2)
      from gs join pv on pv.player_id = gs.player_id where gs.n > pv.n
    union all
    select 'fraude_anual', gs.player_id, pv.n - gs.n, 0, round(gs.n - pv.n, 2)
      from gs join pv on pv.player_id = gs.player_id where gs.n < pv.n
  ),
  rk as (select c.*, rank() over (partition by c.k order by c.x desc, c.tb desc) r from cnt c),
  agg as (
    select rk.k, count(*) filter (where rk.r = 1) nw, count(*) filter (where rk.r <= 3) nn,
           array_agg(rk.pid order by rk.pid) filter (where rk.r = 1) w1,
           array_agg(rk.pid order by rk.pid) filter (where rk.r <= 3) n3,
           max(rk.v) filter (where rk.r = 1) mv
      from rk group by rk.k
  ),
  res (k, w, nom, mv) as (
    select agg.k,
           case when agg.nw <= (prm.p->>'max_shared')::int then agg.w1 end,
           case when agg.nn <= (prm.p->>'max_nominees')::int then agg.n3 end,
           case when agg.nw <= (prm.p->>'max_shared')::int then agg.mv end
      from agg cross join prm
    union all  -- balones de la fama: posición 1/2/3 si cabe en el podio k (con 1,1,3 la plata queda desierta)
    select b.k,
           array_agg(f.player_id order by f.player_id) filter (where f.rk = b.pos and b.pos <= kk.k),
           array_agg(f.player_id order by f.player_id) filter (where f.rk <= kk.k),
           max(f.s) filter (where f.rk = b.pos and b.pos <= kk.k)
      from (values ('balon_oro', 1), ('balon_plata', 2), ('balon_bronce', 3)) b(k, pos)
      cross join kk left join fame f on true
     group by b.k
    union all  -- balones de la vergüenza, sin el podio de la fama
    select b.k,
           array_agg(f.player_id order by f.player_id) filter (where f.rk = b.pos and b.pos <= kk.k),
           array_agg(f.player_id order by f.player_id) filter (where f.rk <= kk.k),
           max(f.s) filter (where f.rk = b.pos and b.pos <= kk.k)
      from (values ('balon_plomo', 1), ('balon_madera', 2), ('balon_carton', 3)) b(k, pos)
      cross join kk left join shame f on true
     group by b.k
    union all
    select 'los_7_magnificos', array_agg(mag.player_id order by mag.player_id), array_agg(mag.player_id order by mag.player_id), null::numeric
      from mag
    union all
    select 'los_7_jinetes', array_agg(jin.player_id order by jin.player_id), array_agg(jin.player_id order by jin.player_id), null::numeric
      from jin
  )
  -- Nominados que coinciden con los ganadores (o menos de 2) los adelantarían antes de la gala: '{}'.
  select k.key, coalesce(res.w, '{}'::uuid[]),
         case when cardinality(res.nom) >= 2 and res.nom is distinct from coalesce(res.w, '{}'::uuid[])
              then res.nom else '{}'::uuid[] end,
         case when cardinality(coalesce(res.w, '{}'::uuid[])) > 0 then res.mv end
    from prm cross join lateral jsonb_array_elements_text((prm.p->'fame') || (prm.p->'shame')) k(key)
    left join res on res.k = k.key
$$;
revoke execute on function public.museum_compute(int) from public, anon, authenticated;

-- Una fila por leyenda alcanzada. match_id = partido en que el acumulado cruzó el umbral; las de temporada usan el
-- último partido de esa temporada y SOLO premios revelados.
create function public.legend_rows()
returns table (player_id uuid, legend_key text, shame boolean, value numeric, match_id uuid, played_on date)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.museum_params() p),
  ok as materialized (select pl.id from public.players pl where pl.active and not pl.pending and pl.user_id is not null),
  mv as materialized (select m.id, m.played_on, m.jornada, m.goals_for, m.goals_against, m.coach_player_id
                        from public.matches m where m.published and m.finished and not m.cancelled),
  ev (pid, src, mid, played_on, jornada, amt) as materialized (
    select a.player_id, 'pj', mv.id, mv.played_on, mv.jornada, 1::numeric
      from public.attendance a join mv on mv.id = a.match_id where a.role = 'played'
    union all
    select r.player_id, x.src, mv.id, mv.played_on, mv.jornada, x.amt
      from public.match_reports r join mv on mv.id = r.match_id
      cross join lateral (values ('goals', r.goals::numeric), ('assists', r.assists::numeric), ('og', r.own_goals::numeric),
                                 ('pm', r.pen_missed::numeric), ('red', (r.red_card and r.red_reason = 'patada')::int::numeric)) x(src, amt)
     where x.amt > 0
    union all
    select s.target_id, x.src, mv.id, mv.played_on, mv.jornada, x.amt
      from public.stat_rows() s join mv on mv.id = s.match_id
      cross join lateral (values ('mvp', s.mvp::int::numeric), ('dandy', s.dandy::int::numeric),
                                 ('vaya', s.vaya_dia::int::numeric), ('neg', s.neg_badges::numeric)) x(src, amt)
     where x.amt > 0
    union all
    select mv.coach_player_id, 'dtwin', mv.id, mv.played_on, mv.jornada, 1
      from mv where mv.coach_player_id is not null and mv.goals_for > mv.goals_against
  ),
  run as (
    select ev.*, sum(ev.amt) over (partition by ev.pid, ev.src order by ev.played_on, ev.jornada nulls last, ev.mid
                                   rows unbounded preceding) acc,
           sum(ev.amt) over (partition by ev.pid, ev.src) tot
      from ev join ok on ok.id = ev.pid
  ),
  lmap (lkey, src) as (values ('leyenda_club', 'pj'), ('bicentenario', 'pj'), ('centenario_gol', 'goals'), ('maestro_pase', 'assists'),
                              ('elegido_eterno', 'mvp'), ('dandy_legendario', 'dandy'), ('leyenda_banquillo', 'dtwin'),
                              ('cono_honorifico', 'vaya'), ('antifutbolista', 'neg'), ('agente_doble', 'og'),
                              ('enemigo_penalti', 'pm'), ('carnicero', 'red')),
  hits as (
    select distinct on (run.pid, lmap.lkey) run.pid, lmap.lkey, run.tot, run.mid, run.played_on
      from run join lmap on lmap.src = run.src cross join prm
     where run.acc >= (prm.p->'legends'->>lmap.lkey)::numeric
     order by run.pid, lmap.lkey, run.played_on, run.jornada nulls last, run.mid
  ),
  sw as materialized (
    select s.id, w.d_from, w.d_to, w.last_match, w.team_matches, lm.played_on last_on
      from public.seasons s cross join lateral public.season_window(s.id) w
      left join public.matches lm on lm.id = w.last_match
  ),
  sa as materialized (
    select r.season_id, u.pid, r.award_key, r.shame
      from public.season_award_results r cross join lateral unnest(r.winner_ids) u(pid)
     where r.revealed_at is not null
  ),
  -- hechos de temporada: (jugador, leyenda, temporada); se cuenta la N-ésima temporada por orden de inicio
  sev (pid, lkey, season_id) as (
    select sa.pid, 'dinastia_oro', sa.season_id from sa where sa.award_key = 'balon_oro'
    union all
    select sa.pid, 'patrimonio_fracaso', sa.season_id from sa where sa.award_key = 'balon_plomo'
    union all
    select a.player_id, 'patrimonio_club', sw.id
      from sw join mv on mv.played_on between sw.d_from and sw.d_to and public.results_visible(mv.id)
      join public.attendance a on a.match_id = mv.id and a.role = 'played'
     where sw.team_matches > 0
     group by a.player_id, sw.id, sw.team_matches
    having count(*) >= ceil(0.5 * sw.team_matches)
    union all  -- premio distinto: cuenta en la temporada en que se ganó por primera vez
    select f.pid, case when f.shame then 'maldicion_eterna' else 'inmortal' end, f.season_id
      from (select distinct on (sa.pid, sa.award_key) sa.pid, sa.award_key, sa.shame, sa.season_id
              from sa join sw on sw.id = sa.season_id
             order by sa.pid, sa.award_key, sw.d_from) f
  ),
  sev_n as (
    select sev.pid, sev.lkey, sw.last_match, sw.last_on,
           row_number() over (partition by sev.pid, sev.lkey order by sw.d_from) rn,
           count(*) over (partition by sev.pid, sev.lkey) tot
      from sev join sw on sw.id = sev.season_id join ok on ok.id = sev.pid
  )
  select h.pid, h.lkey, h.lkey in (select jsonb_array_elements_text(prm.p->'legend_shame')), h.tot, h.mid, h.played_on
    from hits h cross join prm
  union all
  select s.pid, s.lkey, s.lkey in (select jsonb_array_elements_text(prm.p->'legend_shame')), s.tot::numeric, s.last_match, s.last_on
    from sev_n s cross join prm
   where s.rn = (prm.p->'legends'->>s.lkey)::int
$$;
revoke execute on function public.legend_rows() from public, anon, authenticated;

-- Ganchos que 0101 (gala) redefine: estado de la gala, visibilidad de nominados y discursos de un premio.
create function public.museum_gala_status(p_season int) returns text
language sql stable security definer set search_path = '' as $$ select null::text $$;
revoke execute on function public.museum_gala_status(int) from public, anon, authenticated;

create function public.museum_nominees_visible(p_season int) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.season_award_results r where r.season_id = p_season and r.revealed_at is not null)
$$;
revoke execute on function public.museum_nominees_visible(int) from public, anon, authenticated;

create function public.museum_speeches(p_season int, p_key text) returns jsonb
language sql stable security definer set search_path = '' as $$ select '[]'::jsonb $$;
revoke execute on function public.museum_speeches(int, text) from public, anon, authenticated;

-- Personas (orden por nombre visible; jugadores borrados desaparecen).
create function public.museum_people(p_ids uuid[]) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('player_id', pl.id, 'display_name', pl.display_name, 'avatar_path', pl.avatar_path)
                            order by pl.display_name, pl.id), '[]'::jsonb)
    from public.players pl where pl.id = any(p_ids)
$$;
revoke execute on function public.museum_people(uuid[]) from public, anon, authenticated;

-- Un premio para mostrar. Antes de revelarse NO existen las claves winners/metric/deserted/speeches.
create function public.museum_award_json(p_season int, p_key text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('key', r.award_key, 'source', r.source, 'sort', r.sort, 'shame', r.shame,
                            'revealed', r.revealed_at is not null)
         || case when public.museum_nominees_visible(p_season)
                 then jsonb_build_object('nominees', public.museum_people(r.nominee_ids)) else '{}'::jsonb end
         || case when r.revealed_at is not null
                 then jsonb_build_object('winners', public.museum_people(r.winner_ids),
                                         'deserted', cardinality(r.winner_ids) = 0,
                                         'speeches', public.museum_speeches(p_season, r.award_key))
                      || case when r.source = 'auto' and r.metric is not null
                              then jsonb_build_object('metric', r.metric) else '{}'::jsonb end
                 else '{}'::jsonb end
    from public.season_award_results r
   where r.season_id = p_season and r.award_key = p_key
$$;
revoke execute on function public.museum_award_json(int, text) from public, anon, authenticated;

create function public.certify_season(p_season int) returns int
language plpgsql security definer set search_path = '' as $$
declare
  v_w record;
  v_n int;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  perform 1 from public.seasons s where s.id = p_season for update;
  if not found then raise exception 'Esa temporada no existe.'; end if;
  select * into v_w from public.season_window(p_season);
  -- La ventana debe estar cerrada: con la última temporada abierta (hasta infinity) los partidos futuros cambiarían
  -- el palmarés certificado. goal_settle (0102) usa el mismo criterio.
  if v_w.d_to = 'infinity'::date or v_w.d_to >= current_date then
    raise exception 'Crea antes la temporada siguiente.';
  end if;
  if v_w.ends_on >= current_date or exists (
       select 1 from public.matches m
        where not m.cancelled and m.played_on between v_w.d_from and v_w.d_to
          and (not m.finished or m.voting_closes_at > now())) then
    raise exception 'La temporada aún no ha terminado.';
  end if;
  if exists (select 1 from public.season_award_results r where r.season_id = p_season and r.revealed_at is not null) then
    raise exception 'El Museo de esa temporada ya está publicado.';
  end if;
  delete from public.season_award_results r where r.season_id = p_season and r.source = 'auto';
  insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, metric, sort, shame)
  select p_season, c.award_key, 'auto', c.winner_ids, c.nominee_ids, c.metric, coalesce(o.ord::int * 10, 999),
         c.award_key in (select jsonb_array_elements_text(public.museum_params()->'shame'))
    from public.museum_compute(p_season) c
    left join jsonb_array_elements_text(public.museum_params()->'sort') with ordinality o(key, ord) on o.key = c.award_key;
  get diagnostics v_n = row_count;
  insert into public.museum_certifications (season_id, certified_at, certified_by)
  values (p_season, now(), public.me())
  on conflict (season_id) do update set certified_at = excluded.certified_at, certified_by = excluded.certified_by;
  return v_n;
end $$;
revoke execute on function public.certify_season(int) from public, anon, authenticated;
grant execute on function public.certify_season(int) to authenticated;

create function public.museum_seasons() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'season_id', s.id, 'label', s.label,
             'certified', c.season_id is not null,
             'published', c.season_id is not null and not exists (
                select 1 from public.season_award_results r where r.season_id = s.id and r.revealed_at is null)
                and exists (select 1 from public.season_award_results r where r.season_id = s.id),
             'gala_status', public.museum_gala_status(s.id)) order by s.starts_on desc), '[]'::jsonb)
      from public.seasons s left join public.museum_certifications c on c.season_id = s.id
  );
end $$;
revoke execute on function public.museum_seasons() from public, anon, authenticated;
grant execute on function public.museum_seasons() to authenticated;

create function public.season_awards(p_season int) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return (
    select coalesce(jsonb_agg(public.museum_award_json(p_season, r.award_key) order by r.sort, r.award_key), '[]'::jsonb)
      from public.season_award_results r
     where r.season_id = p_season
       and exists (select 1 from public.museum_certifications c where c.season_id = p_season)
  );
end $$;
revoke execute on function public.season_awards(int) from public, anon, authenticated;
grant execute on function public.season_awards(int) to authenticated;

create function public.museum_legends() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return (
    with prm as (select public.museum_params() p), lr as materialized (select * from public.legend_rows())
    select coalesce(jsonb_agg(jsonb_build_object(
             'key', l.key, 'shame', l.key in (select jsonb_array_elements_text(prm.p->'legend_shame')),
             'threshold', l.value::numeric,
             'holders', coalesce((
               select jsonb_agg(jsonb_build_object('player_id', lr.player_id, 'display_name', pl.display_name,
                                                   'avatar_path', pl.avatar_path, 'value', lr.value,
                                                   'match_id', lr.match_id, 'played_on', lr.played_on)
                                order by lr.played_on, pl.display_name)
                 from lr join public.players pl on pl.id = lr.player_id where lr.legend_key = l.key), '[]'::jsonb))
           ), '[]'::jsonb)
      from prm cross join lateral jsonb_each_text(prm.p->'legends') l
  );
end $$;
revoke execute on function public.museum_legends() from public, anon, authenticated;
grant execute on function public.museum_legends() to authenticated;
