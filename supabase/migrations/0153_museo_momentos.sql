-- RajitAPP 0153 (v1.0.53, fase F16): momentos inolvidables del Museo (spec 08 §16). 0 € todos.
-- * museum_moments = propuesta de SOLO texto con AUTOR DECLARADO (como press_interviews): no es un voto. Una por persona,
--   categoría y temporada; el admin la aprueba o la rechaza y editarla la devuelve a pendiente.
-- * ANONIMATO de la votación (patrón gala 0101, sin excepción nueva): museum_moment_ballots = SOLO recibo;
--   museum_moment_votes = SOLO voto (uuid v4, sin votante, fecha ni secuencia); ningún vínculo entre ambas. Voto
--   DEFINITIVO. Al cerrar se cuenta UNA vez, se marca solo `winner` y se BORRAN votos y recibos. Ninguna RPC devuelve nº de
--   votos, recibos, participación ni orden, tampoco al admin. Consecuencia aceptada, como en la gala: «desierto» deja ver
--   que hubo menos de 5 votos o un empate de más de 3.
-- * Se puede votar la propuesta propia A PROPÓSITO: con dos candidatas, prohibirlo delataría el voto de cada autor.
-- * Noche Mágica y Tragedia se derivan del marcador (mayor diferencia de goles; empates compartidos).
-- * Fuera: Meme del Año (exige archivo) y cualquier foto o vídeo.
-- * Las claves viven en TRES sitios que cambian a la vez: museum_moment_params(), el CHECK de museum_moments y lib/museum.ts.

create table public.museum_moments (
  id uuid primary key default gen_random_uuid(),
  season_id smallint not null references public.seasons on delete cascade,
  category text not null check (category in ('gol_siglo', 'cantada_siglo', 'remontada', 'atraco', 'milagro', 'desastre_tactico',
                                             'frase_ano', 'rajada_ano', 'excusa_ano', 'fallo_ano', 'momento_rajitas')),
  author_id uuid not null references public.players on delete cascade,
  body text not null check (char_length(body) between 1 and 300),
  match_id uuid references public.matches on delete set null,
  player_ids uuid[] not null default '{}' check (cardinality(player_ids) <= 5),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  winner boolean not null default false,
  unique (season_id, category, author_id)
);
alter table public.museum_moments enable row level security;
revoke all on public.museum_moments from public, anon, authenticated;

-- La fila existe desde que el admin abre la votación; votes_closed_at = recuento hecho.
create table public.museum_moment_polls (
  season_id smallint primary key references public.museum_certifications on delete cascade,
  votes_close_at timestamptz not null,
  votes_closed_at timestamptz
);
alter table public.museum_moment_polls enable row level security;
revoke all on public.museum_moment_polls from public, anon, authenticated;

create table public.museum_moment_ballots (
  season_id smallint not null,
  category text not null,
  voter_id uuid not null references public.players on delete cascade,
  primary key (season_id, category, voter_id)
);
alter table public.museum_moment_ballots enable row level security;
revoke all on public.museum_moment_ballots from public, anon, authenticated;

create table public.museum_moment_votes (
  id uuid primary key default gen_random_uuid(),
  season_id smallint not null,
  category text not null,
  moment_id uuid not null references public.museum_moments on delete cascade
);
alter table public.museum_moment_votes enable row level security;
revoke all on public.museum_moment_votes from public, anon, authenticated;

create function public.museum_moment_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"version":1,"min_votes":5,"max_shared":3,"body_max":300,"max_players":5,
    "keys":["gol_siglo","cantada_siglo","remontada","atraco","milagro","desastre_tactico","frase_ano","rajada_ano","excusa_ano",
      "fallo_ano","momento_rajitas"]}'::jsonb
$$;
revoke all on function public.museum_moment_params() from public, anon, authenticated;

create function public.museum_moment_status(p_season int) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce((select case when p.votes_closed_at is not null then 'closed'
                               when now() < p.votes_close_at then 'voting' else 'counting' end
                     from public.museum_moment_polls p where p.season_id = p_season), 'proposals')
