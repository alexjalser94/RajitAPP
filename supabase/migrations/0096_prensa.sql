-- 0096: Sala de prensa «El Rajitas».
-- * news: noticias DERIVADAS de datos ya visibles (votación cerrada, results_visible). Se generan de forma perezosa
--   al leer (press_feed/press_news -> press_generate, interna) con upsert por event_key; si cambian los parámetros
--   sube revision (rectificación) y se conservan las reacciones. Nunca p_live, instantáneas, comentarios,
--   retos pendientes ni misiones sin desclasificar. Los textos salen de plantillas en lib/press.ts (sin IA).
-- * press_interviews (zona mixta): una pregunta a MVP, Dandy y ÑVP de cada partido visible (deduplicada por persona);
--   plazo = cierre de votación + 3 días; respuesta <= 300, no editable; caducan al leer. La respuesta es una
--   declaración propia con nombre (no es un voto).
-- * news_reactions guarda quién REACCIONA (excepción del dueño, como 0083): sin fecha, sin permisos; solo se
--   devuelven recuentos por emoji y la reacción propia. Los 6 emojis viven en CINCO sitios (ver AGENTS.md, 0083).
-- * press_generate: try-lock (si otra sesión genera, se sirve lo ya generado) y TTL de 3 min en press_state (salvo
--   admin). Materializa también las misiones pendientes (mission_materialize, 0095). Las lecturas nunca esperan.
-- * news.admin_locked: el estado que fija el admin (published/hidden/draft) no lo cambia la generación.

create table public.news (
  id uuid primary key default gen_random_uuid(),
  event_key text not null unique,
  kind text not null check (kind in ('portada', 'mercado', 'reto', 'mision')),
  match_id uuid references public.matches(id) on delete cascade,
  player_ids uuid[] not null default '{}',
  params jsonb not null default '{}',
  status text not null default 'published' check (status in ('draft', 'published', 'hidden', 'void')),
  admin_locked boolean not null default false,
  revision int not null default 1,
  created_at timestamptz not null default now()
);
create index news_match_idx on public.news (match_id);
alter table public.news enable row level security;
revoke all on public.news from public, anon, authenticated;

create table public.press_interviews (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  question_key text not null check (question_key in ('mvp', 'dandy', 'vaya_dia')),
  answer text check (char_length(answer) <= 300),
  status text not null default 'pending' check (status in ('pending', 'answered', 'declined', 'expired')),
  hidden boolean not null default false,
  deadline timestamptz not null,
  unique (match_id, player_id)
);
alter table public.press_interviews enable row level security;
revoke all on public.press_interviews from public, anon, authenticated;

create table public.news_reactions (
  news_id uuid not null references public.news(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  emoji text not null check (emoji in ('like', 'haha', 'fire', 'wow', 'clap', 'skull')),
  primary key (news_id, player_id)
);
alter table public.news_reactions enable row level security;
revoke all on public.news_reactions from public, anon, authenticated;

-- Una fila: última generación (TTL). RLS sin políticas ni grants.
create table public.press_state (
  id boolean primary key default true check (id),
  last_run timestamptz not null default '-infinity'
);
insert into public.press_state default values;
alter table public.press_state enable row level security;
revoke all on public.press_state from public, anon, authenticated;

-- Interna (sin grant). Genera/rectifica noticias y entrevistas desde datos visibles. Llamar solo como miembro
-- (results_visible exige is_member()).
-- ponytail: recalcula todo como mucho cada 3 min (TTL global); incremental si la temporada crece mucho.
create function public.press_generate() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_member() then return; end if;
  -- Una generación a la vez; quien no obtiene el lock lee lo ya generado sin esperar.
  if not pg_try_advisory_xact_lock(hashtext('press_generate')) then return; end if;
  if not public.is_admin() and (select s.last_run from public.press_state s) > now() - interval '3 minutes' then return; end if;
  update public.press_state set last_run = now() where id; -- WHERE obligatorio (pg_safeupdate)
  -- Misiones pendientes de partidos visibles: la recompensa entra en el mercado sin depender de visitas.
  perform public.mission_materialize(null);
  perform public.mission_settle(null);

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
        from public.market_ledger(null) l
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
   where n.status in ('published', 'draft') and not n.admin_locked and not exists (select 1 from pg_temp.press_gen g where g.event_key = n.event_key);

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
end $$;
revoke execute on function public.press_generate() from public, anon, authenticated;

-- Interna (sin grant): una noticia como jsonb (nombres actuales, reacciones y, en portada, la zona mixta).
create function public.press_item(p_id uuid) returns jsonb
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
        where i.match_id = n.match_id) end)
    from public.news n left join public.matches m on m.id = n.match_id
   where n.id = p_id
$$;
revoke execute on function public.press_item(uuid) from public, anon, authenticated;

create function public.press_feed(p_limit int default 20, p_offset int default 0) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  if public.me() is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  perform public.press_generate();
  return (select coalesce(jsonb_agg(public.press_item(x.id) order by x.ord), '[]')
            from (select n.id, row_number() over (order by m.played_on desc nulls last, m.id,
                                                   array_position(array['portada', 'mercado', 'reto', 'mision'], n.kind), n.id) ord
                    from public.news n left join public.matches m on m.id = n.match_id
                   where n.status = 'published'
                   order by ord
                   limit least(greatest(coalesce(p_limit, 20), 1), 100) offset greatest(coalesce(p_offset, 0), 0)) x);
end $$;
revoke all on function public.press_feed(int, int) from public, anon, authenticated;
grant execute on function public.press_feed(int, int) to authenticated;

