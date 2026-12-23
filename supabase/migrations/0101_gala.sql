-- 0101: Gala del vestuario. 8 premios votados y sesión de gala con revelación en directo.
-- ANONIMATO (mismo patrón que month_ballots/month_votes, sin excepción nueva):
-- * gala_ballots = SOLO recibo (temporada, premio, votante); gala_votes = SOLO voto (temporada, premio, objetivo),
--   uuid v4 aleatorio, sin votante, fecha ni secuencia; ningún vínculo entre ambas.
-- * Recibo y voto en la misma transacción (recibo primero: la PK impide el doble voto). El voto es DEFINITIVO.
-- * Al cerrar la votación se calcula una vez, se guardan solo ganadores/nominados en season_award_results
--   (source 'vote', metric null) y se BORRAN gala_votes y gala_ballots de la temporada. Nunca se devuelve nº de votos,
--   de recibos, participación, orden ni porcentaje, tampoco al admin. Mínimo 5 votos o desierto.
-- * Las claves de los 8 premios viven en DOS sitios que cambian a la vez: gala_params() y el CHECK de gala_votes.

create table public.gala_sessions (
  season_id smallint primary key references public.museum_certifications on delete cascade,
  votes_open_at timestamptz not null,
  votes_close_at timestamptz not null check (votes_close_at > votes_open_at),
  votes_closed_at timestamptz,
  started_at timestamptz,
  finished_at timestamptz
);
alter table public.gala_sessions enable row level security;
revoke all on public.gala_sessions from public, anon, authenticated;

create table public.gala_ballots (
  season_id smallint not null,
  award_key text not null,
  voter_id uuid not null references public.players on delete cascade,
  primary key (season_id, award_key, voter_id)
);
alter table public.gala_ballots enable row level security;
revoke all on public.gala_ballots from public, anon, authenticated;

create table public.gala_votes (
  id uuid primary key default gen_random_uuid(),
  season_id smallint not null,
  award_key text not null check (award_key in ('infravalorado', 'capitan_sin_brazalete', 'companero_perfecto', 'sacrificado',
                                               'rey_del_humo', 'var_humano', 'balon_es_mio', 'excusas')),
  target_id uuid not null references public.players on delete cascade
);
alter table public.gala_votes enable row level security;
revoke all on public.gala_votes from public, anon, authenticated;

create table public.gala_speeches (
  season_id smallint not null,
  award_key text not null,
  player_id uuid not null references public.players on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  hidden boolean not null default false,
  primary key (season_id, award_key, player_id),
  foreign key (season_id, award_key) references public.season_award_results on delete cascade
);
alter table public.gala_speeches enable row level security;
revoke all on public.gala_speeches from public, anon, authenticated;

create function public.gala_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"version":1,"min_votes":5,"vote_days":7,"speech_max":500,"max_shared":3,"max_nominees":5,
    "keys":["infravalorado","capitan_sin_brazalete","companero_perfecto","sacrificado","rey_del_humo","var_humano","balon_es_mio","excusas"],
    "shame":["rey_del_humo","var_humano","balon_es_mio","excusas"]}'::jsonb
$$;
revoke execute on function public.gala_params() from public, anon, authenticated;

-- Participantes de la temporada (cuentas activas): votan quienes jugaron, estuvieron lesionados en el banquillo o
-- fueron DT; solo son candidatos quienes jugaron.
create function public.gala_pool(p_season int) returns table (player_id uuid, candidate boolean)
language sql stable security definer set search_path = '' as $$
  with w as (select * from public.season_window(p_season)),
  mv as (select m.id, m.coach_player_id from public.matches m, w
          where m.published and not m.cancelled and m.played_on between w.d_from and w.d_to),
  x (pid, cand) as (
    select a.player_id, a.role = 'played' from public.attendance a join mv on mv.id = a.match_id
    union all
    select mv.coach_player_id, false from mv where mv.coach_player_id is not null
  )
  select x.pid, bool_or(x.cand) from x
    join public.players pl on pl.id = x.pid and pl.active and not pl.pending and pl.user_id is not null
   group by x.pid
$$;
revoke execute on function public.gala_pool(int) from public, anon, authenticated;

create function public.gala_status_of(s public.gala_sessions) returns text
language sql stable security definer set search_path = '' as $$
  select case when s.finished_at is not null then 'finished'
              when s.started_at is not null then 'live'
              when s.votes_closed_at is not null then 'ready'
              when now() < s.votes_open_at then 'scheduled'
              when now() < s.votes_close_at then 'voting'
              else 'counting' end
