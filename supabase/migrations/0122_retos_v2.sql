-- RajitAPP 0122 (v1.0.22): retos v2, núcleo. 16 modalidades nuevas, importe de 20 € y reglas versionadas.
-- * challenges.rules_version: 1 = reglas de 0090 (todo lo anterior, incluidas las solicitudes aún pendientes) y se
--   resuelve EXACTAMENTE igual; 2 = lo que inserta challenge_send desde ahora. Solo cambia 'lenadores': v2 = 3 puntos
--   por doble amarilla (yellow_cards >= 2), si no amarillas + 4 por roja.
-- * challenge_modalities() es la única lista que usan las funciones (el CHECK de la tabla la repite; retos_test.sql
--   exige que coincidan). pos = grupo de card_pos que deben tener registrado AMBOS; badge = badges.key que se cuenta;
--   low_wins = gana el menor; kind = 'voto' | 'informe' (plazo de informes de 0090) | 'chapa' | 'mejora'.
-- * 'chapa': recuento agregado de badge_rows() (votación cerrada, k >= 3); sin esa chapa = 0.
-- * 'mejora': nota del partido - base congelada al aceptar (base_a emisor, base_b receptor), redondeada a 2 decimales
--   como la nota. callando = media de los 5 últimos de la temporada del partido (mínimo 3); ave_fenix = último válido.
-- * La posición se comprueba al enviar y al aceptar; después no cuenta. 'protagonistas' no admite retos nuevos.
-- * v2 y kind <> 'informe' (todo lo que depende de votos): cada retador necesita >= 5 valoraciones en el partido; si
--   no, void. v1, los de informe/mercado y las bases (partidos pasados) siguen con anon_threshold() = 3.
-- * Sin cambios: informe ausente, valor libre, orden de bloqueo partido -> jugadores, firmas y grants.
-- * Batalla de porteros (R19) no existe: la app no registra minutos bajo palos.

alter table public.challenges
  add column rules_version smallint not null default 1 check (rules_version in (1, 2)),
  add column base_a numeric(4,2),
  add column base_b numeric(4,2),
  drop constraint challenges_modality_check,
  drop constraint challenges_stake_check,
  add constraint challenges_modality_check check (modality in
                     ('paquetes', 'killers', 'camareros', 'egos', 'conos', 'millonarios', 'protagonistas', 'lenadores',
                      'popularidad', 'desgraciados', 'callando', 'ave_fenix', 'mago', 'pulmon', 'manos_hierro', 'muro',
                      'masterclass', 'pulpo', 'killer', 'desaparecido', 'mecha_corta', 'dos_zurdos', 'escopeta', 'turra',
                      'mantequilla', 'coladero')),
  add constraint challenges_stake_check check (stake in (1, 3, 5, 10, 20));

create function public.challenge_modalities()
returns table (key text, pos text, badge text, low_wins boolean, kind text)
language sql immutable security definer set search_path = '' as $$
  values ('paquetes', null::text, null::text, false, 'voto'),
         ('killers', null, null, false, 'informe'),
         ('camareros', null, null, false, 'informe'),
         ('egos', null, null, false, 'voto'),
         ('conos', null, null, true, 'voto'),
         ('millonarios', null, null, false, 'informe'),
         ('protagonistas', null, null, false, 'informe'),
         ('lenadores', null, null, true, 'informe'),
         ('popularidad', null, null, false, 'voto'),
         ('desgraciados', null, null, true, 'voto'),
         ('callando', null, null, false, 'mejora'),
         ('ave_fenix', null, null, false, 'mejora'),
         ('mago', null, 'mago', false, 'chapa'),
         ('pulmon', null, 'pulmon', false, 'chapa'),
         ('desaparecido', null, 'desaparecido', true, 'chapa'),
         ('mecha_corta', null, 'mecha_corta', true, 'chapa'),
         ('dos_zurdos', null, 'dos_zurdos', true, 'chapa'),
         ('escopeta', null, 'escopeta', true, 'chapa'),
         ('turra', null, 'turra', true, 'chapa'),
         ('manos_hierro', 'POR', 'manos_hierro', false, 'chapa'),
         ('mantequilla', 'POR', 'mantequilla', true, 'chapa'),
         ('muro', 'DEF', 'muro', false, 'chapa'),
         ('coladero', 'DEF', 'coladero', true, 'chapa'),
         ('masterclass', 'MED', 'masterclass', false, 'chapa'),
         ('pulpo', 'MED', 'pulpo', false, 'chapa'),
         ('killer', 'DEL', 'killer', false, 'chapa')
