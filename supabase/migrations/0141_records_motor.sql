-- 0141 (v1.0.41): motor de récords (spec 06 v2, F6). Fuente única de definiciones, filas candidatas e historial.
-- * record_defs() = clave, sentido, polaridad, sección y grano (P partido, R racha, H acumulado, T temporada). Las
--   `minor` no salen en records_book. record_rows_calc() = candidatos visibles; los H son el total tras cada partido.
-- * record_rows y record_events son CACHÉ reconstruible (RLS sin políticas ni grants): solo las rellena
--   records_cache_refresh, con el bloqueo y el TTL de siempre. Nunca son fuente de nada que no se pueda recalcular.
-- * Rachas: dos partidos seguidos del equipo sin jugar rompen, y el cambio de temporada también; una ausencia no.
--   Jugar sin informe (o sin nota visible) ni suma ni rompe.
-- * nota_max/nota_min exigen 5 valoraciones; ninguna salida dice cuántas hubo ni por qué falta una marca.
-- * forma_max en enteros, como player_form (0137): con decimales se podría despejar el nº de valoraciones.
-- * Solo perf_rows (vía form_series), attendance, matches, match_reports, retos y mercado. Ninguna tabla de votos.
-- * RPC a miembros: records_book (en vivo, mismo JSON) y records_book_cached (la que usan las pantallas).
-- * Al migrar no nacen noticias ni sobres por el mero cambio de reglas (bloques inicial y final).
set local statement_timeout = 0; -- db push: el recálculo no debe cortarse

-- Foto con las reglas anteriores: al final solo se silencia la diferencia.
do $$
declare
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and not p.pending and p.user_id is not null
                  order by p.created_at limit 1);
begin
  create temp table f141_old (k text primary key, v numeric) on commit drop;
  create temp table f141_trophies (player_id uuid, key text) on commit drop;
  if v_uid is null then return; end if;
  perform pg_advisory_xact_lock(hashtext('press_generate')); -- espera: press_generate usa try y no volvería a intentarlo
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  update public.records_cache set j = public.records_book(), at = now() where id = 1;
  insert into pg_temp.f141_old
  select e->>'key', (e->>'value')::numeric from public.records_cache c cross join jsonb_array_elements(c.j) e where c.id = 1;
  insert into pg_temp.f141_trophies
  select p.id, v.key from public.players p cross join lateral public.trophy_status_a8(p.id) v
   where p.active and not p.pending and v.ok
     and v.key in ('hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros');
  perform set_config('request.jwt.claims', '{}', true);
end $$;

create or replace function public.records_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":2,"note_hi":8,"note_lo":5,"note_min_ratings":5}'::jsonb
$$;
revoke execute on function public.records_params() from public, anon, authenticated;

-- section = lib/records.ts. neg = trophy_status_a8 (más las colectivas, que no tienen dueño jugador).
create function public.record_defs()
returns table (key text, dir int, neg boolean, section text, grain text, minor boolean)
language sql immutable set search_path = '' as $$
  values
    ('goles_partido', 1, false, 'partido', 'P', false),
    ('asistencias_partido', 1, false, 'partido', 'P', false),
    ('ga_partido', 1, false, 'partido', 'P', false),
    ('nota_max', 1, false, 'partido', 'P', false),
    ('nota_min', -1, true, 'partido', 'P', false),
    ('chapas_pos', 1, false, 'partido', 'P', false),
    ('chapas_neg', 1, true, 'partido', 'P', false),
    ('goles_total', 1, false, 'acumulado', 'H', false),
    ('asistencias_total', 1, false, 'acumulado', 'H', false),
    ('partidos_total', 1, false, 'acumulado', 'H', false),
    ('mvp_total', 1, false, 'acumulado', 'H', false),
    ('dandy_total', 1, false, 'acumulado', 'H', false),
    ('nvp_total', 1, true, 'acumulado', 'H', false),
    ('racha_goles', 1, false, 'racha', 'R', false),
    ('racha_asistencias', 1, false, 'racha', 'R', false),
    ('racha_nota_alta', 1, false, 'racha', 'R', false),
    ('racha_nota_baja', 1, true, 'racha', 'R', false),
    ('racha_mvp', 1, false, 'racha', 'R', false),
    ('racha_nvp', 1, true, 'racha', 'R', false),
    ('racha_victorias', 1, false, 'racha', 'R', false),
    ('victoria_max', 1, false, 'equipo', 'P', false),
    ('derrota_max', 1, true, 'equipo', 'P', false),
    ('goles_favor', 1, false, 'equipo', 'P', false),
    ('goles_contra', 1, true, 'equipo', 'P', false),
    ('mercado_max', 1, false, 'mercado', 'P', false),
    ('mercado_min', -1, true, 'mercado', 'P', false),
    ('mercado_subida', 1, false, 'mercado', 'P', false),
    ('mercado_caida', -1, true, 'mercado', 'P', false),
    ('mercado_subida_sport', 1, false, 'mercado', 'P', false),
    ('mercado_caida_sport', -1, true, 'mercado', 'P', false),
    ('retos_ganados', 1, false, 'retos', 'H', false),
    ('retos_balance', 1, false, 'retos', 'H', false),
    ('forma_max', 1, false, 'forma', 'P', false)
