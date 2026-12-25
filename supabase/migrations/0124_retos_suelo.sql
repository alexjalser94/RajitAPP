-- RajitAPP 0124 (v1.0.24): el reto v2 conserva el dinero con el suelo de 0 €, y arreglos de retos y del Humómetro.
-- * Retos rules_version 2: primero el deporte del partido, luego la transferencia = min(apuesta, valor del perdedor
--   tras el deporte) y después el resto (misiones, objetivos, Humómetro), cada paso con suelo 0. El ganador cobra
--   exactamente lo que paga el perdedor. Los retos v1 y los partidos sin reto v2 siguen con UN suelo sobre la suma.
-- * market_run() es el único cálculo: recorre los partidos en orden (lo que paga uno depende de lo cobrado antes) y da
--   el libro (challenge_id null) y el importe efectivo de cada reto v2. market_ledger y market_moves salen de ahí.
-- * challenge_results() = challenge_results_core() (resultado, con la apuesta) + `stake` efectivo en los v2 ganados: así
--   player_challenges, match_challenges, challenge_ranking, prensa, avisos y trofeos muestran lo que se movió.
--   Solo ejecuta market_run si hay algún v2 ganado. Sin recursión: market_run usa core y market_extras_other, NUNCA
--   challenge_results, market_extras, market_moves ni market_ledger.
-- * market_run(año) parte de 100 € el 1 de enero, como market_ledger(año); el importe que se muestra es el de null.
-- * 'millonarios' v2 depende de notas: exige >= 5 valoraciones por retador (si no, void y no bloquea informes).
-- * match_challenges no ofrece como rival a quien ya recibió dos solicitudes mías en el partido.
-- * challenge_open: cerrado también si el partido ya tiene algún recibo. Si el admin mueve el inicio al futuro tras
--   haberse votado, ni pronósticos ni retos se reabren (match_live_results ya enseñó resultados).
-- * Humómetro sin ninguna nota real: precision y h100 null, no 0.

