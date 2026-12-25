-- RajitAPP 0125 (v1.0.25): retos v2, experiencia. Revancha, comparativa previa, más estadísticas y aviso de solicitud cancelada.
-- * challenges.parent_id: reto original de una revancha. challenge_send(..., p_parent) sustituye la firma de 4: solo quien
--   perdió ese reto y contra el mismo rival; modalidad e importe libres y todas las validaciones de siempre.
-- * match_challenges añade `rematches` (retos perdidos que se pueden vengar) y `rematch` en pending y accepted.
-- * challenge_compare(partido, rival): medias de los últimos 5 partidos de la temporada (mínimo 3) de los dos, por modalidad.
--   Sale de perf_rows/badge_rows (votación cerrada, k >= 3): nada que no sea ya público. Es orientativa: no liquida nada.
-- * player_challenges y challenge_ranking: bruto ganado y perdido; peor racha, víctimas favoritas y bestias negras.
-- * Aviso `reto_cancelado`: a quien se queda sin reto porque el otro cerró uno distinto (mismo decided_at que el aceptado:
--   challenge_respond escribe los dos en la misma transacción). Catálogo en DOS sitios: notif_params() y KINDS.

alter table public.challenges add column parent_id uuid references public.challenges on delete set null;
create index challenges_parent on public.challenges (parent_id) where parent_id is not null;

-- 1. = 0122 + p_parent.
drop function public.challenge_send(uuid, uuid, text, numeric);
create function public.challenge_send(p_match uuid, p_receiver uuid, p_modality text, p_stake numeric, p_parent uuid default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches%rowtype;
  v_id uuid;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_m from public.matches where id = p_match for update;
  if not found then raise exception 'Partido no encontrado.'; end if;
  if v_m.cancelled then raise exception 'El partido está cancelado.'; end if;
  if v_m.voting_opens_at is null then raise exception 'El partido aún no tiene hora de inicio.'; end if;
  if not public.challenge_open(p_match) then raise exception 'Los retos se cierran al empezar el partido.'; end if;
  if not exists (select 1 from public.challenge_modalities() mo where mo.key = p_modality and mo.key <> 'protagonistas') then
    raise exception 'Modalidad de reto no válida.';
  end if;
  if p_stake is null or p_stake not in (1, 3, 5, 10, 20) then raise exception 'El importe debe ser 1, 3, 5, 10 o 20 €.'; end if;
  if p_receiver is null or p_receiver = v_me then raise exception 'No puedes retarte a ti mismo.'; end if;
  if not public.challenge_eligible(p_match, v_me) then
    raise exception 'Solo pueden retar los jugadores convocados para jugar este partido.';
  end if;
  if not public.challenge_eligible(p_match, p_receiver) then
    raise exception 'Ese jugador no está convocado para jugar este partido.';
  end if;
  -- Revancha: me ganó p_receiver en ese reto (core: basta el resultado, sin recorrer el mercado).
  if p_parent is not null and not exists (
       select 1 from public.challenges c cross join lateral public.challenge_results_core(c.match_id) r
        where c.id = p_parent and r.challenge_id = c.id and r.state = 'win' and r.winner_id = p_receiver
          and v_me in (r.sender_id, r.receiver_id)) then
    raise exception 'La revancha solo la puede pedir quien perdió ese reto, y al mismo rival.';
  end if;
  if exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'accepted'
               and v_me in (c.sender_id, c.receiver_id)) then
    raise exception 'Ya tienes un reto aceptado en este partido.';
  end if;
  if exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'accepted'
               and p_receiver in (c.sender_id, c.receiver_id)) then
    raise exception 'Ese jugador ya tiene un reto aceptado en este partido.';
  end if;
  if exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'pending' and c.sender_id = v_me) then
    raise exception 'Ya tienes una solicitud de reto pendiente en este partido.';
  end if;
  if exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'rejected'
               and c.sender_id = v_me and c.receiver_id = p_receiver) then
    raise exception 'Ese jugador ya rechazó tu reto en este partido.';
  end if;
  if (select count(*) from public.challenges c where c.match_id = p_match and c.sender_id = v_me
        and c.receiver_id = p_receiver) >= 2 then
    raise exception 'Ya has enviado dos solicitudes a ese jugador en este partido.';
  end if;
  perform public.challenge_check_modality(p_match, p_modality, v_me, p_receiver);
  if public.challenge_free_value(v_me, p_match) < p_stake or public.challenge_free_value(p_receiver, p_match) < p_stake then
    raise exception 'Alguno de los dos no tiene valor de mercado suficiente para ese importe.';
  end if;
  insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, rules_version, parent_id)
  values (p_match, v_me, p_receiver, p_modality, p_stake, 2, p_parent) returning id into v_id;
  return v_id;
