-- 0105 (v1.0.2): Contrato del jugador (Oficina deportiva). Documento humorístico sin efectos reales.
-- * Derivado SOLO de datos ya visibles: form_series() (k >= 3, votación cerrada), market_ledger(null), attendance,
--   match_signups (solo status/absence_reason is null: el motivo nunca sale), season_window, y tablas congeladas
--   (season_award_results revelados, season_goal_settlements, legend_unlocks, museum_certifications).
--   Nunca ratings/award_votes/month_votes/ballots/month_ballots/gala_*. Sin excepción de anonimato ni autores.
-- * Humómetro no existe: pesos renormalizados N .40, F .30, M .15, A .10 (contract_params).
-- * contract_state / contract_events: RLS sin políticas, sin grants; solo player_contract (RPC) las expone.
-- * contract_sync es un paso más de press_generate (redefinida: cuerpo de 0103 + SOLO añadidos).
-- * Internas (sin grant): contract_params, contract_clause, contract_confidence, contract_role, contract_role_step,
--   contract_series, contract_sync. RPC miembros: player_contract.
set local statement_timeout = 0; -- db push: el backfill no debe cortarse

alter table public.press_state add column if not exists contract_check timestamptz not null default '-infinity';

create table public.contract_state (
  season_id smallint not null references public.seasons on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  match_id uuid references public.matches on delete set null,  -- último partido propio evaluado
  role text,
  status text not null,
  confidence numeric(6,2),
  components jsonb,  -- {n,f,m,a}; null = no evaluable
  value numeric(10,2),
  pending_role text,
  pending_n smallint,
  trend smallint,
  rules_version smallint not null,
  updated_at timestamptz not null default now(),
  primary key (season_id, player_id)
);
create index contract_state_player on public.contract_state (player_id);
alter table public.contract_state enable row level security;
revoke all on public.contract_state from public, anon, authenticated;

create table public.contract_events (
  id uuid primary key default gen_random_uuid(),
  event_key text not null unique,  -- season:player:type:match|ref
  season_id smallint not null references public.seasons on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  event_type text not null check (event_type in ('emitido', 'rol', 'estado', 'rehabilitado', 'mejora', 'renovado_objetivos',
                                                 'balon_oro', 'balon_plomo', 'vitalicio', 'archivado')),
  match_id uuid references public.matches on delete set null,
  ref text,
  old_role text,
  new_role text,
  old_status text,
  new_status text,
  snapshot jsonb,  -- {valor, clausula, confianza} (archivado: + role, status)
  rules_version smallint not null,
  revision int not null default 1,
  voided_at timestamptz,  -- nunca se borra: lo que deja de sostenerse se anula
  news boolean not null default false,  -- se fija al insertar
  effective_on date,
  created_at timestamptz not null default now()
);
create index contract_events_player on public.contract_events (player_id, season_id);
create index contract_events_season on public.contract_events (season_id, event_type);
alter table public.contract_events enable row level security;
revoke all on public.contract_events from public, anon, authenticated;

alter table public.news drop constraint news_kind_check,
  add constraint news_kind_check check (kind in ('portada', 'mercado', 'reto', 'mision', 'mensual', 'museo', 'objetivo', 'gala', 'contrato'));


-- Constantes. Las ventanas de los estados (2/3/5 partidos) están fijas en contract_series (frames de ventana).
create function public.contract_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"rules_version":1,"weights":{"n":0.40,"f":0.30,"m":0.15,"a":0.10},"min_matches":3,"clause_mult":2,"base_value":100,
    "bands":[[95,"patrimonio"],[85,"franquicia"],[75,"titular"],[65,"pieza"],[55,"rotacion"],[45,"fondo"],[35,"parche"],
             [25,"transferible"],[15,"cedido"],[5,"revision"],[0,"rescision"]],
    "transfer_f":25,"transfer_c":35,"vaya_n":2,"low_score":5,"top_f":85,"rehab_f":55,"mvp_n":2,
    "trend_gap":3,"trend_min":2,"cooldown":3}'::jsonb
$$;
revoke execute on function public.contract_params() from public, anon, authenticated;

create function public.contract_clause(p_value numeric) returns numeric
language sql immutable security definer set search_path = '' as $$
  select round(greatest(0, p_value) * (public.contract_params()->>'clause_mult')::numeric, 2)
$$;
revoke execute on function public.contract_clause(numeric) from public, anon, authenticated;

-- Media ponderada de los componentes evaluables (nulos fuera, pesos renormalizados); todos nulos -> null.
create function public.contract_confidence(p_n numeric, p_f numeric, p_m numeric, p_a numeric) returns numeric
language sql immutable security definer set search_path = '' as $$
  select round(sum(x.w * x.v) / nullif(sum(x.w), 0), 2)
    from (select public.contract_params()->'weights' wt) p
    cross join lateral (values ((p.wt->>'n')::numeric, p_n), ((p.wt->>'f')::numeric, p_f),
                               ((p.wt->>'m')::numeric, p_m), ((p.wt->>'a')::numeric, p_a)) x(w, v)
   where x.v is not null
$$;
revoke execute on function public.contract_confidence(numeric, numeric, numeric, numeric) from public, anon, authenticated;

