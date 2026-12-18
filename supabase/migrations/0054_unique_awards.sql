-- MVP, Dandy y ÑVP (vaya_dia) únicos por partido. Ya no hay empates en ningún premio.
-- MVP: ya era único desde 0036 (votos desc, media del partido desc, nº de dieces desc, sorteo
--   estable md5(partido:jugador), id). No cambia.
-- Dandy: votos desc, media del partido DESC, id de jugador asc. Como en 0037, se ordena entre
--   todos los votados y si el primero no tiene media visible (< anon_threshold() notas) no hay
--   Dandy (no se promueve al siguiente). Sin media visible cuenta como la peor (nulls last), así
--   que en un empate nunca gana por desempate.
-- ÑVP: votos desc, media del partido ASC (gana el que menos media tiene), id asc. Solo son
--   candidatos los jugadores con media visible que no ganaron MVP ni Dandy (0037).
-- Una sola regla: la versión global match_award_winners() (usada por stat_rows y, a través de
-- ella, trophy_status, market_*, season_wrapped, season_rankings, match_summary...) delega ahora
-- en match_award_winners(p_match, false); match_results_core, match_live_results y match_wrapped
-- ya usaban la versión por partido.

create or replace function public.match_award_winners(p_match uuid, p_live boolean)
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and (p_live or public.results_visible(m.id))
  ), rated_targets as (
    select r.match_id, r.target_id, avg(r.score) avg_score from public.ratings r
      join visible_match vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
  ), mvp as materialized (
    select w.match_id, w.target_id from public.mvp_winners(p_match, p_live) w
  ), dandy_ranked as (
    select av.match_id, av.target_id, rt.avg_score,
           row_number() over (partition by av.match_id
             order by count(*) desc, rt.avg_score desc nulls last, av.target_id) position
      from public.award_votes av
      join visible_match vm on vm.id = av.match_id
      left join rated_targets rt on rt.match_id = av.match_id and rt.target_id = av.target_id
     where av.award = 'dandy'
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

-- ponytail: una llamada por partido; materializar si la temporada crece mucho.
create or replace function public.match_award_winners()
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  select w.* from public.matches m
   cross join lateral public.match_award_winners(m.id, false) w
$$;
revoke execute on function public.match_award_winners() from public, anon, authenticated;
