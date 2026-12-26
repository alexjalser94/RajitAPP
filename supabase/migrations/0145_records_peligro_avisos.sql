-- 0145 (v1.0.45): récords en peligro y avisos record_batido / record_perdido (spec 06 v2, F10).
-- * records_danger(): SOLO la caché (0141). Racha viva a 1 de igualar y acumulado a 2; nunca euros ni recuentos.
-- * Avisos: un aviso por persona, partido y kind; solo partidos con la votación cerrada DESPUÉS de esta migración
--   (press_state.record_notif_since) y como mucho 4 días antes, así ni lo histórico ni reconstruir la caché avisan.
--   Sin chapas (minor), sin ESTABLISHED y sin mejoras propias.

alter table public.press_state add column record_notif_since timestamptz not null default now();

create function public.records_danger() returns jsonb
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
    select rw.key, max(rw.value) v from rw group by rw.key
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
              or (n.value = t.v and exists (select 1 from rw o
                   where o.key = n.key and o.value = t.v and o.player_id <> n.player_id)))
     end
  )
  select coalesce(jsonb_agg(to_jsonb(x) order by x.distance, x.record desc, x.key, x.player_id), '[]') into v_res
    from (select c.key, c.player_id, c.value, c.record, c.distance, c.paused from c
           order by c.distance, c.record desc, c.key, c.player_id limit 5) x;
  return v_res;
end $$;
revoke all on function public.records_danger() from public, anon, authenticated;
grant execute on function public.records_danger() to authenticated;

-- Interna. La llama notif_derive_global con los claims de un admin (la caché exige miembro).
create function public.notif_derive_records() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_since timestamptz := (select s.record_notif_since from public.press_state s);
  v_n int;
begin
  if not public.is_member() or not exists (
    select 1 from public.matches m where m.published and m.finished and not m.cancelled
       and m.voting_closes_at > v_since and m.voting_closes_at > now() - interval '4 days' and m.voting_closes_at <= now())
  then return 0; end if;
  perform public.records_book_cached();

  insert into public.notifications (player_id, kind, match_id, params)
  with ev as (
    select e.key, e.match_id, e.type, e.owners, e.displaced,
           lag(e.owners) over (partition by e.key order by e.mo) before
      from public.record_events e
      join public.record_defs() d on d.key = e.key and not d.minor
  ), who as (
    select ev.match_id, ev.key, 'record_batido' kind, u.p
      from ev cross join lateral unnest(ev.owners) u(p)
     where ev.type in ('BROKEN', 'RECAPTURED') or (ev.type = 'TIED' and u.p <> all (coalesce(ev.before, '{}')))
    union all
    select ev.match_id, ev.key, 'record_perdido', u.p from ev cross join lateral unnest(ev.displaced) u(p)
  )
  select w.p, w.kind, w.match_id, jsonb_build_object('keys', jsonb_agg(w.key order by w.key))
    from who w
    join public.matches m on m.id = w.match_id
    join public.players p on p.id = w.p and p.active and p.user_id is not null and p.profile_completed
   where m.published and m.finished and not m.cancelled
     and m.voting_closes_at > v_since and m.voting_closes_at > now() - interval '4 days' and m.voting_closes_at <= now()
     -- La copia tiene que ser posterior al cierre: si no, faltarían las marcas que salen de las notas.
     and m.voting_closes_at <= (select c.at from public.records_cache c where c.id = 1)
     -- Sin results_visible a propósito: record_events solo tiene datos ya publicables, y sin quórum los goles cuentan igual.
   group by w.p, w.kind, w.match_id
  on conflict do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke all on function public.notif_derive_records() from public, anon, authenticated;

-- Tras reconstruir la caché, cada aviso se queda solo con las claves que conservan su evento (bandeja y push).
-- Sin claves queda leído (el push se descarta) y no se borra, para que no se vuelva a derivar.
create function public.notif_trim_records() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  begin
    update public.notifications n
       set params = jsonb_set(n.params, '{keys}', k.keys),
           read_at = case when k.keys = '[]' then coalesce(n.read_at, now()) else n.read_at end
      from (select x.id, coalesce(jsonb_agg(u.key order by u.key) filter (where exists (
                     select 1 from public.record_events e where e.key = u.key and e.match_id = x.match_id
                        and case x.kind when 'record_batido'
                              then x.player_id = any (e.owners) and e.type in ('BROKEN', 'RECAPTURED', 'TIED')
                              else x.player_id = any (e.displaced) end)), '[]') keys
              from public.notifications x cross join lateral jsonb_array_elements_text(x.params->'keys') u(key)
             where x.kind in ('record_batido', 'record_perdido')
             group by x.id) k
     where n.id = k.id and n.params->'keys' is distinct from k.keys;
  exception when others then
    raise warning 'notif_trim_records: % %', sqlstate, sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.notif_trim_records() from public, anon, authenticated;
create trigger records_cache_trim_notifs after update on public.records_cache
  for each statement execute function public.notif_trim_records();

-- = 0120 + notif_derive_records en su propia subtransacción.
create or replace function public.notif_derive_global() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_claims text := current_setting('request.jwt.claims', true);
  v_sub text := current_setting('request.jwt.claim.sub', true);
  v_admin uuid;
  v_n int;
begin
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  perform set_config('rajit.notif_sweep', 'on', true);
  if v_admin is not null then
    perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', v_admin::text, true);
  end if;
  begin
    v_n := public.notif_derive(null);
    begin
      v_n := v_n + public.notif_derive_extra();
    exception when others then
      raise warning 'notif_derive_extra: % %', sqlstate, sqlerrm;
    end;
    begin
      v_n := v_n + public.notif_derive_records();
    exception when others then
      raise warning 'notif_derive_records: % %', sqlstate, sqlerrm;
    end;
  exception when others then
    perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
    perform set_config('request.jwt.claim.sub', coalesce(v_sub, ''), true);
    perform set_config('rajit.notif_sweep', 'off', true);
    raise;
  end;
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
  perform set_config('request.jwt.claim.sub', coalesce(v_sub, ''), true);
  perform set_config('rajit.notif_sweep', 'off', true);
  return v_n;