create function public.contract_role(p_c numeric) returns text
language sql immutable security definer set search_path = '' as $$
  select b->>1 from jsonb_array_elements(public.contract_params()->'bands') b
   where p_c is not null and greatest(0, round(p_c)) >= (b->>0)::numeric
   order by (b->>0)::numeric desc limit 1
$$;
revoke execute on function public.contract_role(numeric) from public, anon, authenticated;

-- Histéresis del rol: un cambio exige 2 partidos propios seguidos con banda candidata distinta en la misma
-- dirección (nuevo rol = la más cercana al anterior); volver a la banda del rol cancela el pendiente.
create function public.contract_role_step(p_role text, p_pending text, p_n smallint, p_cand text,
                                          out role text, out pending_role text, out pending_n smallint)
language plpgsql immutable security definer set search_path = '' as $$
declare
  v_b jsonb := public.contract_params()->'bands';
  i_r int; i_p int; i_c int;
begin
  role := p_role; pending_role := p_pending; pending_n := coalesce(p_n, 0);
  if p_cand is null then return; end if;
  pending_role := null; pending_n := 0;
  if p_role is null then role := p_cand; return; end if;
  if p_cand = p_role then return; end if;
  select t.o into i_r from jsonb_array_elements(v_b) with ordinality t(b, o) where t.b->>1 = p_role;
  select t.o into i_c from jsonb_array_elements(v_b) with ordinality t(b, o) where t.b->>1 = p_cand;
  select t.o into i_p from jsonb_array_elements(v_b) with ordinality t(b, o) where t.b->>1 = p_pending;
  if i_p is not null and sign(i_p - i_r) = sign(i_c - i_r) then
    pending_n := coalesce(p_n, 0) + 1;
    pending_role := case when abs(i_c - i_r) < abs(i_p - i_r) then p_cand else p_pending end;
  else
    pending_n := 1; pending_role := p_cand;
  end if;
  if pending_n >= 2 then role := pending_role; pending_role := null; pending_n := 0; end if;
end $$;
revoke execute on function public.contract_role_step(text, text, smallint, text) from public, anon, authenticated;

-- Serie del contrato por partido propio válido de la temporada (jugadores activos y no pendientes).
-- N, A acotados a la temporada; F y valor (M) oficiales sin acotar. Ausentarse no genera fila.
create function public.contract_series(p_season smallint)
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, value numeric,
               n numeric, f numeric, m numeric, a numeric, confidence numeric, cand_role text, role text,
               pending_role text, pending_n smallint, status text, trend smallint, events text[])
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  prm jsonb := public.contract_params();
  w record;
  r record;
  st record;
  v_pid uuid;
  v_role text;
  v_pend text;
  v_pn smallint;
  v_status text;
  v_crisis boolean;
  v_mejora boolean;
  v_st text;
  v_ev text[];
