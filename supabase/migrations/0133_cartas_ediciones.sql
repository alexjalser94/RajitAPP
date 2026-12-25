-- 0133 (v1.0.33): ediciones de carta Headliners y Record Breaker (Cartas v2 §9).
-- Redefine (mismas firmas y grants): card_params (copia de 0112) y card_editions_from (copia de 0112).

-- Sin retroactividad: solo desbloquean partidos con fecha >= momento de aplicar.
create table private.edition_since (since timestamptz not null default now());
alter table private.edition_since enable row level security;
revoke all on private.edition_since from public, anon, authenticated, service_role;
insert into private.edition_since default values;

create or replace function public.card_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"start":60,"w_note":0.50,"w_attr":0.25,"w_bal":0.15,"w_form":0.10,"smooth":5,"cap":25,
    "consolidated":5,"badge_scale":100,"event_scale":15,"bal_scale":100,"bal_dandy":0.5,"heroe_min":6,
    "refs":{"goals":0.5,"assists":0.5,"clean":0.3},
    "rarity":[[95,"galactico"],[85,"oro_elite"],[75,"oro"],[60,"plata"],[50,"bronce"],[40,"madera"],[0,"carton"]],
    "field":{"RIT":{"pos":["pulmon"],"neg":["fundido","tortuga"]},
             "TIR":{"pos":["killer"],"neg":["escopeta","francotirador_palomas"],"ev":"goals"},
             "PAS":{"pos":["equipo","guante_pie","arquitecto"],"neg":["inofensivo","asistencia_rival"],"ev":"assists"},
             "REG":{"pos":["mago"],"neg":["dos_zurdos","control_hormigon"]},
             "DEF":{"pos":["muro","salvador","pulpo"],"neg":["coladero","alergico_defender"]},
             "FIS":{"pos":["pulmon","bombero"],"neg":["fundido"]}},
    "gk":{"EST":{"pos":["salvador","pulpo"],"neg":[]},
          "PAR":{"pos":["manos_hierro"],"neg":["mantequilla"]},
          "SAQ":{"pos":["guante_pie"],"neg":[],"ev":"assists"},
          "REF":{"pos":["pulpo","manos_hierro"],"neg":["mantequilla"]},
          "VEL":{"pos":["pulmon"],"neg":["fundido"]},
          "POS":{"pos":["muro"],"neg":["coladero"],"ev":"clean"}},
    "ed":{"on_fire":90,"frozen":15,"modo_dios":9,"cono_oro":5,"sinverguenza":10,"wallapop":25,"black_friday":-10},
    "editions":["mvp","nvp","dandy","modo_dios","cono_oro","on_fire","frozen","sinverguenza","wallapop",
                "black_friday","winter","redencion","heroe",
                "potm","wotm","tots","wots","leyenda","futuras","balon_oro","agente_007","headliners","record_breaker"],
    "v2":{"comment":"propuesta a calibrar (§15); cambiarla = versión nueva",
      "attrs":{"field":["RIT","TIR","PAS","REG","DEF","FIS"],"gk":["EST","PAR","SAQ","REF","VEL","POS"]},
      "weights":{"DEF":{"RIT":0.15,"TIR":0.05,"PAS":0.15,"REG":0.05,"DEF":0.40,"FIS":0.20},
                 "MED":{"RIT":0.15,"TIR":0.10,"PAS":0.30,"REG":0.25,"DEF":0.10,"FIS":0.10},
                 "DEL":{"RIT":0.20,"TIR":0.35,"PAS":0.10,"REG":0.20,"DEF":0.05,"FIS":0.10},
                 "POR":{"EST":0.25,"PAR":0.30,"SAQ":0.10,"REF":0.20,"VEL":0.05,"POS":0.10}},
      "mix":[0.60,0.40],"band":15,"min_votes":5,"badge_steps":[0.25,0.5,0.75],
      "note_mult":[[9,1.5,0.5],[8,1.25,0.65],[6,1,0.85],[5,1,1],[3,0.85,1.15],[0,0.65,1.25],[-2,0.5,1.5]],
      "level_mult":[[95,0.25,1.75],[85,0.5,1.5],[75,0.75,1.25],[60,1,1],[40,1.25,0.5],[0,1.5,0.25]],
      "ev_cap":2,"delta_cap":3,"d_steps":[0.5,1,2,3],"h_default":6,"h_window":10,"h_provisional":3,
      "map":{"field":{"RIT":{"pos":[],"neg":["tortuga"]},
                      "TIR":{"pos":["killer"],"neg":["escopeta","francotirador_palomas"]},
                      "PAS":{"pos":["equipo","guante_pie","arquitecto"],"neg":["inofensivo","asistencia_rival"]},
                      "REG":{"pos":["mago"],"neg":["dos_zurdos","control_hormigon"]},
                      "DEF":{"pos":["muro","salvador"],"neg":["coladero","alergico_defender"]},
                      "FIS":{"pos":["pulmon"],"neg":["fundido"]}},
             "gk":{"EST":{"pos":["pulpo"],"neg":[]},
                   "PAR":{"pos":["manos_hierro"],"neg":["mantequilla"]},
                   "REF":{"pos":["salvador"],"neg":[]},
                   "POS":{"pos":[],"neg":["coladero"]}}},
      "fifa":["mvp","potm","tots","futuras","winter","moments","leyenda","headliners","record_breaker"]}}'::jsonb
