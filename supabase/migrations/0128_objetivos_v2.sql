-- RajitAPP 0128: objetivos de temporada v2 (doc 12). Renegociación voluntaria y única durante 7 días desde
-- la activación; quien no haga nada conserva sus objetivos v1 (rules_version 1) con sus reglas.
-- v2: 5 familias distintas elegidas por el jugador, 0/1/3/6/15/30, sin bonus ni penalización. Los acumulativos
-- se pagan al cumplirse (un movimiento por objetivo), medias/porcentajes/límites al cierre. Solo cuentan partidos
-- empezados después de firmar. Las métricas v2 NO leen el mercado (no pueden medir su propio pago).

alter table private.goal_state add column v2_since timestamptz not null default now();

alter table public.season_goals drop constraint season_goals_difficulty_check;
alter table public.season_goals add constraint season_goals_difficulty_check
  check (difficulty in ('trivial', 'muy_facil', 'facil', 'media', 'dificil', 'legendaria'));
do $$
declare v_name text;
begin
  select c.conname into strict v_name from pg_constraint c
   where c.conrelid = 'public.season_goals'::regclass and c.contype = 'c'
     and pg_get_constraintdef(c.oid) like '%offered%' and pg_get_constraintdef(c.oid) like '%slot%';
  execute format('alter table public.season_goals drop constraint %I', v_name);
end $$;
alter table public.season_goals add constraint season_goals_slot_status_check
  check (case when rules_version >= 2 then status = 'active'
              else (slot = 5) = (status in ('offered', 'signed', 'expired')) end);

-- Copia de auditoría de los objetivos v1 sustituidos al renegociar.
create table private.season_goals_replaced (
  season_id smallint not null,
  player_id uuid not null references public.players on delete cascade,
  goals jsonb not null,
  replaced_at timestamptz not null default now(),
  primary key (season_id, player_id)
);
alter table private.season_goals_replaced enable row level security;
revoke all on private.season_goals_replaced from public, anon, authenticated, service_role;

-- Un pago por objetivo (nunca dos: la clave es el hueco).
create table public.season_goal_payments (
  season_id smallint not null,
  player_id uuid not null,
  slot smallint not null,
  id uuid not null default gen_random_uuid() unique,
  match_id uuid not null references public.matches on delete cascade,
  amount numeric(5,2) not null check (amount > 0),
  paid_at timestamptz not null default now(),
  primary key (season_id, player_id, slot),
  foreign key (season_id, player_id, slot) references public.season_goals on delete cascade
);
alter table public.season_goal_payments enable row level security;
revoke all on public.season_goal_payments from public, anon, authenticated;

-- true = el total ya se abonó objetivo a objetivo (v2): la fila es solo el boletín y no mueve el mercado.
alter table public.season_goal_settlements add column paid_separately boolean not null default false;

-- Baremos de la spec §5 (24 partidos de referencia). d = dificultad; x = nota de corte (regularidad).
create function public.goal2_catalog()
returns table (family text, kind text, pos text, ref numeric, d text, x numeric)
language sql immutable security definer set search_path = '' as $$
  with lv(c, d) as (values ('T', 'trivial'), ('M', 'muy_facil'), ('F', 'facil'), ('D', 'media'), ('H', 'dificil'), ('L', 'legendaria')),
  t(family, kind, pos, refs, lvls) as (values
    ('goles', 'count', 'POR', '{1,2,3}'::numeric[], 'HHL'),
    ('goles', 'count', 'DEF', '{1,2,3,5,8,10}', 'FFDHHL'),
    ('goles', 'count', 'MED', '{1,2,3,5,8,10,15}', 'MFFDDHL'),
    ('goles', 'count', 'DEL', '{1,2,3,5,8,10,15,20}', 'TMMFDDHL'),
    ('asistencias', 'count', 'POR', '{1,3,5}', 'DHL'),
    ('asistencias', 'count', 'DEF', '{1,3,5,8,10,15}', 'MFDHHL'),
    ('asistencias', 'count', 'MED', '{1,3,5,8,10,15}', 'TMFDHL'),
    ('asistencias', 'count', 'DEL', '{1,3,5,8,10,15}', 'MFDDHL'),
    ('mvp', 'count', null, '{1,2,3,5,8}', 'MFDHL'),
    ('dandy', 'count', null, '{1,2,3,5,8}', 'MFDHL'),
    ('porterias_cero', 'count', 'POR', '{1,2,4,8}', 'FDHL'),
    ('penaltis_parados', 'count', 'POR', '{1,2,3}', 'DHL'),
    ('amarillas', 'limit', null, '{12,8,4,2}', 'TMFD'),
    ('rojas', 'limit', null, '{4,1,0}', 'TMF'),
    ('penaltis_cometidos', 'limit', null, '{5,2,0}', 'TMF'),
    ('propia', 'limit', null, '{5,2,0}', 'TMF'),
    ('nota', 'avg', null, '{0,4,5,6,7,8.5}', 'TMFDHL'),
    ('asistencia', 'pct', null, '{25,40,50,65,80,95}', 'TMFDHL')
  )
  select t.family, t.kind, t.pos, u.ref, lv.d, null::numeric
    from t cross join lateral unnest(t.refs) with ordinality u(ref, i)
    join lv on lv.c = substr(t.lvls, u.i::int, 1)
  union all
  select 'regularidad', 'pct', null, v.ref, v.d, v.x
    from (values (50, 'facil', 5), (65, 'media', 6), (75, 'dificil', 7), (85, 'legendaria', 8)) v(ref, d, x)
