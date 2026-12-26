-- 0137 (v1.0.37): Estado de forma v2 (spec 09): rendimiento R, base B, rodaje I y forma final F. Todo derivado.
-- * R = .80 N + .15 P + .05 C. B = media 35/25/20/12/8 de los últimos 5 con nota, desde el primero. F = clamp(B - I).
-- * I (form_rust): cada partido oficial cerrado sin jugar suma 2, 2, 3, 3... (tope 25); jugar resta 5, aunque no haya
--   nota. Solo mira attendance: nunca el motivo de la ausencia.
-- * form_series.f es ahora la F CONSOLIDADA (null con < 5 partidos con nota en la temporada): trofeos, cartas, prensa y
--   récords la leen sin cambios. La provisional va en f_now.
-- * global_score (premios mensuales y Museo): S = media de R. El contrato usa B: la inactividad ya puntúa en asistencia.
-- * Las RPC publican r, base y forma como enteros: con decimales se podría despejar C y de ahí el nº de valoraciones.
-- * Solo perf_rows, attendance y matches; ninguna tabla de votos. Internas sin grant: form_params, form_rust,
--   form_series, form_timeline, global_score, contract_series.
-- * Al migrar no nace ninguna noticia, aviso ni trofeo sin ver por el mero cambio de fórmula (bloques inicial y final).
set local statement_timeout = 0; -- db push: el recálculo no debe cortarse

-- Foto con la fórmula anterior: lo que ya era cierto sigue su curso normal; al final solo se silencia la diferencia.
do $$
declare
  r record;
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and not p.pending and p.user_id is not null
                  order by p.created_at limit 1);
begin
  create temp table f137_trophies (player_id uuid, key text) on commit drop;
  create temp table f137_events (id uuid) on commit drop;
  if v_uid is null then return; end if;
  -- Esperan: las funciones usan try y se saltarían el recálculo.
  perform pg_advisory_xact_lock(hashtext('press_generate'));
  perform pg_advisory_xact_lock(hashtext('contract_sync'));
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  update public.records_cache set j = public.records_book(), at = now() where id = 1;
  perform public.contract_sync_state();
  insert into pg_temp.f137_events select e.id from public.contract_events e where e.voided_at is null;
  for r in select p.id, p.user_id from public.players p where p.active and not p.pending and p.user_id is not null loop
    perform set_config('request.jwt.claims', json_build_object('sub', r.user_id, 'role', 'authenticated')::text, true);
    insert into pg_temp.f137_trophies
    select r.id, v.key from public.trophy_status_v5(r.id) v where v.ok
    union all select r.id, v.key from public.trophy_status_extra(r.id) v where v.ok;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;

create or replace function public.form_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":2,"w_n":0.80,"w_p":0.15,"w_c":0.05,"p_mvp":50,"p_dandy":25,"p_vaya":-50,
           "c_per_rating":3,"weights":[0.35,0.25,0.20,0.12,0.08],"window":5,"min_matches":1,"consolidated":5,
           "rec":5,"inc":[2,2,3],"pen_cap":25,"rusty_team_matches":4,"trend_gap":3,"habitual_min":5}'::jsonb
$$;
revoke execute on function public.form_params() from public, anon, authenticated;

-- Rodaje tras cada partido del equipo (publicado, terminado, no cancelado y con la votación cerrada) desde el alta del
-- jugador: su ficha o su primer partido jugado, lo que sea antes. Se reinicia por temporada.
create function public.form_rust()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, season_id smallint, mo int,
               played boolean, misses int, pen numeric)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  prm jsonb := public.form_params();
  r record;
  v_pid uuid;
  v_sid smallint;
  v_miss int := 0;
  v_pen numeric := 0;