$$;
revoke execute on function public.gala_status_of(public.gala_sessions) from public, anon, authenticated;

-- Ganchos de 0100 (mismas firmas).
create or replace function public.museum_gala_status(p_season int) returns text
language sql stable security definer set search_path = '' as $$
  select public.gala_status_of(s) from public.gala_sessions s where s.season_id = p_season
$$;
revoke execute on function public.museum_gala_status(int) from public, anon, authenticated;

create or replace function public.museum_nominees_visible(p_season int) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.gala_sessions s where s.season_id = p_season and s.votes_closed_at is not null)
      or exists (select 1 from public.season_award_results r where r.season_id = p_season and r.revealed_at is not null)
$$;
revoke execute on function public.museum_nominees_visible(int) from public, anon, authenticated;

create or replace function public.museum_speeches(p_season int, p_key text) returns jsonb
language sql stable security definer set search_path = '' as $$
  -- Ocultos: solo los ven el admin y su autor, marcados con hidden.
  select coalesce(jsonb_agg(jsonb_build_object('player_id', g.player_id, 'display_name', pl.display_name, 'body', g.body)
                            || case when g.hidden then '{"hidden":true}'::jsonb else '{}'::jsonb end
                            order by pl.display_name), '[]'::jsonb)
    from public.gala_speeches g join public.players pl on pl.id = g.player_id
   where g.season_id = p_season and g.award_key = p_key
     and (not g.hidden or g.player_id = public.me() or public.is_admin())
$$;
revoke execute on function public.museum_speeches(int, text) from public, anon, authenticated;

create function public.gala_candidates() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_s public.gala_sessions%rowtype;
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_s from public.gala_sessions s
   where s.votes_closed_at is null and s.votes_open_at <= now() and now() < s.votes_close_at
   order by s.votes_open_at desc limit 1;
  if not found then return null; end if;
  return jsonb_build_object(
    'season_id', v_s.season_id, 'closes_at', v_s.votes_close_at,
    'can_vote', exists (select 1 from public.gala_pool(v_s.season_id) gp where gp.player_id = v_me),
    'awards', (select jsonb_agg(jsonb_build_object('key', k.key, 'voted', exists (
                        select 1 from public.gala_ballots b
                         where b.season_id = v_s.season_id and b.award_key = k.key and b.voter_id = v_me)) order by k.ord)
                 from jsonb_array_elements_text(public.gala_params()->'keys') with ordinality k(key, ord)),
    'candidates', (select public.museum_people(coalesce(array_agg(gp.player_id), '{}'::uuid[]))
                     from public.gala_pool(v_s.season_id) gp where gp.candidate and gp.player_id <> v_me));
end $$;
revoke execute on function public.gala_candidates() from public, anon, authenticated;
grant execute on function public.gala_candidates() to authenticated;