$$;
revoke all on function public.challenge_modalities() from public, anon, authenticated;

create function public.challenge_has_pos(p_player uuid, p_pos text) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_pos is null or exists (select 1 from public.players p cross join lateral unnest(p.positions) x
                                   where p.id = p_player and public.card_pos(x::text) = p_pos)
$$;
revoke all on function public.challenge_has_pos(uuid, text) from public, anon, authenticated;

-- Referencia de cada jugador para las modalidades 'mejora', sin contar el partido del reto. Sin fila = sin histórico.
create function public.challenge_bases(p_match uuid)
returns table (player_id uuid, modality text, base numeric)
language sql stable security definer set search_path = '' as $$
  with p as materialized (
    select r.player_id, r.score, coalesce(r.played_on >= s.lo and r.played_on < s.hi, true) same_season,
           row_number() over (partition by r.player_id order by r.ord desc) i
      from public.matches m
      left join lateral public.season_of(m.played_on) s on true
      join public.perf_rows() r on r.match_id <> m.id and r.played_on <= m.played_on
     where m.id = p_match
  )
  select p.player_id, 'callando', round(avg(p.score), 2) from p
   where p.i <= 5 and p.same_season group by p.player_id having count(*) >= 3
  union all
  select p.player_id, 'ave_fenix', p.score from p where p.i = 1
$$;
revoke all on function public.challenge_bases(uuid) from public, anon, authenticated;

-- Requisitos de la modalidad para los dos (error en español) y sus bases: la usan enviar y aceptar.
create function public.challenge_check_modality(p_match uuid, p_modality text, p_a uuid, p_b uuid, out base_a numeric, out base_b numeric)
language plpgsql stable security definer set search_path = '' as $$
declare v_mod record;
begin
  select * into v_mod from public.challenge_modalities() mo where mo.key = p_modality;
  if not (public.challenge_has_pos(p_a, v_mod.pos) and public.challenge_has_pos(p_b, v_mod.pos)) then
    raise exception 'Los dos necesitáis tener registrada la posición de esa modalidad.';
  end if;
  if v_mod.kind = 'mejora' then
    select max(b.base) filter (where b.player_id = p_a), max(b.base) filter (where b.player_id = p_b) into base_a, base_b
      from public.challenge_bases(p_match) b where b.modality = p_modality;
    if base_a is null or base_b is null then
      raise exception 'Alguno de los dos no tiene suficientes partidos con nota para esa modalidad.';
    end if;
  end if;
end $$;
revoke all on function public.challenge_check_modality(uuid, text, uuid, uuid) from public, anon, authenticated;

-- = 0090 + rules_version, chapas y mejora.
create or replace function public.challenge_results(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable security definer set search_path = '' as $$
  with c as materialized (
    select c.id, c.match_id, c.sender_id, c.receiver_id, c.modality, c.stake, c.rules_version, c.base_a, c.base_b,
           mo.badge, mo.low_wins, c.rules_version >= 2 and mo.kind <> 'informe' min5, m.cancelled, m.finished,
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

-- = 0090 + catálogo, 20 € y rules_version 2.
create or replace function public.challenge_send(p_match uuid, p_receiver uuid, p_modality text, p_stake numeric) returns uuid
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
  insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, rules_version)
  values (p_match, v_me, p_receiver, p_modality, p_stake, 2) returning id into v_id;
  return v_id;
end $$;

-- = 0090 + requisitos de la modalidad y bases congeladas (tras bloquear a los jugadores).
create or replace function public.challenge_respond(p_id uuid, p_accept boolean) returns void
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
  select k.base_a, k.base_b into v_c.base_a, v_c.base_b
    from public.challenge_check_modality(v_c.match_id, v_c.modality, v_c.sender_id, v_me) k;
  if public.challenge_free_value(v_c.sender_id, v_c.match_id) < v_c.stake or public.challenge_free_value(v_me, v_c.match_id) < v_c.stake then
    raise exception 'Alguno de los dos no tiene valor de mercado suficiente para ese importe.';
  end if;
  update public.challenges set status = 'accepted', decided_at = now(), base_a = v_c.base_a, base_b = v_c.base_b where id = p_id;
  update public.challenges c set status = 'cancelled', decided_at = now()
   where c.match_id = v_c.match_id and c.status = 'pending' and c.id <> p_id
     and (c.sender_id in (v_c.sender_id, v_me) or c.receiver_id in (v_c.sender_id, v_me));
end $$;

-- = 0090 + rivals[].modalities.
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
        'incoming', c.receiver_id = v_me,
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
                         and c.sender_id = v_me and c.receiver_id = p.id)));