begin
  select sw.d_from, sw.d_to into w from public.season_window(p_season) sw;
  if w.d_from is null then return; end if;
  for r in
    with fs as materialized (
      select s.player_id pid, s.match_id mid, s.played_on pon, s.jornada jor, s.f, s.score, s.mvp, s.vaya,
             row_number() over (partition by s.player_id order by s.ord)::int sord,
             avg(s.score) over (partition by s.player_id order by s.ord) avg_score
        from public.form_series() s
        join public.players p on p.id = s.player_id and p.active and not p.pending
       where s.played_on >= w.d_from and s.played_on <= w.d_to
    ), ml as materialized (
      select l.player_id pid, l.played_on pon, l.jornada jor, l.value_after from public.market_ledger(null) l
    ), sm as materialized (
      select x.id, x.played_on pon from public.matches x
       where x.published and x.finished and not x.cancelled and public.results_visible(x.id)
         and x.played_on >= w.d_from and x.played_on <= w.d_to
    ), att as materialized (
      select at2.player_id pid, sm.pon, true played from public.attendance at2 join sm on sm.id = at2.match_id
       where at2.role = 'played'
      union all
      select g.player_id, sm.pon, false from public.match_signups g join sm on sm.id = g.match_id
       where g.status = 'absent' and g.absence_reason is null  -- con motivo: fuera (y el motivo nunca sale)
    ), b as (
      select fs.*, v.value_after val,
             case when fs.sord >= (prm->>'min_matches')::int
                  then least(100, greatest(0, 100 * (fs.avg_score + 2) / 12)) end nn,
             least(100, greatest(0, 50 * coalesce(v.value_after, (prm->>'base_value')::numeric) / 100)) mm,
             (select 100.0 * count(*) filter (where att.played) / nullif(count(*), 0)
                from att where att.pid = fs.pid and att.pon <= fs.pon) aa
        from fs
        left join lateral (select ml.value_after from ml where ml.pid = fs.pid and ml.pon <= fs.pon
                            order by ml.pon desc, ml.jor desc nulls last limit 1) v on true
    ), c as (
      select b.*, public.contract_confidence(b.nn, b.f, b.mm, b.aa) cc from b
    )
    select c.*,
           lag(c.f, 1) over wp f1, lag(c.f, 2) over wp f2,
           lag(c.cc, (prm->>'trend_gap')::int) over wp cc_prev,
           count(*) filter (where c.vaya) over w3 vaya3,
           count(*) over w3 n3,
           bool_and(c.score < (prm->>'low_score')::numeric) over w3 low3,
           count(*) filter (where c.mvp) over w5 mvp5
      from c
    window wp as (partition by c.pid order by c.sord),
           w3 as (partition by c.pid order by c.sord rows 2 preceding),
           w5 as (partition by c.pid order by c.sord rows 4 preceding)
     order by c.pid, c.sord
  loop
    if v_pid is distinct from r.pid then
      v_pid := r.pid; v_role := null; v_pend := null; v_pn := 0; v_status := null; v_crisis := false; v_mejora := false;
    end if;
    v_ev := '{}';
    v_st := case when r.sord < (prm->>'min_matches')::int or r.f is null then 'observacion'
                 when r.f < (prm->>'transfer_f')::numeric and r.f1 < (prm->>'transfer_f')::numeric
                      and r.cc <= (prm->>'transfer_c')::numeric then 'transferible'
                 when r.vaya3 >= (prm->>'vaya_n')::int then 'revision'
                 when r.n3 = 3 and r.low3 then 'vigilancia'
                 when r.f >= (prm->>'top_f')::numeric and r.f1 >= (prm->>'top_f')::numeric
                      and r.f2 >= (prm->>'top_f')::numeric then 'intocable'
                 else 'vigente' end;
    if v_status is not null and v_st <> v_status then v_ev := v_ev || 'estado'::text; end if;
    if v_st in ('revision', 'transferible') then
      v_crisis := true;
    elsif v_crisis and r.f >= (prm->>'rehab_f')::numeric and r.f1 >= (prm->>'rehab_f')::numeric then
      v_ev := v_ev || 'rehabilitado'::text; v_crisis := false;
    end if;
    if r.mvp5 >= (prm->>'mvp_n')::int and not v_mejora then v_ev := v_ev || 'mejora'::text; end if;
    v_mejora := r.mvp5 >= (prm->>'mvp_n')::int;
    cand_role := case when v_st <> 'observacion' then public.contract_role(r.cc) end;
    if cand_role is not null then
      if v_role is null then
        v_role := cand_role; v_ev := v_ev || 'emitido'::text;
      else
        st := public.contract_role_step(v_role, v_pend, v_pn, cand_role);
        if st.role <> v_role then v_ev := v_ev || 'rol'::text; end if;
        v_role := st.role; v_pend := st.pending_role; v_pn := st.pending_n;
      end if;
    end if;
    v_status := v_st;
    player_id := r.pid; match_id := r.mid; played_on := r.pon; jornada := r.jor; ord := r.sord; value := r.val;
    n := r.nn; f := r.f; m := r.mm; a := r.aa;
    confidence := case when v_st <> 'observacion' then r.cc end;
    role := v_role; pending_role := v_pend; pending_n := v_pn; status := v_st;
    trend := case when abs(r.cc - r.cc_prev) >= (prm->>'trend_min')::numeric then round(r.cc - r.cc_prev) end;
    events := v_ev;
    return next;
  end loop;
end $$;
revoke execute on function public.contract_series(smallint) from public, anon, authenticated;

-- Materializa contract_state/contract_events. Interna; la llama press_generate (subtransacción propia) y el backfill.
-- Sin esperas: lock consultivo con try; no bloquea matches/players.
create function public.contract_sync() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  prm jsonb := public.contract_params();
  v_honor text[] := '{balon_oro,balon_plomo,renovado_objetivos,vitalicio}';
  s record;
  r record;
  w record;
  v_arch boolean;
