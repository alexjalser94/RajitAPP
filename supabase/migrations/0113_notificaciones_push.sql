-- RajitAPP 0113: notificaciones push e internas (bandeja única + Web Push con outbox).
-- * notifications: match_id opcional (comunicados), params (snapshot de la plantilla; nunca clave/params de misión
--   ni datos de voto) y unicidad con match_id nulo.
-- * Productores: notif_derive (barrido global y my_notifications_v2), trigger de cambios de partido y admin_announce.
-- * Encolado: trigger AFTER INSERT en notifications -> push_deliveries (outbox). Despacho en Node (service_role):
--   notif_sweep -> push_claim -> web-push -> push_report.
-- * Visibilidad: results_visible/challenge_results exigen is_member(); el barrido (sin usuario) se ejecuta con los
--   claims de un admin activo SOLO durante notif_derive (notif_derive_global) y con rajit.notif_sweep = on para que
--   el encolado no excluya a ese admin. Ninguna función de aquí lee ratings/ballots/award_votes/month_votes/private.
-- * Humómetro (0111): solo match_expectations (existencia) + results_visible + attendance played; nunca humo_rows.
-- * El catálogo vive en DOS sitios: notif_params() y KINDS de lib/notifications.ts.

-- 3.1 notifications
alter table public.notifications alter column match_id drop not null;
alter table public.notifications add column params jsonb not null default '{}';
drop index public.notifications_unique;
create unique index notifications_unique on public.notifications
  (player_id, kind, coalesce(match_id, '00000000-0000-0000-0000-000000000000'::uuid),
   coalesce(ref_id, '00000000-0000-0000-0000-000000000000'::uuid));
create index notifications_inbox on public.notifications (player_id, created_at desc);
create index notifications_unread on public.notifications (player_id) where read_at is null;

-- 3.2 tablas nuevas (RLS sin políticas ni grants: solo vía RPC)
create table public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.players on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  label text check (char_length(label) <= 60),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_ok_at timestamptz,
  test_at timestamptz
);
create index push_subscriptions_player on public.push_subscriptions (player_id);

create table public.push_deliveries (
  id bigint generated always as identity primary key,
  notification_id uuid not null references public.notifications on delete cascade,
  subscription_id uuid not null references public.push_subscriptions on delete cascade,
  state text not null default 'queued' check (state in ('queued', 'sending', 'sent', 'failed', 'skipped', 'expired')),
  attempts smallint not null default 0,
  next_at timestamptz not null default now(),
  locked_until timestamptz,
  expires_at timestamptz not null,
  last_error text check (char_length(last_error) <= 40),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (notification_id, subscription_id)
);
create index push_deliveries_pending on public.push_deliveries (next_at) where state in ('queued', 'sending');
create index push_deliveries_subscription on public.push_deliveries (subscription_id);

create table public.notification_prefs (
  player_id uuid primary key references public.players on delete cascade,
  push_off text[] not null default '{}',
  quiet boolean not null default true
);

-- Topes por día de Madrid. player_id cero = global; ffff... = suscripciones borradas (410) del día.
create table public.push_daily (
  day date not null,
  player_id uuid not null,
  n int not null default 0,
  primary key (day, player_id)
);

create table public.push_control (
  id boolean primary key default true check (id),
  paused boolean not null default false,
  admin_only boolean not null default true,
  last_sweep_at timestamptz,
  updated_by uuid,
  updated_at timestamptz
);
insert into public.push_control default values;

create table public.notification_announcements (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references public.players on delete set null,
  created_at timestamptz not null default now(),
  title text not null,
  body text not null,
  recipients int not null
);

alter table public.push_subscriptions enable row level security;
alter table public.push_deliveries enable row level security;
alter table public.notification_prefs enable row level security;
alter table public.push_daily enable row level security;
alter table public.push_control enable row level security;
alter table public.notification_announcements enable row level security;
revoke all on public.push_subscriptions, public.push_deliveries, public.notification_prefs, public.push_daily,
  public.push_control, public.notification_announcements from public, anon, authenticated;

-- 3.3 catálogo (interna, sin grant). ttl_h 0 = hasta el kickoff (votacion_abierta: hasta voting_closes_at).
create function public.notif_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"kinds": {
     "partido_nuevo":        {"cat": "partidos",    "push": true,  "urgent": false, "ttl_h": 0},
     "partido_cambio":       {"cat": "partidos",    "push": true,  "urgent": true,  "ttl_h": 0},
     "partido_cancelado":    {"cat": "partidos",    "push": true,  "urgent": true,  "ttl_h": 48},
     "alineacion":           {"cat": "partidos",    "push": true,  "urgent": false, "ttl_h": 0},
     "asistencia_pendiente": {"cat": "partidos",    "push": true,  "urgent": false, "ttl_h": 0},
     "votacion_abierta":     {"cat": "votaciones",  "push": true,  "urgent": false, "ttl_h": 0},
     "resultados":           {"cat": "votaciones",  "push": true,  "urgent": false, "ttl_h": 72},
     "reto_recibido":        {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 0},
     "reto_respondido":      {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 0},
     "reto_resultado":       {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 72},
     "mision_asignada":      {"cat": "misiones",    "push": true,  "urgent": false, "ttl_h": 0},
     "mision_resultado":     {"cat": "misiones",    "push": true,  "urgent": false, "ttl_h": 72},
     "humometro":            {"cat": "humometro",   "push": true,  "urgent": false, "ttl_h": 72},
     "comunicado":           {"cat": "comunicados", "push": true,  "urgent": false, "ttl_h": 168},
     "rajada":               {"cat": "logros",      "push": false, "urgent": false, "ttl_h": 0}},
   "daily_cap": 200, "user_cap": 5, "quiet_from": 23, "quiet_to": 9, "max_attempts": 3, "keep_days": 30,
   "max_devices": 10}'::jsonb
