-- 0090 (decidido por el dueño): retos entre jugadores (A2). Transferencia de valor de mercado ficticio.
-- * Tabla `challenges` (RLS sin políticas ni grants): solo se escribe con challenge_send/respond/withdraw, que
--   bloquean el partido (for update) antes de validar; así todas las operaciones de un partido se serializan
--   y se cumple "un reto aceptado por jugador y partido" y "aceptar cancela los pendientes de ambos".
-- * Importes 1/3/5/10 €; al enviar y al aceptar los dos deben valer >= importe (último value_after de
--   market_ledger, 100 si no hay movimientos). Plazo: hasta el inicio (voting_opens_at - 1 h); el pendiente
--   pasado el inicio o en partido cancelado se muestra caducado/cancelado al leer (sin cron).
-- * Resultado DERIVADO (no se guarda): challenge_results(p_match). Notas, chapas y premios (MVP/ÑVP sí/no,
--   nunca recuentos de votos) desde stat_rows(); goles, asistencias y tarjetas desde match_reports;
--   millonarios desde market_moves_sport (sin extras). Votos cruzados entre retadores aceptados (dueño).
--   pending_result hasta terminado + votación cerrada; void si cancelado, alguno no jugó, sin results_visible o
--   sin fila en stat_rows (k). Duelos con informe (killers, camareros, millonarios, protagonistas, lenadores):
--   plazo corto propio = voting_closes_at + challenge_report_grace() (3 días); antes, pending_result; después se
--   resuelven con los informes tal como estén: si falta el de UNO solo, gana el que lo entregó; si faltan los dos,
--   void. Pasado el plazo, con el duelo vivo (challenge_report_locked), set_match_report (0088) y report_edit_open
--   rechazan a los no admin solo lo que afecta a la métrica: killers/lenadores los informes de los dos retadores;
--   camareros/protagonistas/millonarios todo el partido (dependen de informes ajenos). El admin edita y recalcula.
-- * Simetría: al enviar y al aceptar, valor - importes de sus retos aceptados pending_result en OTROS partidos
--   >= importe (challenge_free_value). Límite aceptado: pérdidas deportivas posteriores a la aceptación, en el mismo
--   o en otro partido, con valor cerca de 0 €: el suelo 0 de market_ledger hace que el perdedor pague menos.
-- * Límites conocidos: un admin que participa en un reto puede editar su propio informe; el trigger de convocatorias
--   lee matches sin bloqueo; borrar un jugador borra sus retos en cascada; las métricas de informe son declaradas
--   por el propio jugador.
-- * Límites: una solicitud pendiente enviada por partido y máx. 2 solicitudes por pareja (emisor -> receptor) y
--   partido, contando retiradas.
-- * market_extras (misma firma que 0089): +stake al ganador y -stake al perdedor (source 'challenge').
--   Ciclo evitado: extras -> challenge_results -> market_moves_sport, nunca market_moves.
create table public.challenges (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches on delete cascade,
  sender_id uuid not null references public.players on delete cascade,
  receiver_id uuid not null references public.players on delete cascade,
  modality text not null check (modality in ('paquetes', 'killers', 'camareros', 'egos', 'conos', 'millonarios',
                                             'protagonistas', 'lenadores', 'popularidad', 'desgraciados')),
  stake numeric(4,2) not null check (stake in (1, 3, 5, 10)),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'rejected', 'withdrawn', 'cancelled')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  check (sender_id <> receiver_id)
);
create unique index challenges_one_pending_sent on public.challenges (match_id, sender_id) where status = 'pending';
create index challenges_receiver on public.challenges (match_id, receiver_id);
alter table public.challenges enable row level security;
revoke all on public.challenges from public, anon, authenticated;

create function public.challenge_eligible(p_match uuid, p_player uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.matches m join public.players p on p.id = p_player
     where m.id = p_match and m.published and not m.finished and not m.cancelled
       and p.active and not p.pending and p.user_id is not null and p.profile_completed
       and coalesce((select a.role = 'played' from public.attendance a where a.match_id = p_match and a.player_id = p_player),
                    exists (select 1 from public.match_signups s
                             where s.match_id = p_match and s.player_id = p_player
                               and s.signup_role = 'player' and s.status in ('approved', 'attended'))))
$$;
revoke execute on function public.challenge_eligible(uuid, uuid) from public, anon, authenticated;