begin
  for r in
    with ms as materialized (
      select m.id mid, m.played_on pon, m.jornada jor, w.id sid,
             row_number() over (order by m.played_on, m.jornada nulls last, m.id)::int mord
        from public.matches m
        left join public.season_windows() w on m.played_on >= w.lo and m.played_on < w.hi
       where m.published and m.finished and not m.cancelled and m.voting_closes_at <= now()
    ), pj as materialized (
      select a.player_id pid, a.match_id mid from public.attendance a where a.role = 'played'
    ), pl as (
      select p.id pid, least((p.created_at at time zone 'Europe/Madrid')::date,
                             (select min(ms.pon) from pj join ms on ms.mid = pj.mid where pj.pid = p.id)) alta
        from public.players p where p.active and not p.pending
    )
    select pl.pid, ms.*, exists (select 1 from pj where pj.pid = pl.pid and pj.mid = ms.mid) jugo
      from pl join ms on ms.pon >= pl.alta
     order by pl.pid, ms.mord
  loop
    if v_pid is distinct from r.pid or v_sid is distinct from r.sid then
      v_pid := r.pid; v_sid := r.sid; v_miss := 0; v_pen := 0;
    end if;
    if r.jugo then
      v_miss := 0;
      v_pen := greatest(0, v_pen - (prm->>'rec')::numeric);
    else
      v_miss := v_miss + 1;
      v_pen := least((prm->>'pen_cap')::numeric,
                     v_pen + (prm->'inc'->>(least(v_miss, jsonb_array_length(prm->'inc')) - 1))::numeric);
    end if;
    player_id := r.pid; match_id := r.mid; played_on := r.pon; jornada := r.jor; season_id := r.sid; mo := r.mord;
    played := r.jugo; misses := v_miss; pen := v_pen;
    return next;
  end loop;
end $$;
revoke execute on function public.form_rust() from public, anon, authenticated;

-- Forma tras cada partido jugado con nota. La ventana no cruza temporadas (ord sigue global).
-- Devuelve también las columnas de perf_rows para que quien la usa no las calcule dos veces.
drop function public.form_series();
create function public.form_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, r numeric, f numeric,
               score numeric, n int, mvp boolean, dandy boolean, vaya boolean, pos bigint, neg bigint,
               b numeric, pen numeric, k int, f_now numeric)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.form_params() p), pr as materialized (
    select p.*, w.id sid from public.perf_rows() p
      left join public.season_windows() w on p.played_on >= w.lo and p.played_on < w.hi),
  ru as materialized (select * from public.form_rust())
  select x.player_id, x.match_id, x.played_on, x.jornada, x.ord, x.r,
         case when w.cnt >= (prm.p->>'consolidated')::int then y.f end,
         x.score, x.n, x.mvp, x.dandy, x.vaya, x.pos, x.neg,
         w.s / w.sw, coalesce(ru.pen, 0), w.cnt::int, y.f
    from pr x cross join prm
    cross join lateral (
      select count(*) cnt, sum(q.r * (prm.p->'weights'->>(x.ord - q.ord))::numeric) s,
             sum((prm.p->'weights'->>(x.ord - q.ord))::numeric) sw
        from pr q
       where q.player_id = x.player_id and q.sid is not distinct from x.sid and q.ord between x.ord - (prm.p->>'window')::int + 1 and x.ord) w
    left join ru on ru.player_id = x.player_id and ru.match_id = x.match_id
    cross join lateral (
      select case when w.cnt >= (prm.p->>'min_matches')::int
                  then least(100, greatest(0, w.s / w.sw - coalesce(ru.pen, 0))) end f) y
$$;
revoke execute on function public.form_series() from public, anon, authenticated;

-- B, I y F tras cada partido del EQUIPO: en las ausencias se arrastra la última B y solo cambia I.
create function public.form_timeline()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, mo int, played boolean, misses int,
               pen numeric, r numeric, score numeric, b numeric, k int, f numeric)
