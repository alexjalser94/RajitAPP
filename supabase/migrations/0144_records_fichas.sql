-- 0144 (v1.0.44): fichas de récords (spec 06 v2, F9). record_detail y player_records leen SOLO la caché (0141).
-- * p_season: partidos y rachas de esa temporada; acumulados = lo sumado en ella; las medias vigentes ('A') no se
--   desglosan. Historial, anterior y jornadas en propiedad son del récord absoluto (p_season null).
-- * Ni muestras ni nº de votos. retos_balance: la marca es el neto vigente; el historial guarda el máximo alcanzado.

-- Mejor observación de cada jugador (en las marcas del equipo, de cada partido). Misma regla que record_book_json.
create function public.record_best(p_season smallint)
returns table (key text, player_id uuid, match_id uuid, mo int, season_id smallint, value numeric, sv numeric)
language sql stable security definer set search_path = '' as $$
  with x as (
    select r.key, r.player_id, r.match_id, r.mo, r.season_id, d.dir, d.grain,
           -- shortcut: una racha que no se corta por temporada cuenta entera en la temporada donde está cada partido.
           case when p_season is null or d.grain <> 'H' then r.value
                else r.value - coalesce((select b.value from public.record_rows b
                                          where b.key = r.key and b.player_id = r.player_id
                                            and b.mo < (select min(f.mo) from public.record_rows f where f.season_id = p_season)
                                          order by b.mo desc limit 1), 0) end v
      from public.record_rows r
      join public.record_defs() d on d.key = r.key
     where p_season is null or (r.season_id = p_season and d.grain <> 'A')
  ), c as (
    select x.* from x where x.grain in ('P', 'R')
    union all
    -- Acumulados, medias y temporada: el total vigente (en 'T', uno por temporada).
    select z.* from (select distinct on (x.key, x.player_id, case when x.grain = 'T' then x.season_id end) x.*
                       from x where x.grain in ('H', 'A', 'T')
                      order by x.key, x.player_id, case when x.grain = 'T' then x.season_id end, x.mo desc) z
     where z.dir = -1 or z.v > 0
  )
  select distinct on (c.key, coalesce(c.player_id, c.match_id))
         c.key, c.player_id, c.match_id, c.mo, c.season_id, c.v, c.v * c.dir
    from c
   order by c.key, coalesce(c.player_id, c.match_id), c.v * c.dir desc, c.mo
$$;
revoke all on function public.record_best(smallint) from public, anon, authenticated;

create function public.record_detail(p_key text, p_season smallint default null) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  d record;
  v_res jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform public.records_book_cached(); -- refresca la copia si ha caducado
  select * into d from public.record_defs() x where x.key = p_key;
  if not found then return null; end if;

  with b as materialized (
    select rb.*, m.jornada, m.played_on, rank() over (order by rb.sv desc)::int pos,
           -- Temporada en curso: provisional.
           d.grain = 'T' and not public.season_over()
             and rb.season_id is not distinct from (select c.id from public.current_season() c) provisional
      from public.record_best(p_season) rb
      join public.matches m on m.id = rb.match_id
     where rb.key = p_key
  ), j as (
    select b.pos, b.mo, b.player_id,
           jsonb_build_object('rank', b.pos, 'player_id', b.player_id, 'value', b.value, 'provisional', b.provisional)
           || case when d.grain = 'A' then '{}'::jsonb
                   else jsonb_build_object('match_id', b.match_id, 'jornada', b.jornada, 'played_on', b.played_on) end j
      from b
  ), ev as materialized (
    select e.*, m.jornada, m.played_on from public.record_events e
      join public.matches m on m.id = e.match_id
     where e.key = p_key and p_season is null
  ), own as (
    -- Jornadas en propiedad del tramo actual [desde, hoy] de cada dueño vigente.
    select o.p, (select min(e.mo) from ev e
                  where o.p = any (e.owners)
                    and e.mo > coalesce((select max(f.mo) from ev f where o.p <> all (f.owners)), 0)) since
      from (select unnest(e.owners) p from (select ev.owners from ev order by ev.mo desc limit 1) e) o
  ), total as (
    select count(*)::int n from public.matches m where m.published and m.finished and not m.cancelled
  )
  select jsonb_build_object(
      'key', d.key, 'dir', case when d.dir = 1 then 'max' else 'min' end, 'neg', d.neg, 'section', d.section,
      'grain', d.grain, 'minor', d.minor,
      'value', (select b.value from b where b.pos = 1 limit 1),
      'holders', coalesce((select jsonb_agg(j.j order by j.mo, j.player_id) from j where j.pos = 1), '[]'),
      'top', coalesce((select jsonb_agg(j.j order by j.pos, j.mo, j.player_id) from j where j.pos <= 5), '[]'),
      'previous', (select jsonb_build_object('value', e.prev_value, 'owners', to_jsonb(e.displaced))
                     from ev e where e.type in ('BROKEN', 'RECAPTURED', 'SELF_IMPROVED') order by e.mo desc limit 1),
      'broken', (select count(*) from ev e where e.type in ('BROKEN', 'RECAPTURED')),
      'self_improved', (select count(*) from ev e where e.type = 'SELF_IMPROVED'),
      'held', coalesce((select jsonb_agg(jsonb_build_object('player_id', own.p, 'jornadas', total.n - own.since + 1)
                                         order by own.since, own.p) from own cross join total where own.since is not null), '[]'),
      'history', coalesce((select jsonb_agg(jsonb_build_object('type', e.type, 'value', e.value, 'owners', to_jsonb(e.owners),
                                              'match_id', e.match_id, 'jornada', e.jornada, 'played_on', e.played_on)
                                            order by e.mo) from ev e), '[]'))
    || coalesce((select jsonb_build_object('label', g.label, 'emoji', g.emoji) from public.badges g
                  where d.minor and g.key = split_part(d.key, ':', 2)), '{}')
    into v_res;
  return v_res;