end $$;
revoke all on function public.challenge_send(uuid, uuid, text, numeric, uuid) from public, anon;
grant execute on function public.challenge_send(uuid, uuid, text, numeric, uuid) to authenticated;

-- = 0124 + rematches y rematch.
create or replace function public.match_challenges(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches%rowtype;
  v_open boolean;
  v_can boolean;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_m from public.matches where id = p_match and published;
  if not found then return null; end if;
  v_open := public.challenge_open(p_match);
  v_can := v_open and public.challenge_eligible(p_match, v_me)
           and not exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'accepted'
                             and v_me in (c.sender_id, c.receiver_id))
           and not exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'pending'
                             and c.sender_id = v_me);
  return jsonb_build_object(
    'open', v_open,
    'can_challenge', v_can,
    'accepted', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', r.challenge_id, 'sender_id', r.sender_id, 'sender_name', ps.display_name,
        'receiver_id', r.receiver_id, 'receiver_name', pr.display_name, 'modality', r.modality, 'stake', r.stake,
        'state', r.state, 'winner_id', r.winner_id, 'metric_a', r.metric_a, 'metric_b', r.metric_b,
        'rematch', c.parent_id is not null)
        order by c.decided_at, r.challenge_id), '[]'::jsonb)
      from public.challenge_results(p_match) r
      join public.challenges c on c.id = r.challenge_id
      join public.players ps on ps.id = r.sender_id
      join public.players pr on pr.id = r.receiver_id),
    'pending', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'sender_id', c.sender_id, 'sender_name', ps.display_name,
        'receiver_id', c.receiver_id, 'receiver_name', pr.display_name, 'modality', c.modality, 'stake', c.stake,
        'incoming', c.receiver_id = v_me, 'rules_version', c.rules_version, 'rematch', c.parent_id is not null,
        'status', case when v_m.cancelled then 'cancelled' when not v_open then 'expired' else 'pending' end)
        order by c.created_at, c.id), '[]'::jsonb)
      from public.challenges c
      join public.players ps on ps.id = c.sender_id
      join public.players pr on pr.id = c.receiver_id
     where c.match_id = p_match and c.status = 'pending' and v_me in (c.sender_id, c.receiver_id)),
    -- Último reto perdido contra cada rival, sin revancha ya aceptada. La app cruza con `rivals`; valida challenge_send.
    'rematches', case when v_can and exists (select 1 from public.challenges c where c.status = 'accepted' and v_me in (c.sender_id, c.receiver_id))
      then (select coalesce(jsonb_agg(jsonb_build_object('id', x.challenge_id, 'rival_id', x.winner_id, 'modality', x.modality,
                     'stake', x.stake, 'jornada', x.jornada) order by x.played_on desc, x.challenge_id), '[]'::jsonb)
              from (select distinct on (r.winner_id) r.challenge_id, r.winner_id, r.modality, r.stake, m.jornada, m.played_on
                      from public.challenge_results_core(null) r join public.matches m on m.id = r.match_id
                     where r.state = 'win' and v_me in (r.sender_id, r.receiver_id) and r.winner_id <> v_me
                       and not exists (select 1 from public.challenges h where h.parent_id = r.challenge_id and h.status = 'accepted')
                     order by r.winner_id, m.played_on desc, m.jornada desc nulls first, m.id desc) x)
      else '[]'::jsonb end,
    'rivals', (with b as materialized (select * from public.challenge_bases(p_match))
      select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'display_name', p.display_name,
        -- Modalidades posibles entre los dos: posición registrada e histórico suficiente.
        'modalities', (select coalesce(jsonb_agg(mo.key), '[]'::jsonb) from public.challenge_modalities() mo
                        where mo.key <> 'protagonistas'
                          and public.challenge_has_pos(v_me, mo.pos) and public.challenge_has_pos(p.id, mo.pos)
                          and (mo.kind <> 'mejora' or (select count(*) from b where b.modality = mo.key
                                                          and b.player_id in (v_me, p.id)) = 2)))
        order by p.display_name, p.id), '[]'::jsonb)
      from public.players p
     where v_can and p.id <> v_me and public.challenge_eligible(p_match, p.id)
       and not exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'accepted'
                         and p.id in (c.sender_id, c.receiver_id))
       and not exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'rejected'
                         and c.sender_id = v_me and c.receiver_id = p.id)
       -- Mismo límite que challenge_send: dos solicitudes por pareja y partido.
       and (select count(*) from public.challenges c where c.match_id = p_match and c.sender_id = v_me and c.receiver_id = p.id) < 2));