-- 1. Resultado del reto con la apuesta pactada (= challenge_results de 0122 + mínimo de 5 en millonarios v2).
create function public.challenge_results_core(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable security definer set search_path = '' as $$
  with c as materialized (
    select c.id, c.match_id, c.sender_id, c.receiver_id, c.modality, c.stake, c.rules_version, c.base_a, c.base_b,
           mo.badge, mo.low_wins, c.rules_version >= 2 and (mo.kind <> 'informe' or mo.key = 'millonarios') min5, m.cancelled, m.finished,
           m.finished and now() >= m.voting_closes_at closed,
           now() >= m.voting_closes_at + public.challenge_report_grace() due,
           mo.kind = 'informe' rep,
           public.results_visible(m.id) vis
      from public.challenges c join public.matches m on m.id = c.match_id
      join public.challenge_modalities() mo on mo.key = c.modality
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
  ), br as materialized (
    select b.match_id, b.target_id, b.badge_key, b.n from public.badge_rows() b
     where b.match_id in (select c.match_id from c where c.badge is not null)
  ), nr as materialized (
    select t.match_id, t.target_id from public.target_scores(p_match) t
     where t.kind = 'player' and t.n_ratings >= 5 and t.match_id in (select c.match_id from c where c.min5)
  ), x as (
    select c.*,
           not c.min5 or (select count(*) from nr where nr.match_id = c.match_id and nr.target_id in (c.sender_id, c.receiver_id)) = 2 k5,
           exists (select 1 from public.attendance a where a.match_id = c.match_id and a.player_id = c.sender_id and a.role = 'played') pa,
           exists (select 1 from public.attendance a where a.match_id = c.match_id and a.player_id = c.receiver_id and a.role = 'played') pb,
           v.ks, v.ma, v.mb, v.ra, v.rb
      from c
      -- k por retador: sin fila en stat_rows de AMBOS (>= k valoraciones) el reto es nulo en toda modalidad.
      cross join lateral (
        select count(s.target_id) = 2 ks, max(w.met) filter (where w.i = 1) ma, max(w.met) filter (where w.i = 2) mb,
               bool_or(r.player_id is not null) filter (where w.i = 1) ra, bool_or(r.player_id is not null) filter (where w.i = 2) rb
          from (values (1, c.sender_id, c.base_a), (2, c.receiver_id, c.base_b)) w0(i, pid, base)
          left join sr s on s.match_id = c.match_id and s.target_id = w0.pid
          left join rp r on r.match_id = c.match_id and r.player_id = w0.pid
          cross join lateral (select w0.i, case
            when c.modality = 'paquetes' then s.avg_score
            when c.modality = 'egos' then s.pos_badges
            when c.modality = 'conos' then s.neg_badges
            when c.modality = 'popularidad' then s.mvp::int
            when c.modality = 'desgraciados' then s.vaya_dia::int
            when c.modality in ('callando', 'ave_fenix') then s.avg_score - w0.base
            when c.badge is not null then
              coalesce((select b.n from br b where b.match_id = c.match_id and b.target_id = w0.pid and b.badge_key = c.badge), 0)
            when r.player_id is null then null
            when c.modality = 'millonarios' then
              (select ml.d from mil ml where ml.match_id = c.match_id and ml.player_id = w0.pid)
            when c.modality = 'killers' then r.goals
            when c.modality = 'camareros' then r.assists
            when c.modality = 'protagonistas' then r.goals + r.assists
            when c.rules_version >= 2 then case when r.yellow_cards >= 2 then 3 else r.yellow_cards + 4 * r.red_card::int end
            else r.yellow_cards + r.red_card::int end::numeric met) w) v
  )
  select x.id, x.match_id, x.sender_id, x.receiver_id, x.modality, x.stake, st.state,
         case when st.state = 'win' then
           -- Pasado el plazo con un solo informe entregado: gana quien lo entregó.
           case when x.rep and x.ra and not x.rb then x.sender_id
                when x.rep and x.rb and not x.ra then x.receiver_id
                when (x.ma > x.mb) = x.low_wins then x.receiver_id
                else x.sender_id end end,
         case when st.state in ('win', 'draw') then x.ma end,
         case when st.state in ('win', 'draw') then x.mb end
    from x
    cross join lateral (
      select case
        when x.cancelled or (x.finished and not (x.pa and x.pb)) then 'void'
        when not x.closed then 'pending_result'
        when not x.vis or not x.ks or not x.k5 then 'void'
        when x.rep and not x.due then 'pending_result'
        when x.rep and x.ra <> x.rb then 'win'
        when x.ma is null or x.mb is null then 'void'
        when x.ma = x.mb then 'draw'
        else 'win' end state) st
$$;
revoke all on function public.challenge_results_core(uuid) from public, anon, authenticated;

-- 2. Extras que no son retos (= 0123 sin la rama 'challenge').
create function public.market_extras_other(p_year int)
returns table (player_id uuid, match_id uuid, source text, ref_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select r.player_id, r.match_id, 'mission', r.assignment_id, r.reward
    from public.mission_results(null) r
    join public.matches m on m.id = r.match_id
   -- revealed = terminado, no cancelado y results_visible (calculado una vez por partido).
   where r.state = 'completed' and r.revealed and r.reward > 0
     and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  -- 0103: pago de objetivos (0102). Lee una TABLA (goal_settle borra las filas de su temporada antes de medir):
  -- sin recursión market_extras -> objetivos -> market_ledger.
  select s.player_id, s.match_id, 'goal', s.id, s.total
    from public.season_goal_settlements s
    join public.matches m on m.id = s.match_id
   where s.total <> 0 and m.finished and not m.cancelled
     and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  -- 0123: Humómetro (solo reglas v2 con nota real). perf_rows directa, una vez por llamada, y no humo_rows (más cara);
  -- mismo importe que humo_rows.delta (lo exige humometro_test.sql). No toca el mercado: sin recursión.
  select e.player_id, e.match_id, 'humo', e.match_id, z.d
    from public.match_expectations e
    join public.matches m on m.id = e.match_id and m.published and m.finished
    join public.perf_rows() p on p.match_id = e.match_id and p.player_id = e.player_id
    cross join lateral (select public.humo_delta(p.score - e.rating) d) z
   where e.rules_version >= 2 and z.d <> 0
     and (p_year is null or extract(year from m.played_on) = p_year)
$$;
revoke all on function public.market_extras_other(int) from public, anon, authenticated;

-- 3. Pasada única del mercado.
create function public.market_run(p_year int)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, value_after numeric,
               avg_score numeric, challenge_id uuid, paid numeric)
language plpgsql stable security definer set search_path = '' as $$
declare
  v record;
  v_sid smallint;
  v_match uuid;
  v_vals jsonb := '{}';  -- valor actual por jugador (sin clave = 100)
  v_net jsonb := '{}';   -- cobrado o pagado en retos v2 del partido en curso
  v_val numeric(10,2);
  v_paid numeric(10,2);
begin
  for v in
    with w as materialized (
      select r.challenge_id, r.match_id, r.stake, c.rules_version >= 2 v2, r.winner_id win,
             case when r.winner_id = r.sender_id then r.receiver_id else r.sender_id end los
        from public.challenge_results_core(null) r
        join public.challenges c on c.id = r.challenge_id
        join public.matches m on m.id = r.match_id
       where r.state = 'win' and (p_year is null or extract(year from m.played_on) = p_year)
    ), o as (
      select e.player_id, e.match_id, sum(e.delta) d
        from (select x.player_id, x.match_id, x.delta from public.market_extras_other(p_year) x
              union all
              select u.pid, w.match_id, u.d from w
               cross join lateral (values (w.win, w.stake), (w.los, -w.stake)) u(pid, d) where not w.v2) e
       group by e.player_id, e.match_id
    ), mv as materialized (
      select z.*, (z.match_id, z.player_id) in (select w.match_id, w.win from w where w.v2
                                                union all select w.match_id, w.los from w where w.v2) v2
        from (select coalesce(s.player_id, o.player_id) player_id, coalesce(s.match_id, o.match_id) match_id,
                     coalesce(s.delta, 0) sport, coalesce(o.d, 0) rest, s.avg_score
                from public.market_moves_sport(p_year) s
                full join o on o.player_id = s.player_id and o.match_id = s.match_id) z
    ), st as (
      select mv.match_id, 1 stage, mv.player_id, null::uuid rival, null::uuid challenge_id, mv.sport amount,
             null::numeric total, null::numeric avg_score from mv where mv.v2
      union all
      select w.match_id, 2, w.los, w.win, w.challenge_id, w.stake, null, null from w where w.v2
      union all
      select mv.match_id, 3, mv.player_id, null, null, case when mv.v2 then mv.rest else mv.sport + mv.rest end,
             mv.sport + mv.rest, mv.avg_score from mv
    )
    select st.*, m.jornada::int jor, m.played_on pon, sw.id sid
      from st
      join public.matches m on m.id = st.match_id and m.published and m.finished and not m.cancelled
      left join public.season_windows() sw on m.played_on >= sw.lo and m.played_on < sw.hi
     order by m.played_on, m.jornada nulls last, m.id, st.stage, st.challenge_id, st.player_id
  loop
    if v.sid is distinct from v_sid then v_vals := '{}'; v_sid := v.sid; end if;
    if v.match_id is distinct from v_match then v_net := '{}'; v_match := v.match_id; end if;
    v_val := coalesce((v_vals->>v.player_id::text)::numeric, 100);
    player_id := v.player_id; match_id := v.match_id; jornada := v.jor; played_on := v.pon;
    if v.stage = 2 then
      v_paid := least(v.amount, v_val);
      v_vals := v_vals || jsonb_build_object(v.player_id::text, v_val - v_paid,
                                             v.rival::text, coalesce((v_vals->>v.rival::text)::numeric, 100) + v_paid);
      v_net := v_net || jsonb_build_object(v.player_id::text, coalesce((v_net->>v.player_id::text)::numeric, 0) - v_paid,
                                           v.rival::text, coalesce((v_net->>v.rival::text)::numeric, 0) + v_paid);
      delta := -v_paid; value_after := v_val - v_paid; avg_score := null; challenge_id := v.challenge_id; paid := v_paid;
      return next;
      continue;
    end if;
    v_val := greatest(0, v_val + v.amount);
    v_vals := v_vals || jsonb_build_object(v.player_id::text, v_val);
    if v.stage = 3 then
      delta := v.total + coalesce((v_net->>v.player_id::text)::numeric, 0); value_after := v_val;
      avg_score := v.avg_score; challenge_id := null; paid := null;
      return next;
    end if;
  end loop;
end $$;
revoke all on function public.market_run(int) from public, anon, authenticated;

create or replace function public.market_ledger(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, value_after numeric, avg_score numeric)
language sql stable security definer set search_path = '' as $$
  select x.player_id, x.match_id, x.jornada, x.played_on, x.delta, x.value_after, x.avg_score
    from public.market_run(p_year) x where x.challenge_id is null
   order by x.player_id, x.played_on, x.jornada nulls last, x.match_id
$$;
revoke all on function public.market_ledger(int) from public, anon, authenticated;

create or replace function public.market_moves(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, avg_score numeric)
language sql stable security definer set search_path = '' as $$
  select x.player_id, x.match_id, x.jornada, x.played_on, x.delta, x.avg_score
    from public.market_run(p_year) x where x.challenge_id is null
$$;
revoke all on function public.market_moves(int) from public, anon, authenticated;

-- 4. Resultado con el importe efectivo (misma firma).
create or replace function public.challenge_results(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable security definer set search_path = '' as $$
  with r as materialized (select * from public.challenge_results_core(p_match)
  ), s as materialized (
    select x.challenge_id, x.paid from public.market_run(null) x
     where x.challenge_id is not null
       and exists (select 1 from r join public.challenges c on c.id = r.challenge_id where r.state = 'win' and c.rules_version >= 2)
  )
  select r.challenge_id, r.match_id, r.sender_id, r.receiver_id, r.modality, coalesce(s.paid, r.stake), r.state, r.winner_id,
         r.metric_a, r.metric_b
    from r left join s on s.challenge_id = r.challenge_id
$$;
revoke all on function public.challenge_results(uuid) from public, anon, authenticated;

-- Detalle por origen (= 0123): la rama 'challenge' lleva ya el importe efectivo.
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
  union all
  select * from public.market_extras_other(p_year)
$$;
revoke all on function public.market_extras(int) from public, anon, authenticated;

-- = 0109 con core y sin evaluar los retos ya fuera de plazo (no pueden estar pendientes): costaba un cálculo por reto jugado.
create or replace function public.challenge_free_value(p_player uuid, p_match uuid) returns numeric
language sql stable security definer set search_path = '' as $$
  with sw as (
    select coalesce(max(lo), '-infinity'::date) lo, coalesce(max(hi), 'infinity'::date) hi from public.season_of(coalesce((select m.played_on from public.matches m where m.id = p_match), current_date))
  )
  select coalesce((select l.value_after from public.market_ledger(null) l join sw on l.played_on >= sw.lo and l.played_on < sw.hi
                    where l.player_id = p_player
                    order by l.played_on desc, l.jornada desc nulls first, l.match_id desc limit 1), 100)
         - coalesce((select sum(r.stake) from public.challenges c
                       join public.matches cm on cm.id = c.match_id
                       join sw on cm.played_on >= sw.lo and cm.played_on < sw.hi
                       cross join lateral public.challenge_results_core(c.match_id) r
                      where c.status = 'accepted' and (not cm.finished or now() < cm.voting_closes_at + public.challenge_report_grace())
                        and c.match_id <> p_match and p_player in (c.sender_id, c.receiver_id)
                        and r.challenge_id = c.id and r.state = 'pending_result'), 0)
$$;
revoke all on function public.challenge_free_value(uuid, uuid) from public, anon, authenticated;

-- = 0090; un millonarios v2 anulado por falta de valoraciones no bloquea informes.
create or replace function public.challenge_report_locked(p_match uuid, p_player uuid) returns boolean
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
             and s.target_id in (c.sender_id, c.receiver_id)) = 2
       and (c.rules_version = 1 or c.modality <> 'millonarios'
            or (select count(*) from public.target_scores(p_match) t where t.kind = 'player' and t.n_ratings >= 5
                  and t.target_id in (c.sender_id, c.receiver_id)) = 2))
