-- 0166 (v1.0.66): avisos y prensa de XP, ADN, trofeos y rajadas (specs 17 §12, 18 §16.3, 19 §16.1, 20 §10).
-- SIN excepción de anonimato: todo sale de lo que cualquier miembro ya ve (rango público, vitrina sin privados, ADN
-- publicado y match_top_comment). La XP de votar entra en el rango público de golpe al acabar la temporada (0158), así que
-- ni avisos ni noticias la distinguen. De una rajada, solo protagonista y nº de reacciones: ni texto ni clave.
-- * progress_events: rangos y grados ya alcanzados. Solo se añade al superar el máximo anterior, así que corregir a la
--   baja y restituir no repite. Lo cierto al migrar entra con silent.
-- * Avisos (catálogo en DOS sitios: notif_params y KINDS de lib/notifications.ts): xp_rango, trofeo_grado, adn_cambio.
-- * Noticias adn, xp, trofeo y rajada: press_progress (solo press_cron) las regenera y anula las que dejan de cumplirse.
-- * Redefinidas: press_generate (0123, no anula los kinds nuevos), press_priority y press_issue_build (0114),
--   press_cron (0120), notif_params, notif_valid y notif_derive_global (0145).

alter table public.press_state add column progress_since timestamptz not null default now();

alter table public.news drop constraint news_kind_check,
  add constraint news_kind_check check (kind in ('portada', 'mercado', 'reto', 'mision', 'mensual', 'museo', 'objetivo',
    'gala', 'contrato', 'record', 'forma', 'humo', 'adn', 'xp', 'trofeo', 'rajada'));

create table public.progress_events (
  player_id uuid not null references public.players on delete cascade,
  key text not null,    -- 'xp' o clave de trofeo
  value int not null,   -- xp_rank_no o grado
  at timestamptz not null default now(),
  silent boolean not null default false, -- ya alcanzado al migrar: ni aviso ni noticia
  primary key (player_id, key, value)
);
alter table public.progress_events enable row level security;
revoke all on public.progress_events from public, anon, authenticated;

-- Prestigio * 1000 + primer nivel del rango (1, 5, 10...100). Crece siempre, aunque al prestigiar el nivel vuelva a 1.
create function public.xp_rank_no(p_xp bigint) returns int
language sql immutable security definer set search_path = '' as $$
  select l.prestige * 1000 + (select max(u.n) from unnest(array[1, 5, 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100]) u(n) where u.n <= l.level)
    from public.xp_level(p_xp) l
$$;

create function public.progress_events_sync(p_silent boolean default false) returns void
language sql volatile security definer set search_path = '' as $$
  insert into public.progress_events (player_id, key, value, silent)
  select q.player_id, q.key, q.value, p_silent
    from (select t.player_id, 'xp' key, public.xp_rank_no(t.total) value from public.xp_totals(null) t
          union all
          select o.player_id, o.trophy_key, o.grade from public.trophy_owned() o) q
    join public.players p on p.id = q.player_id and not p.pending and (p.active or p_silent)
   -- 1 = Becario o Madera: el punto de partida, no un ascenso.
   where q.value > greatest(1, (select max(e.value) from public.progress_events e where e.player_id = q.player_id and e.key = q.key))
  on conflict do nothing
$$;

-- Primer ADN principal (prev null) y cambios de principal, solo de cortes no silenciosos y posteriores a esta migración.
-- Un corte sin dominante o desactualizado no cuenta como cambio.
create function public.adn_changes()
returns table (publication_id uuid, published_at timestamptz, starts_on date, seq int, player_id uuid, prev text, id text)
language sql stable security definer set search_path = '' as $$
  select z.pub, z.published_at, z.starts_on, z.seq, z.player_id, z.prev, z.primary_id
    from (select p.id pub, p.published_at, w.starts_on, p.seq, p.silent, s.player_id, s.primary_id,
                 lag(s.primary_id) over (partition by s.player_id order by w.starts_on, p.seq) prev
            from public.adn_states s
            join public.adn_publications p on p.id = s.publication_id
            join public.season_windows() w on w.id = p.season_id
           where s.state = 'consolidado' and s.primary_id is not null) z
   where not z.silent and z.published_at > (select s.progress_since from public.press_state s)
     and z.primary_id is distinct from z.prev