$$;
revoke all on function public.museum_moment_status(int) from public, anon, authenticated;

-- Victoria y derrota de mayor diferencia. Solo marcador público; todas las empatadas.
create function public.museum_auto_moments(p_season int)
returns table (key text, match_id uuid, opponent text, played_on date, goals_for int, goals_against int)
language sql stable security definer set search_path = '' as $$
  with g as (
    select m.*, m.goals_for - m.goals_against d
      from public.season_windows() w
      join public.matches m on m.played_on >= w.lo and m.played_on < w.hi and m.published and m.finished and not m.cancelled
     where w.id = p_season
  )
  select case when g.d > 0 then 'noche_magica' else 'tragedia' end, g.id, g.opponent, g.played_on, g.goals_for::int, g.goals_against::int
    from g
   where (g.d > 0 and g.d = (select max(d) from g)) or (g.d < 0 and g.d = (select min(d) from g))
$$;
revoke all on function public.museum_auto_moments(int) from public, anon, authenticated;

-- Todo lo de una temporada. Las pendientes y rechazadas solo las ven su autor y el admin (con `status`); `winner` y
-- `deserted` no existen hasta cerrar; `voted` es solo el recibo propio.
create function public.season_moments(p_season int) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_admin boolean := public.is_admin();
  v_st text := public.museum_moment_status(p_season);
  v_w record;
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_w from public.season_windows() w where w.id = p_season;
  if not found then return null; end if;
  return jsonb_build_object(
    'season_id', v_w.id, 'label', v_w.label, 'status', v_st,
    'certified', exists (select 1 from public.museum_certifications c where c.season_id = p_season),
    'closes_at', (select p.votes_close_at from public.museum_moment_polls p where p.season_id = p_season),
    'can_vote', v_st = 'voting' and exists (select 1 from public.gala_pool(p_season) gp where gp.player_id = v_me),
    'auto', (select coalesce(jsonb_agg(to_jsonb(a) order by a.key, a.played_on, a.match_id), '[]'::jsonb) from public.museum_auto_moments(p_season) a),
    'categories', (
      select jsonb_agg(jsonb_build_object('key', k.key, 'moments', coalesce((
               select jsonb_agg(jsonb_build_object(
                          'id', m.id, 'body', m.body, 'mine', m.author_id = v_me, 'author', au.display_name,
                          'match_id', m.match_id, 'match', mt.opponent, 'played_on', mt.played_on,
                          'players', public.museum_people(m.player_ids))
                        || case when v_admin or m.author_id = v_me then jsonb_build_object('status', m.status) else '{}'::jsonb end
                        || case when v_st = 'closed' then jsonb_build_object('winner', m.winner) else '{}'::jsonb end
                        order by m.winner desc, m.id)
                 from public.museum_moments m join public.players au on au.id = m.author_id
                 left join public.matches mt on mt.id = m.match_id and mt.published
                where m.season_id = p_season and m.category = k.key
                  and (m.status = 'approved' or m.author_id = v_me or v_admin)), '[]'::jsonb))
             || case when v_st = 'voting' then jsonb_build_object('voted', exists (
                       select 1 from public.museum_moment_ballots b
                        where b.season_id = p_season and b.category = k.key and b.voter_id = v_me)) else '{}'::jsonb end
             || case when v_st = 'closed' then jsonb_build_object('deserted', not exists (
                       select 1 from public.museum_moments m
                        where m.season_id = p_season and m.category = k.key and m.winner)) else '{}'::jsonb end
             order by k.ord)
        from jsonb_array_elements_text(public.museum_moment_params()->'keys') with ordinality k(key, ord)),
    -- Opciones del formulario de propuesta.
    'matches', case when v_st = 'proposals' then (
      select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'opponent', m.opponent, 'played_on', m.played_on)
                                order by m.played_on desc, m.id), '[]'::jsonb)
        from public.matches m
       where m.published and m.finished and not m.cancelled and m.played_on >= v_w.lo and m.played_on < v_w.hi) else '[]'::jsonb end,
    'people', case when v_st = 'proposals' then (
      select public.museum_people(coalesce(array_agg(pl.id), '{}'::uuid[]))
        from public.players pl where pl.active and not pl.pending) else '[]'::jsonb end);
