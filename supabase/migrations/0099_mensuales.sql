-- 0099 Premios mensuales automáticos (RajitAwards del mes), DERIVADOS (no se guardan).
-- * Solo datos ya visibles: perf_rows/form_series (0091: stat_rows, votación cerrada, k >= 3, attendance played,
--   no cancelados), badge_rows (0094: agregado con k >= 3 y votación cerrada), match_reports, attendance y
--   market_moves (0089). No lee ninguna tabla de votos, nada en vivo, sin autor ni nº de recibos.
-- * Internas (sin grant): global_score_params, month_params, global_score(p_from, p_to). RPC a miembros:
--   month_awards(p_month). El Jugador/Trozo del mes votados (0067) no cambian.
-- * Se agrupa por played_on: un partido del 31/12 cuya votación cierra el 01/01 cuenta en diciembre.

-- global_score_params/month_params: constantes sin datos; NO son security definer a propósito (sin grants: solo
-- las llaman las funciones definer de abajo).
create function public.global_score_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"w_n":0.60,"w_p":0.25,"w_c":0.15,"p_mvp":3,"p_dandy":1,"p_vaya":3,"p_den":3,
           "c_per_rating":3,"c_neutral":50}'::jsonb
$$;
revoke execute on function public.global_score_params() from public, anon, authenticated;

create function public.month_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"min_floor":2,"min_share":0.5,"main_min_team_matches":2,"main_min_eligible":2,
           "regular_note":6,"disabled":[],
           "badges":{"fantasma":"desaparecido","francotirador":"escopeta","bocachancla":"turra","mecha":"mecha_corta"}}'::jsonb
$$;
revoke execute on function public.month_params() from public, anon, authenticated;

-- S = .60 N + .25 P + .15 C en [0,100]. N = 100(media+2)/12; P = 50 + 50(3 MVP + Dandy - 3 ÑVP)/(3 PJ);
-- C = 50 + 50(pos - neg)/(3 valoraciones), 50 sin valoraciones. Fechas null = sin límite.
create function public.global_score(p_from date, p_to date)
returns table (player_id uuid, matches int, avg_score numeric, mvp int, dandy int, vaya int,
               pos bigint, neg bigint, ratings bigint, n numeric, p numeric, c numeric, s numeric)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.global_score_params() j),
  pr as (select * from public.perf_rows() r
          where r.played_on >= coalesce(p_from, '-infinity'::date) and r.played_on <= coalesce(p_to, 'infinity'::date)),
  a as (select pr.player_id, count(*)::int pj, avg(pr.score) av,
               (count(*) filter (where pr.mvp))::int mv, (count(*) filter (where pr.dandy))::int dd,
               (count(*) filter (where pr.vaya))::int vy,
               sum(pr.pos)::bigint ps, sum(pr.neg)::bigint ng, sum(pr.n)::bigint nr
          from pr group by pr.player_id)
  select a.player_id, a.pj, a.av, a.mv, a.dd, a.vy, a.ps, a.ng, a.nr, x.n, x.p, x.c,
         (prm.j->>'w_n')::numeric * x.n + (prm.j->>'w_p')::numeric * x.p + (prm.j->>'w_c')::numeric * x.c
    from a cross join prm
    cross join lateral (select
      least(100, greatest(0, 100 * (a.av + 2) / 12)) n,
      least(100, greatest(0, 50 + 50 * ((prm.j->>'p_mvp')::numeric * a.mv + (prm.j->>'p_dandy')::numeric * a.dd
                                        - (prm.j->>'p_vaya')::numeric * a.vy)
                                       / ((prm.j->>'p_den')::numeric * a.pj))) p,
      case when a.nr = 0 then (prm.j->>'c_neutral')::numeric
           else least(100, greatest(0, 50 + 50 * (a.ps - a.ng)::numeric / ((prm.j->>'c_per_rating')::numeric * a.nr)))
      end c) x
$$;
revoke execute on function public.global_score(date, date) from public, anon, authenticated;