$$;
revoke all on function public.record_defs() from public, anon, authenticated;

-- Sin claves ajenas a propósito: es caché, y su KEY SHARE sobre matches chocaría con el FOR UPDATE de submit_ballot.
create table public.record_rows (
  key text not null,
  player_id uuid,              -- null = marca del equipo
  match_id uuid not null,
  mo int not null,             -- orden canónico del partido (played_on, jornada, id)
  season_id smallint,
  value numeric not null,
  unique nulls not distinct (key, player_id, mo)
);
create table public.record_events (
  key text not null,
  mo int not null,
  match_id uuid not null,
  season_id smallint,
  type text not null check (type in ('ESTABLISHED', 'TIED', 'BROKEN', 'SELF_IMPROVED', 'RECAPTURED')),
  value numeric not null,
  prev_value numeric,
  owners uuid[] not null,      -- dueños tras el evento (vacío en las marcas del equipo: el dueño es el partido)
  displaced uuid[] not null,   -- dueños que la pierden en él
  primary key (key, mo)
);
alter table public.record_rows enable row level security;
alter table public.record_events enable row level security;
revoke all on public.record_rows, public.record_events from public, anon, authenticated;

create function public.record_rows_calc()
returns table (key text, player_id uuid, match_id uuid, mo int, season_id smallint, value numeric)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.records_params() p),
  ms as materialized (
    select m.id match_id, m.goals_for gf, m.goals_against ga, w.id sid,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id)::int mo
      from public.matches m
      left join public.season_windows() w on m.played_on >= w.lo and m.played_on < w.hi
     where m.published and m.finished and not m.cancelled
  ), led as materialized (select * from public.market_ledger(null)
  ), mvs as materialized (select * from public.market_moves_sport(null)
  ), gx as materialized (select * from public.goal_extras()
  ), fs as materialized (select * from public.form_series()  -- trae las columnas de perf_rows
  ), cr as materialized (select * from public.challenge_player_rows()
  ), pl as materialized (
    select a.player_id, ms.*, r.goals, r.assists
      from public.attendance a
      join ms on ms.match_id = a.match_id
      left join public.match_reports r on r.match_id = a.match_id and r.player_id = a.player_id
     where a.role = 'played'
  ), sg as (
    -- Tramo sin cortes: dos ausencias seguidas o un cambio de temporada abren otro.
    select x.*, count(*) filter (where x.cut) over (partition by x.player_id order by x.mo) seg
      from (select pl.*, pl.mo - lag(pl.mo) over w > 2 or pl.sid is distinct from lag(pl.sid) over w cut
              from pl window w as (partition by pl.player_id order by pl.mo)) x
  ), fl as (
    select u.k, sg.player_id, sg.match_id, sg.mo, sg.seg, u.flag
      from sg cross join prm
      left join fs on fs.match_id = sg.match_id and fs.player_id = sg.player_id
      cross join lateral (values
        ('racha_goles', sg.goals > 0), ('racha_asistencias', sg.assists > 0), ('racha_victorias', sg.gf > sg.ga),
        ('racha_nota_alta', fs.score >= (prm.p->>'note_hi')::numeric),
        ('racha_nota_baja', fs.score < (prm.p->>'note_lo')::numeric),
        ('racha_mvp', fs.mvp), ('racha_nvp', fs.vaya)) u(k, flag)
     where u.flag is not null  -- sin dato: ni suma ni rompe
  ), fr as (
    select fl.*, row_number() over (partition by fl.k, fl.player_id, fl.seg order by fl.mo) rn from fl
  ), tr as (
    select fr.*, fr.rn - row_number() over (partition by fr.k, fr.player_id, fr.seg order by fr.mo) isl from fr where fr.flag
  ), inc as (
    -- Acumulados: lo que suma cada partido; una fila solo cuando el total cambia.
    select u.k, pl.player_id, pl.match_id, pl.mo, u.d
      from pl left join fs on fs.match_id = pl.match_id and fs.player_id = pl.player_id
      cross join lateral (values ('goles_total', pl.goals::numeric), ('asistencias_total', pl.assists), ('partidos_total', 1),
        ('mvp_total', fs.mvp::int), ('dandy_total', fs.dandy::int), ('nvp_total', fs.vaya::int)) u(k, d)
     where u.d <> 0
    union all
    select u.k, cr.player_id, cr.match_id, ms.mo, sum(u.d)
      from cr join ms on ms.match_id = cr.match_id
      cross join lateral (values ('retos_ganados', (cr.result = 'win')::int::numeric), ('retos_balance', cr.delta)) u(k, d)
     where cr.result in ('win', 'draw', 'loss')
     group by u.k, cr.player_id, cr.match_id, ms.mo
    having sum(u.d) <> 0
  ), ev as (
    select u.k, pl.player_id, pl.match_id, u.v
      from pl cross join lateral (values ('goles_partido', pl.goals::numeric), ('asistencias_partido', pl.assists),
                                         ('ga_partido', pl.goals + pl.assists)) u(k, v)
     where u.v > 0
    union all
    select u.k, fs.player_id, fs.match_id, u.v
      from fs cross join prm
      cross join lateral (values ('nota_max', fs.score, fs.n >= (prm.p->>'note_min_ratings')::int),
                                 ('nota_min', fs.score, fs.n >= (prm.p->>'note_min_ratings')::int),
                                 ('chapas_pos', fs.pos::numeric, fs.pos > 0), ('chapas_neg', fs.neg::numeric, fs.neg > 0),
                                 ('forma_max', round(fs.f), fs.f is not null)) u(k, v, ok)
     where u.ok
    union all
    select tr.k, tr.player_id, tr.match_id, row_number() over (partition by tr.k, tr.player_id, tr.seg, tr.isl order by tr.mo)
      from tr
    union all
    select inc.k, inc.player_id, inc.match_id, sum(inc.d) over (partition by inc.k, inc.player_id order by inc.mo) from inc
    union all
    select u.k, null, ms.match_id, u.v
      from ms cross join lateral (values ('victoria_max', (ms.gf - ms.ga)::numeric), ('derrota_max', ms.ga - ms.gf),
                                         ('goles_favor', ms.gf), ('goles_contra', ms.ga)) u(k, v)
     where u.v > 0
    union all
    -- 0103: subidas/caídas sin los pagos que no son del partido; máximo y mínimo con el valor real.
    select u.k, led.player_id, led.match_id, u.v
      from led left join gx on gx.player_id = led.player_id and gx.match_id = led.match_id
      cross join lateral (select led.delta - coalesce(gx.delta, 0) d) q
      cross join lateral (values ('mercado_max', led.value_after, true), ('mercado_min', led.value_after, true),
                                 ('mercado_subida', q.d, q.d > 0), ('mercado_caida', q.d, q.d < 0)) u(k, v, ok)
     where u.ok
    union all
    select case when mvs.delta > 0 then 'mercado_subida_sport' else 'mercado_caida_sport' end, mvs.player_id, mvs.match_id, mvs.delta
      from mvs where mvs.delta <> 0
  )
  select ev.k, ev.player_id, ev.match_id, ms.mo, ms.sid, ev.v
    from ev join ms on ms.match_id = ev.match_id
   -- Dueños válidos: jugadores activos y no pendientes.
   where ev.player_id is null or ev.player_id in (select p.id from public.players p where p.active and not p.pending)
