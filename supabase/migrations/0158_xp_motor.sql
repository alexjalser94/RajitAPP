-- 0158 (v1.0.58): motor de XP, niveles y prestigio (spec 18). Sin pantallas ni RPC de miembros: todo interno.
-- * xp_entries es el libro: la clave (jugador, key) es la obligación, así que nada se paga dos veces. Corregir cambia
--   `amount` y sube `revision`; anular pone `voided_at`; restituir lo quita. El nivel siempre se deriva del saldo.
-- * La XP de votar se abona junta al acabar la temporada (D1): partido a partido delataría quién votó. De `ballots` solo
--   se lee que existe el recibo; ninguna tabla de votos. No hay asiento «pendiente».
-- * Cero euros: nada de mercado, cartas, contrato ni objetivos lee la XP.

-- 1. Baremo (S18 §4). Lo que no está aquí vale 0. amount null = según rareza y grado.
create function public.xp_rules()
returns table (id text, family text, amount int, active boolean, reason text)
language sql immutable security definer set search_path = '' as $$
  values
    ('xp_play', 'participacion', 100, true, null),
    ('xp_dt', 'participacion', 100, true, null),
    ('xp_spectator', 'participacion', 30, true, null),
    ('xp_vote', 'votacion', 50, true, 'en bloque al acabar la temporada'),
    ('xp_porra_entry', 'porra', 10, false, 'sin módulo de porra'),
    ('xp_porra_exact', 'porra', 50, false, 'sin módulo de porra'),
    ('xp_fantasy_entry', 'fantasy', 15, false, 'sin módulo de Fantasy'),
    ('xp_humometer_entry', 'humometro', 15, true, null),
    ('xp_goal', 'goles', 20, true, null),
    ('xp_assist', 'asistencias', 20, true, null),
    ('xp_mvp', 'reconocimientos', 50, true, null),
    ('xp_dandy', 'reconocimientos', 30, true, null),
    ('xp_clean_sheet', 'porteria', 30, true, null),
    ('xp_duel_complete', 'retos', 20, true, null),
    ('xp_duel_win', 'retos', 20, true, null),
    ('xp_mission_easy', 'misiones', 20, true, null),
    ('xp_mission_medium', 'misiones', 40, true, null),
    ('xp_mission_hard', 'misiones', 75, true, null),
    ('xp_mission_legend', 'misiones', 150, true, null),
    ('xp_record', 'records', 75, true, null),
    ('xp_card_special', 'cartas', 50, true, null),
    ('xp_obj_trivial', 'objetivos', 0, true, null),
    ('xp_obj_very_easy', 'objetivos', 10, true, null),
    ('xp_obj_easy', 'objetivos', 25, true, null),
    ('xp_obj_medium', 'objetivos', 75, true, null),
    ('xp_obj_hard', 'objetivos', 150, true, null),
    ('xp_obj_legend', 'objetivos', 300, true, null),
    ('xp_trophy', 'trofeos', null, true, 'rarity_xp y grade_xp, solo ELIGIBLE')
$$;

-- 2. Libro y marca de la última sincronización.
create table public.xp_entries (
  player_id uuid not null references public.players on delete cascade,
  key text not null,
  rule text not null,
  family text not null,
  amount int not null check (amount >= 0),
  match_id uuid references public.matches on delete set null, -- null = no se gana en una jornada concreta
  season_id smallint,
  effective_on date, -- null = no consta
  trophy_key text references public.trophies,
  grade smallint,
  revision int not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  voided_at timestamptz,
  primary key (player_id, key)
);
create table public.xp_state (
  id boolean primary key default true check (id),
  at timestamptz not null default '-infinity'
);
insert into public.xp_state default values;
alter table public.xp_entries enable row level security;
alter table public.xp_state enable row level security;
revoke all on public.xp_entries, public.xp_state from public, anon, authenticated;

-- 3. Lo que cada cuenta activa debería tener hoy. Necesita sesión de miembro (visible_match_ids).
create function public.xp_expected()
returns table (player_id uuid, key text, rule text, family text, amount int, match_id uuid, season_id smallint,
               effective_on date, trophy_key text, grade smallint)