$$;
revoke execute on function public.notif_params() from public, anon, authenticated;

-- 3.4 internas
create function public.notif_expires(p_kind text, p_match uuid, p_created timestamptz) returns timestamptz
language sql stable security definer set search_path = '' as $$
  select greatest(now() + interval '5 minutes',
    case
      when p_kind = 'votacion_abierta' then (select m.voting_closes_at from public.matches m where m.id = p_match)
      when coalesce((public.notif_params()->'kinds'->p_kind->>'ttl_h')::int, 0) > 0
        then p_created + make_interval(hours => (public.notif_params()->'kinds'->p_kind->>'ttl_h')::int)
      else (select (m.played_on + coalesce(m.kickoff, time '23:59')) at time zone 'Europe/Madrid'
              from public.matches m where m.id = p_match)
    end)
$$;
revoke execute on function public.notif_expires(text, uuid, timestamptz) from public, anon, authenticated;

create function public.notif_valid(p_kind text, p_match uuid, p_ref uuid, p_player uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select p.active from public.players p where p.id = p_player), false) and case
    when p_kind = 'reto_recibido' then
      exists (select 1 from public.challenges c where c.id = p_ref and c.status = 'pending')
    when p_kind in ('partido_nuevo', 'partido_cambio', 'alineacion', 'asistencia_pendiente') then
      exists (select 1 from public.matches m where m.id = p_match and not m.cancelled
                 and m.played_on >= (now() at time zone 'Europe/Madrid')::date)
      and (p_kind <> 'asistencia_pendiente' or (
        not exists (select 1 from public.match_signups s where s.match_id = p_match and s.player_id = p_player)
        and not exists (select 1 from public.attendance a where a.match_id = p_match and a.player_id = p_player)))
    when p_kind = 'votacion_abierta' then
      exists (select 1 from public.matches m where m.id = p_match and not m.cancelled and now() < m.voting_closes_at)
    else true
  end
$$;
revoke execute on function public.notif_valid(text, uuid, uuid, uuid) from public, anon, authenticated;

-- p_player null = todos (barrido). Con jugador (my_notifications_v2) no deriva los kinds de difusión
-- (partido_nuevo/partido_cancelado): esos salen del barrido. Idempotente (on conflict do nothing).
create function public.notif_derive(p_player uuid) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_read timestamptz := case when current_setting('rajit.notif_backfill', true) = 'on' then now() end;
  v_today date := (now() at time zone 'Europe/Madrid')::date;
  v_n int := 0;
  v_k int;
