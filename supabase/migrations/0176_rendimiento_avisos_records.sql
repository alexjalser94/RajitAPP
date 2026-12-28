-- 0176: rendimiento de my_notifications y records_danger. Mismas reglas y mismos resultados.
-- create or replace conserva los grants (0010 y 0145).

-- = 0010, con las estadísticas leídas una sola vez por llamada.
create or replace function public.my_notifications()
returns table (id uuid, kind text, match_id uuid, opponent text, played_on date)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_neg uuid[]; -- mis partidos visibles con media negativa
begin
  if v_me is null or not public.is_member() then return; end if;
  -- En variable y no en una CTE: el select final tiene que ver lo que inserta la sentencia anterior.
  v_neg := array(select s.match_id from public.stat_rows() s where s.target_id = v_me and s.avg_score < 0);
  insert into public.notifications (player_id, kind, match_id)
  select v_me, 'rajada', s.match_id
    from unnest(v_neg) s(match_id)
   where (select count(*) from public.ballots b where b.match_id = s.match_id) >=
         (select count(*) from public.attendance a join public.players p on p.id = a.player_id
           where a.match_id = s.match_id and p.active and p.profile_completed)
  on conflict do nothing;
  return query
  select n.id, n.kind, n.match_id, m.opponent, m.played_on
    from public.notifications n join public.matches m on m.id = n.match_id
   where n.player_id = v_me and n.read_at is null and n.match_id = any (v_neg)
   order by n.created_at;
end $$;

-- = 0145, con los dueños de cada récord contados una vez en top.
create or replace function public.records_danger() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare v_res jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform public.records_book_cached(); -- refresca la copia si ha caducado

  with rw as materialized (
    select r.key, r.player_id, r.mo, r.season_id, r.value, d.grain, d.section
      from public.record_rows r
      join public.record_defs() d on d.key = r.key and not d.minor and d.grain in ('R', 'H')
     where d.key not in ('retos_balance', 'retos_perdida', 'dt_pct_victorias') -- ni euros ni porcentajes
  ), last as (
    select max(r.mo) mo from public.record_rows r
  ), played as (
    select r.player_id, max(r.mo) mo from public.record_rows r where r.key = 'partidos_total' group by r.player_id
  ), now_ as (
    -- Total vigente (H) o último tramo (R) de cada uno.
    select distinct on (rw.key, rw.player_id) rw.* from rw order by rw.key, rw.player_id, rw.mo desc
  ), top as (
    -- holders: jugadores distintos con la marca máxima (count distinct no cuenta al equipo, player_id null).
    select x.key, x.v, count(distinct x.player_id) holders
      from (select rw.key, rw.player_id, rw.value, max(rw.value) over (partition by rw.key) v from rw) x
     where x.value = x.v
     group by x.key, x.v
  ), c as (
    select n.key, n.player_id, n.value, t.v record, t.v - n.value distance,
           n.grain = 'R' and coalesce(p.mo < l.mo, false) and n.section not in ('asistencia', 'dt') paused
      from now_ n
      join top t on t.key = n.key
     cross join last l
      left join played p on p.player_id = n.player_id
     where t.v >= 3 and case
       when n.grain = 'H' then t.v - n.value between 1 and 2
       else
         n.season_id is not distinct from (select s.id from public.current_season() s)
         -- Racha viva: equipo, DT y asistencia, en el último partido; el resto, en el último que jugó (una ausencia pausa).
         and case when n.player_id is null or n.section in ('asistencia', 'dt') then n.mo = l.mo
                  else n.mo = p.mo and l.mo - p.mo <= 1 end
         and (t.v - n.value = 1
              -- Empate con otro jugador: n ya es uno de los holders.
              or (n.value = t.v and n.player_id is not null and t.holders > 1))
     end
  )
  select coalesce(jsonb_agg(to_jsonb(x) order by x.distance, x.record desc, x.key, x.player_id), '[]') into v_res
    from (select c.key, c.player_id, c.value, c.record, c.distance, c.paused from c
           order by c.distance, c.record desc, c.key, c.player_id limit 5) x;
  return v_res;
end $$;