language sql stable security definer set search_path = ''
-- como match_award_winners: todo se cruza por igualdad y las funciones se estiman en pocas filas
set enable_nestloop = off as $$
  with sw as materialized (select s.id, s.lo, s.hi, s.ends_on from public.season_windows() s
  ), mc as materialized ( -- partidos cerrados
    select m.id, m.played_on d, m.coach_player_id cp, m.goals_against ga,
           (select sw.id from sw where m.played_on >= sw.lo and m.played_on < sw.hi) sid
      from public.matches m
     where m.published and m.finished and not m.cancelled and m.voting_closes_at <= now()
  ), vis as materialized (select mc.* from mc join public.visible_match_ids() v(id) on v.id = mc.id
  ), ended as materialized (
    -- Temporada acabada: pasó su último día y no le queda ningún partido por jugar o votar.
    select sw.id, sw.ends_on, coalesce(lag(sw.ends_on) over (order by sw.ends_on), '-infinity') prev,
           sw.ends_on < current_date and not exists (
             select 1 from public.matches m where not m.cancelled and m.played_on <= sw.ends_on
                and (not m.finished or coalesce(m.voting_closes_at > now(), false))) ok
      from sw
  ), sg as materialized (
    select m.id mid, m.d, m.sid, u.pid, u.rule
      from (select a.match_id, a.player_id pid, 'xp_play' rule from public.attendance a where a.role = 'played'
            union all select mc.id, mc.cp, 'xp_dt' from mc where mc.cp is not null
            union all select s.match_id, s.player_id, 'xp_spectator' from public.match_signups s
                       where s.signup_role = 'spectator' and s.status = 'attended') u
      join mc m on m.id = u.match_id
  ), ch as materialized (
    select c.match_id, u.pid, bool_or(c.winner_id = u.pid) won
      from public.challenge_results_core(null) c cross join lateral (values (c.sender_id), (c.receiver_id)) u(pid)
     where c.state in ('win', 'draw') group by c.match_id, u.pid
  ), fact (pid, key, rule, qty, mid, sid, d) as (
    -- Rol: uno por partido, el de más valor (el orden alfabético no decide: xp_play y xp_dt valen lo mismo).
    (select distinct on (sg.pid, sg.mid) sg.pid, 'role:' || sg.mid, sg.rule, 1, sg.mid, sg.sid, sg.d
       from sg order by sg.pid, sg.mid, array_position(array['xp_play', 'xp_dt', 'xp_spectator'], sg.rule))
    union all
    -- Un partido posterior al fin de su temporada (amistoso de verano) se abona con el lote de la siguiente: suelto
    -- delataría quién lo votó.
    select b.voter_id, 'vote:' || mc.id, 'xp_vote', 1, mc.id, mc.sid, mc.d
      from public.ballots b join mc on mc.id = b.match_id
     where exists (select 1 from ended e where e.ok and mc.d > e.prev and mc.d <= e.ends_on)
    union all
    select e.player_id, 'humo:' || vis.id, 'xp_humometer_entry', 1, vis.id, vis.sid, vis.d
      from public.match_expectations e join vis on vis.id = e.match_id
    union all
    select r.player_id, v.k || ':' || mc.id, v.rule, v.n, mc.id, mc.sid, mc.d
      from public.match_reports r join mc on mc.id = r.match_id
      cross join lateral (values ('goal', 'xp_goal', r.goals::int), ('assist', 'xp_assist', r.assists::int)) v(k, rule, n)
    union all
    select w.target_id, w.award::text || ':' || mc.id, 'xp_' || w.award::text, 1, mc.id, mc.sid, mc.d
      from public.match_award_winners() w join mc on mc.id = w.match_id where w.award in ('mvp', 'dandy')
    union all
    -- Como en los récords (0142): con dos porteros no se sabe de quién es.
    select g.pid, 'clean:' || mc.id, 'xp_clean_sheet', 1, mc.id, mc.sid, mc.d
      from (select a.match_id, (array_agg(a.player_id))[1] pid from public.attendance a
             where a.role = 'played' and a.goalkeeper group by a.match_id having count(*) = 1) g
      join mc on mc.id = g.match_id where mc.ga = 0
    union all
    select ch.pid, v.k || ':' || mc.id, v.rule, 1, mc.id, mc.sid, mc.d
      from ch join mc on mc.id = ch.match_id
      cross join lateral (values ('duel', 'xp_duel_complete', true), ('duelwin', 'xp_duel_win', ch.won)) v(k, rule, ok)
     where v.ok
    union all
    select a.player_id, 'mission:' || vis.id, case a.difficulty when 'facil' then 'xp_mission_easy' when 'media' then 'xp_mission_medium'
             when 'dificil' then 'xp_mission_hard' when 'legendaria' then 'xp_mission_legend' end, 1, vis.id, vis.sid, vis.d
      from public.mission_assignments a join vis on vis.id = a.match_id where a.settled_status = 'completed'
    union all
    -- Solo liquidados: hasta entonces cada uno es secreto para los demás, también el ya cobrado (0128).
    select g.player_id, 'goal_obj:' || g.season_id || ':' || g.slot,
           case g.difficulty when 'trivial' then 'xp_obj_trivial' when 'muy_facil' then 'xp_obj_very_easy' when 'facil' then 'xp_obj_easy'
             when 'media' then 'xp_obj_medium' when 'dificil' then 'xp_obj_hard' when 'legendaria' then 'xp_obj_legend' end,
           1, null, g.season_id, m.played_on
      from public.season_goals g
      join public.season_goal_settlements z on z.season_id = g.season_id and z.player_id = g.player_id
      left join public.season_goal_payments p on p.season_id = g.season_id and p.player_id = g.player_id and p.slot = g.slot
      left join public.matches m on m.id = coalesce(p.match_id, z.match_id)
     where g.result = 'completed'
    union all
    -- Los totales de trofeos y de cartas serían circulares. Lo de temporada y premios no pertenece a una jornada.
    select u.pid, 'record:' || e.key || ':' || mc.id, 'xp_record', 1,
           case when d.grain <> 'T' and d.section <> 'premios' then mc.id end, mc.sid, mc.d
      from public.record_events e join public.record_defs() d on d.key = e.key join mc on mc.id = e.match_id
      cross join lateral unnest(e.owners) u(pid)
     where (e.type in ('BROKEN', 'RECAPTURED') or (e.type = 'SELF_IMPROVED' and d.grain = 'P'))
       and not d.neg and not d.minor and d.section <> 'equipo' and e.key not in ('trofeos_total', 'cartas_tipos_total')
    union all
    -- Una por tipo. mvp, dandy y record_breaker ya los pagó el hecho; las negativas, 0.
    (select distinct on (c.player_id, c.edition) c.player_id, 'card:' || c.edition, 'xp_card_special', 1,
            case when c.edition not in ('potm', 'tots', 'futuras', 'balon_oro') then mc.id end, mc.sid, mc.d
       from public.card_editions() c join mc on mc.id = c.match_id
      where c.edition in ('modo_dios', 'on_fire', 'winter', 'moments', 'redencion', 'heroe', 'potm', 'tots', 'futuras',
                          'leyenda', 'balon_oro', 'agente_007', 'headliners')
      order by c.player_id, c.edition, c.played_on, c.jornada nulls last, c.match_id)
  ), q as (
    select f.pid, f.key, r.id rule, r.family, r.amount * f.qty amount, f.mid, f.sid::smallint sid, f.d, null::text tk, null::smallint grade
      from fact f join public.xp_rules() r on r.id = f.rule and r.active
    union all
    select t.player_id, 'trophy:' || t.trophy_key || case when t.grade = 0 then ':u' else ':g' || t.grade end, r.id, r.family,
           case when t.grade = 0 then public.rarity_xp(k.rarity)
                else public.grade_xp(public.rarity_xp(k.rarity), t.grade) - public.grade_xp(public.rarity_xp(k.rarity), t.grade - 1) end,
           t.match_id, t.season_id, t.effective_on, t.trophy_key, nullif(t.grade, 0)::smallint
      from public.trophy_milestones() t
      join public.trophies k on k.key = t.trophy_key and k.xp_policy = 'ELIGIBLE' and not k.negative
      join public.xp_rules() r on r.id = 'xp_trophy'
  )
  select q.pid, q.key, q.rule, q.family, q.amount, q.mid, q.sid, q.d, q.tk, q.grade
    from q join public.players p on p.id = q.pid and p.active and not p.pending
   where q.amount > 0