$$;
revoke all on function public.goal2_catalog() from public, anon, authenticated;

create function public.goal2_reward(p_difficulty text) returns numeric
language sql immutable security definer set search_path = '' as $$
  select case p_difficulty when 'muy_facil' then 1 when 'facil' then 3 when 'media' then 6
                           when 'dificil' then 15 when 'legendaria' then 30 else 0 end::numeric
$$;
revoke all on function public.goal2_reward(text) from public, anon, authenticated;

create function public.goal2_deadline(p_season int) returns timestamptz
language sql stable security definer set search_path = '' as $$
  select s.v2_since + interval '7 days'
    from private.goal_state s, public.season_windows() w
   where w.id = p_season and s.v2_since::date >= w.lo and s.v2_since::date < w.hi
     and not exists (select 1 from public.museum_certifications c where c.season_id = p_season)
$$;
revoke all on function public.goal2_deadline(int) from public, anon, authenticated;

-- Partidos aún por empezar.
create function public.goal2_remaining(p_season int) returns int
language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.matches m, public.season_windows() w
   where w.id = p_season and not m.cancelled and not m.finished and m.played_on >= w.lo and m.played_on < w.hi
     and (m.played_on + coalesce(m.kickoff, time '00:00')) at time zone 'Europe/Madrid' > now()
$$;
revoke all on function public.goal2_remaining(int) from public, anon, authenticated;

-- Opciones de un jugador: acumulativos y límites escalados a los partidos restantes; umbrales repetidos se
-- quedan con la dificultad más baja. Con menos de 5 partidos no hay medias ni límites (no habría muestra).
create function public.goal2_options(p_season int, p_player uuid)
returns table (option text, family text, kind text, t numeric, x numeric, cmp text, difficulty text, reward numeric)
language sql stable security definer set search_path = '' as $$
  with n as (select public.goal2_remaining(p_season) e),
  pl as (select public.card_pos(p.positions[1]::text) pos from public.players p where p.id = p_player),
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
revoke all on function public.goal2_options(int, uuid) from public, anon, authenticated;

-- Medición v2 (una pasada para todos los jugadores). hit = partido en que un acumulativo llega a la meta.
create function public.goal2_eval(p_season int, p_players uuid[])
returns table (player_id uuid, slot int, family text, kind text, t numeric, cmp text, value numeric, played int,
               eligible int, lesion int, reports int, hit uuid)