begin
  if p_player is null then
    insert into public.notifications (player_id, kind, match_id, params, read_at)
    select p.id, x.kind, x.mid, x.params, v_read
      from (select 'partido_nuevo' kind, m.id mid,
                   jsonb_build_object('played_on', m.played_on, 'kickoff', m.kickoff, 'venue', m.venue) params
              from public.matches m
             where m.played_on between v_today and v_today + 7 and not m.cancelled and not m.finished
            union all
            select 'partido_cancelado', m.id, '{}'::jsonb from public.matches m
             where m.cancelled and m.played_on >= v_today - 1) x
     cross join public.players p
     where p.active and p.user_id is not null and p.profile_completed
    on conflict do nothing;
    get diagnostics v_k = row_count; v_n := v_n + v_k;
  end if;

  -- Convocatoria (attendance con cuenta): alineación publicada y votación abierta (sin mirar recibos).
  insert into public.notifications (player_id, kind, match_id, read_at)
  select a.player_id, x.kind, m.id, v_read
    from public.matches m
   cross join lateral (values
     ('alineacion', m.published and not m.finished and not m.cancelled and m.played_on >= v_today),
     ('votacion_abierta', m.published and not m.cancelled and m.voting_opens_at <= now() and now() < m.voting_closes_at)
   ) x(kind, ok)
    join public.attendance a on a.match_id = m.id
    join public.players p on p.id = a.player_id and p.active and p.user_id is not null and p.profile_completed
   where x.ok and m.played_on >= v_today - 30 and (p_player is null or a.player_id = p_player)
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- Resultados y Humómetro: solo tras results_visible; filtro barato de "aún sin notificar" antes.
  insert into public.notifications (player_id, kind, match_id, read_at)
  select a.player_id, 'resultados', m.id, v_read
    from public.matches m
    join public.attendance a on a.match_id = m.id
    join public.players p on p.id = a.player_id and p.active and p.user_id is not null and p.profile_completed
   where m.published and not m.cancelled and m.played_on >= v_today - 30 and now() >= m.voting_closes_at
     and (p_player is null or a.player_id = p_player)
     and not exists (select 1 from public.notifications n
                      where n.player_id = a.player_id and n.kind = 'resultados' and n.match_id = m.id)
     and public.results_visible(m.id)
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  insert into public.notifications (player_id, kind, match_id, read_at)
  select e.player_id, 'humometro', m.id, v_read
    from public.match_expectations e
    join public.matches m on m.id = e.match_id
    join public.attendance a on a.match_id = e.match_id and a.player_id = e.player_id and a.role = 'played'
    join public.players p on p.id = e.player_id and p.active and p.user_id is not null and p.profile_completed
   where not m.cancelled and m.played_on >= v_today - 30 and now() >= m.voting_closes_at
     and (p_player is null or e.player_id = p_player)
     and not exists (select 1 from public.notifications n
                      where n.player_id = e.player_id and n.kind = 'humometro' and n.match_id = m.id)
     and public.results_visible(m.id)
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- Retos y misiones (0104 generalizado). Misiones con params vacío.
  insert into public.notifications (player_id, kind, match_id, ref_id, params, read_at)
  select c.receiver_id, 'reto_recibido', c.match_id, c.id,
         jsonb_build_object('rival', ps.display_name, 'modality', c.modality, 'stake', c.stake), v_read
    from public.challenges c join public.players ps on ps.id = c.sender_id
   where c.status = 'pending' and (p_player is null or c.receiver_id = p_player)
  union all
  select c.sender_id, 'reto_respondido', c.match_id, c.id,
         jsonb_build_object('rival', pr.display_name, 'modality', c.modality, 'stake', c.stake, 'status', c.status), v_read
    from public.challenges c join public.players pr on pr.id = c.receiver_id
   where c.status in ('accepted', 'rejected') and (p_player is null or c.sender_id = p_player)
  union all
  select ma.player_id, 'mision_asignada', ma.match_id, null, '{}'::jsonb, v_read
    from public.mission_assignments ma join public.matches m on m.id = ma.match_id
   where (p_player is null or ma.player_id = p_player) and not m.finished and not m.cancelled
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- Resultado de reto: sin ganador ni estado en params (lo pinta la bandeja con datos propios).
  insert into public.notifications (player_id, kind, match_id, ref_id, params, read_at)
  select q.pid, 'reto_resultado', r.match_id, r.challenge_id,
         jsonb_build_object('rival', po.display_name, 'modality', r.modality, 'stake', r.stake), v_read
    from (select distinct c.match_id from public.challenges c
           cross join lateral (values (c.sender_id), (c.receiver_id)) u(pid)
           where c.status = 'accepted' and (p_player is null or u.pid = p_player)
             and not exists (select 1 from public.notifications n
                              where n.player_id = u.pid and n.kind = 'reto_resultado' and n.ref_id = c.id)) cm
   cross join lateral public.challenge_results(cm.match_id) r
   cross join lateral (values (r.sender_id, r.receiver_id), (r.receiver_id, r.sender_id)) q(pid, oid)
    join public.players po on po.id = q.oid
   where (p_player is null or q.pid = p_player) and r.state <> 'pending_result'
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  insert into public.notifications (player_id, kind, match_id, read_at)
  select r.player_id, 'mision_resultado', r.match_id, v_read
    from (select distinct ma.match_id from public.mission_assignments ma join public.matches m on m.id = ma.match_id
           where (p_player is null or ma.player_id = p_player) and m.finished and not m.cancelled
             and not exists (select 1 from public.notifications n
                              where n.player_id = ma.player_id and n.kind = 'mision_resultado' and n.match_id = ma.match_id)) mm
   cross join lateral public.mission_results(mm.match_id) r
   where (p_player is null or r.player_id = p_player) and r.revealed and r.state in ('completed', 'failed', 'void')
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  return v_n;
end $$;
revoke execute on function public.notif_derive(uuid) from public, anon, authenticated;

-- Barrido global: results_visible exige is_member(), así que se usan los claims de un admin activo solo
-- mientras dura notif_derive (y se restauran). Sin admin: deriva sin los kinds que dependen de visibilidad.
create function public.notif_derive_global() returns int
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
revoke execute on function public.notif_derive_global() from public, anon, authenticated;