begin
  if not public.is_member() then return; end if;
  if not pg_try_advisory_xact_lock(hashtext('contract_sync')) then return; end if;
  -- Solo si desde la última pasada hay algo nuevo (el admin se salta la guarda: correcciones).
  -- ponytail: un partido marcado finished después de su voting_closes_at y de otra pasada no reactiva la guarda
  -- (la recoge la siguiente pasada con otro cambio o la de un admin); usar un updated_at de matches si importa.
  if not public.is_admin() and not exists (
       select 1 from public.press_state ps
        where exists (select 1 from public.matches m where m.published and m.finished and not m.cancelled
                         and m.voting_closes_at > ps.contract_check and m.voting_closes_at <= now())
           or exists (select 1 from public.season_award_results x where x.revealed_at > ps.contract_check)
           or exists (select 1 from public.season_goal_settlements x where x.settled_at > ps.contract_check)
           or exists (select 1 from public.legend_unlocks x where x.frozen_at > ps.contract_check)
           or exists (select 1 from public.museum_certifications x where x.certified_at > ps.contract_check)) then
    return;
  end if;
  update public.press_state set contract_check = now() where id; -- WHERE obligatorio (pg_safeupdate)

  if to_regclass('pg_temp.contract_rows') is null then
    create temp table pg_temp.contract_rows (player_id uuid, match_id uuid, played_on date, ord int, value numeric,
      n numeric, f numeric, m numeric, a numeric, confidence numeric, role text, pending_role text, pending_n smallint,
      status text, trend smallint, events text[], old_role text, old_status text) on commit drop;
    create temp table pg_temp.contract_tm (match_id uuid primary key, tm_ord int) on commit drop;
    create temp table pg_temp.contract_ev (event_key text primary key, player_id uuid, event_type text, match_id uuid,
      ref text, old_role text, new_role text, old_status text, new_status text, snapshot jsonb, effective_on date,
      eligible boolean) on commit drop;
  end if;

  for s in select x.id from public.seasons x order by x.starts_on loop
    truncate pg_temp.contract_rows, pg_temp.contract_tm, pg_temp.contract_ev;
    select sw.d_from, sw.d_to, sw.last_match into w from public.season_window(s.id) sw;
    v_arch := exists (select 1 from public.contract_events e
                       where e.season_id = s.id and e.event_type = 'archivado' and e.voided_at is null);

    insert into pg_temp.contract_tm
    select x.id, row_number() over (order by x.played_on, x.jornada nulls first, x.id)
      from public.matches x
     where x.published and x.finished and not x.cancelled and public.results_visible(x.id)
       and x.played_on >= w.d_from and x.played_on <= w.d_to;

    if not v_arch then
      insert into pg_temp.contract_rows
      select x.player_id, x.match_id, x.played_on, x.ord, x.value, x.n, x.f, x.m, x.a, x.confidence, x.role,
             x.pending_role, x.pending_n, x.status, x.trend, x.events,
             lag(x.role) over wp, lag(x.status) over wp
        from public.contract_series(s.id) x
      window wp as (partition by x.player_id order by x.ord);

      insert into public.contract_state as cs (season_id, player_id, match_id, role, status, confidence, components, value,
                                               pending_role, pending_n, trend, rules_version)
      select distinct on (x.player_id) s.id, x.player_id, x.match_id, x.role, x.status, x.confidence,
             jsonb_build_object('n', round(x.n, 2), 'f', round(x.f, 2), 'm', round(x.m, 2), 'a', round(x.a, 2)),
             x.value, x.pending_role, x.pending_n, x.trend, (prm->>'rules_version')::smallint
        from pg_temp.contract_rows x
       order by x.player_id, x.ord desc
      on conflict (season_id, player_id) do update
         set match_id = excluded.match_id, role = excluded.role, status = excluded.status, confidence = excluded.confidence,
             components = excluded.components, value = excluded.value, pending_role = excluded.pending_role,
             pending_n = excluded.pending_n, trend = excluded.trend, rules_version = excluded.rules_version, updated_at = now()
       where (cs.match_id, cs.role, cs.status, cs.confidence, cs.components, cs.value, cs.pending_role, cs.pending_n,
              cs.trend, cs.rules_version)
             is distinct from (excluded.match_id, excluded.role, excluded.status, excluded.confidence, excluded.components,
              excluded.value, excluded.pending_role, excluded.pending_n, excluded.trend, excluded.rules_version);
      delete from public.contract_state cs
       where cs.season_id = s.id and not exists (select 1 from pg_temp.contract_rows x where x.player_id = cs.player_id);

      insert into pg_temp.contract_ev
      select s.id || ':' || x.player_id || ':' || e || ':' || x.match_id, x.player_id, e, x.match_id, null,
             case when e = 'rol' then x.old_role end, case when e in ('rol', 'emitido') then x.role end,
             case when e = 'estado' then x.old_status end, case when e = 'estado' then x.status end,
             jsonb_build_object('valor', x.value, 'clausula', public.contract_clause(x.value), 'confianza', x.confidence),
             x.played_on,
             e in ('rol', 'rehabilitado', 'mejora') or (e = 'estado' and x.status in ('intocable', 'revision', 'transferible'))
        from pg_temp.contract_rows x cross join unnest(x.events) e;

      -- Temporada certificada: foto final y temporada congelada (las siguientes pasadas solo tocan honoríficos).
      insert into pg_temp.contract_ev
      select s.id || ':' || cs.player_id || ':archivado:archivo', cs.player_id, 'archivado', w.last_match, null,
             null, cs.role, null, cs.status,
             jsonb_build_object('valor', cs.value, 'clausula', public.contract_clause(cs.value), 'confianza', cs.confidence,
                                'role', cs.role, 'status', cs.status),
             (select x.played_on from public.matches x where x.id = w.last_match), false
        from public.contract_state cs
       where cs.season_id = s.id and exists (select 1 from public.museum_certifications c where c.season_id = s.id);
    end if;

    -- Honoríficos desde tablas congeladas (exentos del cooldown).
    insert into pg_temp.contract_ev
    select s.id || ':' || h.pid || ':' || h.typ || ':' || h.ref, h.pid, h.typ, h.mid, h.ref, null, null, null, null,
           jsonb_build_object('valor', cs.value, 'clausula', public.contract_clause(cs.value), 'confianza', cs.confidence),
           (select x.played_on from public.matches x where x.id = h.mid), true
      from (
        select u.pid, ar.award_key typ, w.last_match mid, ar.award_key ref
          from public.season_award_results ar cross join lateral unnest(ar.winner_ids) u(pid)
         where ar.season_id = s.id and ar.revealed_at is not null and ar.award_key in ('balon_oro', 'balon_plomo')
           and w.last_match is not null
        union all
        select g.player_id, 'renovado_objetivos', g.match_id, 'objetivos'
          from public.season_goal_settlements g
         where g.season_id = s.id and g.valid > 0 and g.completed = g.valid
        union all
        select l.player_id, 'vitalicio', l.match_id, l.legend_key
          from public.legend_unlocks l
         where not l.shame and l.played_on >= w.d_from and l.played_on <= w.d_to
      ) h
      left join public.contract_state cs on cs.season_id = s.id and cs.player_id = h.pid
    on conflict (event_key) do nothing;

    -- Existentes: actualiza datos (revision solo si cambian) y reactiva; news nunca se toca.
    update public.contract_events e
       set match_id = x.match_id, ref = x.ref, old_role = x.old_role, new_role = x.new_role, old_status = x.old_status,
           new_status = x.new_status, snapshot = x.snapshot, effective_on = x.effective_on, voided_at = null,
           revision = e.revision + case when (e.match_id, e.ref, e.old_role, e.new_role, e.old_status, e.new_status, e.snapshot)
                                             is distinct from (x.match_id, x.ref, x.old_role, x.new_role, x.old_status,
                                                               x.new_status, x.snapshot) then 1 else 0 end
      from pg_temp.contract_ev x
     where x.event_key = e.event_key
       and ((e.match_id, e.ref, e.old_role, e.new_role, e.old_status, e.new_status, e.snapshot, e.effective_on)
            is distinct from (x.match_id, x.ref, x.old_role, x.new_role, x.old_status, x.new_status, x.snapshot, x.effective_on)
            or e.voided_at is not null);

    -- Nuevos en orden cronológico: news con cooldown (ningún otro evento news no honorífico del jugador en las
    -- 3 jornadas anteriores de la temporada).
    for r in
      select x.*, t.tm_ord from pg_temp.contract_ev x left join pg_temp.contract_tm t on t.match_id = x.match_id
       where not exists (select 1 from public.contract_events e where e.event_key = x.event_key)
       order by t.tm_ord nulls last, x.event_key
    loop
      insert into public.contract_events (event_key, season_id, player_id, event_type, match_id, ref, old_role, new_role,
                                          old_status, new_status, snapshot, rules_version, news, effective_on)
      values (r.event_key, s.id, r.player_id, r.event_type, r.match_id, r.ref, r.old_role, r.new_role, r.old_status,
              r.new_status, r.snapshot, (prm->>'rules_version')::smallint,
              r.eligible and (r.event_type = any (v_honor) or not exists (
                select 1 from public.contract_events e join pg_temp.contract_tm t on t.match_id = e.match_id
                 where e.season_id = s.id and e.player_id = r.player_id and e.news and e.voided_at is null
                   and not (e.event_type = any (v_honor))
                   and t.tm_ord >= r.tm_ord - (prm->>'cooldown')::int and t.tm_ord < r.tm_ord)),
              r.effective_on)
      on conflict (event_key) do nothing;
    end loop;

    -- Lo que ya no se sostiene se anula (nunca se borra). Temporada archivada: solo honoríficos.
    update public.contract_events e set voided_at = now()
     where e.season_id = s.id and e.voided_at is null
       and (not v_arch or e.event_type = any (v_honor))
       and not exists (select 1 from pg_temp.contract_ev x where x.event_key = e.event_key);
  end loop;
