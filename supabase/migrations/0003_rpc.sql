-- RajitAPP 0003: RPCs (security definer, search_path vacio).

-- Formato:
--   p_ratings = [{"target_id":uuid,"kind":"player"|"coach","score":7.5,"comment":"..","pos_badge":"mago","neg_badge":null}, ...]
--   p_awards  = {"mvp":uuid,"dandy":uuid,"vaya_dia":uuid}
create function public.submit_ballot(p_match uuid, p_ratings jsonb, p_awards jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches;
  v_expected uuid[];
  v_got uuid[];
begin
  if v_me is null or not public.is_member() then
    raise exception 'no eres miembro con perfil completo' using errcode = '42501';
  end if;

  select * into v_m from public.matches where id = p_match;
  if not found or not v_m.published then
    raise exception 'partido no disponible';
  end if;
  if now() >= v_m.voting_closes_at then
    raise exception 'votacion cerrada';
  end if;
  if not exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'no asististe al partido';
  end if;
  if jsonb_typeof(p_ratings) is distinct from 'array' or jsonb_typeof(p_awards) is distinct from 'object' then
    raise exception 'formato invalido';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where e->>'kind' is null or e->>'kind' not in ('player', 'coach')) then
    raise exception 'kind invalido';
  end if;

  -- Jugadores: exactamente los 'played' menos yo, una vez cada uno (lesionados no puntuables).
  select coalesce(array_agg(player_id order by player_id), '{}') into v_expected
    from public.attendance where match_id = p_match and role = 'played' and player_id <> v_me;
  select coalesce(array_agg((e->>'target_id')::uuid order by (e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'player';
  if v_got is distinct from v_expected then
    raise exception 'debes puntuar una vez a cada jugador que jugo, sin incluirte';
  end if;

  -- DT: obligatorio si existe y no soy yo.
  select coalesce(array_agg((e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'coach';
  if v_got is distinct from (case when v_m.coach_player_id is null or v_m.coach_player_id = v_me
                                  then '{}'::uuid[] else array[v_m.coach_player_id] end) then
    raise exception 'puntuacion de DT invalida';
  end if;

  -- Nota sobre el valor original (antes del redondeo de numeric(3,1)): 1..10 en pasos de 0.5.
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where jsonb_typeof(e->'score') is distinct from 'number'
                or (e->>'score')::numeric not between 1 and 10
                or mod((e->>'score')::numeric * 2, 1) <> 0) then
    raise exception 'nota invalida: 1 a 10 en pasos de 0.5';
  end if;

  -- Premios: los tres, cada uno a un jugador que jugo (no a uno mismo).
  if (select count(*) from jsonb_object_keys(p_awards)) <> 3
     or not (p_awards ?& array['mvp', 'dandy', 'vaya_dia']) then
    raise exception 'premios invalidos: mvp, dandy y vaya_dia';
  end if;
  if exists (select 1 from jsonb_each_text(p_awards) a
             where a.value::uuid = v_me
                or not exists (select 1 from public.attendance t
                               where t.match_id = p_match and t.role = 'played' and t.player_id = a.value::uuid)) then
    raise exception 'premio a un jugador no valido';
  end if;

  -- Recibo PRIMERO: la PK serializa votos concurrentes del mismo jugador.
  begin
    insert into public.ballots (match_id, voter_id) values (p_match, v_me);
  exception when unique_violation then
    raise exception 'ya votaste' using errcode = '23505';
  end;

  -- Insignias (tipo correcto, DT sin insignias) y comentario <=280 los valida la tabla/trigger.
  insert into public.ratings (match_id, target_id, kind, score, comment, pos_badge, neg_badge)
  select p_match, (e->>'target_id')::uuid, (e->>'kind')::public.rating_kind, (e->>'score')::numeric,
         nullif(btrim(e->>'comment'), ''), e->>'pos_badge', e->>'neg_badge'
    from jsonb_array_elements(p_ratings) e;

  insert into public.award_votes (match_id, award, target_id)
  select p_match, a.key::public.award, a.value::uuid from jsonb_each_text(p_awards) a;
end $$;

-- Umbral de anonimato (k): minimo de recibos por partido y de ratings por objetivo
-- para mostrar agregados/comentarios. Cambiar aqui.
create function public.anon_threshold() returns int
language sql immutable set search_path = '' as $$ select 3 $$;

-- Visible solo con votacion cerrada y >= anon_threshold() recibos (si no, vacio).
create function public.results_visible(p_match uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_member() and exists (
    select 1 from public.matches m
     where m.id = p_match and m.published and now() >= m.voting_closes_at
       and (select count(*) from public.ballots b where b.match_id = p_match) >= public.anon_threshold())
$$;

create function public.match_results(p_match uuid)
returns table (target_id uuid, display_name text, kind public.rating_kind, avg_score numeric,
               n_ratings bigint, awards jsonb, badges jsonb)
language sql stable security definer set search_path = '' as $$
  select r.target_id, p.display_name, r.kind, round(avg(r.score), 2), count(*),
         case when r.kind = 'player' then
           (select coalesce(jsonb_object_agg(a.award, a.n), '{}') from
              (select av.award, count(*) n from public.award_votes av
                where av.match_id = p_match and av.target_id = r.target_id group by av.award) a)
         else '{}' end,
         (select coalesce(jsonb_object_agg(x.badge, x.n), '{}') from
            (select bk badge, count(*) n
               from public.ratings r2 cross join lateral unnest(array[r2.pos_badge, r2.neg_badge]) bk
              where r2.match_id = p_match and r2.target_id = r.target_id and r2.kind = r.kind and bk is not null
              group by bk) x)
    from public.ratings r join public.players p on p.id = r.target_id
   where r.match_id = p_match and public.results_visible(p_match)
   group by r.target_id, p.display_name, r.kind
  -- Objetivo con < k ratings: fila entera suprimida (media, insignias y premios).
  having count(*) >= public.anon_threshold()
   order by r.kind, 4 desc
$$;

-- Sin ids y en orden aleatorio dentro de cada jugador para no delatar autoria.
create function public.match_comments(p_match uuid)
returns table (target text, comment text)
language sql volatile security definer set search_path = '' as $$
  select p.display_name, r.comment
    from public.ratings r join public.players p on p.id = r.target_id
   where r.match_id = p_match and r.comment is not null and public.results_visible(p_match)
     -- Solo objetivos con >= k ratings del mismo kind en el partido.
     and (select count(*) from public.ratings r3
           where r3.match_id = p_match and r3.target_id = r.target_id and r3.kind = r.kind)
         >= public.anon_threshold()
   order by p.display_name, random()
$$;

-- Flujo: cliente hace signUp(username@rajit.invalid, password) y luego redeem_invite.
create function public.redeem_invite(p_code text, p_display_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.invites;
  v_email text;
  v_id uuid;
begin
  if v_uid is null then raise exception 'no autenticado' using errcode = '42501'; end if;
  if exists (select 1 from public.players where user_id = v_uid) then
    raise exception 'ya tienes jugador';
  end if;
  select * into v_inv from public.invites where code = p_code for update;
  if not found or v_inv.used_at is not null or v_inv.expires_at <= now() then
    raise exception 'invitacion invalida o caducada';
  end if;
  select email into v_email from auth.users where id = v_uid;
  if v_email is null or v_email not like '%@rajit.invalid' then
    raise exception 'cuenta sin email sintetico';
  end if;

  if v_inv.player_id is null then
    insert into public.players (user_id, username, display_name)
    values (v_uid, split_part(v_email, '@', 1), p_display_name) returning id into v_id;
  else
    update public.players set user_id = v_uid, username = split_part(v_email, '@', 1),
                              display_name = p_display_name
     where id = v_inv.player_id and user_id is null returning id into v_id;
    if v_id is null then raise exception 'jugador ya vinculado'; end if;
  end if;

  update public.invites set used_by = v_uid, used_at = now() where code = p_code;
  return v_id;
end $$;

create function public.check_profile(p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql immutable set search_path = '' as $$
begin
  if p_positions is null or cardinality(p_positions) < 1 or array_position(p_positions, null) is not null then
    raise exception 'indica al menos una posicion';
  end if;
  if p_avatar_path is null then raise exception 'la foto es obligatoria'; end if;
end $$;

create function public.check_avatar(p_avatar_path text) returns void
language plpgsql stable set search_path = '' as $$
begin
  if auth.uid() is null or not starts_with(p_avatar_path, auth.uid()::text || '/')
     or char_length(p_avatar_path) <= char_length(auth.uid()::text) + 1
     or position('..' in p_avatar_path) > 0 then
    raise exception 'avatar_path debe estar en tu carpeta';
  end if;
end $$;

-- p_username debe ser el de acceso (username@rajit.invalid); cambiarlo romperia el login.
create function public.complete_profile(p_username text, p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_email text;
begin
  if v_me is null then raise exception 'sin jugador' using errcode = '42501'; end if;
  perform public.check_profile(p_positions, p_avatar_path);
  perform public.check_avatar(p_avatar_path);
  if p_username is null or p_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'usuario invalido: 3-20 de a-z, 0-9, _';
  end if;
  if exists (select 1 from public.players where username = p_username and id <> v_me) then
    raise exception 'usuario en uso';
  end if;
  select email into v_email from auth.users where id = auth.uid();
  if v_email is distinct from p_username || '@rajit.invalid' then
    raise exception 'el usuario debe coincidir con el de acceso';
  end if;
  update public.players
     set username = p_username, positions = p_positions, avatar_path = p_avatar_path,
         profile_completed = true
   where id = v_me;
end $$;

create function public.update_profile(p_display_name text, p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then
    raise exception 'completa primero tu perfil' using errcode = '42501';
  end if;
  if p_display_name is null or char_length(btrim(p_display_name)) not between 1 and 40 then
    raise exception 'nombre invalido: 1 a 40 caracteres';
  end if;
  perform public.check_profile(p_positions, p_avatar_path);
  perform public.check_avatar(p_avatar_path);
  update public.players
     set display_name = p_display_name, positions = p_positions, avatar_path = p_avatar_path
   where id = v_me;
end $$;

-- Ejecucion: nada por defecto; authenticated solo helpers de RLS y RPCs publicas.
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.me(), public.is_member(), public.is_admin() to authenticated;
grant execute on function
  public.submit_ballot(uuid, jsonb, jsonb),
  public.match_results(uuid),
  public.match_comments(uuid),
  public.redeem_invite(text, text),
  public.complete_profile(text, public.player_position[], text),
  public.update_profile(text, public.player_position[], text)
to authenticated;
