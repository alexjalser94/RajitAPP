-- 0127 (v1.0.27): Contrato del jugador, confianza y situación v2 (spec §8 y §9).
-- * C = .35 N + .35 F + .15 M + .10 A + .05 O (nulos fuera, pesos renormalizados). El Humómetro deja de pesar.
-- * M = valor deportivo (100 + market_moves_sport de la temporada). O = objetivos liquidados (null si < 2 evaluables).
-- * Situación: estados nuevos intransferible, plena_confianza, ultima_oportunidad, rescision_recomendada.
-- * Misma privacidad (0110) y cláusula (2 x valor oficial, mínimo 0). No lee tablas de voto.
-- * Recalcula la temporada en curso SIN noticias ni avisos (decisión del dueño).
set local statement_timeout = 0; -- db push: el recálculo no debe cortarse

create or replace function public.contract_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"rules_version":3,"weights":{"n":0.35,"f":0.35,"m":0.15,"a":0.10,"o":0.05},"min_matches":3,"clause_mult":2,"base_value":100,
    "bands":[[95,"patrimonio"],[85,"franquicia"],[75,"titular"],[65,"pieza"],[55,"rotacion"],[45,"fondo"],[35,"parche"],
             [25,"transferible"],[15,"cedido"],[5,"revision"],[0,"rescision"]],
    "transfer_f":25,"transfer_c":35,"vaya_n":2,"low_score":5,"top_f":85,"rehab_f":55,"mvp_n":2,
    "trend_gap":3,"trend_min":2,"cooldown":3}'::jsonb
$$;
revoke execute on function public.contract_params() from public, anon, authenticated;

drop function public.contract_confidence(numeric, numeric, numeric, numeric, numeric); -- cambia el nombre de p_h

create function public.contract_confidence(p_n numeric, p_f numeric, p_m numeric, p_a numeric, p_o numeric) returns numeric
language sql immutable security definer set search_path = '' as $$
  select round(sum(x.w * x.v) / nullif(sum(x.w), 0), 4)
    from (select public.contract_params()->'weights' wt) p
    cross join lateral (values ((p.wt->>'n')::numeric, p_n), ((p.wt->>'f')::numeric, p_f),
                               ((p.wt->>'m')::numeric, p_m), ((p.wt->>'a')::numeric, p_a),
                               ((p.wt->>'o')::numeric, p_o)) x(w, v)
   where x.v is not null
$$;
revoke execute on function public.contract_confidence(numeric, numeric, numeric, numeric, numeric) from public, anon, authenticated;

