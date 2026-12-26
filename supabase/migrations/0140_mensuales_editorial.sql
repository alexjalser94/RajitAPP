-- RajitAPP 0140 (v1.0.40): se retira el voto mensual y se publica el mes (spec 10, fase F5). SIN excepción de anonimato.
-- * Encuestas abiertas cerradas y open_month_poll/submit_month_vote sin ejecución. Tablas, votos, resultados y trofeos
--   históricos intactos (month_results sigue legible como «Votación (archivo)»).
-- * Especial mensual de El Rajitas: un press_issues 'extra' por mes (columna month, única) con la noticia 'mensual'
--   de portada; no cuenta para Portadista (solo ordinarias). Aviso mes_cerrado: uno por persona y mes.
-- * Sin retroactividad: los meses ya cerrables al migrar quedan como especial 'omitted' (ni edición ni aviso).
-- * month_winners(): los dos principales ya congelados, para Inicio y /mes sin recalcular month_awards.
-- * Redefinidas: notif_params, notif_valid (= 0125), notif_derive_extra (= 0120), press_weekly (= 0114).

-- 1. Retirar el voto.
update public.month_polls set closes_at = now() where closes_at > now();
revoke execute on function public.open_month_poll(date, timestamptz), public.submit_month_vote(date, uuid, text)
  from public, anon, authenticated;

-- 2. Especial mensual.
alter table public.press_issues add column month date check (month is null or (issue_type = 'extra' and extract(day from month) = 1));
create unique index press_issues_month on public.press_issues (month) where month is not null;

insert into public.press_issues (issue_type, month, season_id, state)
select 'extra', x.mo, (select s.id from public.season_of(x.mo) s), 'omitted'
  from (select r.month mo from public.month_award_results r
        union
        select y.mo from (
          select date_trunc('month', m.played_on)::date mo,
                 bool_and(m.finished and coalesce(m.voting_closes_at <= now(), true)) done,
                 bool_or(m.published and m.finished) pub
            from public.matches m where not m.cancelled group by 1) y
         where y.done and y.pub and (y.mo + interval '1 month')::date <= (now() at time zone 'Europe/Madrid')::date) x;

-- Interna. Idempotente por mes (índice único). Solo la noticia 'mensual' aún sin ejemplar.
create function public.press_month_extra() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  r record;
  v_id uuid;
  v_season smallint;
  v_last date;
begin
  for r in
    select a.month, n.id news_id
      from public.month_award_results a
      join public.news n on n.event_key = 'mensual:' || to_char(a.month, 'YYYY-MM') and n.status = 'published'
     where not exists (select 1 from public.press_issue_items it where it.news_id = n.id)
       and not exists (select 1 from public.press_issues i where i.month = a.month)
     order by a.month
  loop
    v_season := (select s.id from public.season_of(r.month) s);
    v_last := (r.month + interval '1 month')::date - 1;
    v_id := null;
    insert into public.press_issues (issue_type, month, season_id, week_start, serial, state, published_at)
    values ('extra', r.month, v_season, v_last - (extract(isodow from v_last)::int - 1),
            coalesce((select max(i.serial) from public.press_issues i
                       where i.issue_type = 'extra' and i.season_id is not distinct from v_season), 0) + 1,
            'published', now())
    on conflict do nothing returning id into v_id;
    if v_id is not null then
      insert into public.press_issue_items (issue_id, news_id, ord) values (v_id, r.news_id, 1);
    end if;
  end loop;
end $$;
revoke all on function public.press_month_extra() from public, anon, authenticated;

create or replace function public.press_weekly() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_ws date; v_today date := (now() at time zone 'Europe/Madrid')::date; v_i int := 0;
        v_complete boolean := (select s.complete_run = now() from public.press_state s);
begin
  if not pg_try_advisory_xact_lock(hashtext('press_weekly')) then return; end if;
  if not public.is_admin() then
    update public.press_state set weekly_run = now() where id and (v_complete or weekly_run < now() - interval '60 seconds');
    if not found then return; end if;
  else
    update public.press_state set weekly_run = now() where id;
  end if;

  -- 0140: el especial mensual va ANTES que los semanales para que su noticia no entre en un ordinario.
  begin
    perform public.press_month_extra();
  exception when others or query_canceled then
    raise warning 'press_weekly: especial % %', sqlstate, sqlerrm;
  end;

  begin
    while v_complete loop -- sin generación completa en esta transacción no se decide nada
      v_ws := public.press_next_week();
      -- El número de la semana sale el lunes siguiente: un cierre en domingo no publica antes.
      exit when v_ws is null or v_ws + 7 > v_today or v_i >= 60;
      exit when public.press_week_decide(v_ws, true) is null;
      v_i := v_i + 1;
    end loop;
  exception when others or query_canceled then
    raise warning 'press_weekly: semanas % %', sqlstate, sqlerrm;
  end;

  begin
    insert into public.press_coach_questions (match_id, player_id, slot, tone, deadline)
    select m.id, m.coach_player_id, s.slot,
           case when m.goals_for > m.goals_against then 'win' when m.goals_for = m.goals_against then 'draw' else 'loss' end,
           m.voting_closes_at + interval '3 days'
      from public.news n
      join public.matches m on m.id = n.match_id
      join public.players p on p.id = m.coach_player_id and p.active and p.user_id is not null
      cross join generate_series(1, 3) s(slot)
     where n.kind = 'portada' and n.status = 'published' and now() < m.voting_closes_at + interval '3 days'
       and m.goals_for is not null and m.goals_against is not null
    on conflict (match_id, slot) do nothing;
  exception when others or query_canceled then
    raise warning 'press_weekly: dt % %', sqlstate, sqlerrm;
  end;

  begin
    update public.press_coach_questions set status = 'expired' where status = 'pending' and now() >= deadline;
  exception when others or query_canceled then
    raise warning 'press_weekly: caducar % %', sqlstate, sqlerrm;
  end;
end $$;
revoke execute on function public.press_weekly() from public, anon, authenticated;

-- 3. Aviso mes_cerrado.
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
    else true
  end
$$;

create or replace function public.notif_derive_extra() returns int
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
   where i.state = 'published' and not i.backfill and i.month is null and i.published_at > now() - interval '4 days'
     and p.active and p.user_id is not null and p.profile_completed
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- 0140: cierre de mes, un aviso por persona y mes (el especial es único por mes). Las omitidas no avisan.
  insert into public.notifications (player_id, kind, ref_id, params, read_at)
  select p.id, 'mes_cerrado', i.id, jsonb_build_object('month', to_char(i.month, 'YYYY-MM')), v_read
    from public.press_issues i cross join public.players p
   where i.month is not null and i.state = 'published' and i.published_at > now() - interval '4 days'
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
revoke all on function public.notif_params(), public.notif_valid(text, uuid, uuid, uuid), public.notif_derive_extra()
  from public, anon, authenticated;

-- 4. Los dos principales de cada mes congelado (lo ya público en month_awards).
create function public.month_winners() returns table (month date, awards jsonb)
language sql stable security definer set search_path = '' as $$
  select r.month, coalesce((select jsonb_agg(a) from jsonb_array_elements(r.awards) a
                             where a->>'key' in ('mejor_puntuacion', 'paquete')), '[]'::jsonb)
    from public.month_award_results r
   where public.is_member()
   order by r.month desc
$$;
revoke all on function public.month_winners() from public, anon, authenticated;
grant execute on function public.month_winners() to authenticated;