create function public.gala_vote(p_key text, p_target uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_season smallint;
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  -- for share: close_votes (for update) espera a los votos en vuelo; ningún voto entra tras el recuento.
  select s.season_id into v_season from public.gala_sessions s
   where s.votes_closed_at is null and s.votes_open_at <= now() and now() < s.votes_close_at
   order by s.votes_open_at desc limit 1 for share;
  if not found then raise exception 'La votación de la gala no está abierta.'; end if;
  if p_key is null or not (p_key in (select jsonb_array_elements_text(public.gala_params()->'keys'))) then
    raise exception 'Premio no válido.';
  end if;
  if p_target = v_me then raise exception 'No puedes votarte.'; end if;
  if not exists (select 1 from public.gala_pool(v_season) gp where gp.player_id = v_me) then
    raise exception 'Solo votan quienes participaron en la temporada.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.gala_pool(v_season) gp where gp.player_id = p_target and gp.candidate) then
    raise exception 'Ese jugador no es candidato.';
  end if;
  begin
    insert into public.gala_ballots (season_id, award_key, voter_id) values (v_season, p_key, v_me);
  exception when unique_violation then
    raise exception 'Ya votaste este premio.' using errcode = '23505';
  end;
  insert into public.gala_votes (season_id, award_key, target_id) values (v_season, p_key, p_target);
end $$;
revoke execute on function public.gala_vote(text, uuid) from public, anon, authenticated;
grant execute on function public.gala_vote(text, uuid) to authenticated;

create function public.gala_session(p_season int, p_action text, p_votes_open_at timestamptz default null,
                                    p_votes_close_at timestamptz default null, p_order text[] default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_s public.gala_sessions%rowtype;
  v_gp jsonb := public.gala_params();
  v_key text;
  v_ord bigint;
  v_total int;
  v_nw int;
  v_nn int;
  v_w uuid[];
  v_nom uuid[];
  v_open timestamptz;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  if p_action = 'publish' then  -- sin gala: abre y cierra la votación con now() de la BD y lo revela todo (una transacción)
    if not exists (select 1 from public.gala_sessions s where s.season_id = p_season and s.votes_closed_at is not null) then
      perform public.gala_session(p_season, 'schedule', now() - interval '1 minute', now(), p_order);
      perform public.gala_session(p_season, 'close_votes');
    end if;
    return public.gala_session(p_season, 'finish');
  end if;
  select * into v_s from public.gala_sessions s where s.season_id = p_season for update;

  if p_action = 'schedule' then
    if not exists (select 1 from public.museum_certifications c where c.season_id = p_season) then
      raise exception 'Certifica antes la temporada.';
    end if;
    if v_s.votes_closed_at is not null then raise exception 'La votación ya está cerrada.'; end if;
    v_open := coalesce(p_votes_open_at, now());
    insert into public.gala_sessions as g (season_id, votes_open_at, votes_close_at)
    values (p_season, v_open, coalesce(p_votes_close_at, v_open + make_interval(days => (v_gp->>'vote_days')::int)))
    on conflict (season_id) do update
      set votes_open_at = excluded.votes_open_at, votes_close_at = excluded.votes_close_at
      where g.votes_closed_at is null;
    if p_order is not null then
      update public.season_award_results r set sort = o.ord::int * 10
        from unnest(p_order) with ordinality o(key, ord)
       where r.season_id = p_season and r.award_key = o.key;
    end if;
  elsif v_s.season_id is null then
    raise exception 'Esa temporada no tiene gala programada.';
  elsif p_action = 'close_votes' then
    if v_s.votes_closed_at is not null then raise exception 'La votación ya está cerrada.'; end if;
    if now() < v_s.votes_close_at then raise exception 'La votación sigue abierta.'; end if;
    for v_key, v_ord in select k.key, k.ord from jsonb_array_elements_text(v_gp->'keys') with ordinality k(key, ord) loop
      select coalesce(sum(t.n), 0)::int,
             count(*) filter (where t.r = 1)::int, count(*) filter (where t.r <= 3)::int,
             array_agg(t.target_id order by t.target_id) filter (where t.r = 1),
             array_agg(t.target_id order by t.target_id) filter (where t.r <= 3)
        into v_total, v_nw, v_nn, v_w, v_nom
        from (select v.target_id, count(*) n, rank() over (order by count(*) desc) r
                from public.gala_votes v where v.season_id = p_season and v.award_key = v_key
               group by v.target_id) t;
      if v_total < (v_gp->>'min_votes')::int or v_nw > (v_gp->>'max_shared')::int then
        v_w := '{}';
      end if;
      -- Nominados = ganadores (o menos de 2) adelantarían el resultado: sin nominados.
      if v_total < (v_gp->>'min_votes')::int or v_nn > (v_gp->>'max_nominees')::int or v_nn < 2 or v_nn <= v_nw then
        v_nom := '{}';
      end if;
      insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, metric, sort, shame)
      values (p_season, v_key, 'vote', coalesce(v_w, '{}'), coalesce(v_nom, '{}'), null, 500 + v_ord::int * 10,
              v_key in (select jsonb_array_elements_text(v_gp->'shame')))
      on conflict (season_id, award_key) do update
        set source = 'vote', winner_ids = excluded.winner_ids, nominee_ids = excluded.nominee_ids, metric = null;
    end loop;
    delete from public.gala_votes v where v.season_id = p_season;
    delete from public.gala_ballots b where b.season_id = p_season;
    update public.gala_sessions s set votes_closed_at = now() where s.season_id = p_season;
  elsif p_action = 'start' then
    if v_s.votes_closed_at is null then raise exception 'Cierra antes la votación.'; end if;
    if v_s.finished_at is not null then raise exception 'La gala ya ha terminado.'; end if;
    update public.gala_sessions s set started_at = coalesce(s.started_at, now()) where s.season_id = p_season;
  elsif p_action = 'finish' then
    if v_s.votes_closed_at is null then raise exception 'Cierra antes la votación.'; end if;
    update public.season_award_results r set revealed_at = now() where r.season_id = p_season and r.revealed_at is null;
    update public.gala_sessions s set started_at = coalesce(s.started_at, now()), finished_at = coalesce(s.finished_at, now())
     where s.season_id = p_season;
  else
    raise exception 'Acción no válida.';
  end if;
  return (select jsonb_build_object('season_id', s.season_id, 'status', public.gala_status_of(s))
            from public.gala_sessions s where s.season_id = p_season);
end $$;
revoke execute on function public.gala_session(int, text, timestamptz, timestamptz, text[]) from public, anon, authenticated;
grant execute on function public.gala_session(int, text, timestamptz, timestamptz, text[]) to authenticated;

create function public.gala_reveal(p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_season smallint;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  select s.season_id into v_season from public.gala_sessions s
   where s.started_at is not null and s.finished_at is null
   order by s.started_at desc limit 1 for update;
  if not found then raise exception 'No hay ninguna gala en directo.'; end if;
  update public.season_award_results r set revealed_at = coalesce(r.revealed_at, now())
   where r.season_id = v_season and r.award_key = p_key;
  if not found then raise exception 'Premio no encontrado.'; end if;
  return public.museum_award_json(v_season, p_key);
end $$;
revoke execute on function public.gala_reveal(text) from public, anon, authenticated;
grant execute on function public.gala_reveal(text) to authenticated;

-- Gala activa o la última. winners/metric/deserted SOLO de premios revelados (museum_award_json).
create function public.gala_state() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_s public.gala_sessions%rowtype;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_s from public.gala_sessions s order by s.votes_open_at desc limit 1;
  if not found then return null; end if;
  return jsonb_build_object(
    'season_id', v_s.season_id,
    'label', (select w.label from public.season_window(v_s.season_id) w),
    'status', public.gala_status_of(v_s),
    'closes_at', v_s.votes_close_at,
    'items', coalesce((select jsonb_agg(public.museum_award_json(v_s.season_id, r.award_key) order by r.sort, r.award_key)
                         from public.season_award_results r where r.season_id = v_s.season_id), '[]'::jsonb),
    'current', (select r.award_key from public.season_award_results r
                 where r.season_id = v_s.season_id and r.revealed_at is not null
                 order by r.revealed_at desc, r.sort desc limit 1));
end $$;
revoke execute on function public.gala_state() from public, anon, authenticated;
grant execute on function public.gala_state() to authenticated;

-- Discurso del ganador de un premio revelado. '' lo borra. El texto se pinta escapado (React).
create function public.gala_speech(p_season int, p_key text, p_text text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_body text := btrim(coalesce(p_text, ''));
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.season_award_results r
                  where r.season_id = p_season and r.award_key = p_key and r.revealed_at is not null
                    and v_me = any(r.winner_ids)) then
    raise exception 'Solo el ganador de un premio ya revelado puede escribir su discurso.';
  end if;
  if v_body = '' then
    delete from public.gala_speeches g where g.season_id = p_season and g.award_key = p_key and g.player_id = v_me;
    return;
  end if;
  if char_length(v_body) > (public.gala_params()->>'speech_max')::int then
    raise exception 'El discurso admite como máximo 500 caracteres.';
  end if;
  insert into public.gala_speeches as g (season_id, award_key, player_id, body) values (p_season, p_key, v_me, v_body)
  on conflict (season_id, award_key, player_id) do update set body = excluded.body;
end $$;
revoke execute on function public.gala_speech(int, text, text) from public, anon, authenticated;
grant execute on function public.gala_speech(int, text, text) to authenticated;

create function public.gala_hide_speech(p_season int, p_key text, p_player uuid, p_hidden boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  update public.gala_speeches g set hidden = coalesce(p_hidden, true)
   where g.season_id = p_season and g.award_key = p_key and g.player_id = p_player;
  if not found then raise exception 'Discurso no encontrado.'; end if;
end $$;
revoke execute on function public.gala_hide_speech(int, text, uuid, boolean) from public, anon, authenticated;
grant execute on function public.gala_hide_speech(int, text, uuid, boolean) to authenticated;
