-- RajitAPP 0130 (v1.0.30): seis arreglos de la v2. Cada función = su última versión más el cambio indicado.

-- 1. Retos (= 0125 y 0122): la revancha solo del último reto perdido contra ese rival, y una sola aceptada por reto.
create or replace function public.challenge_send(p_match uuid, p_receiver uuid, p_modality text, p_stake numeric, p_parent uuid default null) returns uuid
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
  -- Revancha: solo mi último reto perdido contra ese rival sin revancha aceptada (criterio de match_challenges.rematches).
  if p_parent is not null and p_parent is distinct from (
       select r.challenge_id from public.challenge_results_core(null) r join public.matches m on m.id = r.match_id
        where r.state = 'win' and r.winner_id = p_receiver and v_me in (r.sender_id, r.receiver_id)
          and not exists (select 1 from public.challenges h where h.parent_id = r.challenge_id and h.status = 'accepted')
        order by m.played_on desc, m.jornada desc nulls first, m.id desc limit 1) then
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
  -- Tras bloquear a los jugadores: dos revanchas del mismo reto en partidos distintos son de la misma pareja.
  if exists (select 1 from public.challenges c where c.parent_id = v_c.parent_id and c.status = 'accepted') then
    raise exception 'Ese reto ya tiene una revancha aceptada.';
  end if;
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
revoke all on function public.challenge_respond(uuid, boolean) from public, anon;
grant execute on function public.challenge_respond(uuid, boolean) to authenticated;

-- 2. Vestuario (= 0126): archienemigos con challenge_results_core, sin recorrer el mercado.
create or replace function public.affinity_rankings(p_season smallint default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v jsonb;
  v_lo date := '-infinity';
  v_hi date := 'infinity';
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_season is not null then
    select w.lo, w.hi into v_lo, v_hi from public.season_windows() w where w.id = p_season;
    if not found then raise exception 'Temporada no válida.'; end if;
  end if;
  with prm as (select public.affinity_params() p),
  ok as materialized (select id from public.players where active and not pending),
  ms as materialized (select m.id from public.matches m
                       where m.published and m.finished and not m.cancelled and m.played_on >= v_lo and m.played_on < v_hi),
  ap as materialized (select x.* from public.affinity_pairs_in(v_lo, v_hi) x cross join prm
                       where x.n >= (prm.p->>'min_pairs')::int),
  per as (
    select a pid, idx from ap union all select b, idx from ap
  ), avgp as (  -- queridos/menos (§10): >= 5 parejas evaluables y cubierto el 50 % de los compañeros activos
    select pid, avg(idx) m from per group by pid
    having count(*) >= 5 and 2 * count(*) >= (select count(*) - 1 from ok)
  ), mutual as (  -- asistencias en los dos sentidos
    select ap.a, ap.b, sum(ma.counted) k
      from ap join public.match_assists ma on least(ma.assister_id, ma.scorer_id) = ap.a
                                         and greatest(ma.assister_id, ma.scorer_id) = ap.b
      join ms on ms.id = ma.match_id
     group by 1, 2
    having bool_or(ma.counted > 0 and ma.assister_id = ap.a) and bool_or(ma.counted > 0 and ma.assister_id = ap.b)
  ), dt as (
    select x.player_id, s.player_id coach_id, avg(x.starter::int) rate, count(*) n
      from public.attendance x
      join ms on ms.id = x.match_id
      join public.match_signups s on s.match_id = x.match_id and s.signup_role = 'coach'
                                 and s.status in ('approved', 'attended') and s.player_id <> x.player_id
      join ok p on p.id = x.player_id
      join ok c on c.id = s.player_id
     where x.role = 'played' and exists (select 1 from public.attendance z where z.match_id = x.match_id and z.starter)
     group by 1, 2 having count(*) >= (select (p->>'min_coach')::int from prm)
  ), duel as (  -- núcleo sin mercado: aquí no se usan importes
    select least(c.sender_id, c.receiver_id) a, greatest(c.sender_id, c.receiver_id) b, count(*) n
      from public.challenge_results_core(null) c
      join ms on ms.id = c.match_id
      join ok s on s.id = c.sender_id
      join ok r on r.id = c.receiver_id
     where c.state in ('win', 'draw')
     group by 1, 2 having count(*) >= 3
  )
  select jsonb_build_object(
    'pairs', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b, 'index', idx) order by idx desc, a, b) from ap), '[]'),
    'inseparables', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from ap where idx > 50 order by idx desc, a, b limit 5) t), '[]'),
    'oliver_benji', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from mutual order by k desc, a, b limit 5) t), '[]'),
    'archienemigos', coalesce((select jsonb_agg(jsonb_build_object('a', a, 'b', b)) from
                     (select a, b from duel order by n desc, a, b limit 5) t), '[]'),
    'enchufados', coalesce((select jsonb_agg(jsonb_build_object('player_id', player_id, 'coach_id', coach_id)) from
                     (select player_id, coach_id from dt where rate > 0 order by rate desc, n desc, player_id, coach_id limit 5) t), '[]'),
    'mas_queridos', coalesce((select jsonb_agg(pid) from (select pid from avgp order by m desc, pid limit 5) t), '[]'),
    'menos_queridos', coalesce((select jsonb_agg(pid) from (select pid from avgp order by m, pid limit 5) t), '[]'))
  into v;
  return v;
