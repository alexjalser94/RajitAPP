-- 0108 (v1.0.7): Forma colectiva del equipo y noticias de récords y forma.
-- * Solo datos ya visibles: matches (publicados, terminados, no cancelados, results_visible: votación cerrada y k >= 3),
--   perf_rows/form_series (0091, k >= 3) y records_cache (0107, copia de records_book). Nunca ratings/award_votes/
--   month_votes/ballots directamente. Las afinidades no generan noticias (fluctúan).
-- * team_form: R = .5 resultado (100/50/0) + .3 nota colectiva (media de perf_rows del partido, clamp(score*10,0,100))
--   + .2 dif. goles (-5..5 -> 0..100). Sin nota colectiva se renormaliza (no se imputa 0). Ventana, pesos, mínimo (3) y
--   trend_gap de form_params. Rachas solo del marcador.
-- * Prensa: 'record' (récord de partido batido; los acumulados no, cambian cada jornada) y 'forma' (un jugador cruza 85
--   hacia arriba o 15 hacia abajo en el último partido visible). Se insertan una vez y no se anulan (historia).
--   Línea base en press_state: record_base (valor por clave; clave nueva = se fija sin noticia) y forma_base (= ahora:
--   solo partidos cerrados después). El paso va en su propia subtransacción de press_generate.
-- * Coste: los récords leen records_cache (sin recalcular records_book, ~1 s); la forma solo se calcula si se cerró
--   algún partido desde forma_check. Ponytail: la noticia de récord llega cuando records_cache se refresca (my_trophies).
-- * Internas (sin grant): team_form_params, press_records_forma. RPC miembros: team_form.
set local statement_timeout = 0; -- db push: backfill/precalentado no deben cortarse

alter table public.press_state
  add column if not exists record_base jsonb not null default '{}',
  add column if not exists forma_base timestamptz not null default now(),
  add column if not exists forma_check timestamptz not null default '-infinity';

-- Línea base de récords con los valores actuales (la caché ya la llenó el backfill de 0107 si había admin).
update public.press_state ps
   set record_base = coalesce((select jsonb_object_agg(e->>'key', e->'value')
                                 from public.records_cache c cross join jsonb_array_elements(c.j) e
                                where c.id = 1 and e->>'times_broken' is not null), '{}')
 where ps.id;

alter table public.news drop constraint news_kind_check,
  add constraint news_kind_check check (kind in ('portada', 'mercado', 'reto', 'mision', 'mensual', 'museo', 'objetivo',
                                                 'gala', 'contrato', 'record', 'forma'));


create function public.team_form_params() returns jsonb
language sql stable security definer set search_path = '' as $$
  select public.form_params() || '{"w_res":0.5,"w_note":0.3,"w_gd":0.2,"gd_cap":5}'::jsonb
$$;
revoke execute on function public.team_form_params() from public, anon, authenticated;

create function public.team_form() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  prm jsonb := public.team_form_params();
  v_w jsonb := prm->'weights';
  v_win int := (prm->>'window')::int;
  v_gap int := (prm->>'trend_gap')::int;
  v_cap numeric := (prm->>'gd_cap')::numeric;
  rs numeric[] := '{}';
  fs numeric[] := '{}';
  v_last jsonb := '[]';
  cur int[] := '{0,0,0,0,0,0}';
  best int[] := '{0,0,0,0,0,0}';
  fl boolean[];
  r record;
  v_r numeric;
  v_s numeric;
  v_sw numeric;
  n int := 0;
  i int;
  v_f int;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  for r in
    with pr as (select p.match_id, avg(p.score) note from public.perf_rows() p group by p.match_id)
    select m.id, m.goals_for gf, m.goals_against ga, pr.note
      from public.matches m left join pr on pr.match_id = m.id
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
     order by m.played_on, m.jornada nulls first, m.id
  loop
    n := n + 1;
    v_r := ((prm->>'w_res')::numeric * case when r.gf > r.ga then 100 when r.gf = r.ga then 50 else 0 end
            + (prm->>'w_gd')::numeric * (50 + 50 * greatest(-v_cap, least(v_cap, r.gf - r.ga)) / v_cap)
            + coalesce((prm->>'w_note')::numeric * least(100, greatest(0, r.note * 10)), 0))
           / ((prm->>'w_res')::numeric + (prm->>'w_gd')::numeric
              + case when r.note is null then 0 else (prm->>'w_note')::numeric end);
    rs := rs || v_r;
    v_s := 0; v_sw := 0;
    if n >= (prm->>'min_matches')::int then
      for i in 0 .. least(v_win, n) - 1 loop
        v_s := v_s + rs[n - i] * (v_w->>i)::numeric;
        v_sw := v_sw + (v_w->>i)::numeric;
      end loop;
      fs := fs || (v_s / v_sw);
    else
      fs := fs || null::numeric;
    end if;
    fl := array[r.gf > r.ga, r.gf >= r.ga, r.gf < r.ga, r.gf <= r.ga, r.gf > 0, r.ga = 0];
    for i in 1 .. 6 loop
      cur[i] := case when fl[i] then cur[i] + 1 else 0 end;
      best[i] := greatest(best[i], cur[i]);
    end loop;
    v_last := jsonb_build_array(jsonb_build_object('match_id', r.id, 'gf', r.gf, 'ga', r.ga, 'r', round(v_r),
                                  'res', case when r.gf > r.ga then 'V' when r.gf = r.ga then 'E' else 'D' end)) || v_last;
    if jsonb_array_length(v_last) > v_win then v_last := v_last - v_win; end if;
  end loop;
  v_f := round(fs[n]);
  return jsonb_build_object(
    'form', v_f,
    'band', case when v_f is not null then least(90, v_f / 10 * 10) end,
    'n', n,
    'trend', case when n > v_gap and fs[n - v_gap] is not null then v_f - round(fs[n - v_gap])::int end,
    'last', v_last,
    'streaks', (select jsonb_object_agg(k, jsonb_build_object('current', cur[o], 'best', best[o]))
                  from unnest(array['win', 'unbeaten', 'loss', 'winless', 'scoring', 'clean']) with ordinality u(k, o)));
