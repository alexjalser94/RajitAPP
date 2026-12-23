-- RajitAPP 0103 (v1.0.1, Fase C): trofeos de objetivos, Museo/gala y premios mensuales; ediciones de carta que
-- dependían del Museo/mensuales/misiones; prensa de Fase C; exclusión del pago de objetivos (source 'goal') de
-- récords de subida/caída, noticias de mercado y premios de mercado del Museo.
-- * Reglas del dueño: los trofeos/ediciones/noticias de Museo, gala, mensuales y objetivos leen SOLO datos congelados
--   (season_award_results con revealed_at, museum_certifications, season_goals/season_goal_settlements liquidados,
--   month_award_results y legend_unlocks, nuevos aquí). Nunca adelantan ganadores antes de la gala. Jamás ratings,
--   award_votes, month_votes, gala_votes/ballots ni private.*.
-- * Congelados nuevos (RLS sin políticas ni grants; los llena phase_c_freeze desde press_generate, TTL 3 min):
--   month_award_results = salida de month_awards (0099) de cada mes 'final' (una vez; correcciones posteriores no la
--   cambian), legend_unlocks = primera vez que se alcanza cada leyenda (legend_rows, 0100; solo se recalcula cuando
--   hay partidos recién visibles o premios recién revelados: evita una pasada extra de stat_rows por visita).
-- * Pago de objetivos: valor real en market_extras/market_ledger (trofeos de valor de v2, edición wallapop por valor
--   absoluto: aceptado). Fuera de records_book (mercado_subida/caida), noticias 'mercado', el_diamante/wallapop del
--   Museo y pelotazo/crack del mes (gancho goal_paid de 0099, redefinido aquí). legend_rows no lee mercado.
-- * 51 trofeos secretos (sort 199-249), no revocables, no de temporada. trophy_status_v4 (interna, sin grant) = copia
--   de trophy_status_v3 + ramas (reutiliza card_series_json/card_editions_from/mission_results ya materializados);
--   my_trophies (última redefinición de la cadena) llama a v4 en lugar de v3. cristobal_colon sigue sin negativos.
-- * Redefinidas (create or replace, mismas firmas y grants): market_extras (0095), records_book (0092),
--   goal_paid (0099), card_params/card_editions_from (0094), press_generate (0096), my_trophies (0097).

set local statement_timeout = 0;  -- db push: backfill y precalentado no deben cortarse

alter table public.press_state add column if not exists legend_check timestamptz not null default '-infinity';

create table public.month_award_results (
  month date primary key check (extract(day from month) = 1),
  awards jsonb not null default '[]'::jsonb,           -- month_awards(p_month)->'awards' tal cual ([{key, value, holders}])
  last_match uuid references public.matches on delete set null,  -- ancla de ediciones/noticias: último partido visible del mes
  frozen_at timestamptz not null default now()
);
alter table public.month_award_results enable row level security;
revoke all on public.month_award_results from public, anon, authenticated;

create table public.legend_unlocks (
  player_id uuid not null references public.players on delete cascade,
  legend_key text not null,
  shame boolean not null,
  match_id uuid references public.matches on delete set null,
  played_on date,
  frozen_at timestamptz not null default now(),
  primary key (player_id, legend_key)
);
alter table public.legend_unlocks enable row level security;
revoke all on public.legend_unlocks from public, anon, authenticated;

-- Interna (sin grant). Llamar como miembro (month_awards/legend_rows/results_visible lo exigen). Idempotente.
-- Limite conocido: un partido aplazado que nunca se cancela ni termina impide congelar los premios de su mes hasta que se resuelva.
create function public.phase_c_freeze() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_m date;
  v_j jsonb;
  v_today date := (now() at time zone 'Europe/Madrid')::date;
begin
  if not public.is_member() then return; end if;
  -- Meses acabados sin congelar con todo terminado y la votación cerrada (mismas condiciones que 'final' en
  -- month_awards): así no se llama a month_awards en cada pasada para un mes que aún no puede cerrarse.
  for v_m in
    select x.mo from (
      select date_trunc('month', m.played_on)::date mo,
             bool_and(m.finished and coalesce(m.voting_closes_at <= now(), true)) done,
             bool_or(m.published and m.finished) pub
        from public.matches m where not m.cancelled group by 1) x
     where x.done and x.pub and (x.mo + interval '1 month')::date <= v_today
       and not exists (select 1 from public.month_award_results r where r.month = x.mo)
     order by x.mo
  loop
    v_j := public.month_awards(v_m);
    if v_j->>'status' = 'final' then
      insert into public.month_award_results (month, awards, last_match)
      values (v_m, coalesce(v_j->'awards', '[]'::jsonb),
              (select m.id from public.matches m
                where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
                  and m.played_on >= v_m and m.played_on < (v_m + interval '1 month')::date
                order by m.played_on desc, m.jornada desc nulls first, m.id desc limit 1))
      on conflict (month) do nothing;
    end if;
  end loop;

  -- Leyendas: solo si desde la última comprobación se hizo visible algún partido o se reveló algún premio.
  if exists (select 1 from public.matches m, public.press_state s
              where m.published and m.finished and not m.cancelled
                and m.voting_closes_at > s.legend_check and m.voting_closes_at <= now())
     or exists (select 1 from public.season_award_results r, public.press_state s where r.revealed_at > s.legend_check) then
    update public.press_state set legend_check = now() where id; -- WHERE obligatorio (pg_safeupdate)
    insert into public.legend_unlocks (player_id, legend_key, shame, match_id, played_on)
    select l.player_id, l.legend_key, l.shame, l.match_id, l.played_on from public.legend_rows() l
    on conflict (player_id, legend_key) do nothing;
  end if;
