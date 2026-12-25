-- 0132 (v1.0.32): rendimiento de my_trophies. Mismas reglas y mismos resultados.

-- results_visible() partido a partido eran miles de llamadas por petición. Misma condición, en conjunto. Interna.
create function public.visible_match_ids() returns setof uuid
language sql stable security definer set search_path = '' as $$
  select m.id from public.matches m
   where (select public.is_member()) and m.published and now() >= m.voting_closes_at
     and (select count(*) from public.ballots b where b.match_id = m.id) >= public.anon_threshold()
$$;
revoke all on function public.visible_match_ids() from public, anon, authenticated;

-- La función SQL se planifica sin conocer p_match: con `p_match is null or ...` cada partido recorría TODA la tabla
-- de notas (coste cuadrático). En dos ramas, la de un partido usa el índice.
create or replace function public.target_scores(p_match uuid)
returns table (match_id uuid, target_id uuid, kind public.rating_kind, avg_score numeric, n_ratings bigint, tens bigint)
language sql stable security definer set search_path = '' as $$
  with src as (
    select r.match_id, r.target_id, r.kind, r.score from public.ratings r where r.match_id = p_match
    union all
    select r.match_id, r.target_id, r.kind, r.score from public.ratings r where p_match is null
  ), g as (
    select r.match_id, r.target_id, r.kind, count(*) n,
           (percentile_cont(0.5) within group (order by r.score::float8))::numeric med
      from src r
     group by r.match_id, r.target_id, r.kind
  )
  select r.match_id, r.target_id, r.kind,
         avg(case when g.n >= 5 then least(greatest(r.score, g.med - 2.5), g.med + 2.5) else r.score end),
         g.n, count(*) filter (where r.score = 10)
    from src r
    join g on g.match_id = r.match_id and g.target_id = r.target_id and g.kind = r.kind
   group by r.match_id, r.target_id, r.kind, g.n
$$;

-- Los premios de todos los partidos en una sola pasada (antes: match_award_winners(partido) en bucle).
-- Mismas reglas que match_award_winners(p_match, false) + mvp_winners(p_match, false): cambiarlas a la vez.
create or replace function public.match_award_winners()
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = ''
-- todos los cruces son por igualdad y el planificador estima 1 fila en las funciones: sin esto, bucles anidados
set enable_nestloop = off as $$
  with visible as materialized (
    select v.id from public.visible_match_ids() v(id)
  ), rated as materialized (
    select t.match_id, t.target_id, t.avg_score, t.tens
      from public.target_scores(null) t join visible v on v.id = t.match_id
     where t.kind = 'player' and t.n_ratings >= public.anon_threshold()
  ), votes as materialized (
    select av.match_id, av.award, av.target_id, count(*) votes
      from public.award_votes av join visible v on v.id = av.match_id
     group by av.match_id, av.award, av.target_id
  ), mvp as materialized (
    select x.match_id, x.target_id from (
      select rt.match_id, rt.target_id,
             row_number() over (partition by rt.match_id
               order by mv.votes desc, round(rt.avg_score, 2) desc, rt.tens desc,
                        md5(rt.match_id::text || ':' || rt.target_id::text), rt.target_id) rn
        from rated rt
        join votes mv on mv.match_id = rt.match_id and mv.target_id = rt.target_id and mv.award = 'mvp'
    ) x where x.rn = 1
  ), dandy as materialized (
    select x.match_id, x.target_id from (
      select av.match_id, av.target_id, rt.avg_score,
             row_number() over (partition by av.match_id
               order by av.votes desc, rt.avg_score desc nulls last, av.target_id) rn
        from votes av
        left join rated rt on rt.match_id = av.match_id and rt.target_id = av.target_id
       where av.award = 'dandy'
    ) x where x.rn = 1 and x.avg_score is not null
  ), vaya as (
    select x.match_id, x.target_id from (
      select rt.match_id, rt.target_id,
             row_number() over (partition by rt.match_id order by av.votes desc, rt.avg_score, rt.target_id) rn
        from rated rt
        join votes av on av.match_id = rt.match_id and av.target_id = rt.target_id and av.award = 'vaya_dia'
       where not exists (select 1 from mvp w where w.match_id = rt.match_id and w.target_id = rt.target_id)
         and not exists (select 1 from dandy w where w.match_id = rt.match_id and w.target_id = rt.target_id)
    ) x where x.rn = 1
  )
  select m.match_id, 'mvp'::public.award, m.target_id from mvp m
  union all
  select d.match_id, 'dandy'::public.award, d.target_id from dandy d
  union all
  select v.match_id, 'vaya_dia'::public.award, v.target_id from vaya v