-- Outbox: una entrega por suscripción del jugador. Nunca revierte el insert original.
create function public.notif_enqueue() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_k jsonb;
begin
  begin
    v_k := public.notif_params()->'kinds'->new.kind;
    if new.read_at is null and v_k is not null and (v_k->>'push')::boolean
       and (current_setting('rajit.notif_sweep', true) = 'on' or new.player_id is distinct from public.me())
       and not exists (select 1 from public.notification_prefs np
                        where np.player_id = new.player_id and (v_k->>'cat') = any(np.push_off)) then
      insert into public.push_deliveries (notification_id, subscription_id, expires_at)
      select new.id, s.id, public.notif_expires(new.kind, new.match_id, new.created_at)
        from public.push_subscriptions s where s.player_id = new.player_id
      on conflict do nothing;
    end if;
  exception when others then
    raise warning 'notif_enqueue: %', sqlerrm;
  end;
  return null;
end $$;
revoke execute on function public.notif_enqueue() from public, anon, authenticated;
create trigger notifications_enqueue after insert on public.notifications
  for each row execute function public.notif_enqueue();

-- Cambio de fecha, hora o campo (admin o sync-calendario): un partido_cambio por cuenta activa y cambio real.
create function public.matches_notify_change() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_ref uuid := gen_random_uuid();
begin
  begin
    if not new.finished and not new.cancelled and new.played_on >= (now() at time zone 'Europe/Madrid')::date then
      insert into public.notifications (player_id, kind, match_id, ref_id, params)
      select p.id, 'partido_cambio', new.id, v_ref,
             jsonb_build_object('played_on', new.played_on, 'kickoff', new.kickoff, 'venue', new.venue)
        from public.players p
       where p.active and p.user_id is not null and p.profile_completed
      on conflict do nothing;
    end if;
  exception when others then
    raise warning 'matches_notify_change: %', sqlerrm;
  end;
  return null;
end $$;
revoke execute on function public.matches_notify_change() from public, anon, authenticated;
create trigger matches_notify_change after update of played_on, kickoff, venue on public.matches
  for each row when (old.played_on is distinct from new.played_on or old.kickoff is distinct from new.kickoff
                     or old.venue is distinct from new.venue)
  execute function public.matches_notify_change();

-- 3.5 RPC de miembros
create function public.push_subscribe(p_endpoint text, p_p256dh text, p_auth text, p_label text default null)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  -- Anti-SSRF en la frontera: solo servicios push conocidos por https.
  if p_endpoint is null or char_length(p_endpoint) > 1000
     or p_endpoint !~ '^https://(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)/'
     or coalesce(p_p256dh, '') !~ '^[A-Za-z0-9_-]{80,100}$'
     or coalesce(p_auth, '') !~ '^[A-Za-z0-9_-]{16,32}$' then
    raise exception 'Suscripción no válida.' using errcode = '22023';
  end if;
  if (select c.admin_only from public.push_control c) and not public.is_admin() then
    raise exception 'Las notificaciones push están en pruebas.';
  end if;
  insert into public.push_subscriptions (player_id, endpoint, p256dh, auth, label)
  values (v_me, p_endpoint, p_p256dh, p_auth, left(nullif(btrim(p_label), ''), 60))
  on conflict (endpoint) do update set player_id = v_me, p256dh = excluded.p256dh, auth = excluded.auth,
    label = excluded.label, updated_at = now();
  delete from public.push_subscriptions s
   where s.player_id = v_me and s.id not in (
     select x.id from public.push_subscriptions x where x.player_id = v_me
      order by x.updated_at desc limit (public.notif_params()->>'max_devices')::int);
end $$;

