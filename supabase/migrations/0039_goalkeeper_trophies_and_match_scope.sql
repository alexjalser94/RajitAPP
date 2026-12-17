-- Jirafa y Ñirafa se conceden solo cuando el jugador figura como portero en ese partido.
create or replace function public.trophy_status(p_player uuid, p_year int)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with sr as (
    select * from public.stat_rows() where extract(year from played_on) = p_year
  ), s as (
    select * from sr where target_id = p_player
  ), streak as (
    select min(avg_score) over (order by played_on, match_id rows between 2 preceding and current row) mn,
           count(*) over (order by played_on, match_id rows between 2 preceding and current row) c
      from s
  ), ym as (
    select * from public.matches m where m.published and extract(year from m.played_on) = p_year
  ), pl as (
    select a.player_id, count(*) n from public.attendance a join ym on ym.id = a.match_id
     where a.role = 'played' group by a.player_id
  ), agg as (
    select target_id, count(*) rated, avg(avg_score) a, count(*) filter (where mvp) mvps
      from sr group by target_id
  ), spec as (
    select ms.player_id, count(*) n from public.match_signups ms join ym on ym.id = ms.match_id
     where ms.signup_role = 'spectator' and ms.status = 'attended' group by ms.player_id
  ), league as (
    select ym.id, row_number() over (order by ym.played_on, ym.id) rn
      from ym where ym.jornada is not null and ym.finished
  ), lp as (
    -- gaps-and-islands: partidos de liga jugados consecutivos comparten grp.
    select l.rn - row_number() over (order by l.rn) grp
      from league l join public.attendance a on a.match_id = l.id and a.player_id = p_player and a.role = 'played'
  ), rt as (
    -- Solo valoraciones de filas visibles de stat_rows (k >= umbral); se devuelven agregadas.
    select count(*) filter (where r.score < 0) neg,
           count(*) filter (where r.score = 10) tens,
           coalesce(sum((select count(*) from unnest(r.badges) k where k = 'mecha_corta')), 0) mecha
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
  ), career as (
    -- Contadores históricos solo a partir de filas visibles de stat_rows (partido cerrado y umbral k).
    select count(distinct s_all.match_id) filter (where s_all.avg_score < 5) low_matches,
           coalesce(sum(cardinality(array_positions(r.badges, 'coladero'))), 0)::bigint coladero,
           coalesce(sum(cardinality(array_positions(r.badges, 'escopeta'))), 0)::bigint escopeta,
           coalesce(sum(cardinality(array_positions(r.badges, 'desaparecido'))), 0)::bigint desaparecido,
           coalesce(sum(cardinality(array_positions(r.badges, 'salvador'))), 0)::bigint salvador,
           coalesce(sum(cardinality(array_positions(r.badges, 'manos_hierro'))), 0)::bigint manos_hierro,
           coalesce(sum(cardinality(array_positions(r.badges, 'mago'))), 0)::bigint mago,
           coalesce(sum(cardinality(array_positions(r.badges, 'fundido'))), 0)::bigint fundido,
           coalesce(sum(cardinality(array_positions(r.badges, 'mecha_corta'))), 0)::bigint mecha_corta,
           coalesce(sum(cardinality(array_positions(r.badges, 'mantequilla'))), 0)::bigint mantequilla
      from public.stat_rows() s_all
      left join public.ratings r on r.match_id = s_all.match_id and r.target_id = s_all.target_id and r.kind = 'player'
     where s_all.target_id = p_player
  ), rep as (    select coalesce(sum(r.goals), 0) goals, coalesce(sum(r.assists), 0) assists,
           count(*) filter (where r.red_card) reds,
           count(*) filter (where r.red_reason = 'hablar') hablar,
           count(*) filter (where r.red_reason = 'patada') patada,
           coalesce(sum(r.pen_committed), 0) pc, coalesce(sum(r.pen_missed), 0) pm,
           coalesce(sum(r.pen_scored), 0) ps, coalesce(sum(r.pen_won), 0) pw,
           coalesce(sum(r.fk_goals), 0) fk, coalesce(sum(r.bicycle_goals), 0) bi,
           coalesce(sum(r.goals) filter (where a.goalkeeper), 0) gkg,
           coalesce(sum(r.goals_conceded) filter (where a.goalkeeper), 0) conc,
           -- Juan Palomo: goles sin asistencia recibida en ese partido (penaltis cuentan; propia no).
           coalesce(sum(greatest(r.goals - coalesce((select sum(x.n) from public.match_assists x
                                                      where x.match_id = r.match_id and x.scorer_id = p_player), 0), 0)), 0) solo
      from public.match_reports r join ym on ym.id = r.match_id
      left join public.attendance a using (match_id, player_id) -- left: informes sin fila de alineación siguen contando como en 0023
     where r.player_id = p_player
  ), mx as (
    -- Asistencias que he dado por goleador: en el año y en toda la historia (partidos publicados).
    select coalesce(max(ny), 0) year_max, coalesce(max(nt), 0) all_max from (
      select sum(ma.n) filter (where extract(year from m.played_on) = p_year) ny, sum(ma.n) nt
        from public.match_assists ma join public.matches m on m.id = ma.match_id and m.published
       where ma.assister_id = p_player group by ma.scorer_id) q
  ), ab as (
    -- Ausencias propias en partidos terminados del año (motivo solo del propio jugador).
    select count(*) filter (where ms.absence_reason = 'lesion') les,
           count(*) filter (where ms.absence_reason = 'viaje') via,
           count(*) filter (where ms.absence_reason is null or ms.absence_reason = 'otro') sinm
      from public.match_signups ms join public.matches m on m.id = ms.match_id
     where m.finished and extract(year from m.played_on) = p_year
       and ms.player_id = p_player and ms.status = 'absent'
  ), st as (
    select (select count(*) from s) rated,
           coalesce((select n from pl where player_id = p_player), 0) played,
           (select avg(avg_score) from s) avg,
           (select count(*) from s where mvp) mvps,
           (select count(*) from s where vaya_dia) vds,
           exists (select 1 from streak where c = 3 and mn >= 7) racha,
           exists (select 1 from public.stat_rows() r where r.target_id = p_player and r.avg_score < 0) rajado,
           exists (select 1 from lp group by grp having count(*) >= 5) constante,
           (select count(*) from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
             where a.role = 'played' and a.goalkeeper and ym.finished and ym.goals_against = 0) porterias0,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where a.role = 'played' and a.goalkeeper and ym.finished and ym.goals_against >= 6) nirafa,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player) dt,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for > ym.goals_against) dt_w,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for < ym.goals_against) dt_l,
           public.season_closed(p_year) closed,
           exists (select 1 from agg where target_id = p_player and rated >= 5
                     and a = (select max(a) from agg where rated >= 5)) goat,
           exists (select 1 from agg g where g.target_id = p_player and g.mvps > 0
                     and g.mvps = (select max(mvps) from agg)
                     and g.a = (select max(a) from agg where mvps = g.mvps)) elegido,
           exists (select 1 from pl where player_id = p_player and n = (select max(n) from pl)) omni,
           exists (select 1 from pl where player_id = p_player and n = (select min(n) from pl)
                     and (select min(n) from pl) < (select max(n) from pl)) quien,
           exists (select 1 from spec where player_id = p_player and n = (select max(n) from spec)) la12,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where ym.finished and a.starter and ym.coach_player_id is not null
                    group by ym.coach_player_id having count(*) >= 2) bronco,
           -- Histórico (sin año): solo se sabe si ha dado 3 dieces a una misma persona.
           exists (select 1 from private.ten_counts tc where tc.voter_id = p_player and tc.n = 3) chupa
  )
  select t.k, coalesce(t.ok, false) from st, rt, rep, ab, mx, career, lateral (values
    ('debutante', st.rated >= 1), ('fijo_5', st.played >= 5), ('fijo_10', st.played >= 10),
    ('fijo_20', st.played >= 20), ('notable', coalesce(st.avg, 0) >= 8), ('mvp_1', st.mvps >= 1),
    ('mvp_3', st.mvps >= 3), ('racha_7', st.racha), ('vaya_dia_1', st.vds >= 1), ('rajado', st.rajado),
    ('constante', st.constante), ('bocas', rep.hablar >= 1), ('rompepiernas', rep.patada >= 1),
    ('rey_tangana', rt.mecha >= 10),
    ('saco_boxeo', exists (select 1 from private.rajador_counts rc where rc.voter_id = p_player and rc.negative_count = 10)),
    ('diana', exists (select 1 from private.rajador_counts rc where rc.voter_id = p_player and rc.low_count = 10)),
    ('mis_amigos', st.dt >= 5), ('pep_guardiola', st.dt_w >= 3), ('juanma_miranda', st.dt_l >= 3),
    ('pitichi', rep.goals >= 15), ('pablo_alfaro', rep.reds >= 2), ('jirafa', st.porterias0 >= 3),
    ('nirafa', st.nirafa), ('metela_tu', rep.assists >= 10), ('vaya_dia_3', st.vds >= 3),
    ('goat', st.goat and st.closed), ('el_elegido', st.elegido and st.closed),
    ('omnipresente', st.omni and st.closed), ('tu_quien_eres', st.quien and st.closed),
    ('la_12', st.la12 and st.closed),
    ('torpe', rep.pc >= 1), ('metepatas', rep.pc >= 3), ('sergio_ramos', rep.pm >= 1),
    ('deja_intentarlo', rep.pm >= 3), ('nueve_mm', rep.ps >= 1), ('triple_20', rep.ps >= 3),
    ('pillo', rep.pw >= 1), ('salmonete', rep.pw >= 3), ('francotirador', rep.fk >= 1),
    ('juninho', rep.fk >= 3), ('puskas', rep.bi >= 1), ('rogerio_ceni', rep.gkg >= 1),
    ('puchimbol', rt.neg >= 5), ('amigos_bronco', st.bronco), ('t_rex', rep.conc >= 15),
    ('estatua', rep.conc >= 30), ('el_pupas', ab.les >= 5), ('willy_fog', ab.via >= 5),
    ('sinverguenza', ab.sinm >= 10),
    ('mejor_amigo', mx.year_max >= 5), ('hermanos_otra_madre', mx.all_max >= 10),
    ('juan_palomo', rep.solo >= 5), ('impecable', rt.tens >= 1), ('chupapollas', st.chupa),
    ('mala_epoca', career.low_matches >= 3),
    ('queso_suizo', career.coladero >= 30), ('punteria_feria', career.escopeta >= 30),
    ('sturridge', career.desaparecido >= 30), ('dali', career.salvador >= 30),
    ('terminator', career.manos_hierro >= 30), ('oliver_y_benji', career.mago >= 30),
    ('tieso', career.fundido >= 30), ('cerilla', career.mecha_corta >= 30),
    ('flan', career.mantequilla >= 30)
  ) t(k, ok)