$$;

-- stat_rows y badge_rows: como estaban, con los partidos visibles calculados en conjunto.
CREATE OR REPLACE FUNCTION public.stat_rows()
 RETURNS TABLE(match_id uuid, played_on date, opponent text, target_id uuid, avg_score numeric, mvp boolean, dandy boolean, vaya_dia boolean, pos_badges bigint, neg_badges bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with vm as materialized (
    select m.id, m.played_on, m.opponent from public.matches m where m.id in (select public.visible_match_ids())
  ), rr as (
    select vm.id match_id, vm.played_on, vm.opponent, r.target_id,
           coalesce(sum(bc.pos), 0)::bigint pos_badges, coalesce(sum(bc.neg), 0)::bigint neg_badges
      from vm join public.ratings r on r.match_id = vm.id and r.kind = 'player'
      cross join lateral (select count(*) filter (where b.kind = 'positive') pos,
                                 count(*) filter (where b.kind = 'negative') neg
                            from unnest(r.badges) k join public.badges b on b.key = k) bc
     group by vm.id, vm.played_on, vm.opponent, r.target_id
    having count(*) >= public.anon_threshold()
  ), aw as materialized (
    select w.match_id, w.award, w.target_id from public.match_award_winners() w
  )
  select rr.match_id, rr.played_on, rr.opponent, rr.target_id, round(t.avg_score, 2),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'mvp'),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'dandy'),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'vaya_dia'),
         rr.pos_badges, rr.neg_badges
    from rr join public.target_scores(null) t
      on t.match_id = rr.match_id and t.target_id = rr.target_id and t.kind = 'player'
$function$;

