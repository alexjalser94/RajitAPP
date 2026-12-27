-- 0170: Forma, rachas y rankings (spec 09, §10 y §12).
-- * player_form: cuerpo de 0137, misma firma; `streaks` pasa de 11 a 24 claves (nombres y mínimos en lib/form.ts).
-- * form_rankings(): los 10 rankings del Termómetro, derivados de lo que player_form ya publica (F y tendencia enteras).
-- * Solo form_series, form_timeline, badge_rows, market_moves_sport, match_reports y attendance; ninguna tabla de votos.
-- * Ausencia: ni suma ni rompe. Sin dato (sin informe, sin nota válida, sin once) o en otra posición: se omite el partido.
create or replace function public.player_form(p_player uuid default null)
returns table (player_id uuid, form int, trend int, n int, rusty boolean,
               last_scores numeric[], habitual numeric, recent numeric, streaks jsonb,
               base int, penalty int, misses int, provisional boolean, delta_last int)
-- enable_nestloop = off como en 0132 y 0151: sin estadísticas de `ratings`, badge_rows anidaba bucles (15 s; así, 2 s).
language sql stable security definer set search_path = '' set enable_nestloop = off as $$
  with prm as (select public.form_params() p),
  cs as (select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(current_date)),
  -- 0109: solo la temporada actual, ord renumerado desde 1.
  pr as materialized (
    select f.player_id, f.match_id, f.played_on, f.jornada,
           row_number() over (partition by f.player_id order by f.ord)::int ord,
           f.f_now, f.score, f.n, f.mvp, f.dandy, f.vaya, f.pos, f.neg
      from public.form_series() f, cs
     where f.played_on >= cs.lo and f.played_on < cs.hi),
  tl as materialized (
    select t.*, row_number() over (partition by t.player_id order by t.mo desc) rn
      from public.form_timeline() t, cs
     where t.played_on >= cs.lo and t.played_on < cs.hi
  ), pl as (
    select p.id, public.card_pos(p.positions[1]::text) fav from public.players p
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
  ), bg as materialized (
    select b.match_id, b.target_id, array_agg(b.badge_key) keys from public.badge_rows() b
     where b.badge_key in ('desaparecido', 'fundido', 'mantequilla') group by 1, 2
  ), mv as materialized (
    -- Sin nota válida la variación está incompleta: no cuenta.
    select s.player_id, s.match_id, s.delta from public.market_moves_sport(null) s where s.avg_score is not null
  ), al as (
    select a.match_id, bool_or(a.starter) lineup, count(*) filter (where a.goalkeeper) nk from public.attendance a group by 1
  ), ob as (
    -- Observaciones de los partidos jugados; null = no aplicable o sin dato.
    -- shortcut: posición = portero de la alineación o, si no, la favorita actual; cambiar si se guarda la real del partido
    select tl.player_id, tl.mo, u.k, u.flag
      from pl
      join tl on tl.player_id = pl.id and tl.played
      join public.attendance a on a.match_id = tl.match_id and a.player_id = tl.player_id
      join public.matches m on m.id = tl.match_id
      join al on al.match_id = tl.match_id
      left join public.match_reports r on r.match_id = tl.match_id and r.player_id = tl.player_id
      left join bg on bg.match_id = tl.match_id and bg.target_id = tl.player_id
      left join mv on mv.match_id = tl.match_id and mv.player_id = tl.player_id
      cross join lateral (select case when a.goalkeeper then 'POR' else pl.fav end pos,
                                 case when tl.score is not null then coalesce(bg.keys, '{}') end badges) x
      cross join lateral (values
        ('goals', case when x.pos <> 'POR' then r.goals > 0 end),
        ('assists', r.assists > 0),
        ('green', mv.delta > 0),
        ('red', mv.delta < 0),
        ('nocard', r.yellow_cards = 0 and not r.red_card),
        ('card', r.yellow_cards > 0 or r.red_card),
        -- Con dos porteros y goles encajados no se sabe de quién son (goals_conceded vale 0 por defecto).
        ('clean', case when a.goalkeeper and (m.goals_against = 0 or al.nk = 1) then m.goals_against = 0 end),
        ('butter', case when a.goalkeeper then 'mantequilla' = any (x.badges) end),
        ('nogoal', case when x.pos = 'DEL' then r.goals = 0 end),
        ('noassist', case when x.pos in ('MED', 'DEL') then r.assists = 0 end),
        ('ghost', 'desaparecido' = any (x.badges)),
        ('flat', 'fundido' = any (x.badges)),
        ('bench', case when al.lineup then not a.starter end)) u(k, flag)
     where u.flag is not null
  ), ag2 as (
    select z.player_id, jsonb_object_agg(z.k, z.len) streaks
      from (select ob.player_id, ob.k, public.form_run(array_agg(ob.flag order by ob.mo desc)) len from ob group by 1, 2) z
     group by z.player_id
  )
  select pl.id,
         round(cur.f)::int,
         round(cur.f)::int - round(old.f_now)::int,
         coalesce(a.n, 0),
         coalesce(cur.misses, 0) >= (prm.p->>'rusty_team_matches')::int,
         a.last5,
         case when coalesce(a.n, 0) >= (prm.p->>'window')::int + (prm.p->>'habitual_min')::int then
           (select avg(h.score) from pr h where h.player_id = pl.id and h.ord <= a.n - (prm.p->>'window')::int) end,
         (select avg(h.score) from pr h where h.player_id = pl.id and h.ord > a.n - (prm.p->>'window')::int),
         nullif(coalesce(a.streaks, '{}') || coalesce(a2.streaks, '{}'), '{}'),
         round(cur.b)::int, coalesce(cur.pen, 0)::int, coalesce(cur.misses, 0),
         cur.k < (prm.p->>'consolidated')::int,
         round(cur.f)::int - round(prev.f)::int
    from pl cross join prm
    left join agg a on a.player_id = pl.id
    left join ag2 a2 on a2.player_id = pl.id
    left join tl cur on cur.player_id = pl.id and cur.rn = 1
    left join tl prev on prev.player_id = pl.id and prev.rn = 2
    left join pr old on old.player_id = pl.id and old.ord = a.n - (prm.p->>'trend_gap')::int
