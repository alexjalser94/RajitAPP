-- 0121: respaldo diario de misiones. Quien no abre la app recibe la suya antes del partido (cron de avisos, 08:00 UTC).
-- Reglas en un único sitio: mission_assign es el bloque de asignación que tenía my_mission (0115), sin cambios salvo
-- p_ctx: contexto ya calculado para no repetirlo por jugador (null = se calcula). Devuelve si ha asignado.
create function public.mission_assign(p_match uuid, p_player uuid, p_ctx jsonb default null) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_m public.matches%rowtype;
  v_role text;
  v_kick timestamptz;
  prm jsonb := public.mission_params();
begin
  if not public.mission_match_ok(p_match) then return false; end if;
  select * into v_m from public.matches where id = p_match and published;
  if not found or v_m.cancelled or v_m.finished or v_m.voting_opens_at is null then return false; end if;
  v_kick := v_m.voting_opens_at - interval '1 hour';
  if now() < v_kick - make_interval(hours => (prm->>'window_hours')::int) or now() >= v_kick then return false; end if;
  if public.mission_role(p_match, p_player) is null then return false; end if;
  -- Serializa con el resto de operaciones del partido y revalida tras el bloqueo.
  select * into v_m from public.matches where id = p_match for update;
  if v_m.cancelled or v_m.finished or now() >= v_m.voting_opens_at - interval '1 hour' then return false; end if;
  v_role := public.mission_role(p_match, p_player);
  if v_role is null then return false; end if;
  if public.mission_v2(p_match) then perform public.mission_rival_ctx(p_match); end if; -- 0115
  insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp)
  select p_match, p_player, v_role, k.mission_key, k.difficulty, k.params,
         (prm->'reward'->>k.difficulty)::numeric, (prm->'xp'->>k.difficulty)::int
    from public.mission_pick(p_match, p_player, v_role, p_ctx) k
  on conflict do nothing;
  return found;
end $$;
revoke execute on function public.mission_assign(uuid, uuid, jsonb) from public, anon, authenticated, service_role;

-- = 0115 con la asignación en mission_assign.
create or replace function public.my_mission(p_match uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_a public.mission_assignments%rowtype;
  v_out jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not public.mission_match_ok(p_match) then return null; end if;
  select * into v_a from public.mission_assignments where match_id = p_match and player_id = v_me;
  if not found then
    perform public.mission_assign(p_match, v_me); -- 0121
    select * into v_a from public.mission_assignments where match_id = p_match and player_id = v_me;
    if not found then return null; end if;
  end if;
  v_out := public.mission_json(v_a.mission_key, v_a.difficulty, v_a.params, v_a.reward, v_a.xp, v_a.role,
    coalesce((select r.state from public.mission_results(p_match) r where r.player_id = v_me and r.revealed), 'pending'));
  if v_a.params ? '_v' then
    v_out := v_out || jsonb_build_object(
      'rival', (select jsonb_build_object('pos', c.rival_pos, 'reliable', c.reliable,
                         'level', case when c.reliable then case c.k when 2 then 'muy_dificil' when 1 then 'dificil'
                                    when 0 then 'igualado' when -1 then 'asequible' else 'muy_asequible' end end)
                  from public.mission_match_context c where c.match_id = p_match),
      'habitual', v_a.params->'_h'); -- % redondeado a 5, solo con >= habitual_min partidos y solo al dueño
  end if;
  return v_out;
end $$;

-- El historial solo es visible para miembros (results_visible) y es igual para todos: se calcula una vez por pasada con la
-- identidad del primer elegible, que se restaura al salir. Devuelve solo el nº de asignadas.
create function public.mission_cron() returns int
language plpgsql volatile security definer set search_path = '' set lock_timeout = '2s' as $$
declare
  v_sub text := current_setting('request.jwt.claim.sub', true);
  v_m record;
  v_p uuid;
  v_ps uuid[];
  v_ctx jsonb;
  v_n int := 0;
begin
  <<partidos>>
  for v_m in
    select m.id, m.voting_opens_at - interval '1 hour' kick, public.mission_v2(m.id) v2 from public.matches m
     where m.published and not m.finished and not m.cancelled
       and m.voting_opens_at - interval '1 hour' > now()
       and m.voting_opens_at - interval '1 hour'
           <= now() + make_interval(hours => (public.mission_params()->>'window_hours')::int)
     order by m.voting_opens_at, m.id
  loop
    -- Bloque aparte de las asignaciones: un fallo aquí salta el partido sin deshacer nada.
    begin
      perform 1 from public.matches m where m.id = v_m.id for update;
      select coalesce(array_agg(p.id order by p.id), '{}') into v_ps
        from public.players p
       where public.mission_role(v_m.id, p.id) is not null
         and not exists (select 1 from public.mission_assignments a where a.match_id = v_m.id and a.player_id = p.id);
      if cardinality(v_ps) = 0 then continue; end if;
      perform set_config('request.jwt.claim.sub', (select p.user_id::text from public.players p where p.id = v_ps[1]), true);
      if v_m.v2 and v_ctx is null then v_ctx := jsonb_build_object('_v2', public.mission_v2_ctx()); end if;
    exception
      when query_canceled then
        raise warning 'mission_cron: partido %, tiempo agotado con % asignadas', v_m.id, v_n;
        exit partidos;
      when others then
        raise warning 'mission_cron: partido %: % %', v_m.id, sqlstate, sqlerrm;
        continue;
    end;
    foreach v_p in array v_ps loop
      exit when clock_timestamp() >= v_m.kick; -- mission_assign usa now(), fijo desde el inicio de la transacción
      begin
        if public.mission_assign(v_m.id, v_p, case when v_m.v2 then v_ctx end) then v_n := v_n + 1; end if;
      exception
        -- statement_timeout de la API (8 s; OTHERS no lo captura): se conserva lo ya asignado.
        when query_canceled then
          raise warning 'mission_cron: partido %, tiempo agotado con % asignadas', v_m.id, v_n;
          exit partidos;
        when others then
          raise warning 'mission_cron: partido % jugador %: % %', v_m.id, v_p, sqlstate, sqlerrm;
      end;
    end loop;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(v_sub, ''), true);
  return v_n;