create function public.challenge_open(p_match uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select m.published and not m.finished and not m.cancelled and now() < m.voting_opens_at - interval '1 hour'
                     from public.matches m where m.id = p_match), false)
$$;
revoke execute on function public.challenge_open(uuid) from public, anon, authenticated;

create function public.challenge_value(p_player uuid) returns numeric
language sql stable security definer set search_path = '' as $$
  select coalesce((select l.value_after from public.market_ledger(null) l where l.player_id = p_player
                    order by l.played_on desc, l.jornada desc nulls first, l.match_id desc limit 1), 100)
$$;
revoke execute on function public.challenge_value(uuid) from public, anon, authenticated;

-- Constante central: plazo de los duelos con informe tras el cierre de la votación.
create function public.challenge_report_grace() returns interval
language sql immutable set search_path = '' as $$ select interval '3 days' $$;
revoke execute on function public.challenge_report_grace() from public, anon, authenticated;

-- Resultado derivado. stat_rows, match_reports y market_moves_sport se calculan una sola vez por llamada
-- (CTE materializadas; market_moves_sport solo se evalúa si hay algún duelo millonarios).
create function public.challenge_results(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable security definer set search_path = '' as $$
  with c as materialized (
    select c.id, c.match_id, c.sender_id, c.receiver_id, c.modality, c.stake, m.cancelled, m.finished,
           m.finished and now() >= m.voting_closes_at closed,
           now() >= m.voting_closes_at + public.challenge_report_grace() due,
           c.modality in ('killers', 'camareros', 'millonarios', 'protagonistas', 'lenadores') rep,
           public.results_visible(m.id) vis
      from public.challenges c join public.matches m on m.id = c.match_id
     where c.status = 'accepted' and (p_match is null or c.match_id = p_match)
  ), sr as materialized (
    select s.match_id, s.target_id, s.avg_score, s.pos_badges, s.neg_badges, s.mvp, s.vaya_dia
      from public.stat_rows() s where s.match_id in (select c.match_id from c)
  ), rp as materialized (
    select r.match_id, r.player_id, r.goals, r.assists, r.yellow_cards, r.red_card
      from public.match_reports r where r.match_id in (select c.match_id from c)
  ), mil as materialized (
    select s.match_id, s.player_id, sum(s.delta) d from public.market_moves_sport(null) s
     where s.match_id in (select c.match_id from c where c.modality = 'millonarios') group by s.match_id, s.player_id
  ), x as (
    select c.*,
           exists (select 1 from public.attendance a where a.match_id = c.match_id and a.player_id = c.sender_id and a.role = 'played') pa,
           exists (select 1 from public.attendance a where a.match_id = c.match_id and a.player_id = c.receiver_id and a.role = 'played') pb,
           v.ks, v.ma, v.mb, v.ra, v.rb
      from c
      -- k por retador: sin fila en stat_rows de AMBOS (>= k valoraciones) el reto es nulo en toda modalidad.
      cross join lateral (
        select count(s.target_id) = 2 ks, max(w.met) filter (where w.i = 1) ma, max(w.met) filter (where w.i = 2) mb,
               bool_or(r.player_id is not null) filter (where w.i = 1) ra, bool_or(r.player_id is not null) filter (where w.i = 2) rb
          from (values (1, c.sender_id), (2, c.receiver_id)) w0(i, pid)
          left join sr s on s.match_id = c.match_id and s.target_id = w0.pid
          left join rp r on r.match_id = c.match_id and r.player_id = w0.pid
          cross join lateral (select w0.i, case
            when c.modality = 'paquetes' then s.avg_score
            when c.modality = 'egos' then s.pos_badges
            when c.modality = 'conos' then s.neg_badges
            when c.modality = 'popularidad' then s.mvp::int
            when c.modality = 'desgraciados' then s.vaya_dia::int
            when r.player_id is null then null
            when c.modality = 'millonarios' then
              (select ml.d from mil ml where ml.match_id = c.match_id and ml.player_id = w0.pid)
            when c.modality = 'killers' then r.goals
            when c.modality = 'camareros' then r.assists
            when c.modality = 'protagonistas' then r.goals + r.assists
            else r.yellow_cards + r.red_card::int end::numeric met) w) v
  )
  select x.id, x.match_id, x.sender_id, x.receiver_id, x.modality, x.stake, st.state,
         case when st.state = 'win' then
           -- Pasado el plazo con un solo informe entregado: gana quien lo entregó.
           case when x.rep and x.ra and not x.rb then x.sender_id
                when x.rep and x.rb and not x.ra then x.receiver_id
                when (x.ma > x.mb) = (x.modality in ('conos', 'lenadores', 'desgraciados')) then x.receiver_id
                else x.sender_id end end,
         case when st.state in ('win', 'draw') then x.ma end,
         case when st.state in ('win', 'draw') then x.mb end
    from x
    cross join lateral (
      select case
        when x.cancelled or (x.finished and not (x.pa and x.pb)) then 'void'
        when not x.closed then 'pending_result'
        when not x.vis or not x.ks then 'void'
        when x.rep and not x.due then 'pending_result'
        when x.rep and x.ra <> x.rb then 'win'
        when x.ma is null or x.mb is null then 'void'
        when x.ma = x.mb then 'draw'
        else 'win' end state) st
$$;
revoke execute on function public.challenge_results(uuid) from public, anon, authenticated;

-- Valor libre para un reto nuevo: valor actual menos los importes de sus retos aceptados aún pending_result en otros partidos.
create function public.challenge_free_value(p_player uuid, p_match uuid) returns numeric
language sql stable security definer set search_path = '' as $$
  select public.challenge_value(p_player)
         - coalesce((select sum(r.stake) from public.challenges c
                       cross join lateral public.challenge_results(c.match_id) r
                      where c.status = 'accepted' and c.match_id <> p_match and p_player in (c.sender_id, c.receiver_id)
                        and r.challenge_id = c.id and r.state = 'pending_result'), 0)
$$;
revoke execute on function public.challenge_free_value(uuid, uuid) from public, anon, authenticated;

-- Bloqueo de informes tras el plazo: solo con un duelo de informe aceptado aún vivo (partido terminado, no
-- cancelado, results_visible, ambos retadores played y con fila k en stat_rows) y solo lo que afecta a la métrica:
-- killers/lenadores solo los informes de sus dos retadores; camareros/protagonistas/millonarios todo el partido.
create function public.challenge_report_locked(p_match uuid, p_player uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.challenges c join public.matches m on m.id = c.match_id
     where c.match_id = p_match and c.status = 'accepted'
       and c.modality in ('killers', 'camareros', 'millonarios', 'protagonistas', 'lenadores')
       and (c.modality not in ('killers', 'lenadores') or p_player in (c.sender_id, c.receiver_id))
       and m.finished and not m.cancelled and now() >= m.voting_closes_at + public.challenge_report_grace()
       and public.results_visible(m.id)
       and (select count(*) from public.attendance a where a.match_id = p_match and a.role = 'played'
             and a.player_id in (c.sender_id, c.receiver_id)) = 2
       and (select count(*) from public.stat_rows() s where s.match_id = p_match
             and s.target_id in (c.sender_id, c.receiver_id)) = 2)
$$;
revoke execute on function public.challenge_report_locked(uuid, uuid) from public, anon, authenticated;

-- report_edit_open (misma firma y grants que 0046): false también si el plazo de un reto bloquea mi informe.
create or replace function public.report_edit_open(p_match uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_admin()
      or (not public.report_edit_closed(p_match) and not public.challenge_report_locked(p_match, public.me()))
$$;

-- Una fila por retador y reto aceptado, desde su punto de vista.
create function public.challenge_player_rows()
returns table (player_id uuid, rival_id uuid, challenge_id uuid, match_id uuid, modality text, stake numeric,
               state text, result text, delta numeric, metric_own numeric, metric_rival numeric)
language sql stable security definer set search_path = '' as $$
  select v.pid, v.rival, r.challenge_id, r.match_id, r.modality, r.stake, r.state,
         case when r.state = 'win' then case when r.winner_id = v.pid then 'win' else 'loss' end else r.state end,
         case when r.state = 'win' then case when r.winner_id = v.pid then r.stake else -r.stake end else 0 end,
         v.own, v.riv
    from public.challenge_results(null) r
    cross join lateral (values (r.sender_id, r.receiver_id, r.metric_a, r.metric_b),
                               (r.receiver_id, r.sender_id, r.metric_b, r.metric_a)) v(pid, rival, own, riv)
$$;
revoke execute on function public.challenge_player_rows() from public, anon, authenticated;

create or replace function public.market_extras(p_year int)
returns table (player_id uuid, match_id uuid, source text, ref_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select v.pid, r.match_id, 'challenge', r.challenge_id, v.d
    from public.challenge_results(null) r
    join public.matches m on m.id = r.match_id
    cross join lateral (values (r.winner_id, r.stake),
                               (case when r.winner_id = r.sender_id then r.receiver_id else r.sender_id end, -r.stake)) v(pid, d)
   where r.state = 'win' and m.finished and public.results_visible(m.id)
     and (p_year is null or extract(year from m.played_on) = p_year)
$$;
revoke execute on function public.market_extras(int) from public, anon, authenticated;

create function public.challenge_send(p_match uuid, p_receiver uuid, p_modality text, p_stake numeric) returns uuid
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
  if p_modality is null or p_modality not in ('paquetes', 'killers', 'camareros', 'egos', 'conos', 'millonarios',
                                              'protagonistas', 'lenadores', 'popularidad', 'desgraciados') then
    raise exception 'Modalidad de reto no válida.';
  end if;
  if p_stake is null or p_stake not in (1, 3, 5, 10) then raise exception 'El importe debe ser 1, 3, 5 o 10 €.'; end if;
  if p_receiver is null or p_receiver = v_me then raise exception 'No puedes retarte a ti mismo.'; end if;
  if not public.challenge_eligible(p_match, v_me) then
    raise exception 'Solo pueden retar los jugadores convocados para jugar este partido.';
  end if;
  if not public.challenge_eligible(p_match, p_receiver) then
    raise exception 'Ese jugador no está convocado para jugar este partido.';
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
  if public.challenge_free_value(v_me, p_match) < p_stake or public.challenge_free_value(p_receiver, p_match) < p_stake then
    raise exception 'Alguno de los dos no tiene valor de mercado suficiente para ese importe.';
  end if;
  insert into public.challenges (match_id, sender_id, receiver_id, modality, stake)
  values (p_match, v_me, p_receiver, p_modality, p_stake) returning id into v_id;
  return v_id;
end $$;

create function public.challenge_respond(p_id uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_c public.challenges%rowtype;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_accept is null then raise exception 'Indica si aceptas o rechazas el reto.'; end if;
  select c.match_id into v_c.match_id from public.challenges c where c.id = p_id and c.receiver_id = v_me;
  if not found then raise exception 'Reto no encontrado.'; end if;
  perform 1 from public.matches where id = v_c.match_id for update;
  select * into v_c from public.challenges where id = p_id;
  if v_c.status <> 'pending' then raise exception 'Ese reto ya no está pendiente.'; end if;
  if exists (select 1 from public.matches m where m.id = v_c.match_id and m.cancelled) then
    raise exception 'El partido está cancelado.';
  end if;
  if not public.challenge_open(v_c.match_id) then raise exception 'Los retos se cierran al empezar el partido.'; end if;
  if not p_accept then
    update public.challenges set status = 'rejected', decided_at = now() where id = p_id;
    return;
  end if;
  if not (public.challenge_eligible(v_c.match_id, v_c.sender_id) and public.challenge_eligible(v_c.match_id, v_me)) then
    raise exception 'Alguno de los dos ya no está convocado para jugar este partido.';
  end if;
  if exists (select 1 from public.challenges c where c.match_id = v_c.match_id and c.status = 'accepted'
               and (c.sender_id in (v_c.sender_id, v_me) or c.receiver_id in (v_c.sender_id, v_me))) then
    raise exception 'Alguno de los dos ya tiene un reto aceptado en este partido.';
  end if;
  -- Serializa aceptaciones del mismo jugador en partidos distintos (el valor libre mira otros partidos).
  -- Siempre partido -> jugadores en orden de id: sin ciclos de bloqueo.
  perform 1 from public.players where id in (v_c.sender_id, v_me) order by id for no key update;
  if public.challenge_free_value(v_c.sender_id, v_c.match_id) < v_c.stake or public.challenge_free_value(v_me, v_c.match_id) < v_c.stake then
    raise exception 'Alguno de los dos no tiene valor de mercado suficiente para ese importe.';
  end if;
  update public.challenges set status = 'accepted', decided_at = now() where id = p_id;
  update public.challenges c set status = 'cancelled', decided_at = now()
   where c.match_id = v_c.match_id and c.status = 'pending' and c.id <> p_id
     and (c.sender_id in (v_c.sender_id, v_me) or c.receiver_id in (v_c.sender_id, v_me));
end $$;

create function public.challenge_withdraw(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_match uuid;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select c.match_id into v_match from public.challenges c where c.id = p_id and c.sender_id = v_me;
  if not found then raise exception 'Reto no encontrado.'; end if;
  perform 1 from public.matches where id = v_match for update;
  update public.challenges set status = 'withdrawn', decided_at = now() where id = p_id and status = 'pending';
  if not found then raise exception 'Ese reto ya no está pendiente.'; end if;
end $$;

create function public.match_challenges(p_match uuid) returns jsonb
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
        'state', r.state, 'winner_id', r.winner_id, 'metric_a', r.metric_a, 'metric_b', r.metric_b)
        order by c.decided_at, r.challenge_id), '[]'::jsonb)
      from public.challenge_results(p_match) r
      join public.challenges c on c.id = r.challenge_id
      join public.players ps on ps.id = r.sender_id
      join public.players pr on pr.id = r.receiver_id),
    'pending', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'sender_id', c.sender_id, 'sender_name', ps.display_name,
        'receiver_id', c.receiver_id, 'receiver_name', pr.display_name, 'modality', c.modality, 'stake', c.stake,
        'incoming', c.receiver_id = v_me,
        'status', case when v_m.cancelled then 'cancelled' when not v_open then 'expired' else 'pending' end)
        order by c.created_at, c.id), '[]'::jsonb)
      from public.challenges c
      join public.players ps on ps.id = c.sender_id
      join public.players pr on pr.id = c.receiver_id
     where c.match_id = p_match and c.status = 'pending' and v_me in (c.sender_id, c.receiver_id)),
    'rivals', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'display_name', p.display_name)
        order by p.display_name, p.id), '[]'::jsonb)
      from public.players p
     where v_can and p.id <> v_me and public.challenge_eligible(p_match, p.id)
       and not exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'accepted'
                         and p.id in (c.sender_id, c.receiver_id))
       and not exists (select 1 from public.challenges c where c.match_id = p_match and c.status = 'rejected'
                         and c.sender_id = v_me and c.receiver_id = p.id)));