$$;

-- ===== Avisos =====

-- Interna. Un aviso por ascenso de rango (solo el final), uno por día con los grados y uno por corte de ADN.
create function public.notif_derive_progress() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_n int := 0;
  v_k int;
begin
  perform public.progress_events_sync();

  insert into public.notifications (player_id, kind, ref_id, params)
  select p.id, 'xp_rango', md5('xp:' || e.value)::uuid,
         jsonb_build_object('no', e.value, 'prestige', e.value / 1000, 'level', e.value % 1000)
    from public.progress_events e
    join public.players p on p.id = e.player_id and p.active and p.user_id is not null and p.profile_completed
   where e.key = 'xp' and not e.silent and e.at > now() - interval '4 days'
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- Si el mismo día sube otro grado, el aviso se amplía y vuelve a estar sin leer (sin otro push).
  insert into public.notifications as n (player_id, kind, ref_id, params)
  select x.player_id, 'trofeo_grado', md5('trofeo_grado:' || x.day)::uuid,
         jsonb_build_object('items', jsonb_agg(jsonb_build_object('key', x.key, 'label', x.label, 'grade', x.grade) order by x.key))
    from (select e.player_id, (e.at at time zone 'Europe/Madrid')::date as day, e.key, t.label, max(e.value) grade
            from public.progress_events e
            join public.trophies t on t.key = e.key
            join public.players p on p.id = e.player_id and p.active and p.user_id is not null and p.profile_completed
           where not e.silent and e.at > now() - interval '4 days'
           group by 1, 2, 3, 4) x
   group by x.player_id, x.day
  on conflict (player_id, kind, coalesce(match_id, '00000000-0000-0000-0000-000000000000'::uuid),
               coalesce(ref_id, '00000000-0000-0000-0000-000000000000'::uuid))
  do update set params = excluded.params, read_at = null
   where jsonb_array_length(excluded.params->'items') > jsonb_array_length(n.params->'items');
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  insert into public.notifications (player_id, kind, ref_id, params)
  select p.id, 'adn_cambio', c.publication_id, jsonb_build_object('name', d.name, 'emoji', d.emoji, 'first', c.prev is null)
    from public.adn_changes() c
    join public.adn_catalog_def() d on d.id = c.id
    join public.players p on p.id = c.player_id and p.active and p.user_id is not null and p.profile_completed
   where c.published_at > now() - interval '4 days'
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;
  return v_n;
end $$;

-- = 0145 + notif_derive_progress en su propia subtransacción.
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
    begin
      v_n := v_n + public.notif_derive_progress();
    exception when others then
      raise warning 'notif_derive_progress: % %', sqlstate, sqlerrm;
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

-- = 0145 + xp_rango, trofeo_grado y adn_cambio.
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
     "xp_rango":             {"cat": "logros",      "push": true,  "urgent": false, "ttl_h": 72},
     "trofeo_grado":         {"cat": "logros",      "push": true,  "urgent": false, "ttl_h": 72},
     "adn_cambio":           {"cat": "logros",      "push": true,  "urgent": false, "ttl_h": 72},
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
    -- 0166: una corrección puede deshacer el ascenso, el grado o el corte antes del envío.
    when p_kind = 'xp_rango' then
      exists (select 1 from public.notifications n
               where n.player_id = p_player and n.kind = p_kind and n.ref_id = p_ref
                 and (n.params->>'no')::int <= (select public.xp_rank_no(t.total) from public.xp_totals(null) t where t.player_id = p_player))
    when p_kind = 'trofeo_grado' then
      exists (select 1 from public.notifications n cross join lateral jsonb_array_elements(n.params->'items') i
                join public.trophy_owned() o on o.player_id = p_player and o.trophy_key = i->>'key' and o.grade >= (i->>'grade')::int
               where n.player_id = p_player and n.kind = p_kind and n.ref_id = p_ref)
    when p_kind = 'adn_cambio' then
      exists (select 1 from public.adn_changes() c where c.publication_id = p_ref and c.player_id = p_player)
    else true
  end