language sql stable security definer set search_path = '' as $$
  with g as materialized (
    select s.player_id, s.slot::int slot, substr(s.template_key, 4) family, s.params->>'kind' kind,
           (s.params->>'t')::numeric t, s.params->>'cmp' cmp, (s.params->>'x')::numeric x, s.committed_at since
      from public.season_goals s
     where s.season_id = p_season and s.rules_version = 2 and s.player_id = any(p_players)
  ), sc as materialized (
    select s.match_id, s.ord, s.played_on, m.goals_against,
           (m.played_on + coalesce(m.kickoff, time '00:00')) at time zone 'Europe/Madrid' starts
      from public.goal_scope(p_season) s join public.matches m on m.id = s.match_id
  ), fs as materialized (
    select f.player_id, f.match_id, f.score, f.mvp, f.dandy from public.form_series() f
      join sc on sc.match_id = f.match_id where f.player_id = any(p_players)
  ), rw as materialized (
    select p.player_id, sc.match_id, sc.ord, sc.played_on >= pl.created_at::date elig,
           a.match_id is not null played, r.match_id is not null rep,
           exists (select 1 from public.match_signups u where u.player_id = p.player_id and u.match_id = sc.match_id
                    and u.absence_reason = 'lesion') les,
           r.goals, r.assists, r.yellow_cards, r.red_card::int reds, r.pen_committed, r.own_goals, r.pen_saved,
           (coalesce(a.goalkeeper, false) and sc.goals_against = 0)::int clean,
           fs.score, coalesce(fs.mvp, false)::int mvp, coalesce(fs.dandy, false)::int dandy
      from (select distinct g.player_id, g.since from g) p
      join public.players pl on pl.id = p.player_id
      join sc on sc.starts >= p.since
      left join public.attendance a on a.match_id = sc.match_id and a.player_id = p.player_id and a.role = 'played'
      left join public.match_reports r on r.match_id = a.match_id and r.player_id = a.player_id
      left join fs on fs.match_id = a.match_id and fs.player_id = a.player_id
  ), j as (
    select g.*, rw.match_id, rw.ord, rw.elig, rw.played, rw.rep, rw.les, rw.score,
           coalesce(case g.family when 'goles' then rw.goals when 'asistencias' then rw.assists
             when 'amarillas' then rw.yellow_cards when 'rojas' then rw.reds when 'penaltis_cometidos' then rw.pen_committed
             when 'propia' then rw.own_goals when 'penaltis_parados' then rw.pen_saved when 'porterias_cero' then rw.clean
             when 'mvp' then rw.mvp when 'dandy' then rw.dandy end, 0) v
      from g left join rw on rw.player_id = g.player_id
  ), c as (
    select j.*, sum(j.v) over (partition by j.player_id, j.slot order by j.ord) run from j
  )
  select c.player_id, c.slot, c.family, c.kind, c.t, c.cmp,
         case c.family
           when 'nota' then round(avg(c.score), 2)
           when 'regularidad' then round(100.0 * count(*) filter (where c.score >= c.x) / nullif(count(c.score), 0), 2)
           when 'asistencia' then round(100.0 * count(*) filter (where c.played and c.elig) / nullif(count(*) filter (where c.elig), 0), 2)
           else sum(c.v) end::numeric,
         count(*) filter (where c.played)::int, count(*) filter (where c.elig)::int,
         count(*) filter (where c.les)::int, count(*) filter (where c.rep)::int,
         case when c.kind = 'count' then (array_agg(c.match_id order by c.ord) filter (where c.run >= c.t))[1] end
    from c
   group by c.player_id, c.slot, c.family, c.kind, c.t, c.cmp, c.x
$$;
revoke all on function public.goal2_eval(int, uuid[]) from public, anon, authenticated;

-- Abona los acumulativos ya cumplidos. Idempotente.
create function public.goal2_pay(p_season int) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_pl uuid[];
begin
  if not public.is_member() then return; end if;
  select array_agg(distinct g.player_id) into v_pl from public.season_goals g
   where g.season_id = p_season and g.rules_version = 2 and g.params->>'kind' = 'count'
     and (g.params->>'reward')::numeric > 0
     and not exists (select 1 from public.season_goal_payments p
                      where p.season_id = g.season_id and p.player_id = g.player_id and p.slot = g.slot);
  if v_pl is null then return; end if;
  perform pg_advisory_xact_lock(hashtext('goal_settle:' || p_season));
  insert into public.season_goal_payments (season_id, player_id, slot, match_id, amount)
  select p_season, e.player_id, e.slot, e.hit, (g.params->>'reward')::numeric
    from public.goal2_eval(p_season, v_pl) e
    join public.season_goals g on g.season_id = p_season and g.player_id = e.player_id and g.slot = e.slot
   where e.hit is not null and (g.params->>'reward')::numeric > 0 and g.void_reason is distinct from 'admin'
  on conflict (season_id, player_id, slot) do nothing;