end $$;
revoke all on function public.match_challenges(uuid) from public, anon;
grant execute on function public.match_challenges(uuid) to authenticated;

-- 2. Una fila por modalidad y jugador (mine = yo) solo con 3 partidos o más. low_wins null = la media no indica ventaja
--    ('mejora' se mide contra uno mismo). trend = signo de la pendiente.
create function public.challenge_compare(p_match uuid, p_rival uuid)
returns table (modality text, mine boolean, n int, media numeric, trend int, low_wins boolean)
language plpgsql stable security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
  with pr as materialized (
    select r.player_id, r.match_id, r.ord, r.score, r.mvp, r.vaya, r.pos, r.neg
      from public.matches m
      left join lateral public.season_of(m.played_on) s on true
      join public.perf_rows() r on r.match_id <> m.id and r.played_on <= m.played_on
                               and coalesce(r.played_on >= s.lo and r.played_on < s.hi, true)
     where m.id = p_match and m.published and r.player_id in (v_me, p_rival)
  ), br as materialized (select * from public.badge_rows() b where b.target_id in (v_me, p_rival)
  ), mk as materialized (select s.player_id, s.match_id, s.delta from public.market_moves_sport(null) s where s.player_id in (v_me, p_rival)
  ), v as (
    select mo.key, mo.kind, mo.low_wins, pr.player_id, pr.ord, x.val,
           row_number() over (partition by mo.key, pr.player_id order by pr.ord desc) i
      from pr cross join public.challenge_modalities() mo
      left join public.match_reports mr on mr.match_id = pr.match_id and mr.player_id = pr.player_id
      cross join lateral (select case
        when mo.key = 'paquetes' or mo.kind = 'mejora' then pr.score
        when mo.key = 'egos' then pr.pos
        when mo.key = 'conos' then pr.neg
        when mo.key = 'popularidad' then pr.mvp::int
        when mo.key = 'desgraciados' then pr.vaya::int
        when mo.badge is not null then
          coalesce((select br.n from br where br.match_id = pr.match_id and br.target_id = pr.player_id and br.badge_key = mo.badge), 0)
        when mr.player_id is null then null
        when mo.key = 'millonarios' then (select mk.delta from mk where mk.match_id = pr.match_id and mk.player_id = pr.player_id)
        when mo.key = 'killers' then mr.goals
        when mo.key = 'camareros' then mr.assists
        when mo.key = 'lenadores' then case when mr.yellow_cards >= 2 then 3 else mr.yellow_cards + 4 * mr.red_card::int end
        end::numeric val) x
     where mo.key <> 'protagonistas' and x.val is not null
  )
  select v.key, v.player_id = v_me, count(*)::int, round(avg(v.val), 2),
         coalesce(sign(regr_slope(v.val::float8, v.ord::float8)), 0)::int,
         case when v.kind <> 'mejora' then v.low_wins end
    from v where v.i <= 5
   group by v.key, v.kind, v.low_wins, v.player_id having count(*) >= 3;
end $$;
revoke all on function public.challenge_compare(uuid, uuid) from public, anon;
grant execute on function public.challenge_compare(uuid, uuid) to authenticated;