end $$;
revoke execute on function public.phase_c_freeze() from public, anon, authenticated;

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
$$;
revoke execute on function public.market_extras(int) from public, anon, authenticated;

create or replace function public.records_book() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_res jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  with prm as (select public.records_params() p),
  ms as materialized (
    select m.id match_id, m.played_on, m.jornada::int jornada, m.goals_for, m.goals_against,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id)::int mo
      from public.matches m where m.published and m.finished and not m.cancelled
  ), ok as materialized (
    -- Dueños válidos: jugadores activos y no pendientes.
    select p.id from public.players p where p.active and not p.pending
  ), led as materialized (select * from public.market_ledger(null)
  ), mv as materialized (
    -- 0103: subidas/caídas sin el pago de objetivos (mercado_max/min siguen con el valor real).
    select m.player_id, m.match_id, m.delta - coalesce(g.delta, 0) delta
      from public.market_moves(null) m
      left join public.goal_extras() g on g.player_id = m.player_id and g.match_id = m.match_id
  ), mvs as materialized (select * from public.market_moves_sport(null)
  ), fs as materialized (select * from public.form_series()
  ), cr as materialized (select * from public.challenge_ranking()
  ), pr as materialized (
    select x.* from fs x join ms on ms.match_id = x.match_id  -- form_series trae las columnas de perf_rows
  ), pl as materialized (
    select a.player_id, ms.match_id, ms.mo, ms.goals_for gf, ms.goals_against ga, r.goals, r.assists
      from public.attendance a
      join ms on ms.match_id = a.match_id
      left join public.match_reports r on r.match_id = a.match_id and r.player_id = a.player_id
     where a.role = 'played'
  ), fl as (
    select 'racha_goles' k, player_id, match_id, mo, goals > 0 flag from pl where goals is not null
    union all select 'racha_asistencias', player_id, match_id, mo, assists > 0 from pl where assists is not null
    union all select 'racha_victorias', player_id, match_id, mo, gf > ga from pl
    union all select 'racha_nota_alta', x.player_id, x.match_id, ms.mo, x.score >= (prm.p->>'note_hi')::numeric
                from pr x join ms using (match_id) cross join prm
    union all select 'racha_nota_baja', x.player_id, x.match_id, ms.mo, x.score < (prm.p->>'note_lo')::numeric
                from pr x join ms using (match_id) cross join prm
    union all select 'racha_mvp', x.player_id, x.match_id, ms.mo, x.mvp from pr x join ms using (match_id)
    union all select 'racha_nvp', x.player_id, x.match_id, ms.mo, x.vaya from pr x join ms using (match_id)
  ), fr as (
    select fl.*, row_number() over (partition by k, player_id order by mo) rn from fl
  ), tr as (
    select fr.*, fr.rn - row_number() over (partition by k, player_id order by mo) isl from fr where flag
  ), run as (
    select k, player_id, match_id, (row_number() over (partition by k, player_id, isl order by mo))::numeric v from tr
  ), ev as (
    select 'goles_partido' k, 1 dir, player_id, match_id, goals::numeric v from pl where goals > 0
    union all select 'asistencias_partido', 1, player_id, match_id, assists::numeric from pl where assists > 0
    union all select 'ga_partido', 1, player_id, match_id, (goals + assists)::numeric from pl where goals + assists > 0
    union all select 'nota_max', 1, player_id, match_id, score from pr
    union all select 'nota_min', -1, player_id, match_id, score from pr
    union all select 'chapas_pos', 1, player_id, match_id, pos::numeric from pr where pos > 0
    union all select 'chapas_neg', 1, player_id, match_id, neg::numeric from pr where neg > 0
    union all select k, 1, player_id, match_id, v from run
    union all select 'victoria_max', 1, null, match_id, (goals_for - goals_against)::numeric from ms where goals_for > goals_against
    union all select 'derrota_max', 1, null, match_id, (goals_against - goals_for)::numeric from ms where goals_against > goals_for
    union all select 'goles_favor', 1, null, match_id, goals_for::numeric from ms where goals_for > 0
    union all select 'goles_contra', 1, null, match_id, goals_against::numeric from ms where goals_against > 0
    union all select 'mercado_max', 1, player_id, match_id, value_after from led
    union all select 'mercado_min', -1, player_id, match_id, value_after from led
    union all select 'mercado_subida', 1, player_id, match_id, delta from mv where delta > 0
    union all select 'mercado_caida', -1, player_id, match_id, delta from mv where delta < 0
    union all select 'mercado_subida_sport', 1, player_id, match_id, delta from mvs where delta > 0
    union all select 'mercado_caida_sport', -1, player_id, match_id, delta from mvs where delta < 0
    union all select 'forma_max', 1, player_id, match_id, f from fs where f is not null
  ), e as (
    select ev.*, ms.mo, ms.played_on, ms.jornada, ev.v * ev.dir sv from ev join ms using (match_id)
     where ev.player_id is null or ev.player_id in (select id from ok)
  ), bm as (
    select k, mo, max(sv) b from e group by k, mo
  ), pv as (
    select k, b, max(b) over (partition by k order by mo rows between unbounded preceding and 1 preceding) prev from bm
  ), best as (
    select pv.k, max(pv.b) b, count(*) filter (where pv.prev is not null and pv.b > pv.prev)::int broken,
           (select max(e.dir) from e where e.k = pv.k) dir
      from pv group by pv.k
  ), hold as (
    select distinct on (e.k, coalesce(e.player_id::text, e.match_id::text))
           e.k, e.player_id, e.match_id, e.played_on, e.jornada, e.mo
      from e join best on best.k = e.k and e.sv = best.b
     order by e.k, coalesce(e.player_id::text, e.match_id::text), e.mo
  ), acc as (
    select 'goles_total' k, player_id, sum(goals)::numeric v from pl where goals is not null group by player_id
    union all select 'asistencias_total', player_id, sum(assists)::numeric from pl where assists is not null group by player_id
    union all select 'partidos_total', player_id, count(*)::numeric from pl group by player_id
    union all select 'mvp_total', player_id, count(*) filter (where mvp)::numeric from pr group by player_id
    union all select 'dandy_total', player_id, count(*) filter (where dandy)::numeric from pr group by player_id
    union all select 'nvp_total', player_id, count(*) filter (where vaya)::numeric from pr group by player_id
    union all select 'retos_ganados', player_id, wins::numeric from cr
    union all select 'retos_balance', player_id, net from cr
  ), accb as (
    select k, max(v) b from acc where v > 0 and player_id in (select id from ok) group by k
  )
  select coalesce(jsonb_agg(j order by j->>'key'), '[]'::jsonb) into v_res from (
    select jsonb_build_object('key', best.k, 'dir', case when best.dir = 1 then 'max' else 'min' end,
             'value', best.b * best.dir, 'times_broken', best.broken,
             'holders', (select jsonb_agg(jsonb_build_object('player_id', h.player_id, 'match_id', h.match_id,
                                    'jornada', h.jornada, 'played_on', h.played_on) order by h.mo, h.player_id)
                           from hold h where h.k = best.k)) j
      from best
    union all
    select jsonb_build_object('key', accb.k, 'dir', 'max', 'value', accb.b, 'times_broken', null,
             'holders', (select jsonb_agg(jsonb_build_object('player_id', a.player_id) order by a.player_id)
                           from acc a where a.k = accb.k and a.v = accb.b and a.player_id in (select id from ok)))
      from accb
  ) q(j);
  return v_res;