end $$;
revoke execute on function public.contract_sync() from public, anon, authenticated;

-- RPC: contrato de un jugador (temporada actual + archivo). Componentes solo para uno mismo; objetivos solo liquidados.
create function public.player_contract(p_player uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_pid uuid := coalesce(p_player, public.me());
  v_sid smallint;
  v_label text;
  v_st public.contract_state;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.players p where p.id = v_pid and p.active and not p.pending) then return null; end if;
  select cs.id, cs.label into v_sid, v_label from public.current_season() cs;
  select * into v_st from public.contract_state c where c.season_id = v_sid and c.player_id = v_pid;
  return jsonb_build_object(
    'season', case when v_sid is not null then jsonb_build_object('id', v_sid, 'label', v_label) end,
    'issued', (select jsonb_build_object('jornada', m.jornada, 'played_on', m.played_on)
                 from public.contract_events e join public.matches m on m.id = e.match_id
                where e.season_id = v_sid and e.player_id = v_pid and e.event_type = 'emitido' and e.voided_at is null
                order by m.played_on limit 1),
    'updated', (select jsonb_build_object('jornada', m.jornada, 'played_on', m.played_on)
                  from public.matches m where m.id = v_st.match_id),
    'clause_multiplier', (public.contract_params()->>'clause_mult')::numeric,
    'value_at_update', v_st.value,
    -- M4: la confianza mezcla A (faltas con/sin motivo, privado): solo para el propio jugador.
    'confidence', case when v_pid = v_me then round(v_st.confidence)::int end,
    'trend', case when v_pid = v_me then v_st.trend end,
    'role', v_st.role,
    'status', v_st.status,
    'lifetime', exists (select 1 from public.legend_unlocks l where l.player_id = v_pid and not l.shame),
    'goals', (select jsonb_build_object('completed', g.completed, 'valid', g.valid)
                from public.season_goal_settlements g where g.season_id = v_sid and g.player_id = v_pid),
    'components', case when v_pid = v_me then v_st.components end,
    'history', coalesce((select jsonb_agg(jsonb_build_object('type', e.event_type, 'jornada', m.jornada,
                                                             'played_on', coalesce(m.played_on, e.effective_on),
                                                             'old_role', e.old_role, 'new_role', e.new_role,
                                                             'old_status', e.old_status, 'new_status', e.new_status,
                                                             'ref', e.ref)
                                          order by coalesce(m.played_on, e.effective_on), e.created_at, e.event_key)
                           from public.contract_events e left join public.matches m on m.id = e.match_id
                          where e.season_id = v_sid and e.player_id = v_pid and e.voided_at is null
                            and e.event_type <> 'archivado'), '[]'::jsonb),
    'archive', coalesce((select jsonb_agg(jsonb_build_object('season', e.season_id, 'label', s.label,
                                                             'role', e.snapshot->>'role', 'status', e.snapshot->>'status',
                                                             'confidence', case when v_pid = v_me then round((e.snapshot->>'confianza')::numeric)::int end,
                                                             'value', (e.snapshot->>'valor')::numeric,
                                                             'clause', (e.snapshot->>'clausula')::numeric)
                                          order by s.starts_on desc)
                           from public.contract_events e join public.seasons s on s.id = e.season_id
                          where e.player_id = v_pid and e.event_type = 'archivado' and e.voided_at is null), '[]'::jsonb)
  );