language sql stable security definer set search_path = '' as $$
  with g as (
    select ru.*, s.r, s.score, s.b, s.k,
           count(s.b) over (partition by ru.player_id, ru.season_id order by ru.mo) grp
      from public.form_rust() ru
      left join public.form_series() s on s.player_id = ru.player_id and s.match_id = ru.match_id
  ), c as (
    select g.*, max(g.b) over (partition by g.player_id, g.season_id, g.grp) cb,
           max(g.k) over (partition by g.player_id, g.season_id, g.grp) ck  -- un solo B por grupo
      from g
  )
  select c.player_id, c.match_id, c.played_on, c.jornada, c.mo, c.played, c.misses, c.pen, c.r, c.score, c.cb, c.ck,
         case when c.cb is not null then least(100, greatest(0, c.cb - c.pen)) end
    from c
$$;
revoke execute on function public.form_timeline() from public, anon, authenticated;

drop function public.player_form(uuid);
create function public.player_form(p_player uuid default null)
returns table (player_id uuid, form int, trend int, n int, rusty boolean,
               last_scores numeric[], habitual numeric, recent numeric, streaks jsonb,
               base int, penalty int, misses int, provisional boolean, delta_last int)
language sql stable security definer set search_path = '' as $$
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
         round(cur.f)::int,
         round(cur.f)::int - round(old.f_now)::int,
         coalesce(a.n, 0),
         coalesce(cur.misses, 0) >= (prm.p->>'rusty_team_matches')::int,
         a.last5,
         case when coalesce(a.n, 0) >= (prm.p->>'window')::int + (prm.p->>'habitual_min')::int then
           (select avg(h.score) from pr h where h.player_id = pl.id and h.ord <= a.n - (prm.p->>'window')::int) end,
         (select avg(h.score) from pr h where h.player_id = pl.id and h.ord > a.n - (prm.p->>'window')::int),
         a.streaks,
         round(cur.b)::int, coalesce(cur.pen, 0)::int, coalesce(cur.misses, 0),
         cur.k < (prm.p->>'consolidated')::int,
         round(cur.f)::int - round(prev.f)::int
    from pl cross join prm
    left join agg a on a.player_id = pl.id
    left join tl cur on cur.player_id = pl.id and cur.rn = 1
    left join tl prev on prev.player_id = pl.id and prev.rn = 2
    left join pr old on old.player_id = pl.id and old.ord = a.n - (prm.p->>'trend_gap')::int
$$;
revoke execute on function public.player_form(uuid) from public, anon;
grant execute on function public.player_form(uuid) to authenticated;

-- Una fila por partido del equipo desde el alta; en las ausencias r y score son null.
drop function public.form_history(uuid);
create function public.form_history(p_player uuid)
returns table (match_id uuid, jornada smallint, played_on date, played boolean, r int, b int, penalty int, f int,
               score numeric, provisional boolean)
language sql stable security definer set search_path = '' as $$
  select t.match_id, t.jornada, t.played_on, t.played, round(t.r)::int, round(t.b)::int, t.pen::int, round(t.f)::int,
         t.score, t.k < (public.form_params()->>'consolidated')::int
    from public.form_timeline() t
   where public.is_member() and t.player_id = p_player
   order by t.mo
$$;
revoke execute on function public.form_history(uuid) from public, anon;
grant execute on function public.form_history(uuid) to authenticated;

-- S = media de R (.80 N + .15 P + .05 C) de los partidos del periodo. Fechas null = sin límite.
create or replace function public.global_score(p_from date, p_to date)
returns table (player_id uuid, matches int, avg_score numeric, mvp int, dandy int, vaya int,
               pos bigint, neg bigint, ratings bigint, n numeric, p numeric, c numeric, s numeric)
language sql stable security definer set search_path = '' as $$
  select r.player_id, count(*)::int, avg(r.score), (count(*) filter (where r.mvp))::int,
         (count(*) filter (where r.dandy))::int, (count(*) filter (where r.vaya))::int,
         sum(r.pos)::bigint, sum(r.neg)::bigint, sum(r.n)::bigint,
         avg(r.n_pct), avg(r.p_score), avg(r.c_score), avg(r.r)
    from public.perf_rows() r
   where r.played_on >= coalesce(p_from, '-infinity'::date) and r.played_on <= coalesce(p_to, 'infinity'::date)
   group by r.player_id