$$;
revoke execute on function public.trophy_status(uuid, int) from public, anon, authenticated;
-- Helpers internos acotados para la consulta de un partido.
create function public.mvp_winners(p_match uuid)
returns table (match_id uuid, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and public.results_visible(m.id)
  ), rated_targets as (
    select r.match_id, r.target_id, round(avg(r.score), 2) avg_score,
           count(*) filter (where r.score = 10) tens
      from public.ratings r join visible_match vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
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
revoke execute on function public.mvp_winners(uuid) from public, anon, authenticated;

create function public.match_award_winners(p_match uuid)
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and public.results_visible(m.id)
  ), rated_targets as (
    select r.match_id, r.target_id from public.ratings r
      join visible_match vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
  ), mvp as materialized (
    select w.match_id, w.target_id from public.mvp_winners(p_match) w
  ), dandy_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av join visible_match vm on vm.id = av.match_id
     where av.award = 'dandy'
     group by av.match_id, av.target_id
  ), dandy_ranked as (
    select dv.match_id, dv.target_id,
           rank() over (partition by dv.match_id order by dv.votes desc) position
      from dandy_votes dv
  ), dandy as materialized (
    select d.match_id, d.target_id from dandy_ranked d
      join rated_targets rt using (match_id, target_id)
     where d.position = 1
  ), vaya_candidates as (
    select rt.match_id, rt.target_id from rated_targets rt
     where not exists (select 1 from mvp w where w.match_id = rt.match_id and w.target_id = rt.target_id)
       and not exists (select 1 from dandy w where w.match_id = rt.match_id and w.target_id = rt.target_id)
  ), vaya_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av join vaya_candidates vc using (match_id, target_id)
     where av.award = 'vaya_dia'
     group by av.match_id, av.target_id
  ), vaya as (
    select v.match_id, v.target_id from (
      select vv.match_id, vv.target_id,
             rank() over (partition by vv.match_id order by vv.votes desc) position
        from vaya_votes vv
    ) v where v.position = 1
  )
  select m.match_id, 'mvp'::public.award, m.target_id from mvp m
  union all
  select d.match_id, 'dandy'::public.award, d.target_id from dandy d
  union all
  select v.match_id, 'vaya_dia'::public.award, v.target_id from vaya v
$$;
revoke execute on function public.match_award_winners(uuid) from public, anon, authenticated;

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
    select w.target_id, w.award from public.match_award_winners(p_match) w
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
