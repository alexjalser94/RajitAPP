-- 0091 (A4 Estado de forma): rendimiento por partido (R) e índice de forma (F), derivados (no se guardan).
-- * Solo datos ya visibles: parte de stat_rows() (votación cerrada, k >= 3) y target_scores(null) (n); jamás lee
--   ratings/award_votes/month_votes directamente; sin autor ni nº de recibos. Solo partidos JUGADOS (attendance
--   'played') y no cancelados: ausente, espectador y DT sin jugar no generan fila (no restan ni inventan notas).
-- * Constantes de la fórmula en una sola función interna `form_params()` (propuesta a calibrar con histórico).
-- * Internas (sin grant): form_params, form_run, perf_rows, form_series. RPC a miembros: player_form, form_history.
-- * Etiquetas de nivel/tendencia/rachas viven en lib/form.ts. Forma colectiva (§8) no incluida (pendiente de calibrar).

create function public.form_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"w_n":0.70,"w_p":0.20,"w_c":0.10,"p_mvp":50,"p_dandy":25,"p_vaya":-50,
           "c_per_rating":3,"weights":[0.35,0.25,0.20,0.12,0.08],"window":5,"min_matches":3,
           "rusty_team_matches":4,"trend_gap":3,"habitual_min":5}'::jsonb
$$;
revoke execute on function public.form_params() from public, anon, authenticated;

-- Racha actual: nº de elementos verdaderos seguidos desde el primero (el más reciente).
create function public.form_run(p_flags boolean[]) returns int
language sql immutable set search_path = '' as $$
  select coalesce((select min(i) from unnest(p_flags) with ordinality t(v, i) where v is not true) - 1,
                  coalesce(cardinality(p_flags), 0))::int
$$;
revoke execute on function public.form_run(boolean[]) from public, anon, authenticated;

-- N = 100(nota+2)/12; P = 50 + 50 MVP + 25 Dandy - 50 ÑVP; C = 50 + 50(pos-neg)/(3n); R = .70N + .20P + .10C; todo en [0,100].
create function public.perf_rows()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, score numeric, n int,
               mvp boolean, dandy boolean, vaya boolean, pos bigint, neg bigint,
               n_pct numeric, p_score numeric, c_score numeric, r numeric)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.form_params() p), base as (
    select s.target_id, s.match_id, m.played_on, m.jornada, s.avg_score, t.n_ratings::int n,
           s.mvp, s.dandy, s.vaya_dia, s.pos_badges, s.neg_badges,
           row_number() over (partition by s.target_id order by m.played_on, m.jornada nulls last, m.id)::int ord
      from public.stat_rows() s
      join public.matches m on m.id = s.match_id and not m.cancelled
      join public.attendance a on a.match_id = s.match_id and a.player_id = s.target_id and a.role = 'played'
      join public.target_scores(null) t on t.match_id = s.match_id and t.target_id = s.target_id and t.kind = 'player'
  ), calc as (
    select b.*, prm.p,
           least(100, greatest(0, 100 * (b.avg_score + 2) / 12)) np,
           least(100, greatest(0, 50 + (case when b.mvp then (prm.p->>'p_mvp')::numeric else 0 end)
                                     + (case when b.dandy then (prm.p->>'p_dandy')::numeric else 0 end)
                                     + (case when b.vaya_dia then (prm.p->>'p_vaya')::numeric else 0 end))) pp,
           least(100, greatest(0, 50 + 50 * (b.pos_badges - b.neg_badges)::numeric
                                       / ((prm.p->>'c_per_rating')::numeric * b.n))) cp
      from base b cross join prm
  )
  select c.target_id, c.match_id, c.played_on, c.jornada, c.ord, c.avg_score, c.n, c.mvp, c.dandy, c.vaya_dia,
         c.pos_badges, c.neg_badges, c.np, c.pp, c.cp,
         (c.p->>'w_n')::numeric * c.np + (c.p->>'w_p')::numeric * c.pp + (c.p->>'w_c')::numeric * c.cp
    from calc c
$$;
revoke execute on function public.perf_rows() from public, anon, authenticated;