$$;

-- ===== Prensa =====

-- Interna: solo press_cron (match_top_comment exige sesión de miembro). Mismo patrón que press_generate: se recalcula todo,
-- se actualiza por event_key y se anula lo que ya no se cumple (vuelve si se restituye).
create function public.press_progress() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_since timestamptz := (select s.progress_since from public.press_state s);
begin
  -- Sin sesión de miembro las rajadas saldrían vacías y se anularían.
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not pg_try_advisory_xact_lock(hashtext('press_progress')) then return; end if;
  perform public.progress_events_sync();

  with want as materialized (
    -- ADN: una por semana con los cambios reales de principal (el primer ADN no es mutación), en neto.
    select 'adn:' || y.wk event_key, 'adn' kind, null::uuid match_id, array_agg(y.player_id order by y.player_id) player_ids,
           jsonb_build_object('changes', jsonb_agg(jsonb_build_object('id', y.player_id, 'from', a.name, 'to', b.name, 'emoji', b.emoji)
                                                   order by y.player_id)) params
      from (select date_trunc('week', c.published_at at time zone 'Europe/Madrid')::date wk, c.player_id,
                   (array_agg(c.prev order by c.starts_on, c.seq))[1] prev,
                   (array_agg(c.id order by c.starts_on desc, c.seq desc))[1] id
              from public.adn_changes() c where c.prev is not null group by 1, 2) y
      join public.adn_catalog_def() a on a.id = y.prev
      join public.adn_catalog_def() b on b.id = y.id
     where y.id <> y.prev
     group by y.wk
    union all
    -- XP: prestigio nuevo, o rango del nivel 30 en adelante.
    select 'xp:' || e.player_id || ':' || e.value, 'xp', null, array[e.player_id],
           jsonb_build_object('prestige', e.value / 1000, 'level', e.value % 1000, 'up', e.value / 1000 > coalesce(e.prev, 0) / 1000)
      from (select v.*, lag(v.value) over (partition by v.player_id order by v.value) prev
              from public.progress_events v where v.key = 'xp') e
      join public.xp_totals(null) t on t.player_id = e.player_id and public.xp_rank_no(t.total) >= e.value
     where not e.silent and (e.value / 1000 > coalesce(e.prev, 0) / 1000 or e.value % 1000 >= 30)
    union all
    -- Diamante: nombre del trofeo, nunca su condición; los privados, jamás.
    select 'diamante:' || e.player_id || ':' || e.key, 'trofeo', null, array[e.player_id],
           jsonb_build_object('label', t.label, 'emoji', t.emoji)
      from public.progress_events e
      join public.trophies t on t.key = e.key and not t.private
      join public.trophy_owned() o on o.player_id = e.player_id and o.trophy_key = e.key and o.grade = 6
     where e.value = 6 and not e.silent
    union all
    -- La rajada de la jornada: protagonistas y nº de reacciones. Sin texto, clave ni reparto por emoji.
    select 'rajada:' || m.match_id, 'rajada', m.match_id,
           (select array_agg(distinct (x->>'target_id')::uuid) from jsonb_array_elements(m.top) x),
           jsonb_build_object('n', (m.top->0->>'n')::int)
      from (select w.match_id, public.match_top_comment(w.match_id) top
              from (select distinct a.match_id from public.comment_awards a where not a.backfill and a.frozen_at > v_since) w) m
     where m.top is not null
  ), up as (
    insert into public.news as n (event_key, kind, match_id, player_ids, params)
    select w.event_key, w.kind, w.match_id, w.player_ids, w.params from want w
    on conflict (event_key) do update
       set params = excluded.params, player_ids = excluded.player_ids,
           -- Añadir cambios de ADN de la misma semana no es rectificar.
           revision = n.revision + (n.kind <> 'adn' and n.params is distinct from excluded.params)::int,
           status = case when n.status = 'void' and not n.admin_locked then 'published' else n.status end
     where n.params is distinct from excluded.params or n.player_ids is distinct from excluded.player_ids
        or (n.status = 'void' and not n.admin_locked)
  )
  update public.news n set status = 'void'
   where n.kind in ('adn', 'xp', 'trofeo', 'rajada') and n.status in ('published', 'draft') and not n.admin_locked
     and not exists (select 1 from want w where w.event_key = n.event_key);