end $$;
revoke all on function public.affinity_rankings(smallint) from public, anon;
grant execute on function public.affinity_rankings(smallint) to authenticated;

-- 3. Trofeos (= 0103): matrícula de honor y perfeccionista exigen cinco objetivos no triviales.
create or replace function public.trophy_status_v4(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with prm as (select (public.affinity_params()->>'min_pairs')::int mp, public.season_over() so),
  ap as materialized (
    select x.a, x.b, x.n, x.idx from public.affinity_pairs() x, prm where x.n >= prm.mp
  ), mine as (
    select case when ap.a = p_player then ap.b else ap.a end o, ap.n, ap.idx from ap where p_player in (ap.a, ap.b)
  ), riv as (select ap.a, ap.b from ap where ap.idx = (select min(idx) from ap) and ap.idx < 40
  ), av as (
    select u.p, avg(u.idx) v from (select a p, idx from ap union all select b, idx from ap) u
     group by u.p having count(*) >= 5
  ), aff as (
    select
      exists (select 1 from mine where idx > 95 and n >= 10) romeo,
      exists (select 1 from mine where idx < 15 and n >= 10) tom,
      (select count(*) from mine where idx > 75) >= 5 rp,
      (select count(*) >= 5 and max(idx) < 40 from mine) sol,
      exists (select 1 from mine j join mine k on k.o > j.o join ap on ap.a = least(j.o, k.o) and ap.b = greatest(j.o, k.o)
               where j.idx > 90 and k.idx > 90 and ap.idx < 20) tri,
      exists (select 1 from riv join mine x on x.o = riv.a join mine y on y.o = riv.b
               where x.idx > 75 and y.idx > 75) med,
      prm.so and exists (select 1 from av where av.p = p_player and av.v = (select max(v) from av)) rey,
      prm.so and exists (select 1 from av where av.p = p_player and av.v = (select min(v) from av)) oveja
    from prm
  ), sj as materialized (select public.card_series_json() j
  ), cs as materialized (
    select round(s.overall) o, s.ord from sj, jsonb_to_recordset(sj.j) s(player_id uuid, ord int, overall numeric)
     where s.player_id = p_player
  ), ce as materialized (select e.edition, e.played_on from sj, public.card_editions_from(sj.j) e where e.player_id = p_player
  ), crd as (
    select
      (select count(distinct edition) from ce) >= 5 panini,
      (select count(*) from ce) >= 15 colec,
      exists (select 1 from cs a join cs b on b.ord > a.ord where a.o < 40 and b.o > 85) cg,
      coalesce(max(o) >= 75, false) oro, coalesce(max(o) >= 95, false) gal, coalesce(max(o) >= 99, false) perf,
      coalesce(bool_or(o between 40 and 49), false) madera, coalesce(bool_or(o < 40), false) recic,
      coalesce((select o from cs order by ord desc limit 1) <= max(o) - 20, false) promesa,
      coalesce((select o from cs order by ord desc limit 1) <= max(o) - 10, false) epoca
    from cs
  ), mr as materialized (
    select r.player_id, r.role, r.difficulty, r.reward, r.xp, r.state = 'completed' c, r.match_id,
           row_number() over (partition by r.player_id order by m.played_on, m.jornada nulls last, m.id) o
      from public.mission_results(null) r join public.matches m on m.id = r.match_id
     where r.revealed and r.state in ('completed', 'failed')
  ), mx as (
    select mr.*, count(*) filter (where not c) over w gc, count(*) filter (where c) over w gf,
           count(*) filter (where not (c and difficulty = 'legendaria')) over w gl,
           count(*) filter (where not c) over (order by o rows between 5 preceding and 1 preceding) f5
      from mr where mr.player_id = p_player window w as (order by o)
  ), rk as (
    -- Solo con la temporada acabada (su_majestad).
    select g.player_id, rank() over (order by g.xp desc, g.leg desc, round(100.0 * g.comp / g.val) desc) pos
      from (select mr.player_id, coalesce(sum(mr.xp) filter (where c), 0) xp, count(*) filter (where c) comp, count(*) val,
                   count(*) filter (where c and difficulty = 'legendaria') leg
              from mr join public.players p on p.id = mr.player_id and p.active and not p.pending
             where (select so from prm) group by mr.player_id) g
  ), mis as (
    select
      count(*) filter (where c) comp, count(*) val, count(*) filter (where not c) fail,
      count(*) filter (where c and difficulty = 'legendaria') leg,
      count(*) filter (where not c and difficulty = 'facil') ffail,
      coalesce(sum(reward) filter (where c), 0) money,
      count(distinct difficulty) filter (where c) = 4 alllv,
      coalesce((select max(k) from (select count(*) k from mx where c group by gc) z), 0) runc,
      coalesce((select max(k) from (select count(*) k from mx where not c group by gf) z), 0) runf,
      coalesce((select max(k) from (select count(*) k from mx where c and difficulty = 'legendaria' group by gl) z), 0) runl,
      bool_or(mx.c and mx.f5 = 5) rescue,
      bool_or(mx.c and mx.role = 'coach') ck,
      bool_or(mx.c and mx.role = 'player' and coalesce(a.goalkeeper, false)) gk,
      bool_or(mx.c and mx.role = 'player' and not coalesce(a.goalkeeper, false)) fld
    from mx left join public.attendance a on a.match_id = mx.match_id and a.player_id = p_player
  ), nw as (
    select n.id, n.kind,
           (select count(*) from public.news_reactions r where r.news_id = n.id) tot,
           (select count(*) from public.news_reactions r where r.news_id = n.id and r.emoji = 'haha') haha
      from public.news n where n.status = 'published' and p_player = any (n.player_ids)
  ), iv as (
    select i.status = 'expired' or (i.status = 'pending' and now() >= i.deadline) ex, i.status,
           row_number() over (order by i.deadline, i.id) o
      from public.press_interviews i where i.player_id = p_player
  ), ivg as (select iv.*, count(*) filter (where not ex) over (order by o) g from iv
  ), prs as (
    select
      (select count(*) from nw where kind = 'portada') >= 5 portada,
      exists (select 1 from nw where tot >= 20) viral,
      (select coalesce(sum(haha), 0) from nw) >= 30 bufon,
      (select count(*) from iv where status = 'answered') >= 10 tert,
      (select count(*) from iv where status = 'declined') >= 5 sincom,
      coalesce((select max(k) from (select count(*) k from ivg where ex group by g) z), 0) >= 5 cens
  ), sw as materialized (
    select s.id, s.lo, s.hi, (row_number() over (order by s.starts_on))::int si from public.season_windows() s
  ), gl as materialized (
    -- Objetivos: SOLO temporadas liquidadas (con fila en season_goal_settlements); valores congelados.
    select g.season_id, sw.si, g.slot, g.status, g.difficulty, g.template_key, g.result, g.mid_state, g.pre_last_value,
           (g.params->>'t')::numeric t, coalesce(g.params->>'cmp', '>=') cmp, c.kind
      from public.season_goals g
      join public.season_goal_settlements x on x.season_id = g.season_id and x.player_id = g.player_id
      join sw on sw.id = g.season_id
      left join public.goal_catalog() c on c.key = g.template_key
     where g.player_id = p_player and g.result is not null
  ), gx as materialized (
    -- 0130: no hay matrícula (ni perfeccionista) si alguno de los objetivos es trivial.
    select x.season_id, sw.si, x.completed, x.valid,
           case when not exists (select 1 from gl where gl.season_id = x.season_id and gl.difficulty = 'trivial')
                then x.grade end grade
      from public.season_goal_settlements x join sw on sw.id = x.season_id
     where x.player_id = p_player
  ), gp as (  -- compromisos firmados y no anulados, en orden de temporada
    select gl.result = 'completed' c, row_number() over (order by gl.si) o
      from gl where gl.slot = 5 and gl.status = 'signed' and gl.result in ('completed', 'failed')
  ), gpg as (select gp.*, gp.o - row_number() over (partition by gp.c order by gp.o) isl from gp
  ), obj as (
    select
      exists (select 1 from gl where gl.result = 'completed') primer,
      exists (select 1 from gl where gl.slot = 5 and gl.result = 'completed') palabra,
      exists (select 1 from gl where gl.slot = 5 and gl.result = 'failed') humo,
      exists (select 1 from gx where gx.grade = 'matricula') matricula,
      exists (select 1 from gx where gx.completed = 0 and gx.valid >= 3) repite,
      exists (select 1 from gl where gl.difficulty = 'legendaria' and gl.result = 'completed') leg,
      exists (select 1 from gl where gl.result = 'completed' and gl.mid_state = 'completado'
               group by gl.season_id having count(*) >= 3) aventajado,
      exists (select 1 from gl where gl.result = 'completed' and gl.kind in ('count', 'fixed') and gl.cmp = '>='
                                 and gl.pre_last_value < gl.t) suspiro,
      exists (select 1 from gl where gl.result = 'failed' group by gl.season_id having count(*) >= 4) deberes,
      coalesce((select max(k) from (select count(*) k from gpg where gpg.c group by gpg.isl) z), 0) >= 3 honor,
      coalesce((select max(k) from (select count(*) k from gpg where not gpg.c group by gpg.isl) z), 0) >= 3 promesas,
      (select count(*) from gl where gl.result = 'completed') >= 15 currante,
      exists (select 1 from gx a join gx b on b.si = a.si + 1 where a.grade = 'matricula' and b.grade = 'matricula') perfecc,
      (select count(*) from gl where gl.result = 'failed') >= 10 excusas,
      exists (select 1 from gl where gl.difficulty = 'legendaria' and gl.result = 'completed'
                                 and gl.mid_state = 'en_peligro') contra,
      exists (select 1 from gl group by gl.season_id
              having count(*) filter (where gl.mid_state = 'completado') = 0
                 and count(*) filter (where gl.result = 'completed') >= 4) remontada,
      (select count(*) from gl where gl.result = 'completed' and gl.template_key like 'chapa\_%') >= 3 rehab
  ), sa as materialized (
    -- Museo/gala: SOLO premios revelados (revealed_at). grp = selecciones (no cuentan como premio).
    select r.season_id, sw.si, r.award_key k, r.shame, r.award_key in ('los_7_magnificos', 'los_7_jinetes') grp
      from public.season_award_results r join sw on sw.id = r.season_id
     where r.revealed_at is not null and p_player = any (r.winner_ids)
  ), mus as (
    select
      exists (select 1 from sa where not sa.shame and not sa.grp) alfombra,
      exists (select 1 from sa where not sa.grp group by sa.season_id having count(*) filter (where not sa.shame) >= 3) gloria,
      exists (select 1 from sa where not sa.grp group by sa.season_id having count(*) filter (where sa.shame) >= 3) pesadilla,
      exists (select 1 from sa where not sa.grp group by sa.season_id having count(*) filter (where not sa.shame) >= 5) mia,
      exists (select 1 from sa where not sa.grp group by sa.season_id having count(*) filter (where not sa.shame) >= 10) acapara,
      exists (select 1 from sa group by sa.season_id
              having bool_or(sa.k = 'balon_oro') and bool_or(sa.k = 'bota_oro') and bool_or(sa.k = 'rey_mvp')) triplete,
      exists (select 1 from sa group by sa.season_id
              having bool_or(sa.k = 'balon_plomo') and bool_or(sa.k = 'cono_oro') and bool_or(sa.k = 'wallapop')) anti,
      (select count(distinct sa.k) from sa where not sa.grp and not sa.shame) >= 10 estatuillas,
      exists (select 1 from sa a join sa b on b.k = a.k and b.si = a.si + 1 join sa c on c.k = a.k and c.si = a.si + 2
               where not a.grp and not a.shame) dinastia,
      exists (select 1 from sa a join sa b on b.si = a.si + 1 where a.k = 'balon_plomo' and b.k = 'balon_oro') renac,
      exists (select 1 from sa a join sa b on b.si = a.si + 1 where a.k = 'balon_oro' and b.k = 'balon_plomo') decad,
      (select count(*) from sa where not sa.grp and not sa.shame) >= 5
        and (select count(*) from sa where not sa.grp and sa.shame) >= 5 amado,
      exists (select 1 from sa where sa.k = 'los_7_magnificos') elegidos,
      exists (select 1 from public.legend_unlocks l where l.player_id = p_player and not l.shame) icono
  ), alb as (
    -- Ediciones positivas de temporada (sin las únicas de carrera: leyenda, agente_007) en una misma temporada.
    select exists (
      select 1 from ce join sw on ce.played_on >= sw.lo and ce.played_on < sw.hi
       where ce.edition = any (array['mvp', 'dandy', 'modo_dios', 'on_fire', 'winter', 'redencion', 'heroe',
                                     'potm', 'tots', 'futuras', 'balon_oro'])
       group by sw.id having count(distinct ce.edition) = 11) album
  ), mo as materialized (
    select r.month, a->>'key' k, (h->>'player_id')::uuid pid
      from public.month_award_results r
      cross join lateral jsonb_array_elements(r.awards) a
      cross join lateral jsonb_array_elements(a->'holders') h
  ), mi as (  -- posición del mes entre los meses en que se entregó ese premio («seguidos»)
    select z.k, z.month, row_number() over (partition by z.k order by z.month) rn
      from (select distinct mo.k, mo.month from mo) z
  ), gi as (select r.month, row_number() over (order by r.month) n from public.month_award_results r
  ), mm as materialized (
    -- neg = premios negativos del mes (neg: true en MONTH_AWARDS de lib/monthly.ts): no cuentan para acaparador/coleccionista.
    select mo.k, mo.month, mi.rn, gi.n, (select sw.id from sw where mo.month >= sw.lo and mo.month < sw.hi) sid,
           mo.k in ('paquete', 'cono', 'crack', 'decepcion', 'congelado', 'iman', 'fantasma', 'francotirador',
                    'bocachancla', 'mecha', 'carnicero') neg
      from mo join mi on mi.k = mo.k and mi.month = mo.month join gi on gi.month = mo.month
     where mo.pid = p_player
  ), mrun as (
    select y.k, max(y.c) best
      from (select x.k, count(*) c
              from (select mm.k, mm.rn - row_number() over (partition by mm.k order by mm.rn) isl from mm) x
             group by x.k, x.isl) y
     group by y.k
  ), mon as (
    select
      (select count(*) from mm where mm.k = 'mejor_puntuacion') nj,
      (select count(*) from mm where mm.k = 'paquete') np,
      coalesce((select mrun.best from mrun where mrun.k = 'mejor_puntuacion'), 0) rj,
      coalesce((select mrun.best from mrun where mrun.k = 'paquete'), 0) rp,
      coalesce((select mrun.best from mrun where mrun.k = 'revelacion'), 0) rr,
      coalesce((select mrun.best from mrun where mrun.k = 'decepcion'), 0) rd,
      exists (select 1 from mm a join mm b on b.n = a.n + 1 where a.k = 'paquete' and b.k = 'mejor_puntuacion') turno,
      exists (select 1 from mm a join mm b on b.n = a.n + 1 where a.k = 'mejor_puntuacion' and b.k = 'paquete') despido,
      exists (select 1 from mm group by mm.month
              having bool_or(mm.k = 'mejor_puntuacion') and bool_or(mm.k = 'bota') and bool_or(mm.k = 'camarero')) perfecto,
      exists (select 1 from mm group by mm.month
              having bool_or(mm.k = 'paquete') and bool_or(mm.k = 'cono') and bool_or(mm.k = 'iman')) maldito,
      exists (select 1 from mm where not mm.neg group by mm.month having count(distinct mm.k) >= 5) acapara,
      (select count(distinct mm.k) from mm where not mm.neg) >= 10 colec,
      exists (select 1 from mm where mm.k = 'mejor_puntuacion' and extract(month from mm.month) = 12) mesias,
      exists (select 1 from mm where mm.k = 'paquete' and extract(month from mm.month) = 12) grinch,
      exists (select 1 from mm where mm.k = 'revelacion' and extract(month from mm.month) = 1) propositos,
      exists (select 1 from mm group by mm.sid having bool_or(mm.k = 'mejor_puntuacion') and bool_or(mm.k = 'paquete')) dos
  )
  select v.k, coalesce(v.ok, false)
    from aff, crd, mis, prm, obj, mus, alb, mon, prs cross join lateral (values
      ('romeo_julieta', aff.romeo), ('tom_jerry', aff.tom), ('relaciones_publicas', aff.rp), ('el_solitario', aff.sol),
      ('triangulo_amoroso', aff.tri), ('el_mediador', aff.med), ('rey_vestuario', aff.rey), ('oveja_negra', aff.oveja),
      ('panini', crd.panini), ('coleccionista_compulsivo', crd.colec), ('carton_a_galactico', crd.cg),
      ('nino_de_oro', crd.oro), ('carta_galactica', crd.gal), ('hombre_perfecto', crd.perf),
      ('madera_futbolista', crd.madera), ('reciclable', crd.recic), ('promesa_incumplida', crd.promesa),
      ('otra_epoca', crd.epoca),
      ('licencia_para_jugar', mis.comp >= 1), ('agente_007', mis.comp >= 7), ('ethan_hunt', mis.leg >= 1),
      ('mision_imposible', mis.leg >= 5), ('infiltrado', mis.comp >= 25), ('agente_profesional', mis.comp >= 50),
      ('agente_perfecto', mis.runc >= 5), ('mortadelo', mis.runf >= 5), ('filemon', mis.ffail >= 10),
      ('la_tia', mis.fail >= 20), ('agente_expediente', mis.alllv), ('operacion_rescate', mis.rescue),
      ('agente_millonario', mis.money >= 50), ('agente_elegido', mis.runl >= 3),
      ('objetivo_cumplido', prm.so and mis.val >= 15 and 100.0 * mis.comp / mis.val > 80),
      ('agente_desautorizado', prm.so and mis.val >= 15 and 100.0 * mis.comp / mis.val < 20),
      ('su_majestad', prm.so and exists (select 1 from rk where rk.player_id = p_player and rk.pos = 1)),
      ('agente_todoterreno', mis.ck and mis.gk and mis.fld),
      ('portadista', prs.portada), ('el_tertuliano', prs.tert), ('sin_comentarios', prs.sincom),
      ('censurado', prs.cens), ('viral', prs.viral), ('bufon_mediatico', prs.bufon),
      -- 0103
      ('los_elegidos', mus.elegidos), ('icono_club', mus.icono), ('album_completo', alb.album),
      ('primera_alfombra', mus.alfombra), ('noche_gloria', mus.gloria), ('noche_pesadilla', mus.pesadilla),
      ('alfombra_mia', mus.mia), ('acaparador_gala', mus.acapara), ('triplete', mus.triplete), ('antitriplete', mus.anti),
      ('coleccionista_estatuillas', mus.estatuillas), ('dinastia', mus.dinastia), ('renacimiento', mus.renac),
      ('decadencia', mus.decad), ('amado_odiado', mus.amado),
      ('primer_paso', obj.primer), ('hombre_palabra', obj.palabra), ('vendedor_humo', obj.humo),
      ('matricula_honor', obj.matricula), ('repite_curso', obj.repite), ('obj_legendario', obj.leg),
      ('alumno_aventajado', obj.aventajado), ('ultimo_suspiro', obj.suspiro), ('deberes_verano', obj.deberes),
      ('palabra_honor', obj.honor), ('promesas_electorales', obj.promesas), ('currante', obj.currante),
      ('perfeccionista', obj.perfecc), ('coleccionista_excusas', obj.excusas), ('contra_pronostico', obj.contra),
      ('remontada_academica', obj.remontada), ('rehabilitado', obj.rehab),
      ('primer_mes_gloria', mon.nj >= 1), ('primer_mes_verguenza', mon.np >= 1), ('dueno_calendario', mon.rj >= 2),
      ('trimestre_perfecto', mon.rj >= 3), ('trimestre_terror', mon.rp >= 3), ('empleado_mes', mon.nj >= 5),
      ('funcionario_fracaso', mon.np >= 5), ('cambio_turno', mon.turno), ('despido_improcedente', mon.despido),
      ('mes_perfecto', mon.perfecto), ('mes_maldito', mon.maldito), ('acaparador_mensual', mon.acapara),
      ('coleccionista_calendarios', mon.colec), ('revelacion_permanente', mon.rr >= 3),
      ('decepcion_permanente', mon.rd >= 3), ('mesias_navidad', mon.mesias), ('grinch', mon.grinch),
      ('propositos_ano_nuevo', mon.propositos), ('dos_caras_mes', mon.dos)) v(k, ok)
$$;
revoke all on function public.trophy_status_v4(uuid) from public, anon, authenticated;

-- 4. Ofertas (= 0129): una temporada con objetivos y sin partidos que cuenten ya no se queda sin ofertas.
create or replace function public.contract_offers_generate() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  s record; w record; v_next timestamptz;
  v_min int := (public.museum_params()->>'min_matches')::int;
  v_pct numeric := (public.museum_params()->>'min_pct')::numeric;
begin
  if not public.is_member() then return; end if;
  for s in
    select x.id, x.starts_on from public.seasons x
      join public.museum_certifications c on c.season_id = x.id
     where exists (select 1 from public.season_award_results r where r.season_id = x.id)
       and not exists (select 1 from public.season_award_results r where r.season_id = x.id and r.revealed_at is null)
       -- objetivos ya liquidados, temporada sin objetivos o liquidación ya posible que nunca insertará (sin
       -- partidos que cuenten: mismas condiciones previas que goal_settle; O queda null)
       and (not exists (select 1 from public.season_goals g where g.season_id = x.id)
            or exists (select 1 from public.season_goal_settlements g where g.season_id = x.id)
            or exists (
                 select 1 from public.season_window(x.id) v
                  where v.d_to <> 'infinity'::date and v.d_to < current_date and v.ends_on < current_date
                    and not exists (select 1 from public.matches m
                                     where not m.cancelled and m.played_on between v.d_from and v.d_to
                                       and (not m.finished or m.voting_closes_at > now()))
                    and not exists (select 1 from public.goal_scope(x.id))))
       and not exists (select 1 from public.contract_offers o where o.season_id = x.id)
     order by x.starts_on
  loop
    select sw.d_from, sw.d_to, sw.team_matches into w from public.season_window(s.id) sw;
    select min(x.starts_on)::timestamp at time zone 'Europe/Madrid' into v_next
      from public.seasons x where x.starts_on > s.starts_on;

    insert into public.contract_offers (season_id, player_id, offer_type, r, components, rules_version, expires_at)
    with sm as materialized (
      select x.id, x.played_on from public.matches x
       where x.published and x.finished and not x.cancelled and public.results_visible(x.id)
         and x.played_on >= w.d_from and x.played_on <= w.d_to
    ), att as ( -- misma asistencia que contract_series (0127): ausencia con motivo, fuera
      select a.player_id pid, true played from public.attendance a join sm on sm.id = a.match_id where a.role = 'played'
      union all
      select g.player_id, false from public.match_signups g join sm on sm.id = g.match_id
       where g.status = 'absent' and g.absence_reason is null
    ), aa as (
      select att.pid, 100.0 * count(*) filter (where att.played) / count(*) a from att group by att.pid
    ), gs as (
      select g.player_id pid, g.s,
             g.matches >= greatest(v_min, ceil(v_pct * w.team_matches)) eligible
        from public.global_score(w.d_from, w.d_to) g
    ), ff as (
      select distinct on (c.player_id) c.player_id pid, c.f from public.contract_series(s.id) c
       order by c.player_id, c.ord desc
    ), oo as ( -- objetivos definitivos v1 y v2: anulados y sin resolver fuera
      select g.player_id pid, count(*) filter (where g.result = 'completed') done, count(*) valid
        from public.season_goals g
       where g.season_id = s.id and g.result in ('completed', 'failed') group by g.player_id
    )
    select s.id, p.id,
           public.contract_offer_type(x.r, aw.keys, coalesce(gs.eligible, false), debut.d),
           x.r,
           jsonb_build_object('s', round(sv.s, 2), 'o', round(100.0 * oo.done / oo.valid, 2), 'f', round(ff.f, 2),
                              'a', round(aa.a, 2), 'o_done', oo.done, 'o_valid', oo.valid,
                              'reduced', not coalesce(gs.eligible, false), 'awards', to_jsonb(aw.keys)),
           1,
           case when v_next > now() then least(now() + interval '7 days', v_next) else now() + interval '7 days' end
      from public.players p
      left join gs on gs.pid = p.id
      left join aa on aa.pid = p.id
      left join ff on ff.pid = p.id
      left join oo on oo.pid = p.id
      cross join lateral (select case when gs.eligible then gs.s end s) sv
      cross join lateral (select public.contract_renewal_r(sv.s, 100.0 * oo.done / oo.valid, ff.f, aa.a) r) x
      cross join lateral (
        select coalesce(array_agg(r.award_key order by r.award_key), '{}') keys from public.season_award_results r
         where r.season_id = s.id and r.revealed_at is not null and p.id = any (r.winner_ids)
           and r.award_key in ('balon_oro', 'balon_plata', 'balon_bronce', 'revelacion', 'balon_plomo')) aw
      cross join lateral (
        select not exists (select 1 from public.attendance a join public.matches m on m.id = a.match_id
                            where a.player_id = p.id and a.role = 'played' and m.played_on < w.d_from) d) debut
     where p.active and not p.pending and p.user_id is not null
       and (gs.pid is not null or aa.pid is not null)
    on conflict (season_id, player_id) do nothing;
  end loop;
end $$;
revoke all on function public.contract_offers_generate() from public, anon, authenticated;

-- 5. Plazo de respuesta (= 0129): hora real tras bloquear la oferta, no la del inicio de la transacción.
create or replace function public.contract_offer_respond(p_offer uuid, p_accept boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare o public.contract_offers;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_accept is null then raise exception 'Respuesta no válida.'; end if;
  select * into o from public.contract_offers c where c.id = p_offer and c.player_id = public.me() for update;
  if o.id is null then raise exception 'Esa oferta no existe.'; end if;
  if o.status <> 'pending' then raise exception 'Ya respondiste a esta oferta.'; end if;
  if clock_timestamp() > o.expires_at then raise exception 'La oferta ha caducado.'; end if;
  update public.contract_offers c
     set status = case when p_accept then 'accepted' else 'rejected' end, responded_at = now()
   where c.id = o.id;
end $$;
revoke all on function public.contract_offer_respond(uuid, boolean) from public, anon;
grant execute on function public.contract_offer_respond(uuid, boolean) to authenticated;