-- F tras cada partido: ventana de los últimos 5 jugados, pesos 35/25/20/12/8 renormalizados con 3-4; < 3 = null.
-- Devuelve también las columnas de perf_rows para que player_form no lo calcule dos veces.
create function public.form_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, r numeric, f numeric,
               score numeric, n int, mvp boolean, dandy boolean, vaya boolean, pos bigint, neg bigint)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.form_params() p), pr as materialized (select * from public.perf_rows())
  select x.player_id, x.match_id, x.played_on, x.jornada, x.ord, x.r,
         case when w.cnt >= (prm.p->>'min_matches')::int then w.s / w.sw end,
         x.score, x.n, x.mvp, x.dandy, x.vaya, x.pos, x.neg
    from pr x cross join prm
    cross join lateral (
      select count(*) cnt, sum(q.r * (prm.p->'weights'->>(x.ord - q.ord))::numeric) s,
             sum((prm.p->'weights'->>(x.ord - q.ord))::numeric) sw
        from pr q
       where q.player_id = x.player_id and q.ord between x.ord - (prm.p->>'window')::int + 1 and x.ord) w
$$;
revoke execute on function public.form_series() from public, anon, authenticated;

create function public.player_form(p_player uuid default null)
returns table (player_id uuid, form int, form_raw numeric, trend int, n int, rusty boolean,
               last_scores numeric[], habitual numeric, recent numeric, streaks jsonb)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.form_params() p),
  pr as materialized (select * from public.form_series()),
  fs as (select * from pr),
  tm as (
    select m.id from public.matches m
     where m.published and m.finished and not m.cancelled
     order by m.played_on desc, m.jornada desc nulls last, m.id desc
     limit (select (p->>'rusty_team_matches')::int from prm)
  ), pl as (
    select p.id from public.players p
     where public.is_member() and p.active and (p_player is null or p.id = p_player)
  ), pf as (
    select x.*, lag(x.score) over (partition by x.player_id order by x.ord) prev_score from pr x
  ), agg as (
    select pf.player_id, count(*)::int n,
           (array_agg(pf.score order by pf.ord desc))[1:5] last5,
           jsonb_build_object(
             'ge8', public.form_run(array_agg(pf.score >= 8 order by pf.ord desc)),
             'lt5', public.form_run(array_agg(pf.score < 5 order by pf.ord desc)),
             'ge6', public.form_run(array_agg(pf.score >= 6 order by pf.ord desc)),
             'mvp', public.form_run(array_agg(pf.mvp order by pf.ord desc)),
             'dandy', public.form_run(array_agg(pf.dandy order by pf.ord desc)),
             'vaya', public.form_run(array_agg(pf.vaya order by pf.ord desc)),
             'improving', public.form_run(array_agg(pf.score > pf.prev_score order by pf.ord desc)),
             'worsening', public.form_run(array_agg(pf.score < pf.prev_score order by pf.ord desc)),
             'noneg', public.form_run(array_agg(pf.neg = 0 order by pf.ord desc)),
             'pos_gt_neg', public.form_run(array_agg(pf.pos > pf.neg order by pf.ord desc)),
             'neg_gt_pos', public.form_run(array_agg(pf.neg > pf.pos order by pf.ord desc))) streaks
      from pf group by pf.player_id
  )
  select pl.id,
         round(cur.f)::int, cur.f,
         case when cur.f is not null and old.f is not null then round(cur.f)::int - round(old.f)::int end,
         coalesce(a.n, 0),
         coalesce(a.n, 0) >= 1 and (select count(*) from tm) = (select (p->>'rusty_team_matches')::int from prm)
           and not exists (select 1 from tm join public.attendance at on at.match_id = tm.id
                            where at.player_id = pl.id and at.role = 'played'),
         a.last5,
         case when coalesce(a.n, 0) >= (prm.p->>'window')::int + (prm.p->>'habitual_min')::int then
           (select avg(h.score) from pr h where h.player_id = pl.id and h.ord <= a.n - (prm.p->>'window')::int) end,
         (select avg(h.score) from pr h where h.player_id = pl.id and h.ord > a.n - (prm.p->>'window')::int),
         a.streaks
    from pl cross join prm
    left join agg a on a.player_id = pl.id
    left join fs cur on cur.player_id = pl.id and cur.ord = a.n
    left join fs old on old.player_id = pl.id and old.ord = a.n - (prm.p->>'trend_gap')::int
$$;
revoke execute on function public.player_form(uuid) from public, anon;
grant execute on function public.player_form(uuid) to authenticated;

create function public.form_history(p_player uuid)
returns table (match_id uuid, jornada smallint, played_on date, r numeric, f numeric)
language sql stable security definer set search_path = '' as $$
  select s.match_id, s.jornada, s.played_on, s.r, s.f
    from public.form_series() s
   where public.is_member() and s.player_id = p_player
   order by s.ord
$$;
revoke execute on function public.form_history(uuid) from public, anon;
grant execute on function public.form_history(uuid) to authenticated;
