-- Un MVP por partido. Solo se comparan objetivos con resultados ya visibles.
create function public.mvp_winners()
returns table (match_id uuid, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_matches as (
    select m.id from public.matches m where public.results_visible(m.id)
  ), rated_targets as (
    select r.match_id, r.target_id,
           round(avg(r.score), 2) avg_score,
           count(*) filter (where r.score = 10) tens
      from public.ratings r
      join visible_matches vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
  ), mvp_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av
      join visible_matches vm on vm.id = av.match_id
     where av.award = 'mvp'
     group by av.match_id, av.target_id
  ), ranked as (
    select rt.match_id, rt.target_id,
           row_number() over (
             partition by rt.match_id
             order by mv.votes desc, rt.avg_score desc, rt.tens desc,
                      md5(rt.match_id::text || ':' || rt.target_id::text), rt.target_id
           ) rn
      from rated_targets rt
      join mvp_votes mv using (match_id, target_id)
  )
  select r.match_id, r.target_id from ranked r where r.rn = 1
$$;
revoke execute on function public.mvp_winners() from public, anon, authenticated;

-- La firma pública y el formato de awards se conservan; los votos MVP solo salen
-- junto al ganador. Dandy y Vaya día siguen mostrando sus recuentos habituales.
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
  ), winner as (
    select w.target_id from public.mvp_winners() w where w.match_id = p_match
  )
  select r.target_id, p.display_name, r.kind, r.avg_score, r.n_ratings,
         case when r.kind = 'player' then
           (select coalesce(jsonb_object_agg(a.award, a.n), '{}') from award_counts a
             where a.target_id = r.target_id
               and (a.award <> 'mvp' or exists (select 1 from winner w where w.target_id = r.target_id)))
         else '{}' end,
         (select coalesce(jsonb_object_agg(x.badge, x.n), '{}') from
            (select bk badge, count(*) n
               from public.ratings r2 cross join lateral unnest(r2.badges) bk
              where r2.match_id = p_match and r2.target_id = r.target_id and r2.kind = r.kind
              group by bk) x)
    from rated_targets r join public.players p on p.id = r.target_id
   order by r.kind, r.avg_score desc
$$;

-- MVP único; los otros dos premios conservan sus empates y criterio por votos.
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
  ), aw as (
    select av.match_id, av.award, av.target_id,
           rank() over (partition by av.match_id, av.award order by count(*) desc) rk
      from public.award_votes av join vm on vm.id = av.match_id
     where av.award in ('dandy', 'vaya_dia')
     group by av.match_id, av.award, av.target_id
  )
  select rr.match_id, rr.played_on, rr.opponent, rr.target_id, rr.avg_score,
         mw.target_id is not null,
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'dandy' and aw.rk = 1),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'vaya_dia' and aw.rk = 1),
         rr.pos_badges, rr.neg_badges
    from rr
    left join public.mvp_winners() mw on mw.match_id = rr.match_id and mw.target_id = rr.target_id
$$;
revoke execute on function public.stat_rows() from public, anon, authenticated;