end $$;

-- = 0107; coleccionista_retos: 10 modalidades distintas cualesquiera (ahora hay más de 10).
create or replace function public.trophy_status_a8(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with cr as materialized (
    select c.challenge_id, c.modality, c.stake,
           case when c.sender_id = p_player then c.receiver_id else c.sender_id end rival,
           case when c.state = 'draw' then 'd' when c.winner_id = p_player then 'w' else 'l' end res,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id, c.challenge_id) o
      from public.challenge_results(null) c join public.matches m on m.id = c.match_id
     where p_player in (c.sender_id, c.receiver_id) and c.state in ('win', 'draw')
  ), crun as (
    select z.res, max(z.n) best
      from (select y.res, count(*) n
              from (select cr.res, cr.o - row_number() over (partition by cr.res order by cr.o) g from cr) y
             group by y.res, y.g) z
     group by z.res
  ), ret as (
    select
      (select count(*) from cr) dis,
      (select count(*) from cr where res = 'w') wins,
      (select count(*) from cr where res = 'd') draws,
      coalesce((select best from crun where res = 'w'), 0) rw,
      coalesce((select best from crun where res = 'l'), 0) rl,
      coalesce((select max(n) from (select count(*) n from cr where res = 'w' group by rival) z), 0) wr,
      coalesce((select max(n) from (select count(*) n from cr where res = 'l' group by rival) z), 0) lr,
      coalesce((select sum(case res when 'w' then stake when 'l' then -stake else 0 end) from cr), 0) net,
      (select count(distinct modality) from cr where res = 'w') >= 10 colec,
      exists (select 1 from cr w where w.res = 'w'
               and (select count(*) from cr l where l.rival = w.rival and l.res = 'l' and l.o < w.o) >= 3) venganza,
      (select count(*) from public.challenges c where c.receiver_id = p_player and c.status = 'rejected') rej_given,
      (select count(*) from public.challenges c where c.sender_id = p_player and c.status = 'rejected') rej_got
  ), fs as materialized (
    select round(s.f) v, s.ord, s.played_on, row_number() over (order by s.ord) i
      from public.form_series() s where s.player_id = p_player and s.f is not null
  ), fd as (select fs.*, lag(fs.v) over (order by fs.i) pv from fs
  ), fl as (
    select 'up' k, i from fd where v > pv
    union all select 'down', i from fd where v < pv
    union all select 'h85', i from fd where v >= 85
    union all select 'l25', i from fd where v < 25
    union all select 'h65', i from fd where v >= 65
    union all select 'l35', i from fd where v < 35
  ), frun as (
    select z.k, max(z.n) best
      from (select y.k, count(*) n from (select fl.k, fl.i - row_number() over (partition by fl.k order by fl.i) g from fl) y
             group by y.k, y.g) z
     group by z.k
  ), sw as materialized (select s.id, s.lo, s.hi from public.season_windows() s
  ), fsw as materialized (select fs.*, sw.id sid from fs join sw on fs.played_on >= sw.lo and fs.played_on < sw.hi
  ), frm as (
    select
      coalesce(max(v), 0) mx, coalesce(min(v), 100) mn,
      exists (select 1 from fs a join fs b on b.ord > a.ord and b.ord - a.ord <= 10 where a.v < 15 and b.v > 85) resu,
      exists (select 1 from fs a join fs b on b.ord > a.ord and b.ord - a.ord <= 10 where a.v > 85 and b.v < 15) villano,
      exists (select 1 from fs b where b.ord > 20 and b.v > (select max(a.v) from fs a where a.ord < b.ord)) mejor,
      exists (select 1 from fsw a join fsw b on b.sid = a.sid and b.ord > a.ord and b.v - a.v >= 25
               where exists (select 1 from fsw c join fsw d on d.sid = c.sid and d.ord > c.ord and c.v - d.v >= 25
                              where c.sid = a.sid)) termo
      from fs
  ), fr as (
    select coalesce((select best from frun where frun.k = 'up'), 0) up,
           coalesce((select best from frun where frun.k = 'down'), 0) down,
           coalesce((select best from frun where frun.k = 'h85'), 0) h85,
           coalesce((select best from frun where frun.k = 'l25'), 0) l25,
           coalesce((select best from frun where frun.k = 'h65'), 0) h65,
           coalesce((select best from frun where frun.k = 'l35'), 0) l35
  ), rb as materialized (select c.j from public.records_cache c where c.id = 1
  ), rh as (
    -- Negativos = lib/records.ts (nota_min, chapas_neg, nvp_total, rachas malas y caídas/mínimos de mercado).
    select distinct e->>'key' k,
           e->>'key' in ('nota_min', 'chapas_neg', 'nvp_total', 'racha_nota_baja', 'racha_nvp', 'mercado_min',
                         'mercado_caida', 'mercado_caida_sport') neg
      from rb cross join lateral jsonb_array_elements(rb.j) e cross join lateral jsonb_array_elements(e->'holders') h
     where h->>'player_id' = p_player::text
  ), rec as (
    select count(*) n, count(*) filter (where not neg) pos, count(*) filter (where neg) neg from rh
  )
  select v.k, coalesce(v.ok, false)
    from ret, frm, fr, rec cross join lateral (values
      ('gladiador', ret.dis >= 1), ('espartaco', ret.wins >= 1), ('maximo_decimo_meridio', ret.wins >= 10),
      ('invicto_retos', ret.rw >= 5), ('saco_retos', ret.rl >= 5), ('tu_padre', ret.wr >= 3),
      ('paternidad_confirmada', ret.wr >= 5), ('complejo_inferioridad', ret.lr >= 5), ('el_cobarde', ret.rej_given >= 10),
      ('nadie_me_quiere', ret.rej_got >= 10), ('el_pacificador', ret.draws >= 5), ('el_atracador', ret.net >= 50),
      ('la_ruina', ret.net <= -50), ('coleccionista_retos', ret.colec), ('la_venganza', ret.venganza),
      ('esta_pasando', frm.mx >= 75), ('modo_dios', frm.mx >= 85), ('forma_elegido', frm.mx >= 95),
      ('perfeccion_forma', frm.mx >= 100), ('codigo_rojo', frm.mn < 25), ('desahuciado', frm.mn < 15),
      ('ultimo_aliento', frm.mn < 5), ('resurreccion_divina', frm.resu), ('heroe_villano', frm.villano),
      ('ave_fenix', fr.up >= 5), ('titanic', fr.down >= 5), ('fuego_eterno', fr.h85 >= 10), ('edad_hielo', fr.l25 >= 10),
      ('incombustible', fr.h65 >= 20), ('cuesta_abajo', fr.l35 >= 10), ('mi_mejor_version', frm.mejor),
      ('termometro_roto', frm.termo),
      ('hombre_record', rec.n >= 5), ('dueno_historia', rec.n >= 10), ('orgullo_libros', rec.pos >= 5),
      ('verguenza_libros', rec.neg >= 5), ('jekyll_libros', rec.pos >= 3 and rec.neg >= 3)) v(k, ok)
$$;

update public.trophies set descripcion = 'Ganar retos en 10 modalidades distintas.' where key = 'coleccionista_retos';

revoke all on function public.challenge_results(uuid) from public, anon, authenticated;
revoke all on function public.trophy_status_a8(uuid) from public, anon, authenticated;
revoke all on function public.challenge_send(uuid, uuid, text, numeric), public.challenge_respond(uuid, boolean),
  public.match_challenges(uuid) from public, anon;
grant execute on function public.challenge_send(uuid, uuid, text, numeric), public.challenge_respond(uuid, boolean),
  public.match_challenges(uuid) to authenticated;