$$;
revoke execute on function public.global_score(date, date) from public, anon, authenticated;
drop function public.global_score_params();

-- Redefinida: cuerpo de 0108. La nota colectiva se normaliza como N; sin nota = 50 neutral e incomplete.
create or replace function public.team_form() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  prm jsonb := public.team_form_params();
  v_w jsonb := prm->'weights';
  v_win int := (prm->>'window')::int;
  v_gap int := (prm->>'trend_gap')::int;
  v_cap numeric := (prm->>'gd_cap')::numeric;
  rs numeric[] := '{}';
  fs numeric[] := '{}';
  v_last jsonb := '[]';
  cur int[] := '{0,0,0,0,0,0}';
  best int[] := '{0,0,0,0,0,0}';
  fl boolean[];
  r record;
  v_r numeric;
  v_s numeric;
  v_sw numeric;
  n int := 0;
  i int;
  v_f int;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  for r in
    with pr as (select p.match_id, avg(p.score) note from public.perf_rows() p group by p.match_id)
    select m.id, m.goals_for gf, m.goals_against ga, pr.note
      from public.matches m left join pr on pr.match_id = m.id
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
     order by m.played_on, m.jornada nulls first, m.id
  loop
    n := n + 1;
    v_r := (prm->>'w_res')::numeric * case when r.gf > r.ga then 100 when r.gf = r.ga then 50 else 0 end
           + (prm->>'w_gd')::numeric * (50 + 50 * greatest(-v_cap, least(v_cap, r.gf - r.ga)) / v_cap)
           + (prm->>'w_note')::numeric * least(100, greatest(0, coalesce(100 * (r.note + 2) / 12, 50)));
    rs := rs || v_r;
    v_s := 0; v_sw := 0;
    if n >= (prm->>'min_matches')::int then
      for i in 0 .. least(v_win, n) - 1 loop
        v_s := v_s + rs[n - i] * (v_w->>i)::numeric;
        v_sw := v_sw + (v_w->>i)::numeric;
      end loop;
      fs := fs || (v_s / v_sw);
    else
      fs := fs || null::numeric;
    end if;
    fl := array[r.gf > r.ga, r.gf >= r.ga, r.gf < r.ga, r.gf <= r.ga, r.gf > 0, r.ga = 0];
    for i in 1 .. 6 loop
      cur[i] := case when fl[i] then cur[i] + 1 else 0 end;
      best[i] := greatest(best[i], cur[i]);
    end loop;
    v_last := jsonb_build_array(jsonb_build_object('match_id', r.id, 'gf', r.gf, 'ga', r.ga, 'r', round(v_r), 'incomplete', r.note is null,
                                  'res', case when r.gf > r.ga then 'V' when r.gf = r.ga then 'E' else 'D' end)) || v_last;
    if jsonb_array_length(v_last) > v_win then v_last := v_last - v_win; end if;
  end loop;
  v_f := round(fs[n]);
  return jsonb_build_object(
    'form', v_f,
    'band', case when v_f is not null then least(90, v_f / 10 * 10) end,
    'n', n,
    'trend', case when n > v_gap and fs[n - v_gap] is not null then v_f - round(fs[n - v_gap])::int end,
    'last', v_last,
    'streaks', (select jsonb_object_agg(k, jsonb_build_object('current', cur[o], 'best', best[o]))
                  from unnest(array['win', 'unbeaten', 'loss', 'winless', 'scoring', 'clean']) with ordinality u(k, o)));
end $$;
revoke execute on function public.team_form() from public, anon;
grant execute on function public.team_form() to authenticated;