end $$;
revoke execute on function public.records_book() from public, anon;
grant execute on function public.records_book() to authenticated;

-- Gancho de 0099 (misma firma): pago de objetivos por fecha del partido. month_awards (pelotazo/crack) y
-- museum_compute (el_diamante/wallapop, 0100) lo restan; activo a la vez que la rama 'goal' de market_extras.
create or replace function public.goal_paid(p_from date, p_to date) returns table (player_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select s.player_id, s.total
    from public.season_goal_settlements s join public.matches m on m.id = s.match_id
   where s.total <> 0 and m.finished and not m.cancelled
     and m.played_on >= coalesce(p_from, '-infinity'::date) and m.played_on <= coalesce(p_to, 'infinity'::date)
$$;
revoke execute on function public.goal_paid(date, date) from public, anon, authenticated;

create or replace function public.card_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"start":60,"w_note":0.50,"w_attr":0.25,"w_bal":0.15,"w_form":0.10,"smooth":5,"cap":25,
    "consolidated":5,"badge_scale":100,"event_scale":15,"bal_scale":100,"bal_dandy":0.5,"heroe_min":6,
    "refs":{"goals":0.5,"assists":0.5,"clean":0.3},
    "rarity":[[95,"galactico"],[85,"oro_elite"],[75,"oro"],[60,"plata"],[50,"bronce"],[40,"madera"],[0,"carton"]],
    "field":{"RIT":{"pos":["pulmon"],"neg":["fundido","tortuga"]},
             "TIR":{"pos":["killer"],"neg":["escopeta","francotirador_palomas"],"ev":"goals"},
             "PAS":{"pos":["equipo","guante_pie","arquitecto"],"neg":["inofensivo","asistencia_rival"],"ev":"assists"},
             "REG":{"pos":["mago"],"neg":["dos_zurdos","control_hormigon"]},
             "DEF":{"pos":["muro","salvador","pulpo"],"neg":["coladero","alergico_defender"]},
             "FIS":{"pos":["pulmon","bombero"],"neg":["fundido"]}},
    "gk":{"EST":{"pos":["salvador","pulpo"],"neg":[]},
          "PAR":{"pos":["manos_hierro"],"neg":["mantequilla"]},
          "SAQ":{"pos":["guante_pie"],"neg":[],"ev":"assists"},
          "REF":{"pos":["pulpo","manos_hierro"],"neg":["mantequilla"]},
          "VEL":{"pos":["pulmon"],"neg":["fundido"]},
          "POS":{"pos":["muro"],"neg":["coladero"],"ev":"clean"}},
    "ed":{"on_fire":90,"frozen":15,"modo_dios":9,"cono_oro":5,"sinverguenza":10,"wallapop":25,"black_friday":-10},
    "editions":["mvp","nvp","dandy","modo_dios","cono_oro","on_fire","frozen","sinverguenza","wallapop",
                "black_friday","winter","redencion","heroe",
                "potm","wotm","tots","wots","leyenda","futuras","balon_oro","agente_007"]}'::jsonb