$$;

-- 4. Deja el libro como xp_expected(), escribiendo solo diferencias. Como mucho cada 3 minutos y nunca dos a la vez.
-- Las cuentas inactivas conservan lo que tenían.
create or replace function public.xp_sync() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  -- Sin sesión de miembro las fuentes salen vacías y se anularía todo.
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('xp_sync', 0)) then return; end if;
  update public.xp_state set at = now() where id and at < now() - interval '3 minutes';
  if not found then return; end if;
  with e as materialized (select * from public.xp_expected()
  ), up as (
    insert into public.xp_entries as x (player_id, key, rule, family, amount, match_id, season_id, effective_on, trophy_key, grade)
    select e.player_id, e.key, e.rule, e.family, e.amount, e.match_id, e.season_id, e.effective_on, e.trophy_key, e.grade from e
    on conflict (player_id, key) do update
      set rule = excluded.rule, family = excluded.family, amount = excluded.amount, match_id = excluded.match_id,
          season_id = excluded.season_id, effective_on = excluded.effective_on, voided_at = null, updated_at = now(),
          revision = x.revision + (x.amount <> excluded.amount)::int
      where (x.rule, x.family, x.amount, x.match_id, x.season_id, x.effective_on, x.voided_at)
            is distinct from (excluded.rule, excluded.family, excluded.amount, excluded.match_id, excluded.season_id,
                              excluded.effective_on, null::timestamptz)
  )
  update public.xp_entries x set voided_at = now(), updated_at = now()
   where x.voided_at is null
     and x.player_id in (select p.id from public.players p where p.active and not p.pending)
     and not exists (select 1 from e where e.player_id = x.player_id and e.key = x.key);
