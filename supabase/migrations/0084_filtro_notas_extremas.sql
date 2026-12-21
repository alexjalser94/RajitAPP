-- 0084: filtro de notas extremas (decisión del dueño). Para cada objetivo (jugador o DT) de un partido
-- con >= 5 valoraciones, cada nota se acota a [mediana - 2,5 ; mediana + 2,5] y la media es la de las
-- notas acotadas (no se descarta ninguna). Con < 5 valoraciones, media normal. Valor derivado:
-- retroactivo. No afecta a rival_ratings ni team_ratings. n_ratings (umbral k) cuenta TODAS las notas.
-- Nunca se devuelve la mediana ni qué nota se acotó.

-- Punto único (interna, sin grant). p_match null = todos los partidos. avg_score sin redondear;
-- tens = nº de dieces crudos (desempate del MVP).
create function public.target_scores(p_match uuid)
returns table (match_id uuid, target_id uuid, kind public.rating_kind, avg_score numeric,
               n_ratings bigint, tens bigint)
language sql stable security definer set search_path = '' as $$
  with g as (
    select r.match_id, r.target_id, r.kind, count(*) n,
           (percentile_cont(0.5) within group (order by r.score::float8))::numeric med
      from public.ratings r
     where p_match is null or r.match_id = p_match
     group by r.match_id, r.target_id, r.kind
  )
  select r.match_id, r.target_id, r.kind,
         avg(case when g.n >= 5 then least(greatest(r.score, g.med - 2.5), g.med + 2.5) else r.score end),
         g.n, count(*) filter (where r.score = 10)
    from public.ratings r
    join g on g.match_id = r.match_id and g.target_id = r.target_id and g.kind = r.kind
   group by r.match_id, r.target_id, r.kind, g.n
$$;
revoke execute on function public.target_scores(uuid) from public, anon, authenticated;

-- mvp_winners (= 0070) con la media filtrada.
create or replace function public.mvp_winners(p_match uuid, p_live boolean)
returns table (match_id uuid, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and (p_live or public.results_visible(m.id))
  ), rated_targets as (
    select t.match_id, t.target_id, round(t.avg_score, 2) avg_score, t.tens
      from public.target_scores(p_match) t join visible_match vm on vm.id = t.match_id
     where t.kind = 'player' and t.n_ratings >= public.anon_threshold()
  ), mvp_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av join visible_match vm on vm.id = av.match_id
     where av.award = 'mvp'
     group by av.match_id, av.target_id
  ), ranked as (
    select rt.match_id, rt.target_id,
           row_number() over (partition by rt.match_id
             order by mv.votes desc, rt.avg_score desc, rt.tens desc,
                      md5(rt.match_id::text || ':' || rt.target_id::text), rt.target_id) rn
      from rated_targets rt join mvp_votes mv using (match_id, target_id)
  )
  select r.match_id, r.target_id from ranked r where r.rn = 1
$$;
revoke execute on function public.mvp_winners(uuid, boolean) from public, anon, authenticated;