end $$;
revoke execute on function public.mission_cron() from public, anon, authenticated;
grant execute on function public.mission_cron() to service_role;

-- Mismo predicado que 0115 como expresión única: sin FROM ni SET, Postgres la integra en la consulta de mission_pick_v2
-- (36.000 evaluaciones por sorteo a ~0,2 ms no caben en los 8 s de la API). AND de SQL = false > NULL > true, igual que antes;
-- condición vacía o desconocida => NULL. Solo usa pg_catalog y nombres cualificados.
create or replace function public.mission_check(p_cond jsonb, p_params jsonb, p_f jsonb) returns boolean
language sql immutable as $$
  select nullif(p_cond <> '{}' and p_cond - array['score_ge', 'not_vaya', 'mvp', 'dandy', 'goals_ge', 'assists_ge', 'cards_eq0', 'no_pen_og', 'delta_ge', 'badge_le', 'badge_ge', 'ga_le', 'not_lose', 'win', 'margin_ge', 'clean'] = '{}', false)
    and case when p_cond ? 'score_ge' then (p_f->>'s')::numeric >= (p_params->>(p_cond->>'score_ge'))::numeric else true end
    and case when p_cond ? 'not_vaya' then case when p_f ? 's' then not coalesce((p_f->>'vaya')::boolean, false) end else true end
    and case when p_cond ? 'mvp' then case when p_f ? 's' then coalesce((p_f->>'mvp')::boolean, false) end else true end
    and case when p_cond ? 'dandy' then case when p_f ? 's' then coalesce((p_f->>'dandy')::boolean, false) end else true end
    and case when p_cond ? 'goals_ge' then case when (p_f->>'rep')::boolean then (p_f->>'g')::int >= (p_params->>(p_cond->>'goals_ge'))::int end else true end
    and case when p_cond ? 'assists_ge' then case when (p_f->>'rep')::boolean then (p_f->>'a')::int >= (p_params->>(p_cond->>'assists_ge'))::int end else true end
    and case when p_cond ? 'cards_eq0' then case when (p_f->>'rep')::boolean then (p_f->>'cards')::int = 0 end else true end
    and case when p_cond ? 'no_pen_og' then case when (p_f->>'rep')::boolean then (p_f->>'pen')::int = 0 and (p_f->>'og')::int = 0 end else true end
    and case when p_cond ? 'delta_ge' then (p_f->>'d')::numeric >= (p_params->>(p_cond->>'delta_ge'))::numeric else true end
    and case when p_cond ? 'badge_le' then case when (p_f->>'n')::int >= (public.mission_params()->'v2'->>'badge_min_n')::int
      then coalesce((p_f->'b'->>(p_cond->>'badge_le'))::bigint, 0) * 10000 <= (p_params->>'bp')::bigint * (p_f->>'n')::bigint end else true end
    and case when p_cond ? 'badge_ge' then case when (p_f->>'n')::int >= (public.mission_params()->'v2'->>'badge_min_n')::int
      then coalesce((p_f->'b'->>(p_cond->>'badge_ge'))::bigint, 0) * 10000 >= (p_params->>'bp')::bigint * (p_f->>'n')::bigint end else true end
    and case when p_cond ? 'ga_le' then (p_f->>'ga')::int <= (p_params->>(p_cond->>'ga_le'))::int else true end
    and case when p_cond ? 'not_lose' then (p_f->>'gf')::int >= (p_f->>'ga')::int else true end
    and case when p_cond ? 'win' then (p_f->>'gf')::int > (p_f->>'ga')::int else true end
    and case when p_cond ? 'margin_ge' then (p_f->>'gf')::int - (p_f->>'ga')::int >= (p_params->>(p_cond->>'margin_ge'))::int else true end
    and case when p_cond ? 'clean' then (p_f->>'ga')::int = 0 else true end
$$;