$$;
revoke all on function public.challenge_report_locked(uuid, uuid) from public, anon, authenticated;

-- 5. = 0122 + límite de dos solicitudes en `rivals` y rules_version en `pending` (la app avisa de la regla del suelo).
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
        'state', r.state, 'winner_id', r.winner_id, 'metric_a', r.metric_a, 'metric_b', r.metric_b)
        order by c.decided_at, r.challenge_id), '[]'::jsonb)
      from public.challenge_results(p_match) r
      join public.challenges c on c.id = r.challenge_id
      join public.players ps on ps.id = r.sender_id
      join public.players pr on pr.id = r.receiver_id),
    'pending', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'sender_id', c.sender_id, 'sender_name', ps.display_name,
        'receiver_id', c.receiver_id, 'receiver_name', pr.display_name, 'modality', c.modality, 'stake', c.stake,
        'incoming', c.receiver_id = v_me, 'rules_version', c.rules_version,
        'status', case when v_m.cancelled then 'cancelled' when not v_open then 'expired' else 'pending' end)
        order by c.created_at, c.id), '[]'::jsonb)
      from public.challenges c
      join public.players ps on ps.id = c.sender_id
      join public.players pr on pr.id = c.receiver_id
     where c.match_id = p_match and c.status = 'pending' and v_me in (c.sender_id, c.receiver_id)),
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