end $$;
revoke execute on function public.team_form() from public, anon;
grant execute on function public.team_form() to authenticated;


-- Interna: noticias de récords y forma (solo inserta; nunca anula). La llama press_generate en su subtransacción.
create function public.press_records_forma() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_base jsonb;
  v_new jsonb;
  r record;
begin
  select ps.record_base into v_base from public.press_state ps;
  v_new := v_base;
  for r in
    select e->>'key' k, (e->>'value')::numeric v, e->>'dir' d, e->'holders' h
      from public.records_cache c cross join jsonb_array_elements(c.j) e
     where c.id = 1 and e->>'times_broken' is not null
  loop
    if v_base->r.k is null then
      v_new := v_new || jsonb_build_object(r.k, r.v);  -- clave nueva: línea base sin noticia
    elsif (case when r.d = 'min' then r.v < (v_base->>r.k)::numeric else r.v > (v_base->>r.k)::numeric end) then
      insert into public.news (event_key, kind, match_id, player_ids, params)
      values ('record:' || r.k || ':' || r.v, 'record', (r.h->0->>'match_id')::uuid,
              coalesce((select array_agg(distinct (x->>'player_id')::uuid) from jsonb_array_elements(r.h) x
                         where x->>'player_id' is not null), '{}'),
              jsonb_build_object('key', r.k, 'value', r.v, 'prev', (v_base->>r.k)::numeric, 'dir', r.d))
      on conflict (event_key) do nothing;
      v_new := v_new || jsonb_build_object(r.k, r.v);
    end if;
  end loop;
  if v_new is distinct from v_base then
    update public.press_state set record_base = v_new where id; -- WHERE obligatorio (pg_safeupdate)
  end if;

  -- Forma: solo si se cerró algún partido desde la última pasada.
  -- ponytail: un partido marcado finished después de su voting_closes_at y de otra pasada puede no generar la
  -- noticia de forma (limitación aceptada); usar un updated_at de matches si importa.
  if not exists (select 1 from public.matches m, public.press_state ps
                  where m.published and m.finished and not m.cancelled
                    and m.voting_closes_at > ps.forma_check and m.voting_closes_at <= now()) then
    return;
  end if;
  update public.press_state set forma_check = now() where id;
  with lm as (
    select m.id from public.matches m
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
     order by m.played_on desc, m.jornada desc nulls last, m.id desc limit 1
  ), fs as (
    select x.player_id, x.match_id, round(x.f)::int f,
           round(lag(x.f) over (partition by x.player_id order by x.ord))::int pf
      from public.form_series() x join public.players p on p.id = x.player_id and p.active and not p.pending
  )
  insert into public.news (event_key, kind, match_id, player_ids, params)
  select 'forma:' || fs.player_id || ':' || fs.match_id || ':' || t.t, 'forma', fs.match_id, array[fs.player_id],
         jsonb_build_object('type', t.t, 'form', fs.f, 'prev', fs.pf)
    from fs join lm on lm.id = fs.match_id
    join public.matches m on m.id = lm.id
    cross join public.press_state ps
    cross join lateral (select case when fs.f >= 85 and coalesce(fs.pf, 50) < 85 then 'on_fire'
                                    when fs.f < 15 and coalesce(fs.pf, 50) >= 15 then 'hundido' end t) t
   where t.t is not null and m.voting_closes_at > ps.forma_base
  on conflict (event_key) do nothing;
end $$;
revoke execute on function public.press_records_forma() from public, anon, authenticated;


-- Redefinida: cuerpo de 0105 + SOLO el paso 0108 y la exclusión de 'record'/'forma' al anular.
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
  -- 0108: noticias de récords y forma (solo insertan; línea base en press_state).
  begin
    perform public.press_records_forma();
  exception when others or query_canceled then raise warning 'press_generate: records_forma % %', sqlstate, sqlerrm;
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
   where n.status in ('published', 'draft') and not n.admin_locked
     and n.kind not in ('record', 'forma')  -- 0108: historia, no se regeneran
     and not exists (select 1 from pg_temp.press_gen g where g.event_key = n.event_key);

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
