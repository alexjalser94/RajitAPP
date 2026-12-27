-- RajitAPP: auditoría del valor de mercado. NO es migración y es SOLO LECTURA (transacción read only + rollback).
-- Ejecutar con rol postgres (usa funciones internas sin grant): psql -f, o pegarlo en el SQL Editor.
-- Un solo resultado con dos bloques:
--   'jugador': una fila por jugador y temporada con movimientos. base + movimientos + ajuste_suelo = valor, y
--              `diferencia` debe ser 0 (los descuadres salen primero). `valor` = último value_after del libro; el ajuste
--              se calcula aparte (mínimo del saldo acumulado sin suelo), no despejándolo del valor.
--   'origen':  P10/25/50/75/90 del importe de cada movimiento (jugador y partido) por temporada y origen.
--              `movimientos` es la suma; en 'challenge' tiene que ser 0 y por eso repite en `diferencia`.
-- Los importes son los nominales, salvo los retos v2, que ya vienen con lo realmente transferido.
begin transaction read only;

with sw as materialized (
  select * from public.season_windows()
), mov as materialized (
  select s.player_id, s.match_id, 'sport' source, null::uuid ref_id, s.delta from public.market_moves_sport(null) s
  union all
  select e.player_id, e.match_id, e.source, e.ref_id, e.delta from public.market_extras(null) e
), mv as materialized (
  -- Orden de market_run: con reto v2, deporte -> reto -> resto -> gala, cada paso con suelo; sin él, todo junto -> gala.
  select x.*, coalesce(sw.id, 0) sid, sw.label, m.played_on, m.jornada,
         case when x.source = 'annual' then 4
              when not x.v2 then 3
              when x.source = 'sport' then 1
              when x.source = 'challenge' then 2
              else 3 end stage
    from (select mov.*, coalesce(bool_or(c.rules_version >= 2) over (partition by mov.player_id, mov.match_id), false) v2
            from mov left join public.challenges c on mov.source = 'challenge' and c.id = mov.ref_id) x
    join public.matches m on m.id = x.match_id
    left join sw on m.played_on >= sw.lo and m.played_on < sw.hi
), st as (
  select mv.player_id, mv.sid,
         sum(sum(mv.delta)) over (partition by mv.player_id, mv.sid
                                  order by mv.played_on, mv.jornada nulls last, mv.match_id, mv.stage) acc
    from mv group by mv.player_id, mv.sid, mv.played_on, mv.jornada, mv.match_id, mv.stage
), calc as (
  select t.player_id, t.sid, t.n, t.total, greatest(0, -(100 + f.low)) suelo
    from (select mv.player_id, mv.sid, count(*) n, sum(mv.delta) total from mv group by 1, 2) t
    join (select st.player_id, st.sid, min(st.acc) low from st group by 1, 2) f using (player_id, sid)
), led as (
  select distinct on (l.player_id, coalesce(sw.id, 0)) l.player_id, coalesce(sw.id, 0) sid, l.value_after
    from public.market_ledger(null) l
    left join sw on l.played_on >= sw.lo and l.played_on < sw.hi
   order by l.player_id, coalesce(sw.id, 0), l.played_on desc, l.jornada desc nulls first, l.match_id desc
), r as (
  select 'jugador' bloque, sid, p.display_name jugador, null::text origen, coalesce(c.n, 0) n, 100::numeric base,
         coalesce(c.total, 0) movimientos, coalesce(c.suelo, 0) ajuste_suelo, coalesce(l.value_after, 100) valor,
         100 + coalesce(c.total, 0) + coalesce(c.suelo, 0) - coalesce(l.value_after, 100) diferencia,
         null::numeric[] pct
    from calc c full join led l using (player_id, sid)
    join public.players p on p.id = player_id
  union all
  select 'origen', mv.sid, null, mv.source, count(*), null, sum(mv.delta), null, null,
         case when mv.source = 'challenge' then sum(mv.delta) end,
         percentile_cont(array[0.1, 0.25, 0.5, 0.75, 0.9]) within group (order by mv.delta)::numeric[]
    from mv group by mv.sid, mv.source
)
select r.bloque, sw.label temporada, r.jugador, r.origen, r.n, r.base, r.movimientos, r.ajuste_suelo, r.valor, r.diferencia,
       round(r.pct[1], 2) p10, round(r.pct[2], 2) p25, round(r.pct[3], 2) p50, round(r.pct[4], 2) p75, round(r.pct[5], 2) p90
  from r left join sw on sw.id = r.sid
 order by coalesce(r.diferencia, 0) <> 0 desc, r.bloque, sw.lo, r.origen, r.valor desc, r.jugador;

rollback;