create function public.press_news(p_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  if public.me() is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  perform public.press_generate();
  if not exists (select 1 from public.news n where n.id = p_id and (n.status = 'published' or public.is_admin())) then
    return null;
  end if;
  return public.press_item(p_id);
end $$;
revoke all on function public.press_news(uuid) from public, anon, authenticated;
grant execute on function public.press_news(uuid) to authenticated;

create function public.set_news_reaction(p_news uuid, p_emoji text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  if p_emoji is not null and p_emoji not in ('like', 'haha', 'fire', 'wow', 'clap', 'skull') then
    raise exception 'Reacción no válida.';
  end if;
  if not exists (select 1 from public.news n where n.id = p_news and n.status = 'published') then
    raise exception 'Noticia no disponible.';
  end if;
  if p_emoji is null then
    delete from public.news_reactions where news_id = p_news and player_id = v_me;
  else
    insert into public.news_reactions (news_id, player_id, emoji) values (p_news, v_me, p_emoji)
    on conflict (news_id, player_id) do update set emoji = excluded.emoji;
  end if;
exception when foreign_key_violation then
  raise exception 'Noticia no disponible.';
end $$;
revoke all on function public.set_news_reaction(uuid, text) from public, anon, authenticated;
grant execute on function public.set_news_reaction(uuid, text) to authenticated;

-- Entrevistas propias (todas; la UI muestra las pendientes). Solo lee lo generado (la home ya llama a press_feed).
create function public.my_press_interviews()
returns table (id uuid, match_id uuid, opponent text, played_on date, question_key text, status text,
               answer text, deadline timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  return query
  select i.id, i.match_id, m.opponent, m.played_on, i.question_key,
         case when i.status = 'pending' and now() >= i.deadline then 'expired' else i.status end, i.answer, i.deadline
    from public.press_interviews i join public.matches m on m.id = i.match_id
   where i.player_id = v_me
   order by m.played_on desc, i.id;
end $$;
revoke all on function public.my_press_interviews() from public, anon, authenticated;
grant execute on function public.my_press_interviews() to authenticated;

-- Interna: valida que la entrevista sea mía, esté pendiente y en plazo (bloquea la fila).
create function public.press_interview_lock(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v record;
begin
  if public.me() is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  select * into v from public.press_interviews where id = p_id and player_id = public.me() for update;
  if not found then raise exception 'Entrevista no disponible.'; end if;
  if v.status <> 'pending' then raise exception 'La entrevista ya no admite cambios.'; end if;
  if now() >= v.deadline then raise exception 'La entrevista ha caducado.'; end if;
end $$;
revoke execute on function public.press_interview_lock(uuid) from public, anon, authenticated;

create function public.answer_interview(p_id uuid, p_answer text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_a text := btrim(coalesce(p_answer, ''));
begin
  if char_length(v_a) = 0 or char_length(v_a) > 300 then
    raise exception 'La respuesta debe tener entre 1 y 300 caracteres.';
  end if;
  perform public.press_interview_lock(p_id);
  update public.press_interviews set answer = v_a, status = 'answered' where id = p_id;
end $$;
revoke all on function public.answer_interview(uuid, text) from public, anon, authenticated;
grant execute on function public.answer_interview(uuid, text) to authenticated;

create function public.decline_interview(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.press_interview_lock(p_id);
  update public.press_interviews set status = 'declined' where id = p_id;
end $$;
revoke all on function public.decline_interview(uuid) from public, anon, authenticated;
grant execute on function public.decline_interview(uuid) to authenticated;

-- Admin: estado de una noticia (published/hidden/draft; 'void' solo lo pone la generación). Queda fijado (admin_locked).
create function public.set_news_status(p_id uuid, p_status text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_status is null or p_status not in ('draft', 'published', 'hidden') then raise exception 'Estado no válido.'; end if;
  update public.news set status = p_status, admin_locked = true where id = p_id;
  if not found then raise exception 'Noticia no disponible.'; end if;
end $$;
revoke all on function public.set_news_status(uuid, text) from public, anon, authenticated;
grant execute on function public.set_news_status(uuid, text) to authenticated;

-- Admin: ocultar/mostrar una respuesta de la zona mixta (no la edita ni la borra).
create function public.set_interview_hidden(p_id uuid, p_hidden boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  update public.press_interviews set hidden = coalesce(p_hidden, false) where id = p_id;
  if not found then raise exception 'Entrevista no disponible.'; end if;
end $$;
revoke all on function public.set_interview_hidden(uuid, boolean) from public, anon, authenticated;
grant execute on function public.set_interview_hidden(uuid, boolean) to authenticated;

-- Admin: lista para moderar (todas las noticias, con estado, y respuestas con su id). Sin reacciones por persona.
create function public.press_admin() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform public.press_generate();
  return jsonb_build_object(
    'news', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'kind', n.kind, 'event_key', n.event_key,
                                                          'status', n.status, 'revision', n.revision, 'opponent', m.opponent)
                                       order by m.played_on desc nulls last, n.id), '[]')
               from public.news n left join public.matches m on m.id = n.match_id),
    'answers', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'name', p.display_name, 'opponent', m.opponent,
                                                             'answer', i.answer, 'hidden', i.hidden)
                                          order by m.played_on desc, i.id), '[]')
                  from public.press_interviews i join public.players p on p.id = i.player_id
                  join public.matches m on m.id = i.match_id
                 where i.status = 'answered'));
end $$;
revoke all on function public.press_admin() from public, anon, authenticated;
grant execute on function public.press_admin() to authenticated;