$$;
revoke all on function public.record_rows_calc() from public, anon, authenticated;

-- Historial a partir de record_rows. Cada partido es un lote: los que llegan a la vez a la mejor marca la comparten.
-- La marca nunca baja (en retos_balance es el máximo alcanzado, no el neto actual que enseña records_book).
create function public.record_events_calc()
returns table (key text, mo int, match_id uuid, season_id smallint, type text, value numeric, prev_value numeric,
               owners uuid[], displaced uuid[])
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  r record;
  v_key text;
  v_best numeric;
  v_own uuid[];
  v_past uuid[];  -- todos los que han sido dueños
  v_team boolean;
begin
  for r in
    select z.key k, z.mo, z.match_id mid, z.season_id sid, z.dir, z.sv,
           coalesce(array_agg(z.player_id order by z.player_id) filter (where z.player_id is not null), '{}') who
      from (select x.*, d.dir, x.value * d.dir sv, max(x.value * d.dir) over (partition by x.key, x.mo) top
              from public.record_rows x join public.record_defs() d on d.key = x.key
             -- Un acumulado a 0 o negativo no es marca; los de temporada no tienen historial hasta certificarse.
             where d.grain <> 'T' and (d.grain <> 'H' or x.value > 0)) z
     where z.sv = z.top
     group by z.key, z.mo, z.match_id, z.season_id, z.dir, z.sv
     order by z.key, z.mo
  loop
    if v_key is distinct from r.k then v_key := r.k; v_best := null; v_own := '{}'; v_past := '{}'; end if;
    v_team := cardinality(r.who) = 0;
    prev_value := v_best * r.dir;
    displaced := '{}';
    if v_best is null then
      type := 'ESTABLISHED';
      v_own := r.who;
    elsif r.sv > v_best then
      type := case when v_team then 'BROKEN'
                   when r.who <@ v_own then 'SELF_IMPROVED'
                   when exists (select 1 from unnest(r.who) u(p) where u.p = any (v_past) and u.p <> all (v_own)) then 'RECAPTURED'
                   else 'BROKEN' end;
      displaced := array(select u.p from unnest(v_own) u(p) where u.p <> all (r.who) order by 1);
      v_own := r.who;
    elsif r.sv = v_best and (v_team or not r.who <@ v_own) then
      type := 'TIED';
      v_own := array(select u.p from unnest(v_own || r.who) u(p) group by 1 order by 1);
    else
      continue;
    end if;
    v_best := r.sv;
    v_past := v_past || v_own;
    key := r.k; mo := r.mo; match_id := r.mid; season_id := r.sid; value := r.sv * r.dir; owners := v_own;
    return next;
  end loop;