-- Gancho: dinero de objetivos de temporada (market_extras source 'goal') pagado en partidos de [p_from, p_to]
-- (null = sin límite). Aquí vacío; 0103 lo redefine con season_goal_settlements a la vez que añade la rama 'goal'
-- a market_extras, para que pelotazo/crack del mes y el_diamante/wallapop del Museo (0100) lo resten.
create function public.goal_paid(p_from date, p_to date) returns table (player_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select null::uuid, null::numeric where false
$$;
revoke execute on function public.goal_paid(date, date) from public, anon, authenticated;

create function public.month_awards(p_month date) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_prm jsonb := public.month_params();
  v_today date := (now() at time zone 'Europe/Madrid')::date;
  v_from date; v_to date; v_prev date;
  v_team int; v_pend int; v_open int; v_minm int; v_pteam int; v_pminm int;
  v_same boolean; v_main boolean; v_status text; v_res jsonb;
begin
  if not public.is_member() then return null; end if;
  if p_month is null or extract(day from p_month) <> 1 then
    raise exception 'El mes debe indicarse con su día 1.';
  end if;
  v_from := p_month;
  v_to := (p_month + interval '1 month')::date - 1;
  v_prev := (p_month - interval '1 month')::date;

  select count(*) filter (where m.published and m.finished),
         count(*) filter (where not m.finished or m.played_on > v_today or coalesce(m.voting_closes_at > now(), false)),
         count(*) filter (where not m.finished)
    into v_team, v_pend, v_open
    from public.matches m where not m.cancelled and m.played_on between v_from and v_to;
  select count(*) into v_pteam from public.matches m
   where m.published and m.finished and not m.cancelled and m.played_on between v_prev and v_from - 1;
  v_minm := greatest((v_prm->>'min_floor')::int, ceil(v_team * (v_prm->>'min_share')::numeric)::int);
  v_pminm := greatest((v_prm->>'min_floor')::int, ceil(v_pteam * (v_prm->>'min_share')::numeric)::int);
  v_same := (select s.id from public.season_of(v_from) s) is not distinct from (select s.id from public.season_of(v_prev) s);
  v_status := case when v_team = 0 and v_pend = 0 then 'empty'
                   when v_today > v_to and v_pend = 0 then 'final' else 'provisional' end;

  with ok as (select pl.id, pl.display_name, pl.avatar_path from public.players pl
               where pl.active and not pl.pending and pl.user_id is not null),
  tm as (select m.id from public.matches m
          where m.published and m.finished and not m.cancelled and m.played_on between v_from and v_to),
  gs as materialized (select g.*, g.matches >= v_minm eligible
                        from public.global_score(v_from, v_to) g join ok on ok.id = g.player_id),
  gp as (select g.* from public.global_score(v_prev, v_from - 1) g join ok on ok.id = g.player_id),
  fs as materialized (select f.* from public.form_series() f join ok on ok.id = f.player_id
                       where f.played_on between v_from and v_to),
  br as materialized (select b.* from public.badge_rows() b join tm on tm.id = b.match_id join ok on ok.id = b.target_id),
  -- Principales: (s, n, p, c) a precisión completa; empates comparten; mejor = peor -> desiertos.
  mt as (select array[g.s, g.n, g.p, g.c] t, g.player_id from gs g
          where g.eligible and v_team >= (v_prm->>'main_min_team_matches')::int
            and (select count(*) from gs e where e.eligible) >= (v_prm->>'main_min_eligible')::int),
  mx as (select max(t) hi, min(t) lo from mt),
  main as (select 'mejor_puntuacion' k, mt.player_id, mt.t[1] v from mt, mx where mt.t = mx.hi and mx.hi <> mx.lo
           union all
           select 'paquete', mt.player_id, mt.t[1] from mt, mx where mt.t = mx.lo and mx.hi <> mx.lo),
  -- Acumulativos: desde 1 partido, valor > 0, gana el máximo.
  acc as (
    select 'bota' k, r.player_id, sum(r.goals)::numeric v
      from public.match_reports r join tm on tm.id = r.match_id join ok on ok.id = r.player_id group by r.player_id
    union all
    select 'camarero', r.player_id, sum(r.assists)::numeric
      from public.match_reports r join tm on tm.id = r.match_id join ok on ok.id = r.player_id group by r.player_id
    union all select 'rey', g.player_id, g.mvp::numeric from gs g
    union all select 'dandy', g.player_id, g.dandy::numeric from gs g
    union all select 'cono', g.player_id, g.vaya::numeric from gs g
    union all select 'querido', g.player_id, g.pos::numeric from gs g
    union all select 'iman', g.player_id, g.neg::numeric from gs g
    union all
    select bk.k, b.target_id, sum(b.n)::numeric
      from br b join jsonb_each_text(v_prm->'badges') bk(k, badge) on bk.badge = b.badge_key
     group by bk.k, b.target_id
    union all
    select 'banquillo', a.player_id, count(*)::numeric
      from public.attendance a join tm on tm.id = a.match_id join ok on ok.id = a.player_id
     where a.role = 'played' and not a.starter
       and exists (select 1 from public.attendance s where s.match_id = a.match_id and s.starter)
     group by a.player_id
    union all
    select 'carnicero', r.player_id, count(*)::numeric
      from public.match_reports r join tm on tm.id = r.match_id join ok on ok.id = r.player_id
     where r.red_card and r.red_reason = 'patada' group by r.player_id),
  accw as (select z.k, z.player_id, z.v from (select a.*, max(a.v) over (partition by a.k) top from acc a where a.v > 0) z
            where z.v = z.top),
  -- Mercado (valor visible con extras, sin el pago de objetivos: goal_paid).
  mk as (select x.player_id, sum(x.v) v from (
           select mm.player_id, mm.delta v from public.market_moves(null) mm where mm.played_on between v_from and v_to
           union all
           select gp.player_id, -gp.delta from public.goal_paid(v_from, v_to) gp) x
          join ok on ok.id = x.player_id group by x.player_id),
  mkw as (select 'pelotazo' k, mk.player_id, mk.v from mk where mk.v > 0 and mk.v = (select max(q.v) from mk q)
          union all
          select 'crack', mk.player_id, mk.v from mk where mk.v < 0 and mk.v = (select min(q.v) from mk q)),
  -- Tasas: solo elegibles y con >= 2 partidos del equipo.
  rt as (
    select 'regular' k, f.player_id,
           100.0 * count(*) filter (where f.score >= (v_prm->>'regular_note')::numeric) / count(*) v, true hi
      from fs f join gs g on g.player_id = f.player_id and g.eligible
     where v_team >= 2 group by f.player_id
    union all
    select 'incondicional', g.player_id,
           100.0 * (select count(*) from public.attendance a join tm on tm.id = a.match_id
                     where a.player_id = g.player_id and a.role = 'played') / v_team, true
      from gs g where g.eligible and v_team >= 2
    union all
    select x.k, x.player_id, x.v, x.hi from (
      select f.player_id, avg(f.f) v from fs f join gs g on g.player_id = f.player_id and g.eligible
       where v_team >= 2 and f.f is not null group by f.player_id having count(*) >= v_minm) y
    cross join lateral (values ('hombre_moda', y.player_id, y.v, true), ('congelado', y.player_id, y.v, false)) x(k, player_id, v, hi)),
  rtw as (select z.k, z.player_id, z.v from (
            select r.*, case when r.hi then max(r.v) over (partition by r.k) else min(r.v) over (partition by r.k) end top
              from rt r) z where z.v = z.top),
  -- Revelación / Decepción: mes natural anterior, misma temporada, ambos meses elegibles.
  rv as (select g.player_id, g.avg_score - q.avg_score d from gs g join gp q on q.player_id = g.player_id
          where v_same and g.eligible and q.matches >= v_pminm),
  rvw as (select 'revelacion' k, rv.player_id, rv.d v from rv where rv.d > 0 and rv.d = (select max(d) from rv)
          union all
          select 'decepcion', rv.player_id, rv.d from rv where rv.d < 0 and rv.d = (select min(d) from rv)),
  aw as (select * from main union all select * from accw union all select * from mkw
         union all select * from rtw union all select * from rvw),
  awards as (
    select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', x.v, 'holders', x.h) order by x.k), '[]'::jsonb) j
      from (select a.k, max(a.v) v,
                   jsonb_agg(jsonb_build_object('player_id', o.id, 'display_name', o.display_name,
                                                'avatar_path', o.avatar_path) order by o.display_name, o.id) h
              from aw a join ok o on o.id = a.player_id
             where not ((v_prm->'disabled') ? a.k)
             group by a.k) x),
  bt as (select b.badge_key, sum(b.n) tot from br b group by b.badge_key),
  topb as (select distinct on (c.kind) c.kind, c.key, c.label, c.emoji, bt.tot
             from bt join public.badges c on c.key = bt.badge_key
            order by c.kind, bt.tot desc, c.key),
  badges as (
    select jsonb_object_agg(t.kind::text, jsonb_build_object('key', t.key, 'label', t.label, 'emoji', t.emoji, 'total', t.tot,
             'holders', (select coalesce(jsonb_agg(jsonb_build_object('player_id', o.id, 'display_name', o.display_name,
                                                   'avatar_path', o.avatar_path) order by o.display_name, o.id), '[]'::jsonb)
                           from (select b.target_id, sum(b.n) n, max(sum(b.n)) over () top
                                   from br b where b.badge_key = t.key group by b.target_id) h
                           join ok o on o.id = h.target_id where h.n = h.top))) j
      from topb t),
  race as (
    select coalesce(jsonb_agg(jsonb_build_object('player_id', o.id, 'display_name', o.display_name,
             'avatar_path', o.avatar_path, 'matches', g.matches, 's', g.s, 'n', g.n, 'p', g.p, 'c', g.c,
             'eligible', g.eligible, 'can_reach', g.matches + v_open >= v_minm)
             order by g.s desc, o.display_name, o.id), '[]'::jsonb) j
      from gs g join ok o on o.id = g.player_id)
  select jsonb_build_object('month', to_char(v_from, 'YYYY-MM'), 'status', v_status, 'team_matches', v_team,
           'pending', v_pend, 'min_matches', v_minm, 'awards', awards.j, 'race', race.j,
           'badges', jsonb_build_object('positive', badges.j->'positive', 'negative', badges.j->'negative'))
    into v_res
    from awards, race, badges;
  return v_res;
end $$;
revoke execute on function public.month_awards(date) from public, anon, authenticated;
grant execute on function public.month_awards(date) to authenticated;