CREATE OR REPLACE FUNCTION public.badge_rows()
 RETURNS TABLE(match_id uuid, target_id uuid, badge_key text, n integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with vm as (select m.id from public.matches m where m.id in (select public.visible_match_ids())),
  ok as (
    select r.match_id, r.target_id from public.ratings r join vm on vm.id = r.match_id
     where r.kind = 'player' group by 1, 2 having count(*) >= public.anon_threshold()
  )
  select r.match_id, r.target_id, k, count(*)::int
    from public.ratings r join ok on ok.match_id = r.match_id and ok.target_id = r.target_id
    cross join lateral unnest(r.badges) k
   where r.kind = 'player'
   group by 1, 2, 3
$function$;

-- market_moves_sport: stat_rows() ya solo da partidos visibles; repetir results_visible en el cruce costaba una llamada por fila.
CREATE OR REPLACE FUNCTION public.market_moves_sport(p_year integer)
 RETURNS TABLE(player_id uuid, match_id uuid, jornada integer, played_on date, delta numeric, avg_score numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select a.player_id, m.id, m.jornada::int, m.played_on,
    (case
       when s.avg_score is null then 0
       when s.avg_score < 1 then -5 when s.avg_score < 3 then -3 when s.avg_score < 5 then -1
       when s.avg_score <= 6 then 0 when s.avg_score < 7 then 1 when s.avg_score < 8 then 2
       when s.avg_score < 9 then 3 when s.avg_score < 10 then 5 else 10 end
     + case when coalesce(s.mvp, false) then 4 else 0 end
     - case when coalesce(s.vaya_dia, false) then 4 else 0 end
     + case when coalesce(s.dandy, false) then 2 else 0 end
     + case when a.goalkeeper and m.goals_against = 0 then 2
            when m.goals_against > 3 then case when a.goalkeeper then -2 else -1 end
            else 0 end
     + 15 * coalesce(r.bicycle_goals, 0)
     + case when a.goalkeeper then 3 * g.n
            when g.n >= 3 then 6 + 1.5 * (g.n - 3)
            when g.n = 2 then 3.5
            when g.n = 1 then case when r.pen_scored >= 1 then 1 else 1.5 end
            else 0 end
     + 0.2 * coalesce(r.assists, 0)
     + 5 * coalesce(r.pen_saved, 0)
     - case when r.red_card and r.red_reason = 'hablar' then 10
            when r.red_card then 7
            when r.yellow_cards >= 2 then 5
            when r.yellow_cards = 1 then case when r.yellow_talk = 1 then 2 else 1 end
            else 0 end)::numeric(10,2),
    s.avg_score
  from public.matches m
  join public.attendance a on a.match_id = m.id and a.role = 'played'
  left join public.stat_rows() s on s.match_id = m.id and s.target_id = a.player_id
  left join public.match_reports r on r.match_id = m.id and r.player_id = a.player_id
  cross join lateral (select coalesce(r.goals - r.bicycle_goals, 0) as n) g
  where m.published and m.finished and not m.cancelled
    and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  select p.id, m.id, m.jornada::int, m.played_on, (-3)::numeric(10,2), null::numeric
  from public.matches m
  join public.players p on p.active and (p.pending or (p.profile_completed and p.user_id is not null))
                       and p.created_at::date <= m.played_on
  where m.published and m.finished and not m.cancelled
    and (p_year is null or extract(year from m.played_on) = p_year)
    and exists (select 1 from public.attendance x where x.match_id = m.id and x.role = 'played')
    and not exists (select 1 from public.attendance x where x.match_id = m.id and x.player_id = p.id)
    and m.coach_player_id is distinct from p.id
    and not exists (select 1 from public.match_signups ms
                     where ms.match_id = m.id and ms.player_id = p.id and ms.signup_role = 'spectator' and ms.status <> 'absent')
$function$;

-- card_series_v1: las chapas se recorrían enteras por cada (partido, atributo): coste cuadrático.
CREATE OR REPLACE FUNCTION public.card_series_v1()
 RETURNS TABLE(player_id uuid, match_id uuid, played_on date, jornada smallint, ord integer, overall numeric, attrs jsonb, estimated text[], gk boolean, f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
 SET enable_nestloop TO 'off'
AS $function$
  with prm as (select public.card_params() p),
  fs as materialized (
    select s.* from public.form_series() s
      join public.players pl on pl.id = s.player_id and pl.active and not pl.pending and pl.user_id is not null
  ), kind as (
    select fs.player_id, count(*) filter (where a.goalkeeper) * 2 > count(*) gk
      from fs join public.attendance a on a.match_id = fs.match_id and a.player_id = fs.player_id
     group by 1
  ), amap as (
    select t.k ctype, e.key attr, e.value->>'ev' ev, b.badge, b.sgn
      from prm cross join (values ('field'), ('gk')) t(k)
      cross join lateral jsonb_each(prm.p->t.k) e
      cross join lateral (select x badge, 1 sgn from jsonb_array_elements_text(e.value->'pos') x
                          union all select x, -1 from jsonb_array_elements_text(e.value->'neg') x) b
  ), ats as (select distinct ctype, attr, ev from amap),
  br as materialized (select * from public.badge_rows()), sb as materialized (  -- chapas por partido, jugador y atributo, agregadas una sola vez
    select br.match_id, br.target_id, am.ctype, am.attr, sum(am.sgn * br.n) sig, sum(br.n) cnt
      from amap am join br on br.badge_key = am.badge
     group by br.match_id, br.target_id, am.ctype, am.attr
  ), per as (
    select fs.player_id, fs.ord, fs.n, at.attr, at.ev, coalesce(s.sig, 0) sig, coalesce(s.cnt, 0) cnt,
           case at.ev when 'goals' then coalesce(rp.goals, 0) when 'assists' then coalesce(rp.assists, 0)
                      when 'clean' then (a.goalkeeper and m.goals_against = 0)::int else 0 end ev_n
      from fs join kind on kind.player_id = fs.player_id
      join ats at on at.ctype = case when kind.gk then 'gk' else 'field' end
      join public.matches m on m.id = fs.match_id
      join public.attendance a on a.match_id = fs.match_id and a.player_id = fs.player_id
      left join public.match_reports rp on rp.match_id = fs.match_id and rp.player_id = fs.player_id
          left join sb s on s.ctype = at.ctype and s.attr = at.attr and s.match_id = fs.match_id and s.target_id = fs.player_id
  ), cum as (
    select per.player_id, per.ord, per.attr, per.ev,
           sum(per.sig) over w csig, sum(per.cnt) over w ccnt, sum(per.n) over w cn, sum(per.ev_n) over w cev
      from per window w as (partition by per.player_id, per.attr order by per.ord)
  ), av as (
    select c.player_id, c.ord, c.attr, c.ccnt = 0 and c.cev = 0 est,
           least((prm.p->>'cap')::numeric, greatest(-(prm.p->>'cap')::numeric,
             (prm.p->>'badge_scale')::numeric * c.csig / greatest(c.cn, 1)
             + case when c.ev is null then 0 else (prm.p->>'event_scale')::numeric
                    * least(1, c.cev::numeric / c.ord / (prm.p->'refs'->>c.ev)::numeric) end)) contrib
      from cum c cross join prm
  ), ag as (
    select av.player_id, av.ord,
           jsonb_object_agg(av.attr, round(least(99, greatest(0, (prm.p->>'start')::numeric
             + av.ord::numeric / (av.ord + (prm.p->>'smooth')::numeric) * av.contrib)), 1)) attrs,
           coalesce(array_agg(av.attr order by av.attr) filter (where av.est), '{}') est,
           (prm.p->>'start')::numeric + avg(av.contrib) attr_raw
      from av cross join prm group by av.player_id, av.ord, prm.p
  ), cn as (
    select fs.*, avg(fs.score) over w avg_s, count(*) filter (where fs.mvp) over w cm,
           count(*) filter (where fs.dandy) over w cd, count(*) filter (where fs.vaya) over w cv
      from fs window w as (partition by fs.player_id order by fs.ord)
  )
  select cn.player_id, cn.match_id, cn.played_on, cn.jornada, cn.ord,
         least(99, greatest(0, st + cn.ord::numeric / (cn.ord + (prm.p->>'smooth')::numeric) * (
           (prm.p->>'w_note')::numeric * least(99, greatest(0, 99 * (cn.avg_s + 2) / 12))
           + (prm.p->>'w_attr')::numeric * ag.attr_raw
           + (prm.p->>'w_bal')::numeric * least(99, greatest(0, st + (prm.p->>'bal_scale')::numeric
                 * (cn.cm + (prm.p->>'bal_dandy')::numeric * cn.cd - cn.cv) / cn.ord))
           + (prm.p->>'w_form')::numeric * coalesce(0.99 * cn.f, st) - st))),
         ag.attrs, ag.est, kind.gk, cn.f, cn.score, cn.mvp, cn.dandy, cn.vaya
    from cn cross join prm cross join lateral (select (prm.p->>'start')::numeric st) s0
    join ag on ag.player_id = cn.player_id and ag.ord = cn.ord
    join kind on kind.player_id = cn.player_id
$function$;

-- challenge_results_core: cada reto recorría enteras las notas, informes y chapas (coste cuadrático). Ahora un cruce por
-- igualdad de todos los retos a la vez; mismas reglas.
CREATE OR REPLACE FUNCTION public.challenge_results_core(p_match uuid DEFAULT NULL::uuid)
 RETURNS TABLE(challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric, state text, winner_id uuid, metric_a numeric, metric_b numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
 SET enable_nestloop TO 'off'
AS $function$
  with c as materialized (
    select c.id, c.match_id, c.sender_id, c.receiver_id, c.modality, c.stake, c.rules_version, c.base_a, c.base_b,
           mo.badge, mo.low_wins, c.rules_version >= 2 and (mo.kind <> 'informe' or mo.key = 'millonarios') min5, m.cancelled, m.finished,
           m.finished and now() >= m.voting_closes_at closed,
           now() >= m.voting_closes_at + public.challenge_report_grace() due,
           mo.kind = 'informe' rep,
           public.results_visible(m.id) vis
      from public.challenges c join public.matches m on m.id = c.match_id
      join public.challenge_modalities() mo on mo.key = c.modality
     where c.status = 'accepted' and (p_match is null or c.match_id = p_match)
  ), sr as materialized (
    select s.match_id, s.target_id, s.avg_score, s.pos_badges, s.neg_badges, s.mvp, s.vaya_dia
      from public.stat_rows() s where s.match_id in (select c.match_id from c)
  ), rp as materialized (
    select r.match_id, r.player_id, r.goals, r.assists, r.yellow_cards, r.red_card
      from public.match_reports r where r.match_id in (select c.match_id from c)
  ), mil as materialized (
    select s.match_id, s.player_id, sum(s.delta) d from public.market_moves_sport(null) s
     where exists (select 1 from c where c.modality = 'millonarios')  -- sin ese reto no se calcula el mercado
       and s.match_id in (select c.match_id from c where c.modality = 'millonarios') group by s.match_id, s.player_id
  ), br as materialized (
    select b.match_id, b.target_id, b.badge_key, b.n from public.badge_rows() b
     where b.match_id in (select c.match_id from c where c.badge is not null)
  ), nr as materialized (
    select t.match_id, t.target_id from public.target_scores(p_match) t
     where t.kind = 'player' and t.n_ratings >= 5 and t.match_id in (select c.match_id from c where c.min5)
  ), v as materialized (  -- k por retador: sin fila en stat_rows de AMBOS (>= k valoraciones) el reto es nulo en toda modalidad.
    select c.id, count(s.target_id) = 2 ks, max(w.met) filter (where w.i = 1) ma, max(w.met) filter (where w.i = 2) mb,
               bool_or(r.player_id is not null) filter (where w.i = 1) ra, bool_or(r.player_id is not null) filter (where w.i = 2) rb
      from c
      cross join lateral (values (1, c.sender_id, c.base_a), (2, c.receiver_id, c.base_b)) w0(i, pid, base)
      left join sr s on s.match_id = c.match_id and s.target_id = w0.pid
      left join rp r on r.match_id = c.match_id and r.player_id = w0.pid
      left join br b on b.match_id = c.match_id and b.target_id = w0.pid and b.badge_key = c.badge
      left join mil ml on ml.match_id = c.match_id and ml.player_id = w0.pid
          cross join lateral (select w0.i, case
            when c.modality = 'paquetes' then s.avg_score
            when c.modality = 'egos' then s.pos_badges
            when c.modality = 'conos' then s.neg_badges
            when c.modality = 'popularidad' then s.mvp::int
            when c.modality = 'desgraciados' then s.vaya_dia::int
            when c.modality in ('callando', 'ave_fenix') then s.avg_score - w0.base
            when c.badge is not null then
              coalesce(b.n, 0)
            when r.player_id is null then null
            when c.modality = 'millonarios' then
              ml.d
            when c.modality = 'killers' then r.goals
            when c.modality = 'camareros' then r.assists
            when c.modality = 'protagonistas' then r.goals + r.assists
            when c.rules_version >= 2 then case when r.yellow_cards >= 2 then 3 else r.yellow_cards + 4 * r.red_card::int end
            else r.yellow_cards + r.red_card::int end::numeric met) w
     group by c.id
  ), x as (
    select c.*,
           not c.min5 or (ns.target_id is not null and nb.target_id is not null) k5,
           exists (select 1 from public.attendance a where a.match_id = c.match_id and a.player_id = c.sender_id and a.role = 'played') pa,
           exists (select 1 from public.attendance a where a.match_id = c.match_id and a.player_id = c.receiver_id and a.role = 'played') pb,
           v.ks, v.ma, v.mb, v.ra, v.rb
      from c
      join v on v.id = c.id
      left join nr ns on ns.match_id = c.match_id and ns.target_id = c.sender_id
      left join nr nb on nb.match_id = c.match_id and nb.target_id = c.receiver_id
  )
  select x.id, x.match_id, x.sender_id, x.receiver_id, x.modality, x.stake, st.state,
         case when st.state = 'win' then
           -- Pasado el plazo con un solo informe entregado: gana quien lo entregó.
           case when x.rep and x.ra and not x.rb then x.sender_id
                when x.rep and x.rb and not x.ra then x.receiver_id
                when (x.ma > x.mb) = x.low_wins then x.receiver_id
                else x.sender_id end end,
         case when st.state in ('win', 'draw') then x.ma end,
         case when st.state in ('win', 'draw') then x.mb end
    from x
    cross join lateral (
      select case
        when x.cancelled or (x.finished and not (x.pa and x.pb)) then 'void'
        when not x.closed then 'pending_result'
        when not x.vis or not x.ks or not x.k5 then 'void'
        when x.rep and not x.due then 'pending_result'
        when x.rep and x.ra <> x.rb then 'win'
        when x.ma is null or x.mb is null then 'void'
        when x.ma = x.mb then 'draw'
        else 'win' end state) st
$function$;