end $$;
revoke all on function public.notif_derive_global() from public, anon, authenticated;

-- = 0140 + record_batido y record_perdido.
create or replace function public.notif_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"kinds": {
     "partido_nuevo":        {"cat": "partidos",    "push": true,  "urgent": false, "ttl_h": 0},
     "partido_cambio":       {"cat": "partidos",    "push": true,  "urgent": true,  "ttl_h": 0},
     "partido_cancelado":    {"cat": "partidos",    "push": true,  "urgent": true,  "ttl_h": 48},
     "alineacion":           {"cat": "partidos",    "push": true,  "urgent": false, "ttl_h": 0},
     "asistencia_pendiente": {"cat": "partidos",    "push": true,  "urgent": false, "ttl_h": 0},
     "votacion_abierta":     {"cat": "votaciones",  "push": true,  "urgent": false, "ttl_h": 0},
     "resultados":           {"cat": "votaciones",  "push": true,  "urgent": false, "ttl_h": 72},
     "cartas_campana":       {"cat": "votaciones",  "push": true,  "urgent": false, "ttl_h": 0},
     "reto_recibido":        {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 0},
     "reto_respondido":      {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 0},
     "reto_cancelado":       {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 0},
     "reto_resultado":       {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 72},
     "mision_asignada":      {"cat": "misiones",    "push": true,  "urgent": false, "ttl_h": 0},
     "mision_resultado":     {"cat": "misiones",    "push": true,  "urgent": false, "ttl_h": 72},
     "humometro":            {"cat": "humometro",   "push": true,  "urgent": false, "ttl_h": 72},
     "humometro_pendiente":  {"cat": "humometro",   "push": true,  "urgent": false, "ttl_h": 0},
     "prensa_edicion":       {"cat": "prensa",      "push": true,  "urgent": false, "ttl_h": 96},
     "mes_cerrado":          {"cat": "prensa",      "push": true,  "urgent": false, "ttl_h": 96},
     "prensa_entrevista":    {"cat": "prensa",      "push": true,  "urgent": false, "ttl_h": 0},
     "comunicado":           {"cat": "comunicados", "push": true,  "urgent": false, "ttl_h": 168},
     "record_batido":        {"cat": "logros",      "push": true,  "urgent": false, "ttl_h": 72},
     "record_perdido":       {"cat": "logros",      "push": true,  "urgent": false, "ttl_h": 72},
     "rajada":               {"cat": "logros",      "push": false, "urgent": false, "ttl_h": 0}},
   "daily_cap": 200, "user_cap": 5, "quiet_from": 23, "quiet_to": 9, "max_attempts": 3, "keep_days": 30,
   "max_devices": 10}'::jsonb
$$;

create or replace function public.notif_valid(p_kind text, p_match uuid, p_ref uuid, p_player uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select p.active from public.players p where p.id = p_player), false) and case
    when p_kind = 'reto_recibido' then
      exists (select 1 from public.challenges c where c.id = p_ref and c.status = 'pending')
    when p_kind = 'reto_cancelado' then
      exists (select 1 from public.challenges c where c.id = p_ref and c.status = 'cancelled') and public.challenge_open(p_match)
    when p_kind in ('partido_nuevo', 'partido_cambio', 'alineacion', 'asistencia_pendiente') then
      exists (select 1 from public.matches m where m.id = p_match and not m.cancelled
                 and m.played_on >= (now() at time zone 'Europe/Madrid')::date)
      and (p_kind <> 'asistencia_pendiente' or (
        not exists (select 1 from public.match_signups s where s.match_id = p_match and s.player_id = p_player)
        and not exists (select 1 from public.attendance a where a.match_id = p_match and a.player_id = p_player)))
    when p_kind = 'votacion_abierta' then
      exists (select 1 from public.matches m where m.id = p_match and not m.cancelled and now() < m.voting_closes_at)
    when p_kind = 'humometro_pendiente' then
      public.challenge_open(p_match) and public.challenge_eligible(p_match, p_player)
      and not exists (select 1 from public.match_expectations e where e.match_id = p_match and e.player_id = p_player)
    when p_kind = 'cartas_campana' then
      exists (select 1 from public.card_campaigns c where c.status = 'open' and now() < c.closes_at
                 and p_ref in (public.notif_cards_ref(c.id, c.closes_at, 'abierta'), public.notif_cards_ref(c.id, c.closes_at, 'ultimas')))
    when p_kind in ('prensa_edicion', 'mes_cerrado') then
      exists (select 1 from public.press_issues i where i.id = p_ref and i.state = 'published')
    when p_kind = 'prensa_entrevista' then
      exists (select 1 from public.press_interviews i where i.match_id = p_match and i.player_id = p_player
                 and i.status = 'pending' and now() < i.deadline)
      or exists (select 1 from public.press_coach_questions c where c.match_id = p_match and c.player_id = p_player
                    and c.status = 'pending' and now() < c.deadline)
    -- Una rectificación puede quitar la marca antes del envío: notif_trim_records recorta las claves.
    when p_kind in ('record_batido', 'record_perdido') then
      exists (select 1 from public.notifications n where n.player_id = p_player and n.kind = p_kind
                 and n.match_id = p_match and n.params->'keys' <> '[]')
    else true
  end
$$;
revoke all on function public.notif_params(), public.notif_valid(text, uuid, uuid, uuid) from public, anon, authenticated;