$$;
revoke execute on function public.card_params() from public, anon, authenticated;

create or replace function public.card_editions_from(p_series jsonb)
returns table (player_id uuid, edition text, match_id uuid, played_on date, jornada smallint)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.card_params() p),
  act as (select public.card_activation()::date t),
  ok as materialized (select id from public.players where active and not pending and user_id is not null),
  sx as materialized (
    select cs.*, lag(cs.f) over w pf, lag(cs.vaya) over w pv, lag(cs.overall) over w po,
           count(*) filter (where cs.vaya) over w cv
      from jsonb_to_recordset(p_series) cs(player_id uuid, match_id uuid, played_on date, ord int, overall numeric,
                                           f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
     window w as (partition by cs.player_id order by cs.ord)
  ), pre as (
    select sx.player_id, sx.match_id, sx.mvp,
           rank() over (partition by sx.match_id order by coalesce(sx.po, (prm.p->>'start')::numeric)) rk,
           count(*) over (partition by sx.match_id) cnt
      from sx cross join prm
  ), fm as (select m.id, m.played_on, m.jornada from public.matches m where m.published and m.finished and not m.cancelled
  ), ab as (
    select ms.player_id, ms.match_id,
           row_number() over (partition by ms.player_id order by fm.played_on, fm.jornada nulls last, fm.id) k
      from public.match_signups ms join fm on fm.id = ms.match_id where ms.status = 'absent'
  ), ml as (
    select l.player_id, l.match_id, l.value_after,
           lag(l.value_after) over (partition by l.player_id order by l.played_on, l.jornada nulls last, l.match_id) pv
      from public.market_ledger(null) l
  ), sa as materialized (
    -- 0103: premios del Museo YA revelados (gala); ancla = último partido de su temporada.
    select r.award_key, u.pid, sw.last_match mid
      from public.season_award_results r
      cross join lateral unnest(r.winner_ids) u(pid)
      cross join lateral public.season_window(r.season_id) sw
     where r.revealed_at is not null
       and r.award_key in ('balon_oro', 'los_7_magnificos', 'los_7_jinetes', 'revelacion')
  ), mo as materialized (
    -- 0103: Jugador/Paquete del mes congelados (month_award_results); ancla = último partido del mes.
    select r.last_match mid, a->>'key' k, (h->>'player_id')::uuid pid
      from public.month_award_results r
      cross join lateral jsonb_array_elements(r.awards) a
      cross join lateral jsonb_array_elements(a->'holders') h
     where r.last_match is not null and a->>'key' in ('mejor_puntuacion', 'paquete')
  ), m7 as (
    -- 0103: 7.ª misión cumplida y desclasificada (mismo orden que los trofeos de misiones).
    select x.player_id, x.match_id from (
      select r.player_id, r.match_id,
             row_number() over (partition by r.player_id order by m.played_on, m.jornada nulls last, m.id, r.assignment_id) n
        from public.mission_results(null) r join public.matches m on m.id = r.match_id
       where r.revealed and r.state = 'completed') x
     where x.n = 7
  ), wi as (
    -- 0112: candidatos a Winter (MVP en diciembre-enero); w = invierno (año del enero).
    select sx.player_id, sx.match_id, sx.played_on, extract(year from sx.played_on + interval '1 month') w
      from sx where sx.mvp and extract(month from sx.played_on) in (12, 1)
  ), nt as materialized (
    -- 0133: nota visible (votación cerrada y k >= 3), la misma para Headliners y el récord de nota. No la de la serie.
    select t.target_id player_id, t.match_id, round(t.avg_score, 2) v
      from public.target_scores(null) t join public.visible_match_ids() vm(id) on vm.id = t.match_id
     where t.kind = 'player' and t.n_ratings >= public.anon_threshold()
  ), pg as (
    -- 0133: partidos propios ya visibles; uno sin nota (o < 7,5) corta la racha.
    select a.player_id, fm.id match_id, fm.played_on, nt.v, coalesce(nt.v >= 7.5, false) hi,
           row_number() over (partition by a.player_id order by fm.played_on, fm.jornada nulls last, fm.id) k
      from public.attendance a join fm on fm.id = a.match_id join public.visible_match_ids() vm(id) on vm.id = fm.id
      left join nt on nt.match_id = a.match_id and nt.player_id = a.player_id
     where a.role = 'played'
  ), hl as (
    -- 0133: Headliners = primer partido de cada racha con >= 3 notas y media >= 8.
    select distinct on (y.player_id, y.isl) y.player_id, y.match_id, y.played_on
      from (select x.*, count(*) over w n, avg(x.v) over w av
              from (select pg.*, pg.k - row_number() over (partition by pg.player_id, pg.hi order by pg.k) isl from pg) x
             where x.hi window w as (partition by x.player_id, x.isl order by x.k)) y
     where y.n >= 3 and y.av >= 8
     order by y.player_id, y.isl, y.k
  ), rv as materialized (
    -- 0133: marcas por partido; dueños válidos como en Récords (activos no pendientes).
    select z.player_id, z.match_id, z.stat, z.v, fm.played_on, fm.jornada
      from (select rp.player_id, rp.match_id, s.stat, s.v
              from public.match_reports rp
              cross join lateral (values ('g', rp.goals::numeric), ('a', rp.assists::numeric),
                                         ('ga', (rp.goals + rp.assists)::numeric)) s(stat, v)
            union all select nt.player_id, nt.match_id, 'nota', nt.v from nt) z
      join fm on fm.id = z.match_id
      join public.players p on p.id = z.player_id and p.active and not p.pending
  ), rb as (
    -- 0133: supera estrictamente el máximo de los partidos anteriores (sin máximo previo > 0 no hay récord).
    select rv.player_id, rv.match_id, rv.played_on
      from rv join (
        select g.stat, g.match_id, g.mx,
               max(g.mx) over (partition by g.stat order by g.played_on, g.jornada nulls last, g.match_id
                               rows between unbounded preceding and 1 preceding) prev
          from (select rv.stat, rv.match_id, rv.played_on, rv.jornada, max(rv.v) mx from rv group by 1, 2, 3, 4) g
      ) q on q.stat = rv.stat and q.match_id = rv.match_id and q.mx = rv.v
     where q.mx > q.prev and q.prev > 0
  ), ev as (
    select sx.player_id, 'mvp' e, sx.match_id from sx where sx.mvp
    union all select sx.player_id, 'nvp', sx.match_id from sx where sx.vaya
    union all select sx.player_id, 'dandy', sx.match_id from sx where sx.dandy
    union all select sx.player_id, 'modo_dios', sx.match_id from sx, prm where sx.score >= (prm.p->'ed'->>'modo_dios')::numeric
    union all select sx.player_id, 'cono_oro', sx.match_id from sx, prm where sx.vaya and sx.cv = (prm.p->'ed'->>'cono_oro')::int
    union all select sx.player_id, 'on_fire', sx.match_id from sx, prm
               where sx.f >= (prm.p->'ed'->>'on_fire')::numeric and coalesce(sx.pf < (prm.p->'ed'->>'on_fire')::numeric, true)
    union all select sx.player_id, 'frozen', sx.match_id from sx, prm
               where sx.f < (prm.p->'ed'->>'frozen')::numeric and coalesce(sx.pf >= (prm.p->'ed'->>'frozen')::numeric, true)
    -- 0112: Winter v1 (cada MVP de diciembre) solo antes de la activación (legado)...
    union all select wi.player_id, 'winter', wi.match_id from wi, act
               where extract(month from wi.played_on) = 12 and (act.t is null or wi.played_on < act.t)
    -- ...y v2 = primer MVP de diciembre-enero por invierno, si ese invierno no tiene ya una Winter v1.
    union all select x.player_id, 'winter', x.match_id from (
                select distinct on (wi.player_id, wi.w) wi.player_id, wi.match_id from wi, act
                 where act.t is not null and wi.played_on >= act.t
                   and not exists (select 1 from wi w1 where w1.player_id = wi.player_id and w1.w = wi.w
                                      and extract(month from w1.played_on) = 12 and w1.played_on < act.t)
                 order by wi.player_id, wi.w, wi.played_on, wi.match_id) x
    -- 0112: Moments (nota >= 9 o chilena), una por partido, solo con v2 activa.
    union all select sx.player_id, 'moments', sx.match_id from sx, act
               where act.t is not null and sx.played_on >= act.t
                 and (sx.score >= 9 or exists (select 1 from public.match_reports rp where rp.match_id = sx.match_id
                                                  and rp.player_id = sx.player_id and rp.bicycle_goals > 0))
    union all select sx.player_id, 'redencion', sx.match_id from sx where sx.mvp and sx.pv
    union all select pre.player_id, 'heroe', pre.match_id from pre, prm
               where pre.mvp and pre.rk <= 3 and pre.cnt >= (prm.p->>'heroe_min')::int
    union all select ab.player_id, 'sinverguenza', ab.match_id from ab, prm where ab.k = (prm.p->'ed'->>'sinverguenza')::int
    union all select ml.player_id, 'wallapop', ml.match_id from ml, prm
               where ml.value_after < (prm.p->'ed'->>'wallapop')::numeric and coalesce(ml.pv, 100) >= (prm.p->'ed'->>'wallapop')::numeric
    union all select mm.player_id, 'black_friday', mm.match_id from public.market_moves_sport(null) mm, prm
               where mm.delta <= (prm.p->'ed'->>'black_friday')::numeric
    union all select mo.pid, case mo.k when 'mejor_puntuacion' then 'potm' else 'wotm' end, mo.mid from mo
    union all select sa.pid, case sa.award_key when 'balon_oro' then 'balon_oro' when 'los_7_magnificos' then 'tots'
                                               when 'los_7_jinetes' then 'wots' else 'futuras' end, sa.mid
                from sa where sa.mid is not null
    union all select lu.player_id, 'leyenda', lu.match_id
                from (select distinct on (l.player_id) l.player_id, l.match_id from public.legend_unlocks l
                       where not l.shame order by l.player_id, l.played_on, l.legend_key) lu
    union all select m7.player_id, 'agente_007', m7.match_id from m7
    -- 0133: sin retroactividad, solo si el partido disparador es del corte en adelante.
    union all select u.player_id, u.e, u.match_id
                from (select hl.player_id, 'headliners' e, hl.match_id, hl.played_on from hl
                      union all select rb.player_id, 'record_breaker', rb.match_id, rb.played_on from rb) u
                join private.edition_since es on u.played_on >= es.since::date
  )
  select distinct ev.player_id, ev.e, ev.match_id, fm.played_on, fm.jornada
    from ev join ok on ok.id = ev.player_id join fm on fm.id = ev.match_id cross join act cross join prm
   -- 0112 (§4.2): con v2 activa, una edición FIFA posterior exige carta consolidada en esa fecha; lo anterior es legado.
   -- Las Originals quedan congeladas como en v1.
   where act.t is null or fm.played_on < act.t or not (prm.p->'v2'->'fifa' ? ev.e)
      or exists (select 1 from sx where sx.player_id = ev.player_id and sx.played_on >= act.t and sx.played_on <= fm.played_on)
$$;
revoke execute on function public.card_editions_from(jsonb) from public, anon, authenticated;
