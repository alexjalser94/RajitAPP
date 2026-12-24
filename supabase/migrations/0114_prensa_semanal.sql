-- 0114: El Rajitas semanal (Sala de prensa v2, fase 1a). SIN excepción nueva de anonimato.
-- * press_issues / press_issue_items: capa de ejemplar encima de `news` (que sigue generando press_generate, 0111,
--   sin cambios, solo desde datos con results_visible). Una noticia va como máximo en un ejemplar (news_id único).
-- * press_weekly (interna, try-lock + TTL 60 s): publica cada lunes (Europe/Madrid) la semana anterior si no queda
--   ningún partido publicado, no cancelado y con votación abierta/sin terminar y la generación de noticias de esa
--   misma lectura terminó completa (press_generate_full). Un partido cerrado con < k votantes NO
--   bloquea (solo no aporta noticias). No salta semanas pendientes (conserva orden y numeración). Semana sin noticias
--   = 'omitted' sin número. Máx. 10 noticias por número, 2 apariciones por persona (portada no cuenta), portada = ord 1.
-- * Rueda de prensa del DT: press_coach_questions (declaración propia con autor, como press_interviews; no es voto).
-- * Entrevistas: se pueden re-responder o declinar hasta el plazo (antes, no editables).
-- * Backfill: las noticias existentes se reparten en ejemplares «Archivo» (backfill, sin número, sin avisos).
-- * La previa (bola de cristal) NO es una noticia: se calcula al leer con campos de calendario públicos.
-- NO hace: notificaciones (fase 1c), reglas nuevas (fase 2), trofeos (fase 3). No toca press_generate ni 0113.

create table public.press_issues (
  id uuid primary key default gen_random_uuid(),
  issue_type text not null check (issue_type in ('ordinaria', 'extra')),
  season_id smallint references public.seasons(id),
  week_start date,                                           -- lunes de la semana editorial; null en extra
  serial int,                                                -- null = omitida o archivo (backfill)
  state text not null check (state in ('published', 'omitted', 'hidden')),
  partial boolean not null default false,                    -- publicada por el admin con partidos sin cerrar
  backfill boolean not null default false,                   -- histórico creado por 0114 (sin número ni aviso)
  published_at timestamptz,
  check (issue_type = 'extra' or week_start is not null),
  check (case when state = 'omitted' then serial is null else serial is not null or backfill end)
);
create unique index press_issues_week on public.press_issues (week_start) where issue_type = 'ordinaria';
create unique index press_issues_serial on public.press_issues (issue_type, coalesce(season_id, 0), serial)
  where serial is not null;
alter table public.press_issues enable row level security;
revoke all on public.press_issues from public, anon, authenticated;

create table public.press_issue_items (
  issue_id uuid not null references public.press_issues(id) on delete cascade,
  news_id uuid not null unique references public.news(id) on delete cascade,
  ord smallint,                                              -- 1 = portada; null = descartado (solo admin)
  reason text check (reason in ('cap_persona', 'max_10')),
  primary key (issue_id, news_id)
);
create unique index press_issue_items_ord on public.press_issue_items (issue_id, ord) where ord is not null;
alter table public.press_issue_items enable row level security;
revoke all on public.press_issue_items from public, anon, authenticated;

create table public.press_coach_questions (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  slot smallint not null check (slot between 1 and 3),
  tone text not null check (tone in ('win', 'draw', 'loss')),
  answer text check (char_length(answer) <= 300),
  status text not null default 'pending' check (status in ('pending', 'answered', 'declined', 'expired')),
  hidden boolean not null default false,
  deadline timestamptz not null,
  unique (match_id, slot)
);
alter table public.press_coach_questions enable row level security;
revoke all on public.press_coach_questions from public, anon, authenticated;

alter table public.press_state add column weekly_run timestamptz not null default '-infinity';
-- now() de la transacción de la última generación COMPLETA (ver press_generate_full).
alter table public.press_state add column complete_run timestamptz not null default '-infinity';