end $$;
revoke all on function public.goal2_pay(int) from public, anon, authenticated;

-- Cierre v2: sobrescribe lo que la liquidación v1 dejó en las filas y boletines de los jugadores v2.
create function public.goal2_close(p_season int) returns void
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
                when p.slot is not null then null
                when e.kind = 'limit' and e.value > e.t then null
                when e.eligible > 0 and e.lesion >= 0.5 * e.eligible then 'lesion'
                when e.eligible = 0 then 'sin_dato'
                when (e.kind = 'limit' or e.family in ('goles', 'asistencias', 'penaltis_parados'))
                     and e.reports < 0.5 * e.played then 'sin_dato'
           end vr,
           p.slot is not null
             or (case when e.cmp = '<=' then e.value <= e.t else coalesce(e.value >= e.t, false) end
                 and (e.kind = 'count' or e.family = 'asistencia' or (e.played >= 5 and e.played >= 0.5 * e.eligible))) ok
      from e
      join public.season_goals g on g.season_id = p_season and g.player_id = e.player_id and g.slot = e.slot
      left join public.season_goal_payments p
        on p.season_id = p_season and p.player_id = e.player_id and p.slot = e.slot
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
revoke all on function public.goal2_close(int) from public, anon, authenticated;

-- v1 intacta con otro nombre; los envoltorios añaden v2 sin tocar sus reglas.
alter function public.goal_materialize(int) rename to goal_materialize_v1;
create function public.goal_materialize(p_season int) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.season_goal_settlements s where s.season_id = p_season) then
    perform public.goal2_pay(p_season);
  end if;
  perform public.goal_materialize_v1(p_season);
end $$;
revoke all on function public.goal_materialize(int) from public, anon, authenticated;

alter function public.goal_settle(int, boolean) rename to goal_settle_v1;
create function public.goal_settle(p_season int, p_force boolean default false) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare v_n int;
begin
  v_n := public.goal_settle_v1(p_season, p_force);
  if v_n > 0 then
    -- Reliquidar (admin, ya comprobado en v1) rehace los pagos v2: aplica la diferencia sin duplicar.
    if p_force then delete from public.season_goal_payments p where p.season_id = p_season; end if;
    perform public.goal2_close(p_season);
  end if;
  return v_n;
end $$;
revoke all on function public.goal_settle(int, boolean) from public, anon, authenticated;

alter function public.goal_progress(int, uuid) rename to goal_progress_v1;
create function public.goal_progress(p_season int, p_player uuid)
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
           case when exists (select 1 from public.season_goal_payments p
                              where p.season_id = p_season and p.player_id = p_player and p.slot = e.slot) then 'completado'
                when e.played = 0 or e.value is null then 'sin_empezar'
                when e.kind = 'limit' and e.value > e.t then 'fallido'
                when e.kind = 'count' and e.value >= e.t then 'completado'
                when e.cmp = '<=' or e.value >= e.t then 'completado_prov'
                else 'en_progreso' end
      from public.goal2_eval(p_season, array[p_player]) e;
  end if;
end $$;
revoke all on function public.goal_progress(int, uuid) from public, anon, authenticated;

create or replace function public.goal_slot_json(g public.season_goals, p_value numeric, p_projection numeric, p_state text, p_own boolean)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('slot', g.slot, 'key', g.template_key, 'difficulty', g.difficulty,
           't', (g.params->>'t')::numeric, 'cmp', g.params->>'cmp', 'value', p_value, 'projection', p_projection,
           'state', p_state, 'result', g.result, 'reward', g.reward)
         || case when g.rules_version >= 2 then jsonb_build_object('rules_version', 2, 'x', g.params->'x',
                   'potential', g.params->'reward',
                   'paid', coalesce((select p.amount from public.season_goal_payments p
                             where p.season_id = g.season_id and p.player_id = g.player_id and p.slot = g.slot), 0))
                 else '{}'::jsonb end
         || case when p_own then jsonb_build_object('void_reason', g.void_reason, 'baseline', g.baseline) else '{}'::jsonb end
$$;
revoke all on function public.goal_slot_json(public.season_goals, numeric, numeric, text, boolean) from public, anon, authenticated;