end $$;

-- 5. Nivel, prestigio y rango de un saldo (S18 §6, §8 y §9). T(L) = 100(L-1) + 2(L-1)(L-2); ciclo completo = T(100) = 29304.
create function public.xp_level(p_xp bigint)
returns table (prestige int, cycle_xp int, level int, level_xp int, next_cost int, rank text, maxed boolean)
language sql immutable security definer set search_path = '' as $$
  select c.p, c.cx, l.n, c.cx - l.t, case when l.n < 100 then 100 + 4 * (l.n - 1) end,
         case when l.n >= 100 then 'dios_rajitapp' when l.n >= 90 then 'semidios_rajadas' when l.n >= 80 then 'inmortal'
              when l.n >= 70 then 'rajador_supremo' when l.n >= 60 then 'patrimonio_municipal' when l.n >= 50 then 'leyenda_barrio'
              when l.n >= 40 then 'mariscal_municipal' when l.n >= 30 then 'general_vestuario' when l.n >= 25 then 'cacique_vestuario'
              when l.n >= 20 then 'veterano_barro' when l.n >= 15 then 'futbolista_municipal' when l.n >= 10 then 'canterano'
              when l.n >= 5 then 'recogepelotas' else 'becario' end,
         l.n = 100
    from (select z.p, least(29304, z.x - z.p * 29304)::int cx
            from (select v.x, least(10, v.x / 29304)::int p from (select greatest(0, coalesce(p_xp, 0)) x) v) z) c
    cross join lateral (select g.n, 100 * (g.n - 1) + 2 * (g.n - 1) * (g.n - 2) t from generate_series(1, 100) g(n)
                         where 100 * (g.n - 1) + 2 * (g.n - 1) * (g.n - 2) <= c.cx order by g.n desc limit 1) l
$$;

revoke all on function public.xp_rules(), public.xp_expected(), public.xp_sync(), public.xp_level(bigint)
  from public, anon, authenticated;

-- 6. Carga inicial de todo lo ya jugado, sin avisos ni noticias. Sin handler a propósito: si falla, se deshace entera.
-- Sin admin activo no hay sesión posible: la hará el cron. seen_xp sigue a null (la primera visita enseña el resumen).
set local statement_timeout = 0;
do $$
declare v_admin uuid;
begin
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  begin -- las marcas batidas salen de la caché de récords
    perform public.records_cache_refresh();
  exception when others or query_canceled then
    raise warning '0158 records_cache_refresh: % %', sqlstate, sqlerrm;
  end;
  perform public.xp_sync();
end $$;