end $$;

-- = 0114 con sitio para los kinds nuevos.
create or replace function public.press_priority(p_kind text, p_params jsonb) returns int
language sql immutable security definer set search_path = '' as $$
  select case p_kind
    when 'record' then 100 when 'gala' then 100
    when 'portada' then case when abs(coalesce((p_params->>'gf')::int, 0) - coalesce((p_params->>'ga')::int, 0)) >= 5 then 95 else 75 end
    when 'mensual' then 85 when 'mision' then 75 when 'forma' then 72 when 'objetivo' then 68
    when 'adn' then 70 when 'xp' then 66 when 'trofeo' then 64 when 'rajada' then 61
    when 'museo' then 65 when 'contrato' then 63
    when 'mercado' then case when greatest(abs(coalesce((p_params#>>'{up,delta}')::numeric, 0)),
                                           abs(coalesce((p_params#>>'{down,delta}')::numeric, 0))) >= 15 then 78 else 62 end
    when 'humo' then 60 when 'reto' then 58 else 50 end
$$;

-- = 0114; la de ADN agrupa a muchos: como la portada, ni gasta ni sufre el tope por persona.
create or replace function public.press_issue_build(p_issue uuid, p_ws date) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare r record; v_n int := 0; v_seen uuid[] := '{}'; v_reason text;
begin
  for r in
    select n.id, n.kind, n.player_ids
      from public.news n left join public.matches m on m.id = n.match_id
     where n.status = 'published' and public.press_week_of(n.id) <= p_ws
       and not exists (select 1 from public.press_issue_items it where it.news_id = n.id)
     order by public.press_priority(n.kind, n.params) desc, public.press_magnitude(n.kind, n.params) desc,
              m.played_on desc nulls last, n.event_key
  loop
    v_reason := null;
    if v_n >= 10 then
      v_reason := 'max_10';
    elsif r.kind not in ('portada', 'adn') and exists (select 1 from unnest(r.player_ids) p
                                           where (select count(*) from unnest(v_seen) s where s = p) >= 2) then
      v_reason := 'cap_persona';
    end if;
    if v_reason is null then
      v_n := v_n + 1;
      if r.kind not in ('portada', 'adn') then v_seen := v_seen || r.player_ids; end if;
    end if;
    insert into public.press_issue_items (issue_id, news_id, ord, reason)
    values (p_issue, r.id, case when v_reason is null then v_n end, v_reason);
  end loop;
  return v_n;
end $$;

-- = 0120 + press_progress antes de cerrar la semana.
create or replace function public.press_cron() returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare v_admin uuid;
begin
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return false; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  perform public.press_generate_full();
  begin
    perform public.press_progress();
  exception when others or query_canceled then
    raise warning 'press_progress: % %', sqlstate, sqlerrm;
  end;
  perform public.press_weekly();
  return true;
end $$;

-- = 0123; solo cambia qué kinds no anula.
create or replace function public.press_generate() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_member() then return; end if;
  -- Una generación a la vez; quien no obtiene el lock lee lo ya generado sin esperar.
  if not pg_try_advisory_xact_lock(hashtext('press_generate')) then return; end if;
  if not public.is_admin() and (select s.last_run from public.press_state s) > now() - interval '3 minutes' then return; end if;
  update public.press_state set last_run = now() where id; -- WHERE obligatorio (pg_safeupdate)
  -- Cada paso en su subtransacción: un fallo o un statement_timeout (query_canceled, que OTHERS no captura) se
  -- registra (WARNING en el log de Postgres) y no rompe la home. last_run ya quedó fijado: no se reintenta en 3 min.
  -- Misiones pendientes de partidos visibles: la recompensa entra en el mercado sin depender de visitas.
  begin
    perform public.mission_materialize(null);
    perform public.mission_settle(null);
  exception when others or query_canceled then raise warning 'press_generate: misiones % %', sqlstate, sqlerrm;
  end;
  -- 0103: objetivos de la temporada actual y congelados de Fase C (meses cerrados y leyendas). La liquidación y la
  -- congelación tras la gala se hacen al certificar / terminar la gala (triggers de abajo); aquí solo un fallback
  -- (goal_settle comprueba certificado + temporada terminada y es idempotente) para temporadas con algo que liquidar.
  begin
    perform public.goal_materialize(cs.id) from public.current_season() cs;
  exception when others or query_canceled then raise warning 'press_generate: goal_materialize % %', sqlstate, sqlerrm;
  end;
  begin
    perform public.goal_settle(c.season_id) from public.museum_certifications c
     where not exists (select 1 from public.season_goal_settlements x where x.season_id = c.season_id)
       and exists (select 1 from public.season_goals g where g.season_id = c.season_id)
       and exists (select 1 from public.goal_scope(c.season_id));  -- sin partidos que cuenten no inserta nada (B1)
  exception when others or query_canceled then raise warning 'press_generate: goal_settle % %', sqlstate, sqlerrm;
  end;
  begin
    perform public.phase_c_freeze();
  exception when others or query_canceled then raise warning 'press_generate: phase_c_freeze % %', sqlstate, sqlerrm;
  end;
  -- 0105: contrato del jugador (estado y comunicados persistentes en contract_events).
  begin
    perform public.contract_sync();
  exception when others or query_canceled then raise warning 'press_generate: contract_sync % %', sqlstate, sqlerrm;
  end;
  -- 0108: noticias de récords y forma (solo insertan; línea base en press_state).
  begin
    perform public.press_records_forma();
  exception when others or query_canceled then raise warning 'press_generate: records_forma % %', sqlstate, sqlerrm;
  end;

  -- Generación de noticias: también en subtransacción (si falla, la home lee lo ya generado).
  begin

  if to_regclass('pg_temp.press_gen') is null then
  create temp table pg_temp.press_gen (event_key text primary key, kind text, match_id uuid,
                                             player_ids uuid[], params jsonb) on commit drop;
  end if;
  truncate pg_temp.press_gen;

  with vm as materialized (
    select m.id, m.jornada, m.played_on, m.opponent, m.goals_for, m.goals_against, m.voting_closes_at
      from public.matches m
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
  ), sr as materialized (
    select s.* from public.stat_rows() s join vm on vm.id = s.match_id
  ), aw as (
    select w.match_id, w.award, w.target_id, s.avg_score
      from vm cross join lateral public.match_award_winners(vm.id, false) w
      left join sr s on s.match_id = w.match_id and s.target_id = w.target_id
  )
  insert into pg_temp.press_gen
  select 'portada:' || vm.id, 'portada', vm.id,
         coalesce((select array_agg(distinct aw.target_id) from aw where aw.match_id = vm.id), '{}'),
         jsonb_build_object('jornada', vm.jornada, 'played_on', vm.played_on, 'opponent', vm.opponent,
                            'gf', vm.goals_for, 'ga', vm.goals_against,
                            'awards', coalesce((select jsonb_object_agg(aw.award, jsonb_build_object('id', aw.target_id, 'avg', aw.avg_score))
                                                  from aw where aw.match_id = vm.id), '{}'))
    from vm;

  -- Mercado: mayor subida y mayor caída del partido (solo si |delta| >= 5 €).
  insert into pg_temp.press_gen
  select 'mercado:' || x.match_id, 'mercado', x.match_id, array_remove(array[x.up_id, x.down_id], null),
         jsonb_build_object('up', case when x.up_id is not null then jsonb_build_object('id', x.up_id, 'delta', x.up_d) end,
                            'down', case when x.down_id is not null then jsonb_build_object('id', x.down_id, 'delta', x.down_d) end)
    from (
      select l.match_id,
             (array_agg(l.player_id order by l.delta desc, l.player_id) filter (where l.delta >= 5))[1] up_id,
             max(l.delta) filter (where l.delta >= 5) up_d,
             (array_agg(l.player_id order by l.delta, l.player_id) filter (where l.delta <= -5))[1] down_id,
             min(l.delta) filter (where l.delta <= -5) down_d
        -- 0103: el pago de objetivos no es «mayor subida/caída».
        from (select ml.match_id, ml.player_id, ml.delta - coalesce(g.delta, 0) delta
                from public.market_ledger(null) ml
                left join public.goal_extras() g on g.player_id = ml.player_id and g.match_id = ml.match_id) l
       where l.match_id in (select ge.match_id from pg_temp.press_gen ge)
       group by l.match_id
    ) x
   where x.up_id is not null or x.down_id is not null;

  -- Retos aceptados y ya resueltos (nunca pendientes ni anulados).
  insert into pg_temp.press_gen
  select 'reto:' || r.challenge_id, 'reto', r.match_id, array[r.sender_id, r.receiver_id],
         jsonb_build_object('modality', r.modality, 'stake', r.stake, 'state', r.state, 'winner', r.winner_id,
                            'a', r.sender_id, 'b', r.receiver_id)
    from public.challenge_results(null) r
   where r.state in ('win', 'draw') and r.match_id in (select ge.match_id from pg_temp.press_gen ge where ge.kind = 'portada');

  -- Misiones legendarias cumplidas y desclasificadas.
  insert into pg_temp.press_gen
  select 'mision:' || r.assignment_id, 'mision', r.match_id, array[r.player_id],
         jsonb_build_object('mission', r.mission_key, 'reward', r.reward, 'xp', r.xp)
    from public.mission_results(null) r
   where r.revealed and r.state = 'completed' and r.difficulty = 'legendaria'
     and r.match_id in (select ge.match_id from pg_temp.press_gen ge where ge.kind = 'portada');

  -- 0103: premios del mes congelados (month_award_results; ancla = último partido del mes).
  insert into pg_temp.press_gen
  select 'mensual:' || to_char(r.month, 'YYYY-MM'), 'mensual', r.last_match,
         coalesce((select array_agg(distinct (h->>'player_id')::uuid)
                     from jsonb_array_elements(r.awards) a cross join lateral jsonb_array_elements(a->'holders') h
                    where a->>'key' in ('mejor_puntuacion', 'paquete')), '{}'),
         jsonb_build_object('month', to_char(r.month, 'YYYY-MM'), 'awards', r.awards)
    from public.month_award_results r
   where r.last_match is not null and jsonb_array_length(r.awards) > 0;

  -- 0103: gala SOLO terminada (antes no se filtra ningún ganador); premios revelados.
  insert into pg_temp.press_gen
  select 'gala:' || s.id, 'gala', sw.last_match,
         coalesce((select array_agg(distinct u.pid)
                     from public.season_award_results r cross join lateral unnest(r.winner_ids) u(pid)
                    where r.season_id = s.id and r.revealed_at is not null and r.award_key in ('balon_oro', 'balon_plomo')), '{}'),
         jsonb_build_object('season', s.label,
                            'awards', (select coalesce(jsonb_object_agg(r.award_key, to_jsonb(r.winner_ids)), '{}')
                                         from public.season_award_results r
                                        where r.season_id = s.id and r.revealed_at is not null))
    from public.seasons s cross join lateral public.season_window(s.id) sw
   where public.museum_gala_status(s.id) = 'finished';

  -- 0103: entradas en la Galería de leyendas (congeladas en legend_unlocks).
  insert into pg_temp.press_gen
  select 'leyenda:' || l.player_id || ':' || l.legend_key, 'museo', l.match_id, array[l.player_id],
         jsonb_build_object('legend', l.legend_key, 'shame', l.shame)
    from public.legend_unlocks l;

  -- 0103: objetivos. Compromiso firmado (público; texto del sistema, nunca cita), legendarios cumplidos y resumen
  -- de la temporada liquidada. Nunca slots 1-4 antes de liquidar ni void_reason.
  -- Ancla: último partido de SU temporada hasta la firma; sin ancla no hay noticia (B2).
  insert into pg_temp.press_gen
  select 'compromiso:' || g.season_id || ':' || g.player_id, 'objetivo', a.mid,
         array[g.player_id],
         jsonb_build_object('type', 'compromiso', 'goal', g.template_key, 'difficulty', g.difficulty, 't', g.params->'t',
                            'result', case when x.season_id is not null then g.result end)
    from public.season_goals g
    left join public.season_goal_settlements x on x.season_id = g.season_id and x.player_id = g.player_id
    join public.season_windows() sw on sw.id = g.season_id
    cross join lateral (select m.id mid from public.matches m
                         where m.published and m.finished and not m.cancelled
                           and m.played_on >= sw.lo and m.played_on <= g.committed_at::date
                         order by m.played_on desc, m.jornada desc nulls first, m.id desc limit 1) a
   where g.slot = 5 and g.status = 'signed';

  insert into pg_temp.press_gen
  select 'objetivo:' || g.id, 'objetivo', x.match_id, array[g.player_id],
         jsonb_build_object('type', 'legendario', 'goal', g.template_key, 't', g.params->'t', 'value', g.value)
    from public.season_goals g
    join public.season_goal_settlements x on x.season_id = g.season_id and x.player_id = g.player_id
   where g.result = 'completed' and g.difficulty = 'legendaria';

  insert into pg_temp.press_gen
  select 'objetivos:' || x.season_id, 'objetivo', min(x.match_id::text)::uuid,
         coalesce(array_agg(x.player_id order by x.player_id) filter (where x.grade = 'matricula'), '{}'),
         jsonb_build_object('type', 'resumen', 'players', count(*), 'completed', sum(x.completed), 'valid', sum(x.valid),
                            'matriculas', count(*) filter (where x.grade = 'matricula'))
    from public.season_goal_settlements x
   group by x.season_id;

  -- 0105: comunicados del contrato (uno por jugador y partido; balones solo con la gala terminada).
  insert into pg_temp.press_gen
  select 'contrato:' || e.player_id || ':' || e.match_id, 'contrato', e.match_id, array[e.player_id],
         jsonb_build_object('types', jsonb_agg(e.event_type order by e.event_type),
                            'events', jsonb_agg(jsonb_build_object('type', e.event_type, 'old_role', e.old_role,
                                                                   'new_role', e.new_role, 'old_status', e.old_status,
                                                                   'new_status', e.new_status, 'ref', e.ref)
                                                order by e.event_type, e.event_key))
    from public.contract_events e
   where e.news and e.voided_at is null and e.match_id is not null
     and (e.event_type not in ('balon_oro', 'balon_plomo') or public.museum_gala_status(e.season_id) = 'finished')
   group by e.player_id, e.match_id;

  -- 0111: Humómetro, máximo una por partido con portada (prioridad promesas > humilde > plan).
  insert into pg_temp.press_gen
  select 'humo:' || x.match_id, 'humo', x.match_id, array[x.player_id],
         jsonb_build_object('type', x.t, 'exp', x.exp_rating, 'real', x.real_rating, 'd', x.d_rating, 'label', x.label)
    from (select distinct on (y.match_id) y.*
            from (select h.*, case when h.d_rating <= -5 then 'promesas' when h.d_rating >= 3 then 'humilde'
                                   when abs(h.d_rating) <= 0.25
                                    and case when h.rules_version >= 2 then h.x_ok = 2 else h.d_goals = 0 and h.d_assists = 0 end then 'plan' end t
                    from public.humo_rows() h
                   where h.state = 'resolved' and h.d_rating is not null
                     and h.match_id in (select ge.match_id from pg_temp.press_gen ge where ge.kind = 'portada')) y
           where y.t is not null
           order by y.match_id, case y.t when 'promesas' then 1 when 'humilde' then 2 else 3 end,
                    abs(y.d_rating) desc, y.player_id) x;

  insert into public.news (event_key, kind, match_id, player_ids, params)
  select g.event_key, g.kind, g.match_id, g.player_ids, g.params from pg_temp.press_gen g
  on conflict (event_key) do update
     set params = excluded.params, player_ids = excluded.player_ids,
         revision = public.news.revision + case when public.news.params is distinct from excluded.params then 1 else 0 end,
         status = case when public.news.status = 'void' and not public.news.admin_locked then 'published'
                       else public.news.status end
   where public.news.params is distinct from excluded.params
      or (public.news.status = 'void' and not public.news.admin_locked)
      or public.news.player_ids is distinct from excluded.player_ids;

  -- Lo que ya no se sostiene con datos visibles se anula (conserva reacciones por si vuelve).
  update public.news n set status = 'void'
   where n.status in ('published', 'draft') and not n.admin_locked
     and n.kind not in ('record', 'forma', 'adn', 'xp', 'trofeo', 'rajada')  -- 0108: historia; 0166: las lleva press_progress
     and not exists (select 1 from pg_temp.press_gen g where g.event_key = n.event_key);

  -- Zona mixta: solo jugadores con cuenta activa y solo si el plazo sigue abierto.
  insert into public.press_interviews (match_id, player_id, question_key, deadline)
  select distinct on (w.match_id, w.target_id) w.match_id, w.target_id, w.award::text, m.voting_closes_at + interval '3 days'
    from pg_temp.press_gen g
    join public.matches m on m.id = g.match_id
    cross join lateral public.match_award_winners(g.match_id, false) w
    join public.players p on p.id = w.target_id and p.user_id is not null and p.active
   where g.kind = 'portada' and now() < m.voting_closes_at + interval '3 days'
   order by w.match_id, w.target_id, case w.award when 'mvp' then 1 when 'dandy' then 2 else 3 end
  on conflict (match_id, player_id) do nothing;

  update public.press_interviews set status = 'expired' where status = 'pending' and now() >= deadline;
  exception when others or query_canceled then raise warning 'press_generate: noticias % %', sqlstate, sqlerrm;
  end;
end $$;

revoke all on function public.xp_rank_no(bigint), public.progress_events_sync(boolean), public.adn_changes(),
  public.notif_derive_progress(), public.press_progress(), public.notif_derive_global(), public.notif_params(),
  public.notif_valid(text, uuid, uuid, uuid), public.press_priority(text, jsonb), public.press_issue_build(uuid, date),
  public.press_cron(), public.press_generate() from public, anon, authenticated;
grant execute on function public.press_cron() to service_role;

-- Lo ya alcanzado (también por cuentas inactivas, que podrían volver) es el punto de partida.
select public.progress_events_sync(true);