create function public.push_unsubscribe(p_endpoint text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  delete from public.push_subscriptions s where s.endpoint = p_endpoint and s.player_id = v_me;
end $$;

create function public.my_push_devices(p_endpoint text default null)
returns table (id uuid, label text, created_at timestamptz, last_ok_at timestamptz, current boolean)
language sql stable security definer set search_path = '' as $$
  select s.id, s.label, s.created_at, s.last_ok_at, coalesce(s.endpoint = p_endpoint, false)
    from public.push_subscriptions s
   where s.player_id = public.me() and public.is_member()
   order by s.created_at desc
$$;

create function public.push_device_remove(p_id uuid default null) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me(); v_n int;
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  delete from public.push_subscriptions s where s.player_id = v_me and (p_id is null or s.id = p_id);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create function public.my_notification_prefs() returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when public.is_member() then coalesce(
    (select jsonb_build_object('push_off', to_jsonb(np.push_off), 'quiet', np.quiet)
       from public.notification_prefs np where np.player_id = public.me()),
    '{"push_off": [], "quiet": true}'::jsonb) end
$$;

create function public.set_notification_prefs(p_push_off text[], p_quiet boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_quiet is null or p_push_off is null or not p_push_off <@ array(
       select distinct k.value->>'cat' from jsonb_each(public.notif_params()->'kinds') k) then
    raise exception 'Preferencias no válidas.' using errcode = '22023';
  end if;
  insert into public.notification_prefs (player_id, push_off, quiet)
  values (v_me, array(select distinct unnest(p_push_off) order by 1), p_quiet)
  on conflict (player_id) do update set push_off = excluded.push_off, quiet = excluded.quiet;
end $$;

create function public.my_inbox(p_before timestamptz default null, p_category text default null,
                                p_unread boolean default false, p_before_id uuid default null)
returns table (id uuid, kind text, match_id uuid, ref_id uuid, params jsonb, opponent text, jornada smallint,
               played_on date, created_at timestamptz, read_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select n.id, n.kind, n.match_id, n.ref_id, n.params, m.opponent, m.jornada, m.played_on, n.created_at, n.read_at
    from public.notifications n left join public.matches m on m.id = n.match_id
   where n.player_id = public.me() and public.is_member()
     and (p_before is null or (p_before_id is null and n.created_at < p_before)
          or (n.created_at, n.id) < (p_before, p_before_id))
     and (p_category is null or public.notif_params()->'kinds'->n.kind->>'cat' = p_category)
     and (not coalesce(p_unread, false) or n.read_at is null)
   order by n.created_at desc, n.id desc
   limit 20
$$;

create function public.my_inbox_count() returns int
language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.notifications n
   where n.player_id = public.me() and n.read_at is null and public.is_member()
$$;

create function public.mark_all_notifications_read() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me(); v_n int;
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  update public.notifications set read_at = now() where player_id = v_me and read_at is null;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- 0104 con el insert delegado en notif_derive(v_me); firma, salida y grant iguales.
create or replace function public.my_notifications_v2()
returns table (id uuid, kind text, match_id uuid, ref_id uuid, opponent text, played_on date, info jsonb)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;

  perform public.notif_derive(v_me);

  -- ponytail: challenge_results/mission_results se recalculan al devolver las no leídas (una vez por fila);
  -- con pocas no leídas a la vez es barato. Si crece, materializar el estado en la fila.
  return query
  select x.id, x.kind, x.match_id, x.ref_id, x.opponent, x.played_on, x.info from (
    select n.id, n.kind, n.match_id, n.ref_id, m.opponent, m.played_on, n.created_at,
           case
             when n.kind in ('reto_recibido', 'reto_respondido') then
               (select jsonb_build_object('rival', p.display_name, 'modality', c.modality, 'stake', c.stake, 'status', c.status)
                  from public.challenges c join public.players p
                    on p.id = case when c.sender_id = v_me then c.receiver_id else c.sender_id end
                 where c.id = n.ref_id and v_me in (c.sender_id, c.receiver_id)
                   and c.status = case when n.kind = 'reto_recibido' then 'pending' else c.status end
                   and (n.kind = 'reto_recibido' or c.status in ('accepted', 'rejected')))
             when n.kind = 'reto_resultado' then
               (select jsonb_build_object('rival', p.display_name, 'modality', r.modality, 'stake', r.stake,
                         'status', case when r.state = 'win' then case when r.winner_id = v_me then 'won' else 'lost' end
                                        else r.state end)
                  from public.challenge_results(n.match_id) r join public.players p
                    on p.id = case when r.sender_id = v_me then r.receiver_id else r.sender_id end
                 where r.challenge_id = n.ref_id and r.state <> 'pending_result')
             when n.kind = 'mision_asignada' then
               (select '{}'::jsonb from public.mission_assignments ma
                 where ma.match_id = n.match_id and ma.player_id = v_me and not m.cancelled)
             when n.kind = 'mision_resultado' then
               (select jsonb_build_object('status', r.state) from public.mission_results(n.match_id) r
                 where r.player_id = v_me and r.revealed and r.state in ('completed', 'failed', 'void'))
           end info
      from public.notifications n join public.matches m on m.id = n.match_id
     where n.player_id = v_me and n.read_at is null and n.kind <> 'rajada') x
   where x.info is not null
   order by x.created_at;
end $$;

-- Admin
create function public.admin_announce(p_title text, p_body text, p_players uuid[] default null,
                                      p_dry boolean default false) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_title text := btrim(coalesce(p_title, ''));
  v_body text := btrim(coalesce(p_body, ''));
  v_n int;
  v_id uuid;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if char_length(v_title) not between 1 and 60 or char_length(v_body) not between 1 and 200 then
    raise exception 'Título de 1 a 60 caracteres y mensaje de 1 a 200.' using errcode = '22023';
  end if;
  select count(*) into v_n from public.players p
   where p.active and p.user_id is not null and p.profile_completed and (p_players is null or p.id = any(p_players));
  if coalesce(p_dry, false) or v_n = 0 then return v_n; end if;
  insert into public.notification_announcements (created_by, title, body, recipients)
  values (public.me(), v_title, v_body, v_n) returning id into v_id;
  insert into public.notifications (player_id, kind, match_id, ref_id, params)
  select p.id, 'comunicado', null, v_id, jsonb_build_object('title', v_title, 'body', v_body)
    from public.players p
   where p.active and p.user_id is not null and p.profile_completed and (p_players is null or p.id = any(p_players))
  on conflict do nothing;
  return v_n;
end $$;

create function public.admin_push_stats() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Europe/Madrid')::date;
  v_from timestamptz := v_day::timestamp at time zone 'Europe/Madrid';
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return (select jsonb_build_object(
    'paused', c.paused, 'admin_only', c.admin_only,
    'players', (select count(distinct s.player_id) from public.push_subscriptions s),
    'devices', (select count(*) from public.push_subscriptions),
    'today', coalesce((select d.n from public.push_daily d
                        where d.day = v_day and d.player_id = '00000000-0000-0000-0000-000000000000'), 0),
    'cap', (public.notif_params()->>'daily_cap')::int,
    'sent', (select count(*) from public.push_deliveries d where d.state = 'sent' and d.updated_at >= v_from),
    'failed', (select count(*) from public.push_deliveries d where d.state = 'failed' and d.updated_at >= v_from),
    'queued', (select count(*) from public.push_deliveries d where d.state in ('queued', 'sending')),
    'removed', coalesce((select d.n from public.push_daily d
                          where d.day = v_day and d.player_id = 'ffffffff-ffff-ffff-ffff-ffffffffffff'), 0))
    from public.push_control c);
end $$;

create function public.admin_push_control(p_paused boolean, p_admin_only boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  update public.push_control set paused = coalesce(p_paused, paused), admin_only = coalesce(p_admin_only, admin_only),
         updated_by = public.me(), updated_at = now();
end $$;

-- 3.6 RPC de service_role
create function public.notif_sweep(p_reminders boolean default false)
returns table (derived int, sent_today int, cap int)
language plpgsql volatile security definer set search_path = '' as $$
declare
  c jsonb := public.notif_params();
  v_day date := (now() at time zone 'Europe/Madrid')::date;
  v_n int := 0;
  v_k int;
begin
  if pg_try_advisory_xact_lock(hashtext('notif_sweep'))
     and (coalesce(p_reminders, false)
          or coalesce((select pc.last_sweep_at from public.push_control pc), '-infinity') <= now() - interval '60 seconds') then
    v_n := public.notif_derive_global();

    if coalesce(p_reminders, false) then
      -- Recordatorio de asistencia: partidos en las próximas 48 h, sin inscripción ni convocatoria; máx. 2 por partido.
      insert into public.notifications (player_id, kind, match_id, ref_id)
      select p.id, 'asistencia_pendiente', m.id, md5(v_day::text)::uuid
        from public.matches m cross join public.players p
       where not m.cancelled and not m.finished
         and (m.played_on + coalesce(m.kickoff, time '00:00')) at time zone 'Europe/Madrid'
             between now() and now() + interval '48 hours'
         and p.active and p.user_id is not null and p.profile_completed
         and not exists (select 1 from public.match_signups s where s.match_id = m.id and s.player_id = p.id)
         and not exists (select 1 from public.attendance a where a.match_id = m.id and a.player_id = p.id)
         and (select count(*) from public.notifications n
               where n.player_id = p.id and n.kind = 'asistencia_pendiente' and n.match_id = m.id) < 2
      on conflict do nothing;
      get diagnostics v_k = row_count; v_n := v_n + v_k;
    end if;

    update public.push_deliveries set state = 'expired', locked_until = null, updated_at = now()
     where state = 'queued' and expires_at <= now();
    delete from public.push_deliveries
     where state in ('sent', 'failed', 'skipped', 'expired')
       and updated_at < now() - make_interval(days => (c->>'keep_days')::int);
    delete from public.push_daily where day < v_day - 7;
    update public.push_control set last_sweep_at = now();
  end if;

  return query select v_n,
    coalesce((select d.n from public.push_daily d
               where d.day = v_day and d.player_id = '00000000-0000-0000-0000-000000000000'), 0),
    (c->>'daily_cap')::int;
end $$;

create function public.push_claim(p_limit int default 50)
returns table (subscription_id uuid, endpoint text, p256dh text, auth text, ttl int, items jsonb)
language plpgsql volatile security definer set search_path = '' as $$
#variable_conflict use_column
declare
  c jsonb := public.notif_params();
  v_day date := (now() at time zone 'Europe/Madrid')::date;
  v_h int := extract(hour from now() at time zone 'Europe/Madrid')::int;
  v_from int := (c->>'quiet_from')::int;
  v_to int := (c->>'quiet_to')::int;
  v_quiet boolean;
  v_ids bigint[];
  v_subs uuid[];
  v_capped uuid[];
  v_k int;
  v_n int;
  v_allow int;
begin
  if (select pc.paused from public.push_control pc) then return; end if;
  v_quiet := case when v_from > v_to then v_h >= v_from or v_h < v_to else v_h >= v_from and v_h < v_to end;

  -- Envíos colgados (lock vencido): vuelven a la cola; el intento ya contó al reclamarlos.
  update public.push_deliveries d
     set state = case when d.attempts >= (c->>'max_attempts')::int then 'failed' else 'queued' end,
         locked_until = null, last_error = coalesce(d.last_error, 'lock'), updated_at = now()
   where d.id in (select x.id from public.push_deliveries x
                   where x.state = 'sending' and x.locked_until < now() for update skip locked);

  -- Revalidación: leída, dispositivo de otra cuenta, categoría silenciada, inactivo o evento ya no válido.
  update public.push_deliveries d set state = 'skipped', updated_at = now()
    from public.notifications n, public.push_subscriptions s
   where d.id in (select x.id from public.push_deliveries x where x.state = 'queued' for update skip locked)
     and n.id = d.notification_id and s.id = d.subscription_id
     and (n.read_at is not null or s.player_id <> n.player_id
          or ((select pc.admin_only from public.push_control pc)
              and not exists (select 1 from public.players p where p.id = s.player_id and p.active and p.is_admin))
          or exists (select 1 from public.notification_prefs np
                      where np.player_id = n.player_id and (c->'kinds'->n.kind->>'cat') = any(np.push_off))
          or not public.notif_valid(n.kind, n.match_id, n.ref_id, n.player_id));

  update public.push_deliveries d set state = 'expired', updated_at = now()
   where d.id in (select x.id from public.push_deliveries x
                   where x.state = 'queued' and x.expires_at <= now() for update skip locked);

  -- Candidatas (horario tranquilo: las no urgentes se quedan en cola).
  select array_agg(z.id) into v_ids from (
    select d.id from public.push_deliveries d join public.notifications n on n.id = d.notification_id
     where d.state = 'queued' and d.next_at <= now()
       and (not v_quiet or coalesce((c->'kinds'->n.kind->>'urgent')::boolean, false)
            or not coalesce((select np.quiet from public.notification_prefs np where np.player_id = n.player_id), true))
     order by d.id
     for update of d skip locked) z;
  if v_ids is null then return; end if;

  select array_agg(z.sid order by z.m) into v_subs from (
    select d.subscription_id sid, min(d.id) m from public.push_deliveries d where d.id = any(v_ids)
     group by d.subscription_id order by min(d.id) limit greatest(coalesce(p_limit, 50), 1)) z;
  v_ids := array(select d.id from public.push_deliveries d where d.id = any(v_ids) and d.subscription_id = any(v_subs));

  -- Tope por jugador (no urgentes): +1 por jugador y lote; lo que sobre se queda solo en la bandeja.
  with pl as (
    select distinct n.player_id from public.push_deliveries d join public.notifications n on n.id = d.notification_id
     where d.id = any(v_ids) and not coalesce((c->'kinds'->n.kind->>'urgent')::boolean, false)
  ), up as (
    insert into public.push_daily (day, player_id, n) select v_day, pl.player_id, 1 from pl
    on conflict (day, player_id) do update set n = public.push_daily.n + 1
     where public.push_daily.n < (c->>'user_cap')::int
    returning player_id
  )
  select array_agg(pl.player_id) into v_capped from pl where pl.player_id not in (select up.player_id from up);
  if v_capped is not null then
    update public.push_deliveries d set state = 'skipped', last_error = 'user_cap', updated_at = now()
      from public.notifications n
     where d.id = any(v_ids) and n.id = d.notification_id and n.player_id = any(v_capped)
       and not coalesce((c->'kinds'->n.kind->>'urgent')::boolean, false);
    v_ids := array(select d.id from public.push_deliveries d where d.id = any(v_ids) and d.state = 'queued');
  end if;

  -- Tope global (un push por suscripción y lote).
  select count(distinct d.subscription_id) into v_k from public.push_deliveries d where d.id = any(v_ids);
  if v_k = 0 then return; end if;
  insert into public.push_daily (day, player_id, n) values (v_day, '00000000-0000-0000-0000-000000000000', v_k)
  on conflict (day, player_id) do update set n = public.push_daily.n + excluded.n
  returning n into v_n;
  v_allow := v_k - greatest(0, v_n - (c->>'daily_cap')::int);
  if v_allow < v_k then
    update public.push_daily set n = n - (v_k - greatest(v_allow, 0))
     where day = v_day and player_id = '00000000-0000-0000-0000-000000000000';
    if v_allow <= 0 then return; end if;
    select array_agg(z.sid) into v_subs from (
      select d.subscription_id sid from public.push_deliveries d where d.id = any(v_ids)
       group by d.subscription_id order by min(d.id) limit v_allow) z;
    v_ids := array(select d.id from public.push_deliveries d where d.id = any(v_ids) and d.subscription_id = any(v_subs));
  end if;

  update public.push_deliveries d set state = 'sending', attempts = d.attempts + 1,
         locked_until = now() + interval '2 minutes', updated_at = now()
   where d.id = any(v_ids);

  return query
  select s.id, s.endpoint, s.p256dh, s.auth,
         greatest(60, least(2419200, extract(epoch from min(d.expires_at) - now())::int)),
         jsonb_agg(jsonb_build_object('id', d.id, 'kind', n.kind, 'match_id', n.match_id, 'ref_id', n.ref_id,
                     'params', n.params, 'opponent', m.opponent, 'jornada', m.jornada,
                     'urgent', coalesce((c->'kinds'->n.kind->>'urgent')::boolean, false)) order by d.id)
    from public.push_deliveries d
    join public.push_subscriptions s on s.id = d.subscription_id
    join public.notifications n on n.id = d.notification_id
    left join public.matches m on m.id = n.match_id
   where d.id = any(v_ids)
   group by s.id, s.endpoint, s.p256dh, s.auth;
end $$;

create function public.push_report(p_results jsonb) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  c jsonb := public.notif_params();
  r record;
  v_n int;
begin
  if jsonb_typeof(p_results) is distinct from 'array' then
    raise exception 'Resultados no válidos.' using errcode = '22023';
  end if;
  for r in select * from jsonb_to_recordset(p_results)
             as x(subscription_id uuid, ids bigint[], status text, code text, retry_after int) loop
    if r.subscription_id is null or r.status is null or r.status not in ('ok', 'gone', 'retry', 'fail') then
      raise exception 'Resultados no válidos.' using errcode = '22023';
    end if;
    if r.status = 'ok' then
      update public.push_deliveries d set state = 'sent', locked_until = null, updated_at = now()
       where d.id = any(r.ids) and d.subscription_id = r.subscription_id and d.state = 'sending';
      update public.push_subscriptions set last_ok_at = now() where id = r.subscription_id;
    elsif r.status = 'gone' then
      delete from public.push_subscriptions where id = r.subscription_id;
      get diagnostics v_n = row_count;
      if v_n > 0 then
        insert into public.push_daily (day, player_id, n)
        values ((now() at time zone 'Europe/Madrid')::date, 'ffffffff-ffff-ffff-ffff-ffffffffffff', 1)
        on conflict (day, player_id) do update set n = public.push_daily.n + 1;
      end if;
    elsif r.status = 'retry' then
      update public.push_deliveries d
         set state = case when d.attempts < (c->>'max_attempts')::int and d.expires_at > now() then 'queued' else 'failed' end,
             next_at = now() + greatest(make_interval(secs => least(greatest(coalesce(r.retry_after, 0), 0), 86400)),
                                        interval '10 minutes' * power(2, d.attempts)),
             locked_until = null, last_error = left(r.code, 40), updated_at = now()
       where d.id = any(r.ids) and d.subscription_id = r.subscription_id and d.state = 'sending';
    else
      update public.push_deliveries d set state = 'failed', locked_until = null, last_error = left(r.code, 40),
             updated_at = now()
       where d.id = any(r.ids) and d.subscription_id = r.subscription_id and d.state = 'sending';
    end if;
  end loop;
end $$;

create function public.push_test_claim(p_player uuid, p_endpoint text)
returns table (endpoint text, p256dh text, auth text)
language sql volatile security definer set search_path = '' as $$
  update public.push_subscriptions s set test_at = now()
   where s.player_id = p_player and s.endpoint = p_endpoint
     and (s.test_at is null or s.test_at < now() - interval '5 minutes')
     and (not (select pc.admin_only from public.push_control pc)
          or exists (select 1 from public.players p where p.id = s.player_id and p.active and p.is_admin))
  returning s.endpoint, s.p256dh, s.auth
$$;

-- Permisos
revoke execute on function
  public.push_subscribe(text, text, text, text), public.push_unsubscribe(text), public.my_push_devices(text),
  public.push_device_remove(uuid), public.my_notification_prefs(), public.set_notification_prefs(text[], boolean),
  public.my_inbox(timestamptz, text, boolean, uuid), public.my_inbox_count(), public.mark_all_notifications_read(),
  public.admin_announce(text, text, uuid[], boolean), public.admin_push_stats(), public.admin_push_control(boolean, boolean),
  public.notif_sweep(boolean), public.push_claim(int), public.push_report(jsonb), public.push_test_claim(uuid, text)
from public, anon, authenticated;
grant execute on function
  public.push_subscribe(text, text, text, text), public.push_unsubscribe(text), public.my_push_devices(text),
  public.push_device_remove(uuid), public.my_notification_prefs(), public.set_notification_prefs(text[], boolean),
  public.my_inbox(timestamptz, text, boolean, uuid), public.my_inbox_count(), public.mark_all_notifications_read(),
  public.admin_announce(text, text, uuid[], boolean), public.admin_push_stats(), public.admin_push_control(boolean, boolean)
to authenticated;
grant execute on function
  public.notif_sweep(boolean), public.push_claim(int), public.push_report(jsonb), public.push_test_claim(uuid, text)
to service_role;

-- 3.7 Backfill: lo que ya es cierto queda leído. Al migrar no hay suscripciones: cero push.
select set_config('rajit.notif_backfill', 'on', true);
select public.notif_derive_global();
select set_config('rajit.notif_backfill', 'off', true);