end $$;

create function public.player_challenges(p_player uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v record;
  v_cur text;
  v_n int := 0;
  v_best int := 0;
  v_run int := 0;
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
  end loop;
  return (
    with r as (select * from jsonb_to_recordset(v_rows) x(player_id uuid, rival_id uuid, challenge_id uuid, match_id uuid,
                 modality text, stake numeric, state text, result text, delta numeric, metric_own numeric, metric_rival numeric))
    select jsonb_build_object(
      'played', count(*) filter (where r.result in ('win', 'draw', 'loss')),
      'wins', count(*) filter (where r.result = 'win'),
      'draws', count(*) filter (where r.result = 'draw'),
      'losses', count(*) filter (where r.result = 'loss'),
      'net', coalesce(sum(r.delta), 0),
      'streak', case when v_cur is null then null else jsonb_build_object('result', v_cur, 'n', v_n) end,
      'best_win_streak', v_best,
      'history', coalesce(jsonb_agg(jsonb_build_object(
          'id', r.challenge_id, 'match_id', r.match_id, 'jornada', m.jornada, 'played_on', m.played_on,
          'opponent', m.opponent, 'rival_id', r.rival_id, 'rival_name', p.display_name, 'modality', r.modality,
          'stake', r.stake, 'state', r.state, 'result', r.result, 'delta', r.delta,
          'metric_own', r.metric_own, 'metric_rival', r.metric_rival)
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
      join public.matches m on m.id = r.match_id
      join public.players p on p.id = r.rival_id);
end $$;

create function public.challenge_ranking()
returns table (player_id uuid, played int, wins int, draws int, losses int, net numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
    select r.player_id, count(*)::int, (count(*) filter (where r.result = 'win'))::int,
           (count(*) filter (where r.result = 'draw'))::int, (count(*) filter (where r.result = 'loss'))::int,
           sum(r.delta)
      from public.challenge_player_rows() r
     where r.result in ('win', 'draw', 'loss')
     group by r.player_id
     order by sum(r.delta) desc, count(*) filter (where r.result = 'win') desc, r.player_id;
end $$;

revoke execute on function public.challenge_send(uuid, uuid, text, numeric), public.challenge_respond(uuid, boolean),
  public.challenge_withdraw(uuid), public.match_challenges(uuid), public.player_challenges(uuid),
  public.challenge_ranking() from public, anon;
grant execute on function public.challenge_send(uuid, uuid, text, numeric), public.challenge_respond(uuid, boolean),
  public.challenge_withdraw(uuid), public.match_challenges(uuid), public.player_challenges(uuid),
  public.challenge_ranking() to authenticated;