end $$;
revoke all on function public.season_moments(int) from public, anon, authenticated;
grant execute on function public.season_moments(int) to authenticated;

-- Crear o editar la propuesta propia (vuelve a pendiente); el texto vacío la retira. Hasta que se abre la votación.
create function public.moment_propose(p_season int, p_category text, p_text text, p_match uuid default null,
                                      p_players uuid[] default '{}') returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_body text := btrim(coalesce(p_text, ''), E' \t\r\n');
  v_mp jsonb := public.museum_moment_params();
  v_w record;
  v_pl uuid[];
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  -- Serializa propuestas, moderación, apertura y recuento: ningún texto cambia con la votación ya abierta.
  perform pg_advisory_xact_lock(153, p_season);
  select * into v_w from public.season_windows() w where w.id = p_season;
  if not found or v_w.starts_on > current_date then raise exception 'Esa temporada no admite propuestas.'; end if;
  if exists (select 1 from public.museum_moment_polls p where p.season_id = p_season) then
    raise exception 'El plazo de propuestas ya ha terminado.';
  end if;
  if p_category is null or not (v_mp->'keys' ? p_category) then raise exception 'Categoría no válida.'; end if;
  if v_body = '' then
    delete from public.museum_moments m where m.season_id = p_season and m.category = p_category and m.author_id = v_me;
    return;
  end if;
  if char_length(v_body) > (v_mp->>'body_max')::int then raise exception 'El texto admite como máximo 300 caracteres.'; end if;
  if p_match is not null and not exists (
       select 1 from public.matches m where m.id = p_match and m.published and m.finished and not m.cancelled
          and m.played_on >= v_w.lo and m.played_on < v_w.hi) then
    raise exception 'Ese partido no es de esta temporada.';
  end if;
  select coalesce(array_agg(distinct x order by x), '{}') into v_pl from unnest(p_players) x;
  if cardinality(v_pl) > (v_mp->>'max_players')::int then raise exception 'Elige como máximo 5 protagonistas.'; end if;
  if (select count(*) from public.players pl where pl.id = any(v_pl) and pl.active and not pl.pending) <> cardinality(v_pl) then
    raise exception 'Protagonista no válido.';
  end if;
  insert into public.museum_moments as m (season_id, category, author_id, body, match_id, player_ids)
  values (p_season, p_category, v_me, v_body, p_match, v_pl)
  on conflict (season_id, category, author_id) do update
    set body = excluded.body, match_id = excluded.match_id, player_ids = excluded.player_ids, status = 'pending';
end $$;
revoke all on function public.moment_propose(int, text, text, uuid, uuid[]) from public, anon, authenticated;
grant execute on function public.moment_propose(int, text, text, uuid, uuid[]) to authenticated;