$$;
revoke execute on function public.card_params() from public, anon, authenticated;

create or replace function public.card_editions_from(p_series jsonb)
returns table (player_id uuid, edition text, match_id uuid, played_on date, jornada smallint)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.card_params() p),
  ok as materialized (select id from public.players where active and not pending and user_id is not null),
  sx as materialized (
    select cs.*, lag(cs.f) over w pf, lag(cs.vaya) over w pv, lag(cs.overall) over w po,
           count(*) filter (where cs.vaya) over w cv
      from jsonb_to_recordset(p_series) cs(player_id uuid, match_id uuid, played_on date, ord int, overall numeric,
                                           f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
     window w as (partition by cs.player_id order by cs.ord)
  ), pre as (
    select sx.player_id, sx.match_id, sx.mvp,
           rank() over (partition by sx.match_id order by coalesce(sx.po, (prm.p->>'start')::numeric)) rk,
           count(*) over (partition by sx.match_id) cnt
      from sx cross join prm
  ), fm as (select m.id, m.played_on, m.jornada from public.matches m where m.published and m.finished and not m.cancelled
  ), ab as (
    select ms.player_id, ms.match_id,
           row_number() over (partition by ms.player_id order by fm.played_on, fm.jornada nulls last, fm.id) k
      from public.match_signups ms join fm on fm.id = ms.match_id where ms.status = 'absent'
  ), ml as (
    select l.player_id, l.match_id, l.value_after,
           lag(l.value_after) over (partition by l.player_id order by l.played_on, l.jornada nulls last, l.match_id) pv
      from public.market_ledger(null) l
  ), sa as materialized (
    -- 0103: premios del Museo YA revelados (gala); ancla = último partido de su temporada.
    select r.award_key, u.pid, sw.last_match mid
      from public.season_award_results r
      cross join lateral unnest(r.winner_ids) u(pid)
      cross join lateral public.season_window(r.season_id) sw
     where r.revealed_at is not null
       and r.award_key in ('balon_oro', 'los_7_magnificos', 'los_7_jinetes', 'revelacion')
  ), mo as materialized (
    -- 0103: Jugador/Paquete del mes congelados (month_award_results); ancla = último partido del mes.
    select r.last_match mid, a->>'key' k, (h->>'player_id')::uuid pid
      from public.month_award_results r
      cross join lateral jsonb_array_elements(r.awards) a
      cross join lateral jsonb_array_elements(a->'holders') h
     where r.last_match is not null and a->>'key' in ('mejor_puntuacion', 'paquete')
  ), m7 as (
    -- 0103: 7.ª misión cumplida y desclasificada (mismo orden que los trofeos de misiones).
    select x.player_id, x.match_id from (
      select r.player_id, r.match_id,
             row_number() over (partition by r.player_id order by m.played_on, m.jornada nulls last, m.id, r.assignment_id) n
        from public.mission_results(null) r join public.matches m on m.id = r.match_id
       where r.revealed and r.state = 'completed') x
     where x.n = 7
  ), ev as (
    select sx.player_id, 'mvp' e, sx.match_id from sx where sx.mvp
    union all select sx.player_id, 'nvp', sx.match_id from sx where sx.vaya
    union all select sx.player_id, 'dandy', sx.match_id from sx where sx.dandy
    union all select sx.player_id, 'modo_dios', sx.match_id from sx, prm where sx.score >= (prm.p->'ed'->>'modo_dios')::numeric
    union all select sx.player_id, 'cono_oro', sx.match_id from sx, prm where sx.vaya and sx.cv = (prm.p->'ed'->>'cono_oro')::int
    union all select sx.player_id, 'on_fire', sx.match_id from sx, prm
               where sx.f >= (prm.p->'ed'->>'on_fire')::numeric and coalesce(sx.pf < (prm.p->'ed'->>'on_fire')::numeric, true)
    union all select sx.player_id, 'frozen', sx.match_id from sx, prm
               where sx.f < (prm.p->'ed'->>'frozen')::numeric and coalesce(sx.pf >= (prm.p->'ed'->>'frozen')::numeric, true)
    union all select sx.player_id, 'winter', sx.match_id from sx where sx.mvp and extract(month from sx.played_on) = 12
    union all select sx.player_id, 'redencion', sx.match_id from sx where sx.mvp and sx.pv
    union all select pre.player_id, 'heroe', pre.match_id from pre, prm
               where pre.mvp and pre.rk <= 3 and pre.cnt >= (prm.p->>'heroe_min')::int
    union all select ab.player_id, 'sinverguenza', ab.match_id from ab, prm where ab.k = (prm.p->'ed'->>'sinverguenza')::int
    union all select ml.player_id, 'wallapop', ml.match_id from ml, prm
               where ml.value_after < (prm.p->'ed'->>'wallapop')::numeric and coalesce(ml.pv, 100) >= (prm.p->'ed'->>'wallapop')::numeric
    union all select mm.player_id, 'black_friday', mm.match_id from public.market_moves_sport(null) mm, prm
               where mm.delta <= (prm.p->'ed'->>'black_friday')::numeric
    union all select mo.pid, case mo.k when 'mejor_puntuacion' then 'potm' else 'wotm' end, mo.mid from mo
    union all select sa.pid, case sa.award_key when 'balon_oro' then 'balon_oro' when 'los_7_magnificos' then 'tots'
                                               when 'los_7_jinetes' then 'wots' else 'futuras' end, sa.mid
                from sa where sa.mid is not null
    union all select lu.player_id, 'leyenda', lu.match_id
                from (select distinct on (l.player_id) l.player_id, l.match_id from public.legend_unlocks l
                       where not l.shame order by l.player_id, l.played_on, l.legend_key) lu
    union all select m7.player_id, 'agente_007', m7.match_id from m7
  )
  select distinct ev.player_id, ev.e, ev.match_id, fm.played_on, fm.jornada
    from ev join ok on ok.id = ev.player_id join fm on fm.id = ev.match_id
$$;
revoke execute on function public.card_editions_from(jsonb) from public, anon, authenticated;


-- Prensa de Fase C: nuevos tipos (plantillas y secciones en lib/press.ts).
alter table public.news drop constraint news_kind_check,
  add constraint news_kind_check check (kind in ('portada', 'mercado', 'reto', 'mision', 'mensual', 'museo', 'objetivo', 'gala'));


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

-- Trabajo caro fuera de la home: liquidar objetivos al certificar (certify_season) y congelar Fase C (leyendas de
-- los premios recién revelados) al terminar la gala (gala_session 'finish'/'publish'). Mismo efecto que el fallback
-- de press_generate, en la transacción del admin. Un fallo/timeout solo emite WARNING: no deshace la certificación
-- ni la gala (press_generate lo reintentará).
create function public.phase_c_after_admin() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform public.goal_settle(new.season_id);
    if tg_table_name = 'gala_sessions' then perform public.phase_c_freeze(); end if;
  exception when others or query_canceled then
    raise warning 'phase_c_after_admin (%): % %', tg_table_name, sqlstate, sqlerrm;
  end;
  return null;
end $$;
revoke execute on function public.phase_c_after_admin() from public, anon, authenticated;
create trigger museum_certifications_goal_settle after insert or update on public.museum_certifications
  for each row execute function public.phase_c_after_admin();
create trigger gala_sessions_finish_freeze after update of finished_at on public.gala_sessions
  for each row when (old.finished_at is null and new.finished_at is not null)
  execute function public.phase_c_after_admin();


-- 51 trofeos secretos (sort 199-249). Todos: season = false, revocable = false, secret = true.
insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable, secret, negative) values
  -- Cartas que dependían del Museo
  ('los_elegidos',          'Los elegidos',                 '✨', 'Entrar en Los 7 Magníficos de una temporada.', 199, false, false, true, false),
  ('icono_club',            'Icono del club',               '🏛️', 'Entrar en la Galería de leyendas con una distinción de fama.', 200, false, false, true, false),
  ('album_completo',        'Álbum completo',               '📚', 'Conseguir en una misma temporada todas las ediciones positivas de carta de temporada.', 201, false, false, true, false),
  -- Museo y gala (solo premios ya revelados)
  ('primera_alfombra',      'Primera alfombra roja',        '🎞️', 'Ganar tu primer premio positivo del Museo.', 202, false, false, true, false),
  ('noche_gloria',          'Noche de gloria',              '🌠', 'Ganar 3 premios positivos del Museo en una misma temporada.', 203, false, false, true, false),
  ('noche_pesadilla',       'Noche de pesadilla',           '😱', 'Ganar 3 premios de la vergüenza del Museo en una misma temporada.', 204, false, false, true, true),
  ('alfombra_mia',          'La alfombra roja es mía',      '💃', 'Ganar 5 premios positivos del Museo en una misma temporada.', 205, false, false, true, false),
  ('acaparador_gala',       'Acaparador de gala',           '🏆', 'Ganar 10 premios positivos del Museo en una misma temporada.', 206, false, false, true, false),
  ('triplete',              'Triplete',                     '🥇', 'Ganar el Balón de Oro, la Bota de Oro y El Elegido en la misma temporada.', 207, false, false, true, false),
  ('antitriplete',          'Antitriplete',                 '🪦', 'Ganar el Balón de Plomo, el Cono de Oro y Wallapop en la misma temporada.', 208, false, false, true, true),
  ('coleccionista_estatuillas', 'Coleccionista de estatuillas', '🗿', 'Ganar 10 premios distintos del Museo.', 209, false, false, true, false),
  ('dinastia',              'Dinastía',                     '👑', 'Ganar el mismo premio del Museo 3 temporadas seguidas.', 210, false, false, true, false),
  ('renacimiento',          'Renacimiento',                 '🦅', 'Pasar del Balón de Plomo al Balón de Oro la temporada siguiente.', 211, false, false, true, false),
  ('decadencia',            'Decadencia',                   '🏚️', 'Pasar del Balón de Oro al Balón de Plomo la temporada siguiente.', 212, false, false, true, true),
  ('amado_odiado',          'Amado y odiado',               '🎭', 'Ganar 5 premios positivos y 5 de la vergüenza del Museo.', 213, false, false, true, false),
  -- Objetivos de temporada (solo temporadas liquidadas)
  ('primer_paso',           'Primer paso',                  '👣', 'Cumplir tu primer objetivo de temporada.', 214, false, false, true, false),
  ('hombre_palabra',        'Hombre de palabra',            '🤞', 'Cumplir un compromiso de temporada.', 215, false, false, true, false),
  ('vendedor_humo',         'Vendedor de humo',             '💨', 'Fallar un compromiso de temporada.', 216, false, false, true, true),
  ('matricula_honor',       'Matrícula de honor',           '🎓', 'Cumplir los 5 objetivos de una temporada.', 217, false, false, true, false),
  ('repite_curso',          'Repite curso',                 '📕', 'Acabar una temporada sin cumplir ningún objetivo (con al menos 3 válidos).', 218, false, false, true, true),
  ('obj_legendario',        'Misión cumplida',              '🏅', 'Cumplir un objetivo legendario.', 219, false, false, true, false),
  ('alumno_aventajado',     'Alumno aventajado',            '🤓', 'Tener 3 objetivos ya cumplidos a mitad de temporada (y cumplirlos).', 220, false, false, true, false),
  ('ultimo_suspiro',        'Último suspiro',               '⏱️', 'Cumplir un objetivo en el último partido de la temporada.', 221, false, false, true, false),
  ('deberes_verano',        'Deberes de verano',            '🏖️', 'Fallar 4 objetivos en una misma temporada.', 222, false, false, true, true),
  ('palabra_honor',         'Palabra de honor',             '🤝', 'Cumplir 3 compromisos seguidos.', 223, false, false, true, false),
  ('promesas_electorales',  'Promesas electorales',         '🗳️', 'Fallar 3 compromisos seguidos.', 224, false, false, true, true),
  ('currante',              'El currante',                  '🛠️', 'Cumplir 15 objetivos de temporada.', 225, false, false, true, false),
  ('perfeccionista',        'Perfeccionista',               '💎', 'Cumplir los 5 objetivos dos temporadas seguidas.', 226, false, false, true, false),
  ('coleccionista_excusas', 'Coleccionista de excusas',     '🙊', 'Fallar 10 objetivos de temporada.', 227, false, false, true, true),
  ('contra_pronostico',     'Contra todo pronóstico',       '🎢', 'Cumplir un objetivo legendario que a mitad de temporada estaba en peligro.', 228, false, false, true, false),
  ('remontada_academica',   'Remontada académica',          '📈', 'Cumplir 4 objetivos sin tener ninguno cumplido a mitad de temporada.', 229, false, false, true, false),
  ('rehabilitado',          'Rehabilitado',                 '🧘', 'Cumplir 3 objetivos de quitarte una chapa negativa.', 230, false, false, true, false),
  -- Premios mensuales (solo meses cerrados y congelados; «seguidos» = meses consecutivos en que se entregó ese premio)
  ('primer_mes_gloria',     'Primer mes de gloria',         '📅', 'Ser Mejor puntuación del mes por primera vez.', 231, false, false, true, false),
  ('primer_mes_verguenza',  'Primer mes de vergüenza',      '🗓️', 'Ser Paquete del mes por primera vez.', 232, false, false, true, true),
  ('dueno_calendario',      'Dueño del calendario',         '📆', 'Ser Mejor puntuación del mes 2 veces seguidas.', 233, false, false, true, false),
  ('trimestre_perfecto',    'Trimestre perfecto',           '🌟', 'Ser Mejor puntuación del mes 3 veces seguidas.', 234, false, false, true, false),
  ('trimestre_terror',      'Trimestre del terror',         '🎃', 'Ser Paquete del mes 3 veces seguidas.', 235, false, false, true, true),
  ('empleado_mes',          'Empleado del mes',             '🪪', 'Ser Mejor puntuación del mes 5 veces.', 236, false, false, true, false),
  ('funcionario_fracaso',   'Funcionario del fracaso',      '🗄️', 'Ser Paquete del mes 5 veces.', 237, false, false, true, true),
  ('cambio_turno',          'Cambio de turno',              '🔄', 'Ser Mejor puntuación del mes justo después de ser Paquete del mes.', 238, false, false, true, false),
  ('despido_improcedente',  'Despido improcedente',         '📦', 'Ser Paquete del mes justo después de ser Mejor puntuación del mes.', 239, false, false, true, true),
  ('mes_perfecto',          'Mes perfecto',                 '💯', 'Ser Mejor puntuación del mes, Bota y Camarero del mes a la vez.', 240, false, false, true, false),
  ('mes_maldito',           'Mes maldito',                  '🐈‍⬛', 'Ser Paquete del mes, Cono e Imán de chapas negativas del mes a la vez.', 241, false, false, true, true),
  ('acaparador_mensual',    'Acaparador mensual',           '🧲', 'Ganar 5 premios mensuales distintos en un mismo mes.', 242, false, false, true, false),
  ('coleccionista_calendarios', 'Coleccionista de calendarios', '🗃️', 'Ganar 10 premios mensuales distintos.', 243, false, false, true, false),
  ('revelacion_permanente', 'Revelación permanente',        '🌱', 'Ser Revelación del mes 3 veces seguidas.', 244, false, false, true, false),
  ('decepcion_permanente',  'Decepción permanente',         '🥀', 'Ser Decepción del mes 3 veces seguidas.', 245, false, false, true, true),
  ('mesias_navidad',        'El mesías de Navidad',         '🎄', 'Ser Mejor puntuación del mes de diciembre.', 246, false, false, true, false),
  ('grinch',                'El Grinch',                    '💚', 'Ser Paquete del mes de diciembre.', 247, false, false, true, true),
  ('propositos_ano_nuevo',  'Propósitos de año nuevo',      '🥂', 'Ser Revelación del mes de enero.', 248, false, false, true, false),
  ('dos_caras_mes',         'Dos caras',                    '🌗', 'Ser Mejor puntuación del mes y Paquete del mes en una misma temporada.', 249, false, false, true, false);