end $$;
revoke execute on function public.player_contract(uuid) from public, anon;
grant execute on function public.player_contract(uuid) to authenticated;


create or replace function public.press_generate() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_member() then return; end if;
  -- Una generación a la vez; quien no obtiene el lock lee lo ya generado sin esperar.
  if not pg_try_advisory_xact_lock(hashtext('press_generate')) then return; end if;
  if not public.is_admin() and (select s.last_run from public.press_state s) > now() - interval '3 minutes' then return; end if;
  update public.press_state set last_run = now() where id; -- WHERE obligatorio (pg_safeupdate)
  -- Cada paso en su subtransacción: un fallo o un statement_timeout (query_canceled, que OTHERS no captura) se
  -- registra (WARNING en el log de Postgres) y no rompe la home. last_run ya quedó fijado: no se reintenta en 3 min.
  -- Misiones pendientes de partidos visibles: la recompensa entra en el mercado sin depender de visitas.
  begin
    perform public.mission_materialize(null);
    perform public.mission_settle(null);
  exception when others or query_canceled then raise warning 'press_generate: misiones % %', sqlstate, sqlerrm;
  end;
  -- 0103: objetivos de la temporada actual y congelados de Fase C (meses cerrados y leyendas). La liquidación y la
  -- congelación tras la gala se hacen al certificar / terminar la gala (triggers de abajo); aquí solo un fallback
  -- (goal_settle comprueba certificado + temporada terminada y es idempotente) para temporadas con algo que liquidar.
  begin
    perform public.goal_materialize(cs.id) from public.current_season() cs;
  exception when others or query_canceled then raise warning 'press_generate: goal_materialize % %', sqlstate, sqlerrm;
  end;
  begin
    perform public.goal_settle(c.season_id) from public.museum_certifications c
     where not exists (select 1 from public.season_goal_settlements x where x.season_id = c.season_id)
       and exists (select 1 from public.season_goals g where g.season_id = c.season_id)
       and exists (select 1 from public.goal_scope(c.season_id));  -- sin partidos que cuenten no inserta nada (B1)
  exception when others or query_canceled then raise warning 'press_generate: goal_settle % %', sqlstate, sqlerrm;
  end;
  begin
    perform public.phase_c_freeze();
  exception when others or query_canceled then raise warning 'press_generate: phase_c_freeze % %', sqlstate, sqlerrm;
  end;
  -- 0105: contrato del jugador (estado y comunicados persistentes en contract_events).
  begin
    perform public.contract_sync();
  exception when others or query_canceled then raise warning 'press_generate: contract_sync % %', sqlstate, sqlerrm;
  end;

  -- Generación de noticias: también en subtransacción (si falla, la home lee lo ya generado).
  begin

  if to_regclass('pg_temp.press_gen') is null then
  create temp table pg_temp.press_gen (event_key text primary key, kind text, match_id uuid,
                                             player_ids uuid[], params jsonb) on commit drop;
  end if;
  truncate pg_temp.press_gen;

  with vm as materialized (
    select m.id, m.jornada, m.played_on, m.opponent, m.goals_for, m.goals_against, m.voting_closes_at
      from public.matches m
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
  ), sr as materialized (
    select s.* from public.stat_rows() s join vm on vm.id = s.match_id
  ), aw as (
    select w.match_id, w.award, w.target_id, s.avg_score
      from vm cross join lateral public.match_award_winners(vm.id, false) w
      left join sr s on s.match_id = w.match_id and s.target_id = w.target_id
  )
  insert into pg_temp.press_gen
  select 'portada:' || vm.id, 'portada', vm.id,
         coalesce((select array_agg(distinct aw.target_id) from aw where aw.match_id = vm.id), '{}'),
         jsonb_build_object('jornada', vm.jornada, 'played_on', vm.played_on, 'opponent', vm.opponent,
                            'gf', vm.goals_for, 'ga', vm.goals_against,
                            'awards', coalesce((select jsonb_object_agg(aw.award, jsonb_build_object('id', aw.target_id, 'avg', aw.avg_score))
                                                  from aw where aw.match_id = vm.id), '{}'))
    from vm;

  -- Mercado: mayor subida y mayor caída del partido (solo si |delta| >= 5 €).
  insert into pg_temp.press_gen
  select 'mercado:' || x.match_id, 'mercado', x.match_id, array_remove(array[x.up_id, x.down_id], null),
         jsonb_build_object('up', case when x.up_id is not null then jsonb_build_object('id', x.up_id, 'delta', x.up_d) end,
                            'down', case when x.down_id is not null then jsonb_build_object('id', x.down_id, 'delta', x.down_d) end)
    from (
      select l.match_id,
             (array_agg(l.player_id order by l.delta desc, l.player_id) filter (where l.delta >= 5))[1] up_id,
             max(l.delta) filter (where l.delta >= 5) up_d,
             (array_agg(l.player_id order by l.delta, l.player_id) filter (where l.delta <= -5))[1] down_id,
             min(l.delta) filter (where l.delta <= -5) down_d
        -- 0103: el pago de objetivos no es «mayor subida/caída».
        from (select ml.match_id, ml.player_id, ml.delta - coalesce(g.delta, 0) delta
                from public.market_ledger(null) ml
                left join public.goal_extras() g on g.player_id = ml.player_id and g.match_id = ml.match_id) l
       where l.match_id in (select ge.match_id from pg_temp.press_gen ge)
       group by l.match_id
    ) x
   where x.up_id is not null or x.down_id is not null;

  -- Retos aceptados y ya resueltos (nunca pendientes ni anulados).
  insert into pg_temp.press_gen
  select 'reto:' || r.challenge_id, 'reto', r.match_id, array[r.sender_id, r.receiver_id],
         jsonb_build_object('modality', r.modality, 'stake', r.stake, 'state', r.state, 'winner', r.winner_id,
                            'a', r.sender_id, 'b', r.receiver_id)
    from public.challenge_results(null) r
   where r.state in ('win', 'draw') and r.match_id in (select ge.match_id from pg_temp.press_gen ge where ge.kind = 'portada');

  -- Misiones legendarias cumplidas y desclasificadas.
  insert into pg_temp.press_gen
  select 'mision:' || r.assignment_id, 'mision', r.match_id, array[r.player_id],
         jsonb_build_object('mission', r.mission_key, 'reward', r.reward, 'xp', r.xp)
    from public.mission_results(null) r
   where r.revealed and r.state = 'completed' and r.difficulty = 'legendaria'
     and r.match_id in (select ge.match_id from pg_temp.press_gen ge where ge.kind = 'portada');

  -- 0103: premios del mes congelados (month_award_results; ancla = último partido del mes).
  insert into pg_temp.press_gen
  select 'mensual:' || to_char(r.month, 'YYYY-MM'), 'mensual', r.last_match,
         coalesce((select array_agg(distinct (h->>'player_id')::uuid)
                     from jsonb_array_elements(r.awards) a cross join lateral jsonb_array_elements(a->'holders') h
                    where a->>'key' in ('mejor_puntuacion', 'paquete')), '{}'),
         jsonb_build_object('month', to_char(r.month, 'YYYY-MM'), 'awards', r.awards)
    from public.month_award_results r
   where r.last_match is not null and jsonb_array_length(r.awards) > 0;

  -- 0103: gala SOLO terminada (antes no se filtra ningún ganador); premios revelados.
  insert into pg_temp.press_gen
  select 'gala:' || s.id, 'gala', sw.last_match,
         coalesce((select array_agg(distinct u.pid)
                     from public.season_award_results r cross join lateral unnest(r.winner_ids) u(pid)
                    where r.season_id = s.id and r.revealed_at is not null and r.award_key in ('balon_oro', 'balon_plomo')), '{}'),
         jsonb_build_object('season', s.label,
                            'awards', (select coalesce(jsonb_object_agg(r.award_key, to_jsonb(r.winner_ids)), '{}')
                                         from public.season_award_results r
                                        where r.season_id = s.id and r.revealed_at is not null))
    from public.seasons s cross join lateral public.season_window(s.id) sw
   where public.museum_gala_status(s.id) = 'finished';

  -- 0103: entradas en la Galería de leyendas (congeladas en legend_unlocks).
  insert into pg_temp.press_gen
  select 'leyenda:' || l.player_id || ':' || l.legend_key, 'museo', l.match_id, array[l.player_id],
         jsonb_build_object('legend', l.legend_key, 'shame', l.shame)
    from public.legend_unlocks l;

  -- 0103: objetivos. Compromiso firmado (público; texto del sistema, nunca cita), legendarios cumplidos y resumen
  -- de la temporada liquidada. Nunca slots 1-4 antes de liquidar ni void_reason.
  -- Ancla: último partido de SU temporada hasta la firma; sin ancla no hay noticia (B2).
  insert into pg_temp.press_gen
  select 'compromiso:' || g.season_id || ':' || g.player_id, 'objetivo', a.mid,
         array[g.player_id],
         jsonb_build_object('type', 'compromiso', 'goal', g.template_key, 'difficulty', g.difficulty, 't', g.params->'t',
                            'result', case when x.season_id is not null then g.result end)
    from public.season_goals g
    left join public.season_goal_settlements x on x.season_id = g.season_id and x.player_id = g.player_id
    join public.season_windows() sw on sw.id = g.season_id
    cross join lateral (select m.id mid from public.matches m
                         where m.published and m.finished and not m.cancelled
                           and m.played_on >= sw.lo and m.played_on <= g.committed_at::date
                         order by m.played_on desc, m.jornada desc nulls first, m.id desc limit 1) a
   where g.slot = 5 and g.status = 'signed';

  insert into pg_temp.press_gen
  select 'objetivo:' || g.id, 'objetivo', x.match_id, array[g.player_id],
         jsonb_build_object('type', 'legendario', 'goal', g.template_key, 't', g.params->'t', 'value', g.value)
    from public.season_goals g
    join public.season_goal_settlements x on x.season_id = g.season_id and x.player_id = g.player_id
   where g.result = 'completed' and g.difficulty = 'legendaria';

  insert into pg_temp.press_gen
  select 'objetivos:' || x.season_id, 'objetivo', min(x.match_id::text)::uuid,
         coalesce(array_agg(x.player_id order by x.player_id) filter (where x.grade = 'matricula'), '{}'),
         jsonb_build_object('type', 'resumen', 'players', count(*), 'completed', sum(x.completed), 'valid', sum(x.valid),
                            'matriculas', count(*) filter (where x.grade = 'matricula'))
    from public.season_goal_settlements x
   group by x.season_id;

  -- 0105: comunicados del contrato (uno por jugador y partido; balones solo con la gala terminada).
  insert into pg_temp.press_gen
  select 'contrato:' || e.player_id || ':' || e.match_id, 'contrato', e.match_id, array[e.player_id],
         jsonb_build_object('types', jsonb_agg(e.event_type order by e.event_type),
                            'events', jsonb_agg(jsonb_build_object('type', e.event_type, 'old_role', e.old_role,
                                                                   'new_role', e.new_role, 'old_status', e.old_status,
                                                                   'new_status', e.new_status, 'ref', e.ref)
                                                order by e.event_type, e.event_key))
    from public.contract_events e
   where e.news and e.voided_at is null and e.match_id is not null
     and (e.event_type not in ('balon_oro', 'balon_plomo') or public.museum_gala_status(e.season_id) = 'finished')
   group by e.player_id, e.match_id;

  insert into public.news (event_key, kind, match_id, player_ids, params)
  select g.event_key, g.kind, g.match_id, g.player_ids, g.params from pg_temp.press_gen g
  on conflict (event_key) do update
     set params = excluded.params, player_ids = excluded.player_ids,
         revision = public.news.revision + case when public.news.params is distinct from excluded.params then 1 else 0 end,
         status = case when public.news.status = 'void' and not public.news.admin_locked then 'published'
                       else public.news.status end
   where public.news.params is distinct from excluded.params
      or (public.news.status = 'void' and not public.news.admin_locked)
      or public.news.player_ids is distinct from excluded.player_ids;

  -- Lo que ya no se sostiene con datos visibles se anula (conserva reacciones por si vuelve).
  update public.news n set status = 'void'
   where n.status in ('published', 'draft') and not n.admin_locked and not exists (select 1 from pg_temp.press_gen g where g.event_key = n.event_key);

  -- Zona mixta: solo jugadores con cuenta activa y solo si el plazo sigue abierto.
  insert into public.press_interviews (match_id, player_id, question_key, deadline)
  select distinct on (w.match_id, w.target_id) w.match_id, w.target_id, w.award::text, m.voting_closes_at + interval '3 days'
    from pg_temp.press_gen g
    join public.matches m on m.id = g.match_id
    cross join lateral public.match_award_winners(g.match_id, false) w
    join public.players p on p.id = w.target_id and p.user_id is not null and p.active
   where g.kind = 'portada' and now() < m.voting_closes_at + interval '3 days'
   order by w.match_id, w.target_id, case w.award when 'mvp' then 1 when 'dandy' then 2 else 3 end
  on conflict (match_id, player_id) do nothing;

  update public.press_interviews set status = 'expired' where status = 'pending' and now() >= deadline;
  exception when others or query_canceled then raise warning 'press_generate: noticias % %', sqlstate, sqlerrm;
  end;
end $$;
revoke execute on function public.press_generate() from public, anon, authenticated;


-- Backfill: como el primer admin activo (sesión simulada solo en esta transacción). El histórico entra sin noticias.
-- Un fallo solo emite WARNING: nunca tumba la migración (press_generate lo reintentará).
do $$
declare v_uid uuid := (select p.user_id from public.players p
                        where p.active and p.is_admin and not p.pending and p.user_id is not null
                        order by p.created_at limit 1);
begin
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform public.contract_sync();
  update public.contract_events set news = false where news; -- WHERE obligatorio (pg_safeupdate)
  perform set_config('request.jwt.claims', '{}', true);
exception when others then
  perform set_config('request.jwt.claims', '{}', true);
  raise warning '0105 backfill contract_sync: % %', sqlstate, sqlerrm;
end $$;