end $$;
revoke all on function public.record_events_calc() from public, anon, authenticated;

-- JSON del libro (0092/0103). p_live = recalcula; si no, lee record_rows (el filtro constante evita ejecutar la otra rama).
create function public.record_book_json(p_live boolean) returns jsonb
language sql stable security definer set search_path = '' as $$
  with e as materialized (
    select x.key k, x.player_id, x.match_id, x.mo, x.value * d.dir sv, d.dir, d.grain, m.played_on, m.jornada
      from (select * from public.record_rows_calc() where p_live
            union all select * from public.record_rows where not p_live) x
      join public.record_defs() d on d.key = x.key and not d.minor
      join public.matches m on m.id = x.match_id
  ), pv as (
    select y.k, y.b, max(y.b) over (partition by y.k order by y.mo rows between unbounded preceding and 1 preceding) prev
      from (select e.k, e.mo, max(e.sv) b from e where e.grain <> 'H' group by e.k, e.mo) y
  ), best as (
    select pv.k, max(pv.b) b, count(*) filter (where pv.prev is not null and pv.b > pv.prev)::int broken from pv group by pv.k
  ), hold as (
    select distinct on (e.k, coalesce(e.player_id, e.match_id)) e.*
      from e join best on best.k = e.k and e.sv = best.b
     order by e.k, coalesce(e.player_id, e.match_id), e.mo
  ), acc as (
    -- Acumulados: el total vigente de cada jugador.
    select distinct on (e.k, e.player_id) e.k, e.player_id, e.sv from e where e.grain = 'H' order by e.k, e.player_id, e.mo desc
  ), top as (
    select a.k, a.player_id, a.sv from (select acc.*, max(acc.sv) over (partition by acc.k) b from acc where acc.sv > 0) a where a.sv = a.b
  )
  select coalesce(jsonb_agg(q.j order by q.j->>'key'), '[]'::jsonb) from (
    select jsonb_build_object('key', h.k, 'dir', case when h.dir = 1 then 'max' else 'min' end, 'value', best.b * h.dir,
             'times_broken', best.broken,
             'holders', jsonb_agg(jsonb_build_object('player_id', h.player_id, 'match_id', h.match_id,
                                    'jornada', h.jornada, 'played_on', h.played_on) order by h.mo, h.player_id))
      from hold h join best on best.k = h.k group by h.k, h.dir, best.b, best.broken
    union all
    select jsonb_build_object('key', top.k, 'dir', 'max', 'value', top.sv, 'times_broken', null,
             'holders', jsonb_agg(jsonb_build_object('player_id', top.player_id) order by top.player_id))
      from top group by top.k, top.sv
  ) q(j)
$$;
revoke all on function public.record_book_json(boolean) from public, anon, authenticated;

