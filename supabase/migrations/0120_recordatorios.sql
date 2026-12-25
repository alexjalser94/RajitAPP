-- 0120: recordatorios y avisos de prensa (v1.0.20). Kinds: humometro_pendiente, cartas_campana, prensa_edicion, prensa_entrevista.
-- * Redefine notif_params, notif_expires, notif_valid y notif_derive_global (= 0113). notif_derive, notif_sweep (0116) y
--   press_generate(_full) no cambian. Catálogo en DOS sitios: notif_params() y KINDS de lib/notifications.ts.
-- * Anonimato: sin lectura de votos NI de recibos; la última llamada de cartas es genérica, para todos (decisión del dueño).
-- * press_cron(): solo service_role; la llama /api/cron/notificaciones antes del barrido. Sin cron nueva.
-- * Sin retroactividad: lo que ya se cumple al migrar se inserta como leído (ni push ni pendiente en la bandeja).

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
     "reto_resultado":       {"cat": "retos",       "push": true,  "urgent": false, "ttl_h": 72},
     "mision_asignada":      {"cat": "misiones",    "push": true,  "urgent": false, "ttl_h": 0},
     "mision_resultado":     {"cat": "misiones",    "push": true,  "urgent": false, "ttl_h": 72},
     "humometro":            {"cat": "humometro",   "push": true,  "urgent": false, "ttl_h": 72},
     "humometro_pendiente":  {"cat": "humometro",   "push": true,  "urgent": false, "ttl_h": 0},
     "prensa_edicion":       {"cat": "prensa",      "push": true,  "urgent": false, "ttl_h": 96},
     "prensa_entrevista":    {"cat": "prensa",      "push": true,  "urgent": false, "ttl_h": 0},
     "comunicado":           {"cat": "comunicados", "push": true,  "urgent": false, "ttl_h": 168},
     "rajada":               {"cat": "logros",      "push": false, "urgent": false, "ttl_h": 0}},
   "daily_cap": 200, "user_cap": 5, "quiet_from": 23, "quiet_to": 9, "max_attempts": 3, "keep_days": 30,
   "max_devices": 10}'::jsonb
$$;

-- = 0113 + cartas_campana (cierre de la campaña) y prensa_entrevista (plazo de la zona mixta).
create or replace function public.notif_expires(p_kind text, p_match uuid, p_created timestamptz) returns timestamptz
language sql stable security definer set search_path = '' as $$
  select greatest(now() + interval '5 minutes',
    case
      when p_kind = 'votacion_abierta' then (select m.voting_closes_at from public.matches m where m.id = p_match)
      when p_kind = 'prensa_entrevista' then (select m.voting_closes_at + interval '3 days' from public.matches m where m.id = p_match)
      when p_kind = 'cartas_campana' then (select c.closes_at from public.card_campaigns c where c.status = 'open')
      when coalesce((public.notif_params()->'kinds'->p_kind->>'ttl_h')::int, 0) > 0
        then p_created + make_interval(hours => (public.notif_params()->'kinds'->p_kind->>'ttl_h')::int)
      else (select (m.played_on + coalesce(m.kickoff, time '23:59')) at time zone 'Europe/Madrid'
              from public.matches m where m.id = p_match)
    end)
$$;

-- Interna: referencia de un aviso de campaña. Cambia con el cierre, así que reabrir con otro plazo invalida los anteriores.
create function public.notif_cards_ref(p_campaign uuid, p_closes timestamptz, p_fase text) returns uuid
language sql immutable set search_path = '' as $$
  select md5(p_campaign::text || ':' || extract(epoch from p_closes)::bigint || ':' || p_fase)::uuid
$$;
revoke execute on function public.notif_cards_ref(uuid, timestamptz, text) from public, anon, authenticated;

-- = 0113 + los 4 kinds nuevos (se revalida justo antes de enviar).
create or replace function public.notif_valid(p_kind text, p_match uuid, p_ref uuid, p_player uuid) returns boolean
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
    when p_kind = 'humometro_pendiente' then
      public.challenge_open(p_match) and public.challenge_eligible(p_match, p_player)
      and not exists (select 1 from public.match_expectations e where e.match_id = p_match and e.player_id = p_player)
    when p_kind = 'cartas_campana' then
      exists (select 1 from public.card_campaigns c where c.status = 'open' and now() < c.closes_at
                 and p_ref in (public.notif_cards_ref(c.id, c.closes_at, 'abierta'), public.notif_cards_ref(c.id, c.closes_at, 'ultimas')))
    when p_kind = 'prensa_edicion' then
      exists (select 1 from public.press_issues i where i.id = p_ref and i.state = 'published')
    when p_kind = 'prensa_entrevista' then
      exists (select 1 from public.press_interviews i where i.match_id = p_match and i.player_id = p_player
                 and i.status = 'pending' and now() < i.deadline)
      or exists (select 1 from public.press_coach_questions c where c.match_id = p_match and c.player_id = p_player
                    and c.status = 'pending' and now() < c.deadline)
    else true
  end
$$;

-- Interna. Campaña de cartas: apertura (o reapertura: cambia closes_at) y última llamada en las 36 h finales, si la apertura
-- se avisó hace >= 20 h. Genérico para todos los que tienen a alguien que valorar: no se consulta quién ha votado.
create function public.notif_derive_cards() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_read timestamptz := case when current_setting('rajit.notif_backfill', true) = 'on' then now() end;
  v_n int;