-- match_award_winners (= 0070) con la media filtrada (Dandy = mayor, Vaya día = menor).
create or replace function public.match_award_winners(p_match uuid, p_live boolean)
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and (p_live or public.results_visible(m.id))
  ), rated_targets as (
    select t.match_id, t.target_id, t.avg_score
      from public.target_scores(p_match) t join visible_match vm on vm.id = t.match_id
     where t.kind = 'player' and t.n_ratings >= public.anon_threshold()
  ), mvp as materialized (
    select w.match_id, w.target_id from public.mvp_winners(p_match, p_live) w
  ), dandy_ranked as (
    select av.match_id, av.target_id, rt.avg_score,
           row_number() over (partition by av.match_id
             order by count(*) desc, rt.avg_score desc nulls last, av.target_id) position
      from public.award_votes av
      join visible_match vm on vm.id = av.match_id
      left join rated_targets rt on rt.match_id = av.match_id and rt.target_id = av.target_id
     where av.award = 'dandy' and (not p_live or rt.target_id is not null)
     group by av.match_id, av.target_id, rt.avg_score
  ), dandy as materialized (
    select d.match_id, d.target_id from dandy_ranked d
     where d.position = 1 and d.avg_score is not null
  ), vaya_candidates as (
    select rt.match_id, rt.target_id, rt.avg_score from rated_targets rt
     where not exists (select 1 from mvp w where w.match_id = rt.match_id and w.target_id = rt.target_id)
       and not exists (select 1 from dandy w where w.match_id = rt.match_id and w.target_id = rt.target_id)
  ), vaya as (
    select v.match_id, v.target_id from (
      select vc.match_id, vc.target_id,
             row_number() over (partition by vc.match_id
               order by count(*) desc, vc.avg_score asc, vc.target_id) position
        from public.award_votes av join vaya_candidates vc using (match_id, target_id)
       where av.award = 'vaya_dia'
       group by vc.match_id, vc.target_id, vc.avg_score
    ) v where v.position = 1
  )
  select m.match_id, 'mvp'::public.award, m.target_id from mvp m
  union all
  select d.match_id, 'dandy'::public.award, d.target_id from dandy d
  union all
  select v.match_id, 'vaya_dia'::public.award, v.target_id from vaya v
$$;
revoke execute on function public.match_award_winners(uuid, boolean) from public, anon, authenticated;

-- match_results_core (= 0056) con la media filtrada. De ella cuelgan match_results, match_wrapped,
-- live_stat_rows y live_snapshot_payload (las instantáneas ya guardadas no se reescriben).
create or replace function public.match_results_core(p_match uuid, p_live boolean)
returns table (target_id uuid, display_name text, kind public.rating_kind, avg_score numeric,
               n_ratings bigint, awards jsonb, badges jsonb)
language sql stable security definer set search_path = '' as $$
  with rated_targets as (
    select t.target_id, t.kind, round(t.avg_score, 2) avg_score, t.n_ratings
      from public.target_scores(p_match) t
     where (p_live or public.results_visible(p_match))
       and t.n_ratings >= case when p_live then 1 else public.anon_threshold() end
  ), award_counts as (
    select av.target_id, av.award, count(*) n
      from public.award_votes av
     where av.match_id = p_match
     group by av.target_id, av.award
  ), winners as materialized (
    select w.target_id, w.award from public.match_award_winners(p_match, p_live) w
  )
  select r.target_id, p.display_name, r.kind, r.avg_score, r.n_ratings,
         case when r.kind = 'player' then
           (select coalesce(jsonb_object_agg(a.award, a.n), '{}') from award_counts a
             join winners w on w.target_id = a.target_id and w.award = a.award
            where a.target_id = r.target_id)
         else '{}' end,
         (select coalesce(jsonb_object_agg(x.badge, x.n), '{}') from
            (select bk badge, count(*) n
               from public.ratings r2 cross join lateral unnest(r2.badges) bk
              where r2.match_id = p_match and r2.target_id = r.target_id and r2.kind = r.kind
              group by bk) x)
    from rated_targets r join public.players p on p.id = r.target_id
   order by r.kind, r.avg_score desc
$$;
revoke execute on function public.match_results_core(uuid, boolean) from public, anon, authenticated;

-- stat_rows (= 0037) con la media filtrada. De ella cuelgan rankings, Wrapped, mercado, trofeos,
-- jugador del mes y match_summary.
create or replace function public.stat_rows()
returns table (match_id uuid, played_on date, opponent text, target_id uuid, avg_score numeric,
               mvp boolean, dandy boolean, vaya_dia boolean, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with vm as (
    select m.id, m.played_on, m.opponent from public.matches m where public.results_visible(m.id)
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
$$;
revoke execute on function public.stat_rows() from public, anon, authenticated;