-- RPC: ¿puedo renegociar y qué puedo elegir?
create function public.goal_options() returns jsonb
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
    'position', (select public.card_pos(p.positions[1]::text) from public.players p where p.id = v_me),
    'options', case when v_open then coalesce((
       select jsonb_agg(to_jsonb(o) order by o.family, o.reward, o.t) from public.goal2_options(v_s, v_me) o), '[]'::jsonb)
       else '[]'::jsonb end);
end $$;
revoke all on function public.goal_options() from public, anon, authenticated;
grant execute on function public.goal_options() to authenticated;

-- RPC: firma las 5 cláusulas (ids de goal_options). Sustituye las v1 de la temporada; sin vuelta atrás.
create function public.goal_sign(p_options text[]) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_s int;
  v_rest int;
  v_n int;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_s := (select cs.id from public.current_season() cs);
  perform pg_advisory_xact_lock(hashtext('goals:' || v_s));
  if not coalesce(now() < public.goal2_deadline(v_s), false) then
    raise exception 'El plazo para renegociar tus objetivos ha terminado.';
  end if;
  if exists (select 1 from public.season_goals g where g.season_id = v_s and g.player_id = v_me
              and (g.rules_version = 2 or g.settled_at is not null)) then
    raise exception 'Ya has firmado tus objetivos.';
  end if;
  select count(distinct o.family) into v_n
    from public.goal2_options(v_s, v_me) o where o.option = any(p_options);
  if coalesce(cardinality(p_options), 0) <> 5 or v_n <> 5
     or (select count(*) from public.goal2_options(v_s, v_me) o where o.option = any(p_options)) <> 5 then
    raise exception 'Elige cinco objetivos válidos de cinco categorías distintas.';
  end if;
  v_rest := public.goal2_remaining(v_s);

  insert into private.season_goals_replaced (season_id, player_id, goals)
  select v_s, v_me, jsonb_agg(to_jsonb(g)) from public.season_goals g
   where g.season_id = v_s and g.player_id = v_me
  having count(*) > 0;
  delete from public.season_goals g where g.season_id = v_s and g.player_id = v_me;

  insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, status, committed_at, rules_version)
  select v_s, v_me, u.i, 'v2_' || o.family, o.difficulty,
         jsonb_build_object('t', o.t, 'cmp', o.cmp, 'x', o.x, 'kind', o.kind, 'reward', o.reward, 'planned', v_rest),
         'active', now(), 2
    from unnest(p_options) with ordinality u(option, i)
    join public.goal2_options(v_s, v_me) o on o.option = u.option;

  return (select jsonb_agg(public.goal_slot_json(g, null, null, 'sin_empezar', true) order by g.slot)
            from public.season_goals g where g.season_id = v_s and g.player_id = v_me);
end $$;
revoke all on function public.goal_sign(text[]) from public, anon, authenticated;
grant execute on function public.goal_sign(text[]) to authenticated;

-- Mercado: los pagos v2 entran por el mismo origen 'goal' (así Museo y premios mensuales los descuentan).
create or replace function public.goal_extras()
returns table (player_id uuid, match_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select x.player_id, x.match_id, sum(x.d)
    from (select s.player_id, s.match_id, s.total d from public.season_goal_settlements s
           where s.total <> 0 and not s.paid_separately
          union all
          select p.player_id, p.match_id, p.amount from public.season_goal_payments p) x
   group by 1, 2
$$;
revoke all on function public.goal_extras() from public, anon, authenticated;

create or replace function public.goal_paid(p_from date, p_to date) returns table (player_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select e.player_id, e.delta
    from (select s.player_id, s.match_id, s.total delta from public.season_goal_settlements s
           where s.total <> 0 and not s.paid_separately
          union all
          select p.player_id, p.match_id, p.amount from public.season_goal_payments p) e
    join public.matches m on m.id = e.match_id and m.finished and not m.cancelled
   where m.played_on >= coalesce(p_from, '-infinity'::date) and m.played_on <= coalesce(p_to, 'infinity'::date)
$$;
revoke all on function public.goal_paid(date, date) from public, anon, authenticated;

create or replace function public.market_extras_other(p_year int)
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
    from (select x.player_id, x.match_id, x.id, x.total from public.season_goal_settlements x where not x.paid_separately
          union all
          select p.player_id, p.match_id, p.id, p.amount from public.season_goal_payments p) s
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