begin
  insert into public.notifications (player_id, kind, ref_id, params, read_at)
  select p.id, 'cartas_campana', public.notif_cards_ref(c.id, c.closes_at, f.fase), jsonb_build_object('fase', f.fase), v_read
    from public.card_campaigns c
   cross join public.players p
   cross join (values ('abierta'), ('ultimas')) f(fase)
   where c.status = 'open' and now() < c.closes_at and p.active and p.user_id is not null and p.profile_completed
     and (f.fase = 'abierta' or (c.closes_at <= now() + interval '36 hours'
          and (v_read is not null
               or exists (select 1 from public.notifications n where n.player_id = p.id and n.kind = 'cartas_campana'
                             and n.ref_id = public.notif_cards_ref(c.id, c.closes_at, 'abierta')
                             and n.created_at <= now() - interval '20 hours'))))
     and exists (select 1 from public.card_campaign_targets t where t.campaign_id = c.id and t.player_id <> p.id
                    and (not c.complementary or t.reopened))
  on conflict do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke execute on function public.notif_derive_cards() from public, anon, authenticated;

-- Abrir o reabrir avisa en la misma transacción: notif_sweep puede saltarse la derivación (TTL de 60 s o lock).
-- Un fallo no impide abrir (lo reintenta el barrido), como matches_notify_change.
create function public.card_campaigns_notify_open() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform public.notif_derive_cards();
  exception when others then
    raise warning 'card_campaigns_notify_open: % %', sqlstate, sqlerrm;
  end;
  return null;
end $$;
revoke execute on function public.card_campaigns_notify_open() from public, anon, authenticated;
create trigger card_campaigns_notify_open after update of status, closes_at on public.card_campaigns
  for each row when (new.status = 'open' and (old.status <> 'open' or old.closes_at is distinct from new.closes_at))
  execute function public.card_campaigns_notify_open();

-- Interna (sin grant): recordatorios y prensa. Solo la llama el barrido (notif_derive_global). Nunca mira recibos.
create function public.notif_derive_extra() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_read timestamptz := case when current_setting('rajit.notif_backfill', true) = 'on' then now() end;
  v_n int := 0;
  v_k int;
begin
  -- Humómetro: un aviso por partido, en las 30 h previas al kickoff (así toda hora de partido cae en alguna cron diaria).
  insert into public.notifications (player_id, kind, match_id, read_at)
  select p.id, 'humometro_pendiente', m.id, v_read
    from public.matches m cross join public.players p
   where not m.finished and not m.cancelled and m.voting_opens_at - interval '1 hour' <= now() + interval '30 hours'
     and public.challenge_open(m.id) and p.active and public.challenge_eligible(m.id, p.id)
     and not exists (select 1 from public.match_expectations e where e.match_id = m.id and e.player_id = p.id)
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  v_n := v_n + public.notif_derive_cards();

  -- El Rajitas: un aviso por ejemplar y persona; nunca archivo ni omitidas (no tienen state published sin backfill).
  insert into public.notifications (player_id, kind, ref_id, read_at)
  select p.id, 'prensa_edicion', i.id, v_read
    from public.press_issues i cross join public.players p
   where i.state = 'published' and not i.backfill and i.published_at > now() - interval '4 days'
     and p.active and p.user_id is not null and p.profile_completed
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- Zona mixta y rueda del DT: un aviso por persona y partido, aunque sea protagonista y DT a la vez.
  insert into public.notifications (player_id, kind, match_id, params, read_at)
  select q.player_id, 'prensa_entrevista', q.match_id, jsonb_build_object('dt', bool_and(q.dt)), v_read
    from (select i.player_id, i.match_id, false dt from public.press_interviews i where i.status = 'pending' and now() < i.deadline
          union all
          select c.player_id, c.match_id, true from public.press_coach_questions c where c.status = 'pending' and now() < c.deadline) q
    join public.players p on p.id = q.player_id and p.active and p.user_id is not null and p.profile_completed
   group by q.player_id, q.match_id
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;
  return v_n;
end $$;
revoke execute on function public.notif_derive_extra() from public, anon, authenticated;

-- = 0113 + notif_derive_extra en su propia subtransacción (un fallo no tumba el resto de avisos).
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

-- Cron: genera noticias y publica la semana lista sin esperar a que alguien abra la app. RPC aparte del barrido: si tarda
-- o falla, los avisos salen igual. press_* exige miembro: claims de un admin activo SOLO en esta transacción (API = 1 RPC).
create function public.press_cron() returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare v_admin uuid;
begin
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return false; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  perform public.press_generate_full();
  perform public.press_weekly();
  return true;
end $$;

revoke execute on function public.notif_params(), public.notif_expires(text, uuid, timestamptz),
  public.notif_valid(text, uuid, uuid, uuid), public.notif_derive_global(), public.press_cron() from public, anon, authenticated;
grant execute on function public.press_cron() to service_role;

-- Lo que ya se cumple al migrar queda avisado y leído (mismo mecanismo que notif_derive).
do $$
begin
  perform set_config('rajit.notif_backfill', 'on', true);
  perform public.notif_derive_extra();
  perform set_config('rajit.notif_backfill', 'off', true);
end $$;