-- Interna (sin grant): solo la llama my_trophies. = trophy_status_v3 (0097) + ramas de Fase C. Reutiliza la serie
-- de cartas ya materializada (sj/ce) y solo lee congelados: season_goals/settlements liquidados, season_award_results
-- revelados, legend_unlocks y month_award_results.
create function public.trophy_status_v4(p_player uuid)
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
    select x.season_id, sw.si, x.completed, x.valid, x.grade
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

create or replace function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_ok text[];
  v_meta constant text[] := array['caza_tesoros', 'cristobal_colon', 'el_antiheroe'];
  v_meta_ok text[] := '{}';
  v_n int;
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  select coalesce(array_agg(distinct ts.key), '{}') into v_ok
    from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
         lateral public.trophy_status(v_me, yr.y) ts
   where ts.ok;
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v2(v_me) v where v.ok), '{}');
  -- 0103: v4 = v3 + Fase C (sustituye a v3: misma serie de cartas, una sola pasada).
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v4(v_me) v where v.ok), '{}');
  v_ok := v_ok || coalesce((select array_agg(distinct h.trophy_key) from public.honorary_trophies h
                             where h.player_id = v_me), '{}');
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   using public.trophies t
   where pt.player_id = v_me and t.key = pt.trophy_key and t.revocable
     and not (pt.trophy_key = any (v_ok)) and not (pt.trophy_key = any (v_meta));
  -- Meta: se calculan sobre los demás trofeos ya concedidos.
  select count(*) into v_n from public.player_trophies pt
   where pt.player_id = v_me and not (pt.trophy_key = any (v_meta));
  if v_n >= 25 then v_meta_ok := array['caza_tesoros']; end if;
  if (select count(*) from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
       where pt.player_id = v_me and t.negative) >= 10 then
    v_meta_ok := v_meta_ok || array['el_antiheroe'];
  end if;
  if not exists (select 1 from public.trophies t
                  -- Sin negativos ni el_antiheroe (meta de negativos): decisión del dueño.
                  -- 0103: tampoco los que exigen un premio negativo (dos_caras_mes, amado_odiado, renacimiento, cambio_turno).
                  where not t.honorary and not t.negative
                    and t.key not in ('cristobal_colon', 'el_antiheroe', 'dos_caras_mes', 'amado_odiado', 'renacimiento', 'cambio_turno')
                    and not (t.key = any (v_meta_ok))
                    and not exists (select 1 from public.player_trophies pt
                                     where pt.player_id = v_me and pt.trophy_key = t.key
                                       and not (pt.trophy_key = any (v_meta)))) then
    v_meta_ok := v_meta_ok || array['cristobal_colon'];
  end if;
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_meta_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   where pt.player_id = v_me and pt.trophy_key = any (v_meta) and not (pt.trophy_key = any (v_meta_ok));
  return query
  -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
  -- Secreto no conseguido: sin key real, nombre, emoji ni regla.
  select case when t.secret and pt.unlocked_at is null then 'secreto_' || t.sort else t.key end,
         case when t.secret and pt.unlocked_at is null then 'Trofeo secreto' else t.label end,
         case when t.secret and pt.unlocked_at is null then '❓' else t.emoji end,
         case when t.secret and pt.unlocked_at is null then '' else t.descripcion end,
         case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                    where r.target_id = v_me and r.avg_score < 0)
              then null else pt.unlocked_at end
    from public.trophies t
    left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
   order by t.sort;
