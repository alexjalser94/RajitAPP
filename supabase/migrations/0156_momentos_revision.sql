-- RajitAPP 0156 (v1.0.56): la moderación de momentos (0153) aprueba exactamente la propuesta revisada. Comparar solo el
-- texto dejaba cambiar partido o protagonistas entre la lectura del admin y la aprobación. `rev` se renueva en cada edición.

alter table public.museum_moments add column rev uuid not null default gen_random_uuid();

-- Todo lo de una temporada. Las pendientes y rechazadas solo las ven su autor y el admin (con `status`); `winner` y
-- `deserted` no existen hasta cerrar; `voted` es solo el recibo propio.
create or replace function public.season_moments(p_season int) returns jsonb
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
                        || case when v_admin then jsonb_build_object('rev', m.rev) else '{}'::jsonb end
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

-- Crear o editar la propuesta propia (vuelve a pendiente); el texto vacío la retira. Hasta que se abre la votación.
create or replace function public.moment_propose(p_season int, p_category text, p_text text, p_match uuid default null,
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
    set body = excluded.body, match_id = excluded.match_id, player_ids = excluded.player_ids, status = 'pending',
        rev = gen_random_uuid();
end $$;

drop function public.moment_moderate(uuid, boolean, text);

-- Rechazar vale siempre (retira un texto incluso ya votado: sus votos no cuentan). Aprobar no, con la votación en curso:
-- quien ya votó no podría elegirla. p_rev = la revisión que el admin leyó: si el autor editó texto, partido o
-- protagonistas entretanto, no se aprueba.
create function public.moment_moderate(p_id uuid, p_approve boolean, p_rev uuid) returns void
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
   where m.id = p_id and (not p_approve or m.rev = p_rev);
  if not found then raise exception 'La propuesta ha cambiado. Vuelve a leerla.'; end if;
end $$;
revoke all on function public.moment_moderate(uuid, boolean, uuid) from public, anon, authenticated;
grant execute on function public.moment_moderate(uuid, boolean, uuid) to authenticated;