create or replace function public.records_book() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return public.record_book_json(true);
end $$;
revoke execute on function public.records_book() from public, anon;
grant execute on function public.records_book() to authenticated;

-- Interna (0107): mismo bloqueo y TTL. Quien espera el bloqueo reevalúa el WHERE y no repite el cálculo.
create or replace function public.records_cache_refresh() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform 1 from public.records_cache c where c.id = 1 and c.at < now() - interval '3 minutes' for update;
  if not found then return; end if;
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  delete from public.record_rows where key is not null; -- WHERE obligatorio (pg_safeupdate)
  insert into public.record_rows (key, player_id, match_id, mo, season_id, value)
  select c.key, c.player_id, c.match_id, c.mo, c.season_id, c.value from public.record_rows_calc() c;
  delete from public.record_events where key is not null;
  insert into public.record_events (key, mo, match_id, season_id, type, value, prev_value, owners, displaced)
  select c.key, c.mo, c.match_id, c.season_id, c.type, c.value, c.prev_value, c.owners, c.displaced
    from public.record_events_calc() c;
  update public.records_cache set j = public.record_book_json(false), at = now() where id = 1;
end $$;
revoke all on function public.records_cache_refresh() from public, anon, authenticated;

-- El libro para las pantallas: como mucho 3 minutos por detrás.
create function public.records_book_cached() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  begin
    -- Si otro ya lo está rehaciendo (my_trophies retiene la fila hasta el final) se sirve la copia anterior sin esperar.
    perform 1 from public.records_cache c
      where c.id = 1 and c.at < now() - interval '3 minutes' for update skip locked;
    if found then perform public.records_cache_refresh(); end if;
  exception when others or query_canceled then
    raise warning 'records_book_cached: % %', sqlstate, sqlerrm;
  end;
  return (select c.j from public.records_cache c where c.id = 1);
end $$;
revoke all on function public.records_book_cached() from public, anon, authenticated;
grant execute on function public.records_book_cached() to authenticated;

-- Primera carga con las reglas nuevas. Sin handler a propósito: si falla, la migración se deshace entera.
do $$
declare
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and not p.pending and p.user_id is not null
                  order by p.created_at limit 1);
  -- Como en 0137: inicio de temporada, para no contar en el Coleccionista del mes.
  v_at timestamptz := coalesce((select (s.starts_on + time '12:00') at time zone 'Europe/Madrid'
                                  from public.current_season() s), now());
begin
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  update public.records_cache set at = '-infinity' where id = 1;
  perform public.records_cache_refresh();
  -- Línea base de noticias: solo las claves cuyo valor cambia con las reglas; las demás conservan lo pendiente de publicar.
  with ch as (
    select coalesce(o.k, n.k) k, n.v, n.live
      from pg_temp.f141_old o
      full join (select e->>'key' k, (e->>'value')::numeric v, e->>'times_broken' is not null live
                   from public.records_cache c cross join jsonb_array_elements(c.j) e where c.id = 1) n on n.k = o.k
     where o.v is distinct from n.v
  )
  update public.press_state ps
     set record_base = coalesce((select jsonb_object_agg(b.key, b.value) from jsonb_each(ps.record_base) b
                                  where b.key not in (select ch.k from ch)), '{}')
                    || coalesce((select jsonb_object_agg(ch.k, ch.v) from ch where ch.live), '{}')
   where ps.id;
  -- Trofeos de récords que aparecen solo por el cambio de reglas (y sus metas): vistos, sin sobre.
  with nuevos as (
    insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
    select p.id, v.key, true, v_at
      from public.players p cross join lateral public.trophy_status_a8(p.id) v
     where p.active and not p.pending and p.user_id is not null and v.ok
       and v.key in ('hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros')
       and not exists (select 1 from pg_temp.f141_trophies x where x.player_id = p.id and x.key = v.key)
    on conflict do nothing
    returning player_id, trophy_key
  ), c as (
    select a.player_id, count(*) n, count(*) filter (where t.negative) neg
      from (select n.player_id, n.trophy_key from nuevos n
            union select pt.player_id, pt.trophy_key from public.player_trophies pt
                   where pt.player_id in (select n.player_id from nuevos n)) a
      join public.trophies t on t.key = a.trophy_key
     where a.trophy_key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe')
     group by a.player_id
  )
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
  select c.player_id, k.key, true, v_at
    from c cross join lateral (values ('caza_tesoros', c.n >= 25), ('el_antiheroe', c.neg >= 10)) k(key, ok)
   where k.ok
  on conflict do nothing;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
