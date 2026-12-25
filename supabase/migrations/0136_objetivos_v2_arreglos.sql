-- RajitAPP 0136: arreglos de objetivos v2 (0128).
-- 1) Los pagos de una temporada sin liquidar siguen a las actas: corregir un acta mueve o retira el pago,
--    y el cierre decide con el valor medido, no con la existencia del pago.
-- 2) Las metas salen de la posición que tenía cada jugador al aplicar esta migración, no de la editable.

create table private.goal2_positions (
  player_id uuid primary key references public.players on delete cascade,
  pos text not null
);
alter table private.goal2_positions enable row level security;
revoke all on private.goal2_positions from public, anon, authenticated, service_role;

insert into private.goal2_positions (player_id, pos)
select p.id, public.card_pos(p.positions[1]::text) from public.players p
 where public.card_pos(p.positions[1]::text) is not null;

-- Sin foto (alta posterior o sin posiciones entonces) = posición actual.
create function public.goal2_position(p_player uuid) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce((select f.pos from private.goal2_positions f where f.player_id = p.id),
                  public.card_pos(p.positions[1]::text))
    from public.players p where p.id = p_player
$$;
revoke all on function public.goal2_position(uuid) from public, anon, authenticated;

create or replace function public.goal2_options(p_season int, p_player uuid)
returns table (option text, family text, kind text, t numeric, x numeric, cmp text, difficulty text, reward numeric)
language sql stable security definer set search_path = '' as $$
  with n as (select public.goal2_remaining(p_season) e),
  pl as (select public.goal2_position(p_player) pos),
  o as (
    select c.family, c.kind, c.x, c.d, public.goal2_reward(c.d) reward,
           case c.kind when 'count' then greatest(1, ceil(c.ref * n.e / 24))
                       when 'limit' then floor(c.ref * n.e / 24)
                       else c.ref end t,
           n.e
      from public.goal2_catalog() c cross join pl cross join n
     where c.pos is null or c.pos = pl.pos
  ), u as (
    select distinct on (o.family, o.t, o.x) o.* from o
     where o.e >= 1 and (o.kind = 'count' or o.e >= 5 or o.family = 'asistencia')
       and (o.family <> 'porterias_cero' or o.t <= o.e)
     order by o.family, o.t, o.x, o.reward
  )
  select u.family || ':' || u.t || coalesce(':' || u.x, ''), u.family, u.kind, u.t, u.x,
         case when u.kind = 'limit' then '<=' else '>=' end, u.d, u.reward
    from u
$$;

create or replace function public.goal_options() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_s int;
  v_until timestamptz;
  v_signed boolean;
  v_open boolean;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_s := (select cs.id from public.current_season() cs);
  v_until := public.goal2_deadline(v_s);
  v_signed := exists (select 1 from public.season_goals g
                       where g.season_id = v_s and g.player_id = v_me and g.rules_version = 2);
  v_open := not v_signed and coalesce(now() < v_until, false);
  return jsonb_build_object('season_id', v_s, 'open', v_open, 'signed', v_signed, 'deadline', v_until,
    'planned', public.goal2_remaining(v_s),
    'position', public.goal2_position(v_me),
    'options', case when v_open then coalesce((
       select jsonb_agg(to_jsonb(o) order by o.family, o.reward, o.t) from public.goal2_options(v_s, v_me) o), '[]'::jsonb)
       else '[]'::jsonb end);
end $$;

-- Reconcilia los acumulativos con las actas: abona, mueve de partido o retira. Idempotente.
-- No toca temporadas ya liquidadas (boletín v2 cerrado = paid_separately).
create or replace function public.goal2_pay(p_season int) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_pl uuid[];
begin
  if not public.is_member() then return; end if;
  -- Solo acumulativos con recompensa (los únicos con pago antes del cierre), tengan ya pago o no.
  select array_agg(distinct g.player_id) into v_pl from public.season_goals g
   where g.season_id = p_season and g.rules_version = 2 and g.params->>'kind' = 'count'
     and (g.params->>'reward')::numeric > 0;
  if v_pl is null then return; end if;
  perform pg_advisory_xact_lock(hashtext('goal_settle:' || p_season));
  if exists (select 1 from public.season_goal_settlements s
              where s.season_id = p_season and s.paid_separately) then
    return;
  end if;
  -- Una sola medición para retirar y abonar.
  with due as materialized (
    select e.player_id, e.slot, e.hit, (g.params->>'reward')::numeric amount
      from public.goal2_eval(p_season, v_pl) e
      join public.season_goals g on g.season_id = p_season and g.player_id = e.player_id and g.slot = e.slot
     where e.hit is not null and (g.params->>'reward')::numeric > 0 and g.void_reason is distinct from 'admin'
  ), gone as (
    delete from public.season_goal_payments p
     where p.season_id = p_season
       and not exists (select 1 from due d where d.player_id = p.player_id and d.slot = p.slot)
  )
  insert into public.season_goal_payments as p (season_id, player_id, slot, match_id, amount)
  select p_season, d.player_id, d.slot, d.hit, d.amount from due d
  on conflict (season_id, player_id, slot) do update set match_id = excluded.match_id
   where p.match_id <> excluded.match_id;
