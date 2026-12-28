-- RajitAPP 0177: los objetivos v2 cuentan la temporada completa, no solo los partidos ya cargados en el calendario.
-- Restantes = max(calendario de la temporada, temporada anterior o planned_default) menos los ya pasados (como 0102).
-- Sin ningún partido por jugar en el calendario sigue siendo 0: no hay opciones ni firma.
-- Lo firmado no cambia (meta y planned viven en season_goals.params); opciones y proyección se calculan al vuelo.
create or replace function public.goal2_remaining(p_season int) returns int
language sql stable security definer set search_path = '' as $$
  with w as (
    select x.* from (select sw.id, sw.lo, sw.hi, lag(sw.id) over (order by sw.starts_on) prev
                       from public.season_windows() sw) x
     where x.id = p_season
  ), c as (
    select count(*)::int total,
           count(*) filter (where not m.finished
             and (m.played_on + coalesce(m.kickoff, time '00:00')) at time zone 'Europe/Madrid' > now())::int rest
      from public.matches m, w
     where not m.cancelled and m.played_on >= w.lo and m.played_on < w.hi
  ), fb as (
    -- nullif: sin temporada anterior (o vacía) count() da 0, no null.
    select coalesce(nullif((select count(*)::int from w, public.season_windows() sw, public.matches m
                             where sw.id = w.prev and not m.cancelled
                               and m.played_on >= sw.lo and m.played_on < sw.hi), 0),
                    (public.goal_params()->>'planned_default')::int) n
  )
  select case when c.rest = 0 then 0 else greatest(c.rest, fb.n - (c.total - c.rest)) end from c, fb
$$;
revoke all on function public.goal2_remaining(int) from public, anon, authenticated;