end $$;


-- Backfill: congela meses cerrados y leyendas (sesión simulada del primer admin con cuenta, o de cualquier miembro)
-- y concede los trofeos NUEVOS (sort >= 199) ya cumplidos con seen = true (sin sobres en cascada). Los trofeos de
-- v3 conseguidos desde 0097 se dejan a my_trophies (abren sobre como siempre). cristobal_colon se ajusta en el
-- próximo my_trophies de cada jugador.
do $$
declare
  r record;
  v_uid uuid;
begin
  select p.user_id into v_uid from public.players p
   where p.active and not p.pending and p.user_id is not null
   order by p.is_admin desc, p.id limit 1;
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform public.phase_c_freeze();
  for r in select p.id, p.user_id from public.players p where p.active and not p.pending and p.user_id is not null loop
    perform set_config('request.jwt.claims', json_build_object('sub', r.user_id, 'role', 'authenticated')::text, true);
    insert into public.player_trophies (player_id, trophy_key, seen)
    select r.id, v.key, true
      from public.trophy_status_v4(r.id) v join public.trophies t on t.key = v.key
     where v.ok and (t.sort >= 199 or t.key in ('panini', 'coleccionista_compulsivo'))  -- 0103 añade 8 ediciones
    on conflict do nothing;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;



-- Precalentado: la primera press_generate real congela de golpe meses cerrados, liquida misiones/objetivos, etc.
-- (~7,6 s medidos, > statement_timeout de la API). Se hace aquí, sin límite, como el primer admin activo SOLO en esta
-- transacción (press_generate de admin salta el TTL y deja last_run = now()). Sin admin o sin partidos, nada.
-- Un fallo solo emite WARNING: nunca tumba la migración (la home seguirá calculando perezosamente).
do $$
declare v_uid uuid := (select p.user_id from public.players p
                        where p.active and p.is_admin and not p.pending and p.user_id is not null
                        order by p.created_at limit 1);
begin
  if v_uid is null or not exists (select 1 from public.matches) then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform public.press_generate();
  perform set_config('request.jwt.claims', '{}', true);
exception when others then
  perform set_config('request.jwt.claims', '{}', true);
  raise warning '0103 precalentado press_generate: % %', sqlstate, sqlerrm;
end $$;