-- Redefinida: cuerpo de 0127 con la base B (sin rodaje) en lugar de F, desde los mismos 3 partidos.
create or replace function public.contract_series(p_season smallint)
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, value numeric,
               n numeric, f numeric, m numeric, a numeric, confidence numeric, cand_role text, role text,
               pending_role text, pending_n smallint, status text, trend smallint, events text[])
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  prm jsonb := public.contract_params();
  w record;
  r record;
  st record;
  v_pid uuid;
  v_role text;
  v_pend text;
  v_pn smallint;
  v_status text;
  v_crisis boolean;
  v_mejora boolean;
  v_st text;
  v_ev text[];
begin
  select sw.d_from, sw.d_to into w from public.season_window(p_season) sw;
  if w.d_from is null then return; end if;
  for r in
    with fs as materialized (
      select s.player_id pid, s.match_id mid, s.played_on pon, s.jornada jor,
             case when s.k >= (prm->>'min_matches')::int then s.b end f, s.score, s.mvp, s.vaya,
             row_number() over (partition by s.player_id order by s.ord)::int sord,
             avg(s.score) over (partition by s.player_id order by s.ord) avg_score,
             count(*) over (partition by s.player_id)::int total
        from public.form_series() s
        join public.players p on p.id = s.player_id and p.active and not p.pending
       where s.played_on >= w.d_from and s.played_on <= w.d_to
    ), ml as materialized (
      select l.player_id pid, l.played_on pon, l.jornada jor, l.value_after from public.market_ledger(null) l
    ), sm as materialized (
      select x.id, x.played_on pon from public.matches x
       where x.published and x.finished and not x.cancelled and public.results_visible(x.id)
         and x.played_on >= w.d_from and x.played_on <= w.d_to
    ), att as materialized (
      select at2.player_id pid, sm.pon, true played from public.attendance at2 join sm on sm.id = at2.match_id
       where at2.role = 'played'
      union all
      select g.player_id, sm.pon, false from public.match_signups g join sm on sm.id = g.match_id
       where g.status = 'absent' and g.absence_reason is null  -- con motivo: fuera (y el motivo nunca sale)
    ), sp as materialized (  -- valor deportivo: solo mercado ordinario (sin porra, retos, misiones ni objetivos)
      select x.player_id pid, x.played_on pon, x.delta from public.market_moves_sport(null) x
       where x.played_on >= w.d_from and x.played_on <= w.d_to
    ), gs as materialized (  -- cumplimiento definitivo: solo liquidaciones con >= 2 objetivos evaluables
      select g.player_id pid, 100.0 * g.completed / g.valid o from public.season_goal_settlements g
       where g.season_id = p_season and g.valid >= 2
    ), b as (
      select fs.*, v.value_after val,
             case when fs.sord >= (prm->>'min_matches')::int
                  then least(100, greatest(0, 100 * (fs.avg_score + 2) / 12)) end nn,
             -- shortcut: el suelo 0 se aplica a la suma, no partido a partido; M ya queda acotado a 0..100
             least(100, greatest(0, 50 * ((prm->>'base_value')::numeric
               + coalesce((select sum(sp.delta) from sp where sp.pid = fs.pid and sp.pon <= fs.pon), 0)) / 100)) mm,
             (select 100.0 * count(*) filter (where att.played) / nullif(count(*), 0)
                from att where att.pid = fs.pid and att.pon <= fs.pon) aa,
             -- la liquidación es de fin de temporada: solo entra en el último partido propio
             case when fs.sord = fs.total then (select gs.o from gs where gs.pid = fs.pid) end oo
        from fs
        left join lateral (select ml.value_after from ml where ml.pid = fs.pid and ml.pon <= fs.pon
                            order by ml.pon desc, ml.jor desc nulls last limit 1) v on true
    ), c as (
      select b.*, public.contract_confidence(b.nn, b.f, b.mm, b.aa, b.oo) cc from b
    )
    select c.*,
           lag(c.f, 1) over wp f1, lag(c.f, 2) over wp f2, lag(c.f, 3) over wp f3, lag(c.f, 4) over wp f4,
           lag(c.cc, 1) over wp c1, lag(c.cc, 2) over wp c2,
           lag(c.cc, (prm->>'trend_gap')::int) over wp cc_prev,
           count(*) filter (where c.vaya) over w3 vaya3,
           count(*) over w3 n3,
           bool_and(c.score < (prm->>'low_score')::numeric) over w3 low3,
           count(*) filter (where c.mvp) over w5 mvp5
      from c
    window wp as (partition by c.pid order by c.sord),
           w3 as (partition by c.pid order by c.sord rows 2 preceding),
           w5 as (partition by c.pid order by c.sord rows 4 preceding)
     order by c.pid, c.sord
  loop
    if v_pid is distinct from r.pid then
      v_pid := r.pid; v_role := null; v_pend := null; v_pn := 0; v_status := null; v_crisis := false; v_mejora := false;
    end if;
    v_ev := '{}';
    -- §9.2: un solo estado, por prioridad. Una condición con lags nulos no se cumple.
    v_st := case
      when r.sord < (prm->>'min_matches')::int or r.f is null then 'observacion'
      when r.cc < 15 and r.c1 < 15 and r.c2 < 15 and r.f < 15 and r.f1 < 15 and r.f2 < 15 then 'rescision_recomendada'
      when r.cc <= (prm->>'transfer_c')::numeric and r.c1 <= (prm->>'transfer_c')::numeric
           and r.f < (prm->>'transfer_f')::numeric and r.f1 < (prm->>'transfer_f')::numeric then 'transferible'
      when r.n3 = 3 and r.low3 and r.f < (prm->>'transfer_f')::numeric and r.f1 < (prm->>'transfer_f')::numeric
           and r.f2 < (prm->>'transfer_f')::numeric then 'ultima_oportunidad'
      when r.vaya3 >= (prm->>'vaya_n')::int or (r.cc < 40 and r.c1 < 40 and r.f < 35 and r.f1 < 35) then 'revision'
      when (r.n3 = 3 and r.low3) or (r.f3 - r.f >= 8 and r.f4 - r.f1 >= 8) then 'vigilancia'
      when r.cc >= 90 and r.c1 >= 90 and r.c2 >= 90 and r.f >= (prm->>'top_f')::numeric
           and r.f1 >= (prm->>'top_f')::numeric and r.f2 >= (prm->>'top_f')::numeric then 'intransferible'
      when r.f >= (prm->>'top_f')::numeric and r.f1 >= (prm->>'top_f')::numeric
           and r.f2 >= (prm->>'top_f')::numeric then 'intocable'
      when r.cc >= 75 and r.c1 >= 75 then 'plena_confianza'
      else 'vigente' end;
    if v_status is not null and v_st <> v_status then v_ev := v_ev || 'estado'::text; end if;
    if v_st in ('revision', 'ultima_oportunidad', 'transferible', 'rescision_recomendada') then
      v_crisis := true;
    elsif v_crisis and r.f >= (prm->>'rehab_f')::numeric and r.f1 >= (prm->>'rehab_f')::numeric then
      v_ev := v_ev || 'rehabilitado'::text; v_crisis := false;
    end if;
    if r.mvp5 >= (prm->>'mvp_n')::int and not v_mejora then v_ev := v_ev || 'mejora'::text; end if;
    v_mejora := r.mvp5 >= (prm->>'mvp_n')::int;
    cand_role := case when v_st <> 'observacion' then public.contract_role(r.cc) end;
    if cand_role is not null then
      if v_role is null then
        v_role := cand_role; v_ev := v_ev || 'emitido'::text;
      else
        st := public.contract_role_step(v_role, v_pend, v_pn, cand_role);
        if st.role <> v_role then v_ev := v_ev || 'rol'::text; end if;
        v_role := st.role; v_pend := st.pending_role; v_pn := st.pending_n;
      end if;
    end if;
    v_status := v_st;
    player_id := r.pid; match_id := r.mid; played_on := r.pon; jornada := r.jor; ord := r.sord; value := r.val;
    n := r.nn; f := r.f; m := r.mm; a := r.aa;
    confidence := case when v_st <> 'observacion' then r.cc end;
    role := v_role; pending_role := v_pend; pending_n := v_pn; status := v_st;
    trend := case when abs(r.cc - r.cc_prev) >= (prm->>'trend_min')::numeric then round(r.cc - r.cc_prev) end;
    events := v_ev;
    return next;
  end loop;