-- ===== Internas (sin grant) =====

create function public.press_week_of(p_news uuid) returns date
language sql stable security definer set search_path = '' as $$
  select d - (extract(isodow from d)::int - 1)
    from (select coalesce(m.played_on, (n.created_at at time zone 'Europe/Madrid')::date) d
            from public.news n left join public.matches m on m.id = n.match_id where n.id = p_news) x
$$;
revoke execute on function public.press_week_of(uuid) from public, anon, authenticated;

create function public.press_priority(p_kind text, p_params jsonb) returns int
language sql immutable security definer set search_path = '' as $$
  select case p_kind
    when 'record' then 100 when 'gala' then 100
    when 'portada' then case when abs(coalesce((p_params->>'gf')::int, 0) - coalesce((p_params->>'ga')::int, 0)) >= 5 then 95 else 75 end
    when 'mensual' then 85 when 'mision' then 75 when 'forma' then 72 when 'objetivo' then 68
    when 'museo' then 65 when 'contrato' then 63
    when 'mercado' then case when greatest(abs(coalesce((p_params#>>'{up,delta}')::numeric, 0)),
                                           abs(coalesce((p_params#>>'{down,delta}')::numeric, 0))) >= 15 then 78 else 62 end
    when 'humo' then 60 when 'reto' then 58 else 50 end
$$;
revoke execute on function public.press_priority(text, jsonb) from public, anon, authenticated;

create function public.press_magnitude(p_kind text, p_params jsonb) returns numeric
language sql immutable security definer set search_path = '' as $$
  select case p_kind
    when 'portada' then abs(coalesce((p_params->>'gf')::numeric, 0) - coalesce((p_params->>'ga')::numeric, 0))
    when 'mercado' then greatest(abs(coalesce((p_params#>>'{up,delta}')::numeric, 0)),
                                 abs(coalesce((p_params#>>'{down,delta}')::numeric, 0)))
    else 0 end
$$;
revoke execute on function public.press_magnitude(text, jsonb) from public, anon, authenticated;

-- Semana con partidos sin cerrar. No usa results_visible: un partido cerrado sin k votantes no bloquea.
create function public.press_week_pending(p_ws date) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.matches m
                  where m.played_on >= p_ws and m.played_on < p_ws + 7 and m.published and not m.cancelled
                    and (not m.finished or now() < m.voting_closes_at))
$$;
revoke execute on function public.press_week_pending(date) from public, anon, authenticated;

-- Temporada del domingo de la semana (ventanas de 0098: hi exclusivo).
create function public.press_week_season(p_ws date) returns smallint
language sql stable security definer set search_path = '' as $$
  select s.id from public.season_of(p_ws + 6) s
$$;
revoke execute on function public.press_week_season(date) from public, anon, authenticated;

-- Siguiente semana a decidir: la posterior al último ordinario o, sin ninguno, la de la noticia libre más antigua.
create function public.press_next_week() returns date
language sql stable security definer set search_path = '' as $$
  select coalesce((select max(i.week_start) + 7 from public.press_issues i where i.issue_type = 'ordinaria'),
                  (select min(public.press_week_of(n.id)) from public.news n
                    where n.status = 'published'
                      and not exists (select 1 from public.press_issue_items it where it.news_id = n.id)))
$$;
revoke execute on function public.press_next_week() from public, anon, authenticated;

-- Pool libre hasta la semana p_ws (las tardías de semanas cerradas entran aquí). Devuelve el nº de seleccionadas.
create function public.press_issue_build(p_issue uuid, p_ws date) returns int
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
    elsif r.kind <> 'portada' and exists (select 1 from unnest(r.player_ids) p
                                           where (select count(*) from unnest(v_seen) s where s = p) >= 2) then
      v_reason := 'cap_persona';
    end if;
    if v_reason is null then
      v_n := v_n + 1;
      if r.kind <> 'portada' then v_seen := v_seen || r.player_ids; end if;
    end if;
    insert into public.press_issue_items (issue_id, news_id, ord, reason)
    values (p_issue, r.id, case when v_reason is null then v_n end, v_reason);
  end loop;
  return v_n;
end $$;
revoke execute on function public.press_issue_build(uuid, date) from public, anon, authenticated;

-- Decide la semana: id del ordinario (existente o nuevo) o null si sigue pendiente. p_force: 'publish' | 'omit'.
-- p_notify: reservado para la fase 1c (avisos); hoy no envía nada.
create function public.press_week_decide(p_ws date, p_notify boolean, p_force text default null) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare v_id uuid; v_season smallint := public.press_week_season(p_ws); v_pool boolean;
begin
  select id into v_id from public.press_issues where issue_type = 'ordinaria' and week_start = p_ws;
  if found then return v_id; end if;
  if p_force is null and public.press_week_pending(p_ws) then return null; end if;
  v_pool := exists (select 1 from public.news n
                     where n.status = 'published' and public.press_week_of(n.id) <= p_ws
                       and not exists (select 1 from public.press_issue_items it where it.news_id = n.id));
  if p_force = 'omit' or not v_pool then
    insert into public.press_issues (issue_type, season_id, week_start, state)
    values ('ordinaria', v_season, p_ws, 'omitted')
    on conflict do nothing returning id into v_id;
  else
    insert into public.press_issues (issue_type, season_id, week_start, serial, state, partial, published_at)
    values ('ordinaria', v_season, p_ws,
            coalesce((select max(serial) from public.press_issues
                       where issue_type = 'ordinaria' and season_id is not distinct from v_season), 0) + 1,
            'published', p_force is not distinct from 'publish', now())
    on conflict do nothing returning id into v_id;
    if v_id is not null then perform public.press_issue_build(v_id, p_ws); end if;
  end if;
  -- Carrera perdida contra otra sesión: devuelve lo que ya existe.
  if v_id is null then
    select id into v_id from public.press_issues where issue_type = 'ordinaria' and week_start = p_ws;
  end if;
  return v_id;
end $$;
revoke execute on function public.press_week_decide(date, boolean, text) from public, anon, authenticated;

-- Genera y, si hay una semana lista para decidir, comprueba que la generación es COMPLETA. press_generate no lo indica:
-- fija last_run antes de empezar, puede volver por TTL o lock y convierte los errores de cada sección en WARNING. Señal:
--   1) sus pasos previos (idempotentes) se ejecutan antes aquí SIN tragar errores: si pasan, sus datos ya están fijados;
--   2) tras press_generate existe pg_temp.press_gen: la crea la subtransacción de noticias, así que si esta no se
--      ejecutó (TTL/lock) o falló, la tabla no existe (se borra antes la de una llamada previa).
-- Con 1 y 2, complete_run = now(), que identifica ESTA transacción: press_weekly solo decide semanas con esa igualdad,
-- luego la generación es siempre posterior al cierre del último partido. Si no, la semana sigue pendiente y se reintenta
-- en la siguiente lectura (tras el TTL de 3 min de press_generate); el admin puede usar press_week_resolve.
-- Si una migración añade un paso previo a press_generate, añadirlo también aquí.
create function public.press_generate_full() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_ws date := public.press_next_week(); v_ok boolean := false;
begin
  -- Sin semana lista no hace falta comprobar nada (v_ws null: aún no hay noticias; esta generación puede crearlas).
  if coalesce(v_ws + 7 <= (now() at time zone 'Europe/Madrid')::date and not public.press_week_pending(v_ws), true)
     and (public.is_admin() or (select s.last_run from public.press_state s) <= now() - interval '3 minutes')
     and pg_try_advisory_xact_lock(hashtext('press_generate')) then -- reentrante: press_generate lo vuelve a tomar
    begin
      perform public.mission_materialize(null);
      perform public.mission_settle(null);
      perform public.goal_materialize(cs.id) from public.current_season() cs;
      perform public.goal_settle(c.season_id) from public.museum_certifications c
       where not exists (select 1 from public.season_goal_settlements x where x.season_id = c.season_id)
         and exists (select 1 from public.season_goals g where g.season_id = c.season_id)
         and exists (select 1 from public.goal_scope(c.season_id));
      perform public.phase_c_freeze();
      perform public.contract_sync();
      perform public.press_records_forma();
      v_ok := true;
    exception when others or query_canceled then
      raise warning 'press_generate_full: % %', sqlstate, sqlerrm;
    end;
    if to_regclass('pg_temp.press_gen') is not null then drop table pg_temp.press_gen; end if;
  end if;
  perform public.press_generate();
  if v_ok and to_regclass('pg_temp.press_gen') is not null then
    update public.press_state set complete_run = now() where id;
  end if;
end $$;
revoke execute on function public.press_generate_full() from public, anon, authenticated;

create function public.press_weekly() returns void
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

-- ===== Redefinidas (misma firma) =====

-- Entrevistas: re-responder o declinar mientras dure el plazo.
create or replace function public.press_interview_lock(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v record;
begin
  if public.me() is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  select * into v from public.press_interviews where id = p_id and player_id = public.me() for update;
  if not found then raise exception 'Entrevista no disponible.'; end if;
  if v.status not in ('pending', 'answered', 'declined') then raise exception 'La entrevista ya no admite cambios.'; end if;
  if now() >= v.deadline then raise exception 'La entrevista ha caducado.'; end if;
end $$;
revoke execute on function public.press_interview_lock(uuid) from public, anon, authenticated;

-- press_item: añade 'coach' (portada) e 'issue' (ejemplar). Solo añade claves.
create or replace function public.press_item(p_id uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', n.id, 'event_key', n.event_key, 'kind', n.kind, 'match_id', n.match_id, 'params', n.params,
    'revision', n.revision, 'status', n.status, 'played_on', m.played_on, 'jornada', m.jornada,
    'players', (select coalesce(jsonb_object_agg(p.id, p.display_name), '{}') from public.players p where p.id = any(n.player_ids)),
    'reactions', jsonb_build_object(
      'counts', (select coalesce(jsonb_object_agg(x.emoji, x.c), '{}')
                   from (select r.emoji, count(*) c from public.news_reactions r where r.news_id = n.id group by r.emoji) x),
      'mine', (select r.emoji from public.news_reactions r where r.news_id = n.id and r.player_id = public.me())),
    'interviews', case when n.kind = 'portada' then
      (select coalesce(jsonb_agg(jsonb_build_object('player_id', i.player_id, 'name', p.display_name,
                                                    'question_key', i.question_key, 'status', i.status,
                                                    'answer', case when i.status = 'answered' and not i.hidden then i.answer end)
                                 order by i.question_key), '[]')
         from public.press_interviews i join public.players p on p.id = i.player_id
        where i.match_id = n.match_id) end,
    'coach', case when n.kind = 'portada' then
      (select coalesce(jsonb_agg(jsonb_build_object('slot', c.slot, 'tone', c.tone, 'name', p.display_name,
                                                    'status', case when c.status = 'pending' and now() >= c.deadline then 'expired' else c.status end,
                                                    'answer', case when c.status = 'answered' and not c.hidden then c.answer end)
                                 order by c.slot), '[]')
         from public.press_coach_questions c join public.players p on p.id = c.player_id
        where c.match_id = n.match_id) end,
    'issue', (select jsonb_build_object('id', i.id, 'serial', i.serial, 'issue_type', i.issue_type, 'backfill', i.backfill)
                from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
               where it.news_id = n.id and it.ord is not null
                 and (i.state = 'published' or (i.state = 'hidden' and public.is_admin()))))
    from public.news n left join public.matches m on m.id = n.match_id
   where n.id = p_id
$$;
revoke execute on function public.press_item(uuid) from public, anon, authenticated;

-- ===== RPC =====

-- Interna: un ejemplar como jsonb (sin comprobar permisos).
create function public.press_issue_json(p_id uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', i.id, 'issue_type', i.issue_type, 'serial', i.serial, 'state', i.state,
    'season_label', (select s.label from public.seasons s where s.id = i.season_id),
    'week_start', i.week_start, 'nominal_monday', i.week_start + 7, 'published_at', i.published_at,
    'partial', i.partial, 'backfill', i.backfill,
    'items', (select coalesce(jsonb_agg(public.press_item(it.news_id) order by it.ord), '[]')
                from public.press_issue_items it join public.news n on n.id = it.news_id
               where it.issue_id = i.id and it.ord is not null and n.status = 'published'))
    from public.press_issues i where i.id = p_id
$$;
revoke execute on function public.press_issue_json(uuid) from public, anon, authenticated;

create function public.press_issue(p_id uuid default null) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare v_id uuid := p_id; v_last uuid; v_next date; v jsonb;
begin
  if public.me() is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  perform public.press_generate_full();
  perform public.press_weekly();
  select id into v_last from public.press_issues
   where issue_type = 'ordinaria' and state = 'published' order by week_start desc limit 1;
  v_id := coalesce(v_id, v_last);
  if v_id is null or not exists (select 1 from public.press_issues i where i.id = v_id
                                   and (i.state = 'published' or (i.state = 'hidden' and public.is_admin()))) then
    return null;
  end if;
  v_next := public.press_next_week();
  v := public.press_issue_json(v_id) || jsonb_build_object(
    -- Terminada y sin decidir: por votación abierta o por generación aún incompleta.
    'pending', v_next is not null and v_next + 7 <= (now() at time zone 'Europe/Madrid')::date,
    -- Previa: solo calendario público del siguiente partido (sin porra, Fantasy ni retos).
    'preview', case when v_id = v_last then
      (select jsonb_build_object('match_id', m.id, 'opponent', m.opponent, 'played_on', m.played_on,
                                 'kickoff', m.kickoff, 'venue', m.venue)
         from public.matches m
        where m.published and not m.cancelled and not m.finished and m.played_on >= current_date
        order by m.played_on, m.kickoff limit 1) end);
  return v;
end $$;
revoke all on function public.press_issue(uuid) from public, anon, authenticated;
grant execute on function public.press_issue(uuid) to authenticated;

-- Hemeroteca (solo lee lo publicado).
create function public.press_issues(p_season smallint default null, p_type text default null, p_player uuid default null,
                                    p_match uuid default null, p_limit int default 20, p_offset int default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.me() is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  return (select coalesce(jsonb_agg(x.j order by x.season_id desc nulls last, x.week_start desc nulls last, x.published_at desc), '[]')
            from (select i.season_id, i.week_start, i.published_at,
                         jsonb_build_object('id', i.id, 'issue_type', i.issue_type, 'serial', i.serial,
                                            'season_label', (select s.label from public.seasons s where s.id = i.season_id),
                                            'week_start', i.week_start, 'nominal_monday', i.week_start + 7,
                                            'published_at', i.published_at, 'partial', i.partial, 'backfill', i.backfill,
                                            'cover', (select public.press_item(it.news_id)
                                                        from public.press_issue_items it join public.news n on n.id = it.news_id
                                                       where it.issue_id = i.id and it.ord is not null and n.status = 'published'
                                                       order by it.ord limit 1)) j
                    from public.press_issues i
                   where i.state = 'published'
                     and (p_season is null or i.season_id = p_season)
                     and (p_type is null or i.issue_type = p_type)
                     and (p_player is null or exists (select 1 from public.press_issue_items it join public.news n on n.id = it.news_id
                                                       where it.issue_id = i.id and it.ord is not null and n.status = 'published'
                                                         and p_player = any(n.player_ids)))
                     and (p_match is null or exists (select 1 from public.press_issue_items it join public.news n on n.id = it.news_id
                                                      where it.issue_id = i.id and it.ord is not null and n.status = 'published'
                                                        and n.match_id = p_match))
                   order by i.season_id desc nulls last, i.week_start desc nulls last, i.published_at desc
                   limit least(greatest(coalesce(p_limit, 20), 1), 50) offset greatest(coalesce(p_offset, 0), 0)) x);
end $$;
revoke all on function public.press_issues(smallint, text, uuid, uuid, int, int) from public, anon, authenticated;
grant execute on function public.press_issues(smallint, text, uuid, uuid, int, int) to authenticated;

create function public.my_coach_questions()
returns table (id uuid, match_id uuid, opponent text, played_on date, slot smallint, tone text, status text,
               answer text, deadline timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  return query
  select c.id, c.match_id, m.opponent, m.played_on, c.slot, c.tone,
         case when c.status = 'pending' and now() >= c.deadline then 'expired' else c.status end, c.answer, c.deadline
    from public.press_coach_questions c join public.matches m on m.id = c.match_id
   where c.player_id = v_me
   order by m.played_on desc, c.slot;
end $$;
revoke all on function public.my_coach_questions() from public, anon, authenticated;
grant execute on function public.my_coach_questions() to authenticated;

create function public.press_coach_lock(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v record;
begin
  if public.me() is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  select * into v from public.press_coach_questions where id = p_id and player_id = public.me() for update;
  if not found then raise exception 'Pregunta no disponible.'; end if;
  if v.status not in ('pending', 'answered', 'declined') then raise exception 'La pregunta ya no admite cambios.'; end if;
  if now() >= v.deadline then raise exception 'La pregunta ha caducado.'; end if;
end $$;
revoke execute on function public.press_coach_lock(uuid) from public, anon, authenticated;

create function public.answer_coach_question(p_id uuid, p_answer text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_a text := btrim(coalesce(p_answer, ''));
begin
  if char_length(v_a) = 0 or char_length(v_a) > 300 then
    raise exception 'La respuesta debe tener entre 1 y 300 caracteres.';
  end if;
  perform public.press_coach_lock(p_id);
  update public.press_coach_questions set answer = v_a, status = 'answered' where id = p_id;
end $$;
revoke all on function public.answer_coach_question(uuid, text) from public, anon, authenticated;
grant execute on function public.answer_coach_question(uuid, text) to authenticated;

create function public.decline_coach_question(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.press_coach_lock(p_id);
  update public.press_coach_questions set status = 'declined', answer = null where id = p_id;
end $$;
revoke all on function public.decline_coach_question(uuid) from public, anon, authenticated;
grant execute on function public.decline_coach_question(uuid) to authenticated;

-- ===== Admin =====

create function public.press_issues_admin() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare v_next date;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_next := public.press_next_week();
  return jsonb_build_object(
    'issues', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', i.id, 'issue_type', i.issue_type, 'serial', i.serial, 'state', i.state, 'week_start', i.week_start,
                 'season_label', (select s.label from public.seasons s where s.id = i.season_id),
                 'partial', i.partial, 'backfill', i.backfill, 'published_at', i.published_at,
                 'items', (select coalesce(jsonb_agg(jsonb_build_object('news_id', n.id, 'kind', n.kind, 'event_key', n.event_key,
                                                                        'status', n.status, 'ord', it.ord, 'reason', it.reason,
                                                                        'params', n.params)
                                                     order by it.ord nulls last, n.event_key), '[]')
                             from public.press_issue_items it join public.news n on n.id = it.news_id
                            where it.issue_id = i.id))
               order by i.week_start desc nulls last, i.published_at desc), '[]')
                 from public.press_issues i),
    'pending', case when v_next is not null and v_next + 7 <= (now() at time zone 'Europe/Madrid')::date then
      jsonb_build_object('week_start', v_next, 'nominal_monday', v_next + 7,
                         'open_matches', (select count(*) from public.matches m
                                           where m.played_on >= v_next and m.played_on < v_next + 7 and m.published
                                             and not m.cancelled and (not m.finished or now() < m.voting_closes_at))) end,
    'coach', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', p.display_name, 'opponent', m.opponent,
                                                           'slot', c.slot, 'status', c.status, 'answer', c.answer,
                                                           'hidden', c.hidden) order by m.played_on desc, c.slot), '[]')
                from public.press_coach_questions c join public.players p on p.id = c.player_id
                join public.matches m on m.id = c.match_id where c.status = 'answered'));
end $$;
revoke all on function public.press_issues_admin() from public, anon, authenticated;
grant execute on function public.press_issues_admin() to authenticated;

create function public.press_week_resolve(p_ws date, p_action text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare v_next date;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_action is null or p_action not in ('publish', 'omit') then raise exception 'Acción no válida.'; end if;
  if not pg_try_advisory_xact_lock(hashtext('press_weekly')) then raise exception 'La redacción está ocupada, reinténtalo.'; end if;
  v_next := public.press_next_week();
  if v_next is null or p_ws is distinct from v_next then raise exception 'Resuelve primero la semana anterior.'; end if;
  if p_ws + 7 > (now() at time zone 'Europe/Madrid')::date then raise exception 'La semana aún no ha terminado.'; end if;
  return public.press_week_decide(p_ws, true, p_action);
end $$;
revoke all on function public.press_week_resolve(date, text) from public, anon, authenticated;
grant execute on function public.press_week_resolve(date, text) to authenticated;

create function public.set_press_issue_state(p_id uuid, p_state text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_state is null or p_state not in ('published', 'hidden') then raise exception 'Estado no válido.'; end if;
  update public.press_issues set state = p_state where id = p_id and state <> 'omitted';
  if not found then raise exception 'Ejemplar no disponible.'; end if;
end $$;
revoke all on function public.set_press_issue_state(uuid, text) from public, anon, authenticated;
grant execute on function public.set_press_issue_state(uuid, text) to authenticated;

create function public.set_press_issue_cover(p_issue uuid, p_news uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_ord smallint;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform 1 from public.press_issues where id = p_issue for update;
  select ord into v_ord from public.press_issue_items where issue_id = p_issue and news_id = p_news and ord is not null;
  if not found then raise exception 'Noticia no disponible.'; end if;
  if v_ord = 1 then return; end if;
  -- Intercambio en tres pasos por el índice único (issue_id, ord).
  update public.press_issue_items set ord = 0 where issue_id = p_issue and news_id = p_news;
  update public.press_issue_items set ord = v_ord where issue_id = p_issue and ord = 1;
  update public.press_issue_items set ord = 1 where issue_id = p_issue and news_id = p_news;
end $$;
revoke all on function public.set_press_issue_cover(uuid, uuid) from public, anon, authenticated;
grant execute on function public.set_press_issue_cover(uuid, uuid) to authenticated;

create function public.set_coach_question_hidden(p_id uuid, p_hidden boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  update public.press_coach_questions set hidden = coalesce(p_hidden, false) where id = p_id;
  if not found then raise exception 'Pregunta no disponible.'; end if;
end $$;
revoke all on function public.set_coach_question_hidden(uuid, boolean) from public, anon, authenticated;
grant execute on function public.set_coach_question_hidden(uuid, boolean) to authenticated;

-- ===== Backfill: histórico «Archivo» (sin número, sin avisos) =====
do $$
declare v_ws date; v_id uuid; v_today date := (now() at time zone 'Europe/Madrid')::date;
begin
  loop
    v_ws := public.press_next_week();
    exit when v_ws is null or v_ws + 7 > v_today;
    -- Cerrada después de la última generación: sus noticias pueden faltar; la decide press_weekly.
    exit when exists (select 1 from public.matches m, public.press_state s
                       where m.played_on >= v_ws and m.played_on < v_ws + 7 and m.published and not m.cancelled
                         and m.voting_closes_at > s.last_run);
    v_id := public.press_week_decide(v_ws, false);
    exit when v_id is null;
    update public.press_issues set backfill = true, serial = null,
           published_at = case when state = 'published' then (v_ws + 7)::timestamptz end
     where id = v_id;
  end loop;
end $$;