-- Redefinida: cuerpo de 0111 con M deportivo, O en vez del Humómetro y los estados de §9.2.
create or replace function public.contract_series(p_season smallint)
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
             avg(s.score) over (partition by s.player_id order by s.ord) avg_score,
             count(*) over (partition by s.player_id)::int total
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
    ), sp as materialized (  -- valor deportivo: solo mercado ordinario (sin porra, retos, misiones ni objetivos)
      select x.player_id pid, x.played_on pon, x.delta from public.market_moves_sport(null) x
       where x.played_on >= w.d_from and x.played_on <= w.d_to
    ), gs as materialized (  -- cumplimiento definitivo: solo liquidaciones con >= 2 objetivos evaluables
      select g.player_id pid, 100.0 * g.completed / g.valid o from public.season_goal_settlements g
       where g.season_id = p_season and g.valid >= 2
    ), b as (
      select fs.*, v.value_after val,
             case when fs.sord >= (prm->>'min_matches')::int
                  then least(100, greatest(0, 100 * (fs.avg_score + 2) / 12)) end nn,
             -- shortcut: el suelo 0 se aplica a la suma, no partido a partido; M ya queda acotado a 0..100
             least(100, greatest(0, 50 * ((prm->>'base_value')::numeric
               + coalesce((select sum(sp.delta) from sp where sp.pid = fs.pid and sp.pon <= fs.pon), 0)) / 100)) mm,
             (select 100.0 * count(*) filter (where att.played) / nullif(count(*), 0)
                from att where att.pid = fs.pid and att.pon <= fs.pon) aa,
             -- la liquidación es de fin de temporada: solo entra en el último partido propio
             case when fs.sord = fs.total then (select gs.o from gs where gs.pid = fs.pid) end oo
        from fs
        left join lateral (select ml.value_after from ml where ml.pid = fs.pid and ml.pon <= fs.pon
                            order by ml.pon desc, ml.jor desc nulls last limit 1) v on true
    ), c as (
      select b.*, public.contract_confidence(b.nn, b.f, b.mm, b.aa, b.oo) cc from b
    )
    select c.*,
           lag(c.f, 1) over wp f1, lag(c.f, 2) over wp f2, lag(c.f, 3) over wp f3, lag(c.f, 4) over wp f4,
           lag(c.cc, 1) over wp c1, lag(c.cc, 2) over wp c2,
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
    -- §9.2: un solo estado, por prioridad. Una condición con lags nulos no se cumple.
    v_st := case
      when r.sord < (prm->>'min_matches')::int or r.f is null then 'observacion'
      when r.cc < 15 and r.c1 < 15 and r.c2 < 15 and r.f < 15 and r.f1 < 15 and r.f2 < 15 then 'rescision_recomendada'
      when r.cc <= (prm->>'transfer_c')::numeric and r.c1 <= (prm->>'transfer_c')::numeric
           and r.f < (prm->>'transfer_f')::numeric and r.f1 < (prm->>'transfer_f')::numeric then 'transferible'
      when r.n3 = 3 and r.low3 and r.f < (prm->>'transfer_f')::numeric and r.f1 < (prm->>'transfer_f')::numeric
           and r.f2 < (prm->>'transfer_f')::numeric then 'ultima_oportunidad'
      when r.vaya3 >= (prm->>'vaya_n')::int or (r.cc < 40 and r.c1 < 40 and r.f < 35 and r.f1 < 35) then 'revision'
      when (r.n3 = 3 and r.low3) or (r.f3 - r.f >= 8 and r.f4 - r.f1 >= 8) then 'vigilancia'
      when r.cc >= 90 and r.c1 >= 90 and r.c2 >= 90 and r.f >= (prm->>'top_f')::numeric
           and r.f1 >= (prm->>'top_f')::numeric and r.f2 >= (prm->>'top_f')::numeric then 'intransferible'
      when r.f >= (prm->>'top_f')::numeric and r.f1 >= (prm->>'top_f')::numeric
           and r.f2 >= (prm->>'top_f')::numeric then 'intocable'
      when r.cc >= 75 and r.c1 >= 75 then 'plena_confianza'
      else 'vigente' end;
    if v_status is not null and v_st <> v_status then v_ev := v_ev || 'estado'::text; end if;
    if v_st in ('revision', 'ultima_oportunidad', 'transferible', 'rescision_recomendada') then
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

-- Redefinida: cuerpo de 0105; SOLO cambia qué estados son noticia.
create or replace function public.contract_sync() returns void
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
             e in ('rol', 'rehabilitado', 'mejora') or (e = 'estado' and x.status in ('intransferible', 'intocable', 'revision', 'ultima_oportunidad', 'transferible',
                                                     'rescision_recomendada'))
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

-- Recálculo como el primer admin activo. Sin handler a propósito: si falla, la migración se deshace entera;
-- tragarse el error dejaría las reglas nuevas publicando noticias en la siguiente visita.
do $$
declare v_uid uuid := (select p.user_id from public.players p
                        where p.active and p.is_admin and not p.pending and p.user_id is not null
                        order by p.created_at limit 1);
begin
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform pg_advisory_xact_lock(hashtext('contract_sync')); -- espera: contract_sync usa try y se saltaría el recálculo
  create temp table contract_0127_void on commit drop as select e.id from public.contract_events e where e.voided_at is not null;
  perform public.contract_sync();
  -- Solo lo que nace o revive en este recálculo; las noticias ya publicadas conservan su marca.
  update public.contract_events e set news = false
   where e.news and (e.created_at = now()
          or (e.voided_at is null and e.id in (select v.id from pg_temp.contract_0127_void v)));
  perform set_config('request.jwt.claims', '{}', true);
end $$;
