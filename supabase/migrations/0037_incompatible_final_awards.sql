-- Los premios finales se calculan sobre resultados visibles. MVP mantiene su
-- desempate actual; Dandy conserva sus empates; Vaya día excluye a ambos.
create function public.match_award_winners()
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_matches as (
    select m.id from public.matches m where public.results_visible(m.id)
  ), rated_targets as (
    select r.match_id, r.target_id
      from public.ratings r
      join visible_matches vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
  ), mvp as materialized (
    select w.match_id, w.target_id from public.mvp_winners() w
  ), dandy_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av
      join visible_matches vm on vm.id = av.match_id
     where av.award = 'dandy'
     group by av.match_id, av.target_id
  ), dandy as materialized (
    select d.match_id, d.target_id
      from (
        select dv.match_id, dv.target_id,
               rank() over (partition by dv.match_id order by dv.votes desc) position
          from dandy_votes dv
      ) d
      join rated_targets rt using (match_id, target_id)
     where d.position = 1
  ), vaya_candidates as (
    select rt.match_id, rt.target_id
      from rated_targets rt
     where not exists (select 1 from mvp w where w.match_id = rt.match_id and w.target_id = rt.target_id)
       and not exists (select 1 from dandy w where w.match_id = rt.match_id and w.target_id = rt.target_id)
  ), vaya_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av
      join vaya_candidates vc using (match_id, target_id)
     where av.award = 'vaya_dia'
     group by av.match_id, av.target_id
  ), vaya as (
    select v.match_id, v.target_id
      from (
        select vv.match_id, vv.target_id,
               rank() over (partition by vv.match_id order by vv.votes desc) position
          from vaya_votes vv
      ) v
     where v.position = 1
  )
  select m.match_id, 'mvp'::public.award, m.target_id from mvp m
  union all
  select d.match_id, 'dandy'::public.award, d.target_id from dandy d
  union all
  select v.match_id, 'vaya_dia'::public.award, v.target_id from vaya v
$$;
revoke execute on function public.match_award_winners() from public, anon, authenticated;

-- Conserva firma/shape; los chips cuentan votos solo para ganadores finales.
create or replace function public.match_results(p_match uuid)
returns table (target_id uuid, display_name text, kind public.rating_kind, avg_score numeric,
               n_ratings bigint, awards jsonb, badges jsonb)
language sql stable security definer set search_path = '' as $$
  with rated_targets as (
    select r.target_id, r.kind, round(avg(r.score), 2) avg_score, count(*) n_ratings
      from public.ratings r
     where r.match_id = p_match and public.results_visible(p_match)
     group by r.target_id, r.kind
    having count(*) >= public.anon_threshold()
  ), award_counts as (
    select av.target_id, av.award, count(*) n
      from public.award_votes av
     where av.match_id = p_match
     group by av.target_id, av.award
  ), winners as materialized (
    select w.target_id, w.award from public.match_award_winners() w where w.match_id = p_match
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

-- Todos los consumidores de estadísticas usan los mismos premios finales.
create or replace function public.stat_rows()
returns table (match_id uuid, played_on date, opponent text, target_id uuid, avg_score numeric,
               mvp boolean, dandy boolean, vaya_dia boolean, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with vm as (
    select m.id, m.played_on, m.opponent from public.matches m where public.results_visible(m.id)
  ), rr as (
    select vm.id match_id, vm.played_on, vm.opponent, r.target_id, round(avg(r.score), 2) avg_score,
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
  select rr.match_id, rr.played_on, rr.opponent, rr.target_id, rr.avg_score,
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'mvp'),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'dandy'),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'vaya_dia'),
         rr.pos_badges, rr.neg_badges
    from rr
$$;
revoke execute on function public.stat_rows() from public, anon, authenticated;