-- = 0113; el importe efectivo encarece challenge_results: una llamada en total y no una por aviso sin leer.
create or replace function public.my_notifications_v2()
returns table (id uuid, kind text, match_id uuid, ref_id uuid, opponent text, played_on date, info jsonb)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;

  perform public.notif_derive(v_me);

  -- challenge_results una sola vez (y solo si hay algún resultado de reto sin leer); mission_results, una por fila.
  return query
  with cr as materialized (select * from public.challenge_results(null))
  select x.id, x.kind, x.match_id, x.ref_id, x.opponent, x.played_on, x.info from (
    select n.id, n.kind, n.match_id, n.ref_id, m.opponent, m.played_on, n.created_at,
           case
             when n.kind in ('reto_recibido', 'reto_respondido') then
               (select jsonb_build_object('rival', p.display_name, 'modality', c.modality, 'stake', c.stake, 'status', c.status)
                  from public.challenges c join public.players p
                    on p.id = case when c.sender_id = v_me then c.receiver_id else c.sender_id end
                 where c.id = n.ref_id and v_me in (c.sender_id, c.receiver_id)
                   and c.status = case when n.kind = 'reto_recibido' then 'pending' else c.status end
                   and (n.kind = 'reto_recibido' or c.status in ('accepted', 'rejected')))
             when n.kind = 'reto_resultado' then
               (select jsonb_build_object('rival', p.display_name, 'modality', r.modality, 'stake', r.stake,
                         'status', case when r.state = 'win' then case when r.winner_id = v_me then 'won' else 'lost' end
                                        else r.state end)
                  from cr r join public.players p
                    on p.id = case when r.sender_id = v_me then r.receiver_id else r.sender_id end
                 where r.challenge_id = n.ref_id and r.state <> 'pending_result')
             when n.kind = 'mision_asignada' then
               (select '{}'::jsonb from public.mission_assignments ma
                 where ma.match_id = n.match_id and ma.player_id = v_me and not m.cancelled)
             when n.kind = 'mision_resultado' then
               (select jsonb_build_object('status', r.state) from public.mission_results(n.match_id) r
                 where r.player_id = v_me and r.revealed and r.state in ('completed', 'failed', 'void'))
           end info
      from public.notifications n join public.matches m on m.id = n.match_id
     where n.player_id = v_me and n.read_at is null and n.kind <> 'rajada') x
   where x.info is not null
   order by x.created_at;