end $$;

-- Cierre v2: sobrescribe lo que la liquidación v1 dejó en las filas y boletines de los jugadores v2.
create or replace function public.goal2_close(p_season int) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_pl uuid[];
  v_last uuid := public.goal_last_match(p_season);
begin
  select array_agg(distinct g.player_id) into v_pl from public.season_goals g
   where g.season_id = p_season and g.rules_version = 2;
  if v_pl is null then return; end if;
  perform public.goal2_pay(p_season);

  with e as (select * from public.goal2_eval(p_season, v_pl)),
  r as (
    select e.player_id, e.slot, e.value,
           case when g.void_reason = 'admin' then 'admin'
                when e.hit is not null then null
                when e.kind = 'limit' and e.value > e.t then null
                when e.eligible > 0 and e.lesion >= 0.5 * e.eligible then 'lesion'
                when e.eligible = 0 then 'sin_dato'
                when (e.kind = 'limit' or e.family in ('goles', 'asistencias', 'penaltis_parados'))
                     and e.reports < 0.5 * e.played then 'sin_dato'
           end vr,
           case when e.cmp = '<=' then e.value <= e.t else coalesce(e.value >= e.t, false) end
             and (e.kind = 'count' or e.family = 'asistencia' or (e.played >= 5 and e.played >= 0.5 * e.eligible)) ok
      from e
      join public.season_goals g on g.season_id = p_season and g.player_id = e.player_id and g.slot = e.slot
  )
  update public.season_goals g
     set value = r.value, mid_value = null, pre_last_value = null, mid_state = null, void_reason = r.vr,
         result = case when r.vr is not null then 'void' when r.ok then 'completed' else 'failed' end,
         reward = case when r.vr is null and r.ok then (g.params->>'reward')::numeric else 0 end,
         settled_at = now()
    from r
   where g.season_id = p_season and g.player_id = r.player_id and g.slot = r.slot;

  -- Lo que solo se decide al cierre (y acumulativos de recompensa aún sin abonar).
  if v_last is not null then
    insert into public.season_goal_payments (season_id, player_id, slot, match_id, amount)
    select g.season_id, g.player_id, g.slot, v_last, g.reward from public.season_goals g
     where g.season_id = p_season and g.rules_version = 2 and g.result = 'completed' and g.reward > 0
    on conflict (season_id, player_id, slot) do nothing;
  end if;

  update public.season_goal_settlements s
     set total = x.total, bonus = 0, completed = x.c, valid = x.v, paid_separately = true,
         grade = case when x.v = 0 then null when x.c = 5 then 'matricula' when x.c = 4 then 'sobresaliente'
                      when x.c = 3 then 'progresa' when x.c >= 1 then 'necesita' else 'repite' end
    from (select g.player_id, coalesce(sum(g.reward), 0) total,
                 count(*) filter (where g.result = 'completed')::int c,
                 count(*) filter (where g.result <> 'void')::int v
            from public.season_goals g where g.season_id = p_season and g.rules_version = 2 group by 1) x
   where s.season_id = p_season and s.player_id = x.player_id;
end $$;

-- El estado sale de la medición, no del pago (que puede estar aún sin reconciliar).
create or replace function public.goal_progress(p_season int, p_player uuid)
returns table (slot int, value numeric, target numeric, projection numeric, state text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not exists (select 1 from public.season_goals g
                  where g.season_id = p_season and g.player_id = p_player and g.rules_version = 2) then
    return query select * from public.goal_progress_v1(p_season, p_player);
  elsif exists (select 1 from public.season_goals g
                 where g.season_id = p_season and g.player_id = p_player and g.settled_at is not null) then
    return query select g.slot::int, g.value, (g.params->>'t')::numeric, g.value, g.result
                   from public.season_goals g where g.season_id = p_season and g.player_id = p_player;
  else
    return query
    select e.slot, e.value, e.t,
           case when e.kind = 'count' and e.eligible > 0
                then round(e.value + e.value / e.eligible * public.goal2_remaining(p_season), 2) else e.value end,
           case when e.played = 0 or e.value is null then 'sin_empezar'
                when e.kind = 'limit' and e.value > e.t then 'fallido'
                when e.kind = 'count' and e.value >= e.t then 'completado'
                when e.cmp = '<=' or e.value >= e.t then 'completado_prov'
                else 'en_progreso' end
      from public.goal2_eval(p_season, array[p_player]) e;
  end if;
end $$;