-- Rechazar vale siempre (retira un texto incluso ya votado: sus votos no cuentan). Aprobar no, con la votación en curso:
-- quien ya votó no podría elegirla. p_body = el texto que el admin leyó: si el autor lo cambió entretanto, no se aprueba.
create function public.moment_moderate(p_id uuid, p_approve boolean, p_body text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_season smallint;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  select m.season_id into v_season from public.museum_moments m where m.id = p_id;
  if not found then raise exception 'Propuesta no encontrada.'; end if;
  perform pg_advisory_xact_lock(153, v_season);
  if p_approve is null then raise exception 'Acción no válida.'; end if;
  if p_approve and public.museum_moment_status(v_season) in ('voting', 'counting') then
    raise exception 'No se puede aprobar con la votación en curso.';
  end if;
  update public.museum_moments m set status = case when p_approve then 'approved' else 'rejected' end
   where m.id = p_id and (not p_approve or m.body = p_body);
  if not found then raise exception 'La propuesta ha cambiado. Vuelve a leerla.'; end if;
end $$;
revoke all on function public.moment_moderate(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.moment_moderate(uuid, boolean, text) to authenticated;

create function public.moment_vote(p_moment uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m record;
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select m.season_id, m.category into v_m from public.museum_moments m where m.id = p_moment and m.status = 'approved';
  if not found then raise exception 'Ese momento no es candidato.'; end if;
  -- for share: el recuento (for update) espera a los votos en vuelo; ningún voto entra después.
  perform 1 from public.museum_moment_polls p
   where p.season_id = v_m.season_id and p.votes_closed_at is null and now() < p.votes_close_at for share;
  if not found then raise exception 'La votación de momentos no está abierta.'; end if;
  if not exists (select 1 from public.gala_pool(v_m.season_id) gp where gp.player_id = v_me) then
    raise exception 'Solo votan quienes participaron en la temporada.' using errcode = '42501';
  end if;
  begin
    insert into public.museum_moment_ballots (season_id, category, voter_id) values (v_m.season_id, v_m.category, v_me);
  exception when unique_violation then
    raise exception 'Ya votaste esta categoría.' using errcode = '23505';
  end;
  insert into public.museum_moment_votes (season_id, category, moment_id) values (v_m.season_id, v_m.category, p_moment);
end $$;
revoke all on function public.moment_vote(uuid) from public, anon, authenticated;
grant execute on function public.moment_vote(uuid) to authenticated;

-- open (abre o cambia el plazo, en días desde ahora) y close (cuenta y borra). Solo admin.
create function public.moment_session(p_season int, p_action text, p_days int default 7) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_mp jsonb := public.museum_moment_params();
  v_p public.museum_moment_polls%rowtype;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(153, p_season);
  select * into v_p from public.museum_moment_polls p where p.season_id = p_season for update;
  if v_p.votes_closed_at is not null then raise exception 'La votación ya está cerrada.'; end if;
  if p_action = 'open' then
    if not exists (select 1 from public.museum_certifications c where c.season_id = p_season) then
      raise exception 'Certifica antes la temporada.';
    end if;
    if p_days is null or p_days not between 1 and 30 then raise exception 'La votación dura entre 1 y 30 días.'; end if;
    if v_p.season_id is null and exists (select 1 from public.museum_moments m where m.season_id = p_season and m.status = 'pending') then
      raise exception 'Quedan propuestas por moderar.';
    end if;
    if not exists (select 1 from public.museum_moments m where m.season_id = p_season and m.status = 'approved') then
      raise exception 'No hay propuestas aprobadas.';
    end if;
    insert into public.museum_moment_polls as p (season_id, votes_close_at) values (p_season, now() + make_interval(days => p_days))
    on conflict (season_id) do update set votes_close_at = excluded.votes_close_at where p.votes_closed_at is null;
  elsif p_action = 'close' then
    if v_p.season_id is null then raise exception 'La votación de momentos no está abierta.'; end if;
    if now() < v_p.votes_close_at then raise exception 'La votación sigue abierta.'; end if;
    with n as (
      select v.category, v.moment_id, count(*) n
        from public.museum_moment_votes v join public.museum_moments m on m.id = v.moment_id and m.status = 'approved'
       where v.season_id = p_season group by v.category, v.moment_id
    ), r as (
      select n.*, sum(n.n) over (partition by n.category) total, rank() over (partition by n.category order by n.n desc) rk from n
    ), w as (
      select r.moment_id, r.total, count(*) over (partition by r.category) nw from r where r.rk = 1
    )
    update public.museum_moments m set winner = true from w
     where m.id = w.moment_id and w.total >= (v_mp->>'min_votes')::int and w.nw <= (v_mp->>'max_shared')::int;
    delete from public.museum_moment_votes v where v.season_id = p_season;
    delete from public.museum_moment_ballots b where b.season_id = p_season;
    update public.museum_moment_polls p set votes_closed_at = now() where p.season_id = p_season;
  else
    raise exception 'Acción no válida.';
  end if;
  return public.museum_moment_status(p_season);
end $$;
revoke all on function public.moment_session(int, text, int) from public, anon, authenticated;
grant execute on function public.moment_session(int, text, int) to authenticated;