end $$;
revoke all on function public.my_notifications_v2() from public, anon;
grant execute on function public.my_notifications_v2() to authenticated;

-- 6. = 0090 + sin recibos. La usan retos, Humómetro (guardar, `state` y `open`) y sus avisos.
create or replace function public.challenge_open(p_match uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select m.published and not m.finished and not m.cancelled and now() < m.voting_opens_at - interval '1 hour'
                          and not exists (select 1 from public.ballots b where b.match_id = m.id)
                     from public.matches m where m.id = p_match), false)
$$;
revoke all on function public.challenge_open(uuid) from public, anon, authenticated;

-- 7. = 0123; sin nota real no hay precisión ni medidor.
create or replace function public.humo_stats(p_season smallint)
returns table (player_id uuid, n int, bias numeric, mae numeric, "precision" numeric, within_pct numeric,
               g_n int, g_exact_pct numeric, g_mae numeric, g_pred int, g_real int,
               a_n int, a_exact_pct numeric, a_mae numeric, a_pred int, a_real int,
               x_n int, x_ok int, eur numeric)
language sql stable security definer set search_path = '' as $$
  select h.player_id,
         count(h.real_rating)::int,
         round(avg(h.exp_rating - h.real_rating), 2),
         round(avg(abs(h.exp_rating - h.real_rating)), 2),
         case when count(h.real_rating) > 0 then round(least(100, greatest(0, 100 * (1 - avg(abs(h.exp_rating - h.real_rating)) / 12))), 2) end,
         round(100.0 * count(*) filter (where abs(h.d_rating) <= (public.humo_params()->>'tol')::numeric)
               / nullif(count(h.real_rating), 0), 2),
         count(h.real_goals)::int,
         round(100.0 * count(*) filter (where h.d_goals = 0) / nullif(count(h.real_goals), 0), 2),
         round(avg(abs(h.d_goals)), 2),
         (sum(h.exp_goals) filter (where h.real_goals is not null))::int,
         sum(h.real_goals)::int,
         count(h.real_assists)::int,
         round(100.0 * count(*) filter (where h.d_assists = 0) / nullif(count(h.real_assists), 0), 2),
         round(avg(abs(h.d_assists)), 2),
         (sum(h.exp_assists) filter (where h.real_assists is not null))::int,
         sum(h.real_assists)::int,
         coalesce(sum(h.x_n), 0)::int, coalesce(sum(h.x_ok), 0)::int, coalesce(sum(h.delta), 0)
    from public.humo_rows() h
    join public.players p on p.id = h.player_id and p.active and not p.pending
   where h.state = 'resolved' and h.season_id = p_season
   group by h.player_id