-- 3. = 0090 + brutos, peor racha, víctimas, bestias negras y rematch en el historial.
create or replace function public.player_challenges(p_player uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v record;
  v_cur text;
  v_n int := 0;
  v_best int := 0;
  v_run int := 0;
  v_worst int := 0;
  v_lrun int := 0;
  v_rows jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  -- challenge_player_rows() una sola vez por llamada.
  v_rows := (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from public.challenge_player_rows() x where x.player_id = p_player);
  for v in select r.result from jsonb_to_recordset(v_rows) r(result text, match_id uuid) join public.matches m on m.id = r.match_id
            where r.result in ('win', 'draw', 'loss')
            order by m.played_on, m.jornada nulls last, m.id loop
    if v.result is distinct from v_cur then v_cur := v.result; v_n := 0; end if;
    v_n := v_n + 1;
    v_run := case when v.result = 'win' then v_run + 1 else 0 end;
    v_best := greatest(v_best, v_run);
    v_lrun := case when v.result = 'loss' then v_lrun + 1 else 0 end;
    v_worst := greatest(v_worst, v_lrun);
  end loop;
  return (
    with r as (select * from jsonb_to_recordset(v_rows) x(player_id uuid, rival_id uuid, challenge_id uuid, match_id uuid,
                 modality text, stake numeric, state text, result text, delta numeric, metric_own numeric, metric_rival numeric)),
    vs as (select r.rival_id, p.display_name, count(*) filter (where r.result = 'win') w, count(*) filter (where r.result = 'loss') l
             from r join public.players p on p.id = r.rival_id group by r.rival_id, p.display_name)
    select jsonb_build_object(
      'played', count(*) filter (where r.result in ('win', 'draw', 'loss')),
      'wins', count(*) filter (where r.result = 'win'),
      'draws', count(*) filter (where r.result = 'draw'),
      'losses', count(*) filter (where r.result = 'loss'),
      'net', coalesce(sum(r.delta), 0),
      'streak', case when v_cur is null then null else jsonb_build_object('result', v_cur, 'n', v_n) end,
      'best_win_streak', v_best,
      'worst_loss_streak', v_worst,
      'gross_win', coalesce(sum(r.delta) filter (where r.delta > 0), 0),
      'gross_loss', coalesce(-sum(r.delta) filter (where r.delta < 0), 0),
      -- Mínimo 2; con empate en el récord salen todos.
      'victims', (select coalesce(jsonb_agg(jsonb_build_object('rival_id', vs.rival_id, 'rival_name', vs.display_name, 'n', vs.w)
                    order by vs.display_name, vs.rival_id), '[]'::jsonb) from vs where vs.w >= 2 and vs.w = (select max(w) from vs)),
      'nemeses', (select coalesce(jsonb_agg(jsonb_build_object('rival_id', vs.rival_id, 'rival_name', vs.display_name, 'n', vs.l)
                    order by vs.display_name, vs.rival_id), '[]'::jsonb) from vs where vs.l >= 2 and vs.l = (select max(l) from vs)),
      'history', coalesce(jsonb_agg(jsonb_build_object(
          'id', r.challenge_id, 'match_id', r.match_id, 'jornada', m.jornada, 'played_on', m.played_on,
          'opponent', m.opponent, 'rival_id', r.rival_id, 'rival_name', p.display_name, 'modality', r.modality,
          'stake', r.stake, 'state', r.state, 'result', r.result, 'delta', r.delta,
          'metric_own', r.metric_own, 'metric_rival', r.metric_rival,
          'rematch', c.parent_id is not null)
          order by m.played_on desc, m.jornada desc nulls first, m.id desc), '[]'::jsonb),
      'head_to_head', (select coalesce(jsonb_agg(h order by h->>'rival_name'), '[]'::jsonb) from (
          select jsonb_build_object('rival_id', r2.rival_id, 'rival_name', p2.display_name,
                   'played', count(*), 'wins', count(*) filter (where r2.result = 'win'),
                   'draws', count(*) filter (where r2.result = 'draw'),
                   'losses', count(*) filter (where r2.result = 'loss'), 'net', sum(r2.delta)) h
            from r r2 join public.players p2 on p2.id = r2.rival_id
           where r2.result in ('win', 'draw', 'loss')
           group by r2.rival_id, p2.display_name) hh))
      from r
      join public.challenges c on c.id = r.challenge_id
      join public.matches m on m.id = r.match_id
      join public.players p on p.id = r.rival_id);
end $$;
revoke all on function public.player_challenges(uuid) from public, anon;
grant execute on function public.player_challenges(uuid) to authenticated;

-- = 0090 + brutos (cambia el tipo de retorno). La app reordena por victorias con las mismas filas.
drop function public.challenge_ranking();
create function public.challenge_ranking()
returns table (player_id uuid, played int, wins int, draws int, losses int, net numeric,
               gross_win numeric, gross_loss numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
    select r.player_id, count(*)::int, (count(*) filter (where r.result = 'win'))::int,
           (count(*) filter (where r.result = 'draw'))::int, (count(*) filter (where r.result = 'loss'))::int,
           sum(r.delta), coalesce(sum(r.delta) filter (where r.delta > 0), 0), coalesce(-sum(r.delta) filter (where r.delta < 0), 0)
      from public.challenge_player_rows() r
     where r.result in ('win', 'draw', 'loss')
     group by r.player_id
     order by sum(r.delta) desc, count(*) filter (where r.result = 'win') desc, r.player_id;
end $$;
revoke all on function public.challenge_ranking() from public, anon;
grant execute on function public.challenge_ranking() to authenticated;

-- 4. = 0120 + reto_cancelado.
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

-- Interna. Avisa a la parte de la solicitud cancelada que NO está en el reto aceptado; `rival` es la otra. Solo partidos por jugar.
create function public.notif_derive_cancelled(p_player uuid) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_read timestamptz := case when current_setting('rajit.notif_backfill', true) = 'on' then now() end;
  v_n int;
begin
  insert into public.notifications (player_id, kind, match_id, ref_id, params, read_at)
  select q.pid, 'reto_cancelado', c.match_id, c.id, jsonb_build_object('rival', po.display_name), v_read
    from public.challenges c
    join public.matches m on m.id = c.match_id and not m.finished and not m.cancelled
   cross join lateral (values (c.sender_id, c.receiver_id), (c.receiver_id, c.sender_id)) q(pid, oid)
    join public.players p on p.id = q.pid and p.active
    join public.players po on po.id = q.oid
   where c.status = 'cancelled' and (p_player is null or q.pid = p_player)
     and exists (select 1 from public.challenges a where a.match_id = c.match_id and a.status = 'accepted' and a.decided_at = c.decided_at
                    and q.oid in (a.sender_id, a.receiver_id) and q.pid not in (a.sender_id, a.receiver_id))
  on conflict do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- = 0113 + notif_derive_cancelled.
create or replace function public.notif_derive(p_player uuid) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_read timestamptz := case when current_setting('rajit.notif_backfill', true) = 'on' then now() end;
  v_today date := (now() at time zone 'Europe/Madrid')::date;
  v_n int := 0;
  v_k int;
begin
  if p_player is null then
    insert into public.notifications (player_id, kind, match_id, params, read_at)
    select p.id, x.kind, x.mid, x.params, v_read
      from (select 'partido_nuevo' kind, m.id mid,
                   jsonb_build_object('played_on', m.played_on, 'kickoff', m.kickoff, 'venue', m.venue) params
              from public.matches m
             where m.played_on between v_today and v_today + 7 and not m.cancelled and not m.finished
            union all
            select 'partido_cancelado', m.id, '{}'::jsonb from public.matches m
             where m.cancelled and m.played_on >= v_today - 1) x
     cross join public.players p
     where p.active and p.user_id is not null and p.profile_completed
    on conflict do nothing;
    get diagnostics v_k = row_count; v_n := v_n + v_k;
  end if;

  -- Convocatoria (attendance con cuenta): alineación publicada y votación abierta (sin mirar recibos).
  insert into public.notifications (player_id, kind, match_id, read_at)
  select a.player_id, x.kind, m.id, v_read
    from public.matches m
   cross join lateral (values
     ('alineacion', m.published and not m.finished and not m.cancelled and m.played_on >= v_today),
     ('votacion_abierta', m.published and not m.cancelled and m.voting_opens_at <= now() and now() < m.voting_closes_at)
   ) x(kind, ok)
    join public.attendance a on a.match_id = m.id
    join public.players p on p.id = a.player_id and p.active and p.user_id is not null and p.profile_completed
   where x.ok and m.played_on >= v_today - 30 and (p_player is null or a.player_id = p_player)
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- Resultados y Humómetro: solo tras results_visible; filtro barato de "aún sin notificar" antes.
  insert into public.notifications (player_id, kind, match_id, read_at)
  select a.player_id, 'resultados', m.id, v_read
    from public.matches m
    join public.attendance a on a.match_id = m.id
    join public.players p on p.id = a.player_id and p.active and p.user_id is not null and p.profile_completed
   where m.published and not m.cancelled and m.played_on >= v_today - 30 and now() >= m.voting_closes_at
     and (p_player is null or a.player_id = p_player)
     and not exists (select 1 from public.notifications n
                      where n.player_id = a.player_id and n.kind = 'resultados' and n.match_id = m.id)
     and public.results_visible(m.id)
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  insert into public.notifications (player_id, kind, match_id, read_at)
  select e.player_id, 'humometro', m.id, v_read
    from public.match_expectations e
    join public.matches m on m.id = e.match_id
    join public.attendance a on a.match_id = e.match_id and a.player_id = e.player_id and a.role = 'played'
    join public.players p on p.id = e.player_id and p.active and p.user_id is not null and p.profile_completed
   where not m.cancelled and m.played_on >= v_today - 30 and now() >= m.voting_closes_at
     and (p_player is null or e.player_id = p_player)
     and not exists (select 1 from public.notifications n
                      where n.player_id = e.player_id and n.kind = 'humometro' and n.match_id = m.id)
     and public.results_visible(m.id)
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  -- Retos y misiones (0104 generalizado). Misiones con params vacío.
  insert into public.notifications (player_id, kind, match_id, ref_id, params, read_at)
  select c.receiver_id, 'reto_recibido', c.match_id, c.id,
         jsonb_build_object('rival', ps.display_name, 'modality', c.modality, 'stake', c.stake), v_read
    from public.challenges c join public.players ps on ps.id = c.sender_id
   where c.status = 'pending' and (p_player is null or c.receiver_id = p_player)
  union all
  select c.sender_id, 'reto_respondido', c.match_id, c.id,
         jsonb_build_object('rival', pr.display_name, 'modality', c.modality, 'stake', c.stake, 'status', c.status), v_read
    from public.challenges c join public.players pr on pr.id = c.receiver_id
   where c.status in ('accepted', 'rejected') and (p_player is null or c.sender_id = p_player)
  union all
  select ma.player_id, 'mision_asignada', ma.match_id, null, '{}'::jsonb, v_read
    from public.mission_assignments ma join public.matches m on m.id = ma.match_id
   where (p_player is null or ma.player_id = p_player) and not m.finished and not m.cancelled
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  v_n := v_n + public.notif_derive_cancelled(p_player);

  -- Resultado de reto: sin ganador ni estado en params (lo pinta la bandeja con datos propios).
  insert into public.notifications (player_id, kind, match_id, ref_id, params, read_at)
  select q.pid, 'reto_resultado', r.match_id, r.challenge_id,
         jsonb_build_object('rival', po.display_name, 'modality', r.modality, 'stake', r.stake), v_read
    from (select distinct c.match_id from public.challenges c
           cross join lateral (values (c.sender_id), (c.receiver_id)) u(pid)
           where c.status = 'accepted' and (p_player is null or u.pid = p_player)
             and not exists (select 1 from public.notifications n
                              where n.player_id = u.pid and n.kind = 'reto_resultado' and n.ref_id = c.id)) cm
   cross join lateral public.challenge_results(cm.match_id) r
   cross join lateral (values (r.sender_id, r.receiver_id), (r.receiver_id, r.sender_id)) q(pid, oid)
    join public.players po on po.id = q.oid
   where (p_player is null or q.pid = p_player) and r.state <> 'pending_result'
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  insert into public.notifications (player_id, kind, match_id, read_at)
  select r.player_id, 'mision_resultado', r.match_id, v_read
    from (select distinct ma.match_id from public.mission_assignments ma join public.matches m on m.id = ma.match_id
           where (p_player is null or ma.player_id = p_player) and m.finished and not m.cancelled
             and not exists (select 1 from public.notifications n
                              where n.player_id = ma.player_id and n.kind = 'mision_resultado' and n.match_id = ma.match_id)) mm
   cross join lateral public.mission_results(mm.match_id) r
   where (p_player is null or r.player_id = p_player) and r.revealed and r.state in ('completed', 'failed', 'void')
  on conflict do nothing;
  get diagnostics v_k = row_count; v_n := v_n + v_k;

  return v_n;
end $$;
revoke all on function public.notif_params(), public.notif_valid(text, uuid, uuid, uuid), public.notif_derive_cancelled(uuid),
  public.notif_derive(uuid) from public, anon, authenticated;

-- Lo ya cancelado al migrar queda avisado y leído (como en 0120).
do $$
begin
  perform set_config('rajit.notif_backfill', 'on', true);
  perform public.notif_derive_cancelled(null);
  perform set_config('rajit.notif_backfill', 'off', true);
end $$;