end $$;
revoke execute on function public.contract_series(smallint) from public, anon, authenticated;

-- Recálculo con la fórmula nueva. Sin handler a propósito: si falla, la migración se deshace entera.
do $$
declare
  r record;
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and not p.pending and p.user_id is not null
                  order by p.created_at limit 1);
  -- Fecha de lo que concede este recálculo: inicio de temporada, para no contar en el Coleccionista del mes.
  -- Mediodía: el mismo día en UTC y en Madrid.
  v_at timestamptz := coalesce((select (s.starts_on + time '12:00') at time zone 'Europe/Madrid'
                                  from public.current_season() s), now());
begin
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  update public.records_cache set j = public.records_book(), at = now() where id = 1;
  -- Solo forma_max depende de la fórmula: las demás líneas base conservan sus récords pendientes de noticia.
  update public.press_state ps
     set forma_base = now(),
         record_base = (ps.record_base - 'forma_max')
           || coalesce((select jsonb_object_agg(e->>'key', e->'value')
                          from public.records_cache c cross join jsonb_array_elements(c.j) e
                         where c.id = 1 and e->>'key' = 'forma_max'), '{}')
   where ps.id;
  perform public.contract_sync_state();
  update public.contract_events e set news = false
   where e.news and e.voided_at is null and not exists (select 1 from pg_temp.f137_events x where x.id = e.id);
  for r in select p.id, p.user_id from public.players p where p.active and not p.pending and p.user_id is not null loop
    perform set_config('request.jwt.claims', json_build_object('sub', r.user_id, 'role', 'authenticated')::text, true);
    insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
    select r.id, v.key, true, v_at
      from (select v5.key from public.trophy_status_v5(r.id) v5 where v5.ok
            union select ex.key from public.trophy_status_extra(r.id) ex where ex.ok) v
     where not exists (select 1 from pg_temp.f137_trophies x where x.player_id = r.id and x.key = v.key)
    on conflict do nothing;
    -- Los meta de my_trophies que se cumplen al sumar los anteriores tampoco abren sobre.
    insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
    select r.id, m.k, true, v_at
      from (select count(*) n, count(*) filter (where t.negative) neg
              from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
             where pt.player_id = r.id and t.key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe')) c
      cross join lateral (values ('caza_tesoros', c.n >= 25), ('el_antiheroe', c.neg >= 10),
        -- Cristóbal Colón: mismas exclusiones que my_trophies (0134).
        ('cristobal_colon', not exists (
           select 1 from public.trophies t
            where not t.honorary and not t.negative
              and t.key not in ('cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes',
                                    'amado_odiado', 'renacimiento', 'cambio_turno', 'hombre_record', 'dueno_historia',
                                    'orgullo_libros', 'verguenza_libros', 'jekyll_libros', 'perfeccion_forma',
                                    'humo_resurreccion', 'humo_personalidad', 'humo_globo', 'humo_perfil_bajo', 'john_wick',
                                    'justicia_poetica', 'contrato_segunda', 'contrato_resurreccion', 'contrato_ascensor',
                                    'contrato_despacho', 'contrato_abismo', 'contra_viento')
              and not (t.key = 'caza_tesoros' and c.n >= 25)
              and not exists (select 1 from public.player_trophies pt
                               where pt.player_id = r.id and pt.trophy_key = t.key
                                 and pt.trophy_key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe'))))) m(k, ok)
     where m.ok
    on conflict do nothing;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