$$;
revoke all on function public.humo_stats(smallint) from public, anon, authenticated;

create or replace function public.player_humometer(p_player uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_p uuid := coalesce(p_player, public.me());
  v_s smallint;
  v jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.players p where p.id = v_p and p.active and not p.pending) then return null; end if;
  select cs.id into v_s from public.current_season() cs;
  with s as materialized (select * from public.humo_stats(v_s)),
  me as (select * from s where s.player_id = v_p),
  rk as (select * from s where s.n >= (public.humo_params()->>'min_rank')::int),
  ve as (select * from rk where rk.bias > 0 and rk.bias = (select max(bias) from rk)),
  hu as (select * from rk where rk.bias < 0 and rk.bias = (select min(bias) from rk)),
  h as materialized (select * from public.humo_rows(null, v_p) x where x.state = 'resolved' and x.season_id = v_s)
  select jsonb_build_object(
           'season', v_s,
           'n', coalesce((select me.n from me), 0),
           'consolidated', coalesce((select me.n from me), 0) >= (public.humo_params()->>'min_stats')::int,
           'ranked', coalesce((select me.n from me), 0) >= (public.humo_params()->>'min_rank')::int,
           'bias', (select me.bias from me), 'mae', (select me.mae from me),
           'precision', (select me."precision" from me), 'within_pct', (select me.within_pct from me),
           -- H100 sobre el sesgo mostrado: 50 = equilibrado, satura a ±4 puntos.
           'h100', (select case when me.bias is not null then round(least(100, greatest(0, 50 + 50 * me.bias / 4))) end from me),
           -- Suma de los importes por partido (sin el suelo de 0 € de market_ledger).
           'eur', coalesce((select me.eur from me), 0),
           'extras', (select jsonb_build_object('n', me.x_n, 'ok', me.x_ok) from me),
           'goals', (select jsonb_build_object('n', me.g_n, 'exact_pct', me.g_exact_pct, 'mae', me.g_mae,
                                               'pred', me.g_pred, 'real', me.g_real) from me),
           'assists', (select jsonb_build_object('n', me.a_n, 'exact_pct', me.a_exact_pct, 'mae', me.a_mae,
                                                 'pred', me.a_pred, 'real', me.a_real) from me),
           'best', coalesce((select jsonb_agg(jsonb_build_object('match_id', x.match_id, 'jornada', x.jornada,
                                                                 'd_rating', x.d_rating, 'label', x.label) order by x.o)
                               from (select h.*, row_number() over (order by abs(h.d_rating), h.played_on desc) o
                                       from h where h.d_rating is not null) x where x.o <= 3), '[]'),
           'worst', coalesce((select jsonb_agg(jsonb_build_object('match_id', x.match_id, 'jornada', x.jornada,
                                                                  'd_rating', x.d_rating, 'label', x.label) order by x.o)
                                from (select h.*, row_number() over (order by h.d_rating, h.played_on desc) o
                                        from h where h.d_rating < 0) x where x.o <= 3), '[]'),
           'history', coalesce((select jsonb_agg(jsonb_build_object('match_id', h.match_id, 'jornada', h.jornada,
                                                                    'played_on', h.played_on, 'exp_rating', h.exp_rating,
                                                                    'real_rating', h.real_rating, 'd_rating', h.d_rating,
                                                                    'label', h.label, 'delta', h.delta) order by h.played_on desc, h.jornada desc)
                                  from h), '[]'),
           'awards', jsonb_build_object(
             'vendedor', coalesce((select jsonb_agg(ve.player_id order by ve.player_id) from ve
                                    where ve.mae = (select min(y.mae) from ve y)), '[]'),
             'humilde', coalesce((select jsonb_agg(hu.player_id order by hu.player_id) from hu
                                   where hu.mae = (select min(y.mae) from hu y)), '[]'),
             'realista', coalesce((select jsonb_agg(rk.player_id order by rk.player_id) from rk
                                    where rk.mae = (select min(y.mae) from rk y)), '[]')))
    into v;
  return v;
end $$;
revoke all on function public.player_humometer(uuid) from public, anon;
grant execute on function public.player_humometer(uuid) to authenticated;