$$;
revoke execute on function public.player_form(uuid) from public, anon;
grant execute on function public.player_form(uuid) to authenticated;

-- Tres primeros puestos de cada ranking, con empates compartidos sobre el valor publicado. Fuera los inactivos (>= 4
-- ausencias seguidas). Los pares opuestos (calientes/congelador, metronomo/montana) exigen dos valores distintos.
create function public.form_rankings()
returns table (key text, pos int, player_id uuid, value numeric, provisional boolean)
language sql stable security definer set search_path = '' as $$
  with cs as (select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(current_date)),
  pf as materialized (
    select f.*, round(f.recent - f.habitual, 2) gap,
           case when cardinality(f.last_scores) = 5 then (select round(stddev_pop(s), 2) from unnest(f.last_scores) s) end dev
      from public.player_form(null) f where f.form is not null and not f.rusty
  ), fs as (
    -- F consolidada tras cada partido jugado con nota: las ausencias no repiten observación.
    select s.player_id, s.ord, round(s.f) >= 75 hot, round(s.f) < 35 cold
      from public.form_series() s join pf on pf.player_id = s.player_id cross join cs
     where s.f is not null and s.played_on >= cs.lo and s.played_on < cs.hi
  ), isl as (
    select fs.player_id, x.k, x.hit,
           row_number() over (partition by fs.player_id, x.k order by fs.ord)
             - row_number() over (partition by fs.player_id, x.k, x.hit order by fs.ord) g
      from fs cross join lateral (values ('enchufado', fs.hot), ('crisis', fs.cold)) x(k, hit)
  ), v as (
    -- s: signo del orden (el menor va primero)
    select u.k, pf.player_id, u.val, u.s, pf.provisional
      from pf cross join lateral (values
        ('calientes', pf.form::numeric, -1), ('congelador', pf.form, 1),
        ('resucitados', case when pf.trend > 0 then pf.trend end, -1), ('titanic', case when pf.trend < 0 then pf.trend end, 1),
        ('metronomo', pf.dev, 1), ('montana', pf.dev, -1),
        ('milagro', case when pf.gap > 0 then pf.gap end, -1), ('impostor', case when pf.gap < 0 then pf.gap end, 1)) u(k, val, s)
     where u.val is not null
    union all
    select z.k, z.player_id, max(z.len), -1, false
      from (select isl.k, isl.player_id, isl.g, count(*) len from isl where isl.hit group by 1, 2, 3) z
     group by 1, 2
  ), rk as (
    select v.*, rank() over (partition by v.k order by v.s * v.val)::int r,
           min(v.val) over (partition by v.k) lo, max(v.val) over (partition by v.k) hi from v
  )
  select rk.k, rk.r, rk.player_id, rk.val, rk.provisional from rk
   where rk.r <= 3 and (rk.lo < rk.hi or rk.k not in ('calientes', 'congelador', 'metronomo', 'montana'))
   order by rk.k, rk.r, rk.player_id
$$;
revoke execute on function public.form_rankings() from public, anon;
grant execute on function public.form_rankings() to authenticated;