end $$;
revoke all on function public.record_detail(text, smallint) from public, anon, authenticated;
grant execute on function public.record_detail(text, smallint) to authenticated;

-- Marcas propias de un jugador. 'improved' = veces que se superó a sí mismo (solo partido y racha).
create function public.player_records(p_player uuid, p_season smallint default null) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_res jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform public.records_book_cached();

  with b as materialized (
    select * from public.record_best(p_season)
  ), top as (
    select b.key, max(b.sv) sv from b group by b.key
  ), h as (
    select y.key, y.value, y.mo, y.season_id,
           max(y.sv) over (partition by y.key order by y.mo rows between unbounded preceding and 1 preceding) prev, y.sv
      from (select r.key, r.value, r.mo, r.season_id, r.value * d.dir sv
              from public.record_rows r join public.record_defs() d on d.key = r.key and d.grain in ('P', 'R')
             where r.player_id = p_player and (p_season is null or r.season_id = p_season)) y
  ), imp as (
    select h.key, count(*) n,
           bool_or(h.season_id is not distinct from (select c.id from public.current_season() c)) now
      from h where h.sv > h.prev group by h.key
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'key', b.key, 'dir', case when d.dir = 1 then 'max' else 'min' end, 'neg', d.neg, 'section', d.section,
      'minor', d.minor, 'value', b.value, 'absolute', top.sv * d.dir, 'distance', top.sv - b.sv,
      'holds', b.sv = top.sv,
      'shared', b.sv = top.sv and (select count(*) from b o where o.key = b.key and o.sv = top.sv) > 1,
      'provisional', d.grain = 'T' and not public.season_over()
                     and b.season_id is not distinct from (select c.id from public.current_season() c),
      'improved', coalesce(imp.n, 0), 'improved_season', coalesce(imp.now, false))
      || case when d.grain = 'A' then '{}'::jsonb
              else jsonb_build_object('match_id', b.match_id, 'jornada', m.jornada, 'played_on', m.played_on) end
      || case when d.minor then jsonb_build_object('label', g.label, 'emoji', g.emoji) else '{}' end
      order by b.key), '[]')
    into v_res
    from b
    join top on top.key = b.key
    join public.record_defs() d on d.key = b.key
    join public.matches m on m.id = b.match_id
    left join imp on imp.key = b.key
    left join public.badges g on d.minor and g.key = split_part(b.key, ':', 2)
   where b.player_id = p_player;
  return v_res;
end $$;
revoke all on function public.player_records(uuid, smallint) from public, anon, authenticated;
grant execute on function public.player_records(uuid, smallint) to authenticated;
