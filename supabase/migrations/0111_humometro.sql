-- 0111 (v1.0.10): El Humómetro (expectativas vs. realidad). Humor, sin efecto en dinero ni mercado.
-- * match_expectations guarda el AUTOR de su propia declaración (como press_interviews), sin fecha ni vínculo con
--   ratings/ballots/attendance. RLS sin políticas ni grants; solo set_my_expectation escribe (partido for update,
--   hasta el kickoff: challenge_open). Antes de results_visible solo la ve su dueño (my_expectation).
-- * Fuentes: perf_rows (0091, k >= 3, votación cerrada; ÚNICA fuente de nota), match_reports (goles sin propia,
--   asistencias counted), attendance (role = 'played'), challenge_eligible/challenge_open (0090).
--   Nunca ratings/award_votes/month_votes/ballots directamente.
-- * Resultado, estados, estadísticas, premios y noticia se derivan (correcciones se reflejan solas).
-- * Contrato: componente H (.05, solo precisión) con >= 5 pronósticos resueltos; si no, null y renormaliza (0105).
--   contract_series y press_generate redefinidas: cuerpo de 0105/0108 + SOLO lo del Humómetro.
-- * Internas (sin grant): humo_params, humo_label, humo_rows, humo_stats, contract_confidence(5).
--   RPC miembros: set_my_expectation, my_expectation, match_expectations, player_humometer.

create table public.match_expectations (
  match_id uuid not null references public.matches on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  rating numeric(4,1) not null check (rating between -2 and 10 and rating * 2 = trunc(rating * 2)),
  goals smallint not null check (goals between 0 and 20),
  assists smallint not null check (assists between 0 and 20),
  rules_version smallint not null default 1,
  primary key (match_id, player_id)
);
create index match_expectations_player on public.match_expectations (player_id);
alter table public.match_expectations enable row level security;
revoke all on public.match_expectations from public, anon, authenticated;

alter table public.news drop constraint news_kind_check,
  add constraint news_kind_check check (kind in ('portada', 'mercado', 'reto', 'mision', 'mensual', 'museo', 'objetivo',
                                                 'gala', 'contrato', 'record', 'forma', 'humo'));


create function public.humo_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"rules_version":1,"max":20,"tol":0.5,"min_stats":3,"min_rank":5,"min_contract":5,"w_h":0.05}'::jsonb
$$;
revoke execute on function public.humo_params() from public, anon, authenticated;

-- Clasifica sobre la cifra mostrada (2 decimales). d = real - pronóstico.
create function public.humo_label(p_d numeric) returns text
language sql immutable security definer set search_path = '' as $$
  select case when p_d is null then null
              when round(p_d, 2) >= 3 then 'falso_humilde'
              when round(p_d, 2) >= 2 then 'por_encima'
              when round(p_d, 2) >= 1 then 'sorpresa'
              when round(p_d, 2) > -1 then 'realista'
              when round(p_d, 2) > -2 then 'optimista'
              when round(p_d, 2) > -3 then 'vendedor'
              when round(p_d, 2) > -4 then 'charlatan'
              when round(p_d, 2) > -5 then 'estafador'
              else 'promesas' end
$$;
revoke execute on function public.humo_label(numeric) from public, anon, authenticated;

-- Estado y resultado por pronóstico. Reales y deltas solo si resolved; sin k o sin informe = null (nunca 0).
create function public.humo_rows(p_match uuid default null, p_player uuid default null)
returns table (match_id uuid, player_id uuid, played_on date, jornada smallint, season_id smallint, state text,
               exp_rating numeric, exp_goals int, exp_assists int, real_rating numeric, real_goals int, real_assists int,
               d_rating numeric, d_goals int, d_assists int, label text)
language sql stable security definer set search_path = '' as $$
  with pr as materialized (
    select p.player_id, p.match_id, p.score from public.perf_rows() p
     where (p_match is null or p.match_id = p_match) and (p_player is null or p.player_id = p_player)
  ), b as (
    select e.match_id, e.player_id, m.played_on, m.jornada, (select s.id from public.season_of(m.played_on) s) season_id,
           case when m.cancelled or not m.published then 'void'
                when not m.finished and (m.voting_opens_at is null or public.challenge_open(m.id)) then 'open'
                when not m.finished then 'locked'
                when not public.results_visible(m.id) then 'pending'
                when not exists (select 1 from public.attendance a where a.match_id = e.match_id
                                    and a.player_id = e.player_id and a.role = 'played') then 'void'
                else 'resolved' end state,
           e.rating, e.goals::int goals, e.assists::int assists
      from public.match_expectations e join public.matches m on m.id = e.match_id
     where (p_match is null or e.match_id = p_match) and (p_player is null or e.player_id = p_player)
  ), r as (
    select b.*, case when b.state = 'resolved' then pr.score end rr,
           case when b.state = 'resolved' then mr.goals::int end rg,
           case when b.state = 'resolved' then mr.assists::int end ra
      from b
      left join pr on pr.match_id = b.match_id and pr.player_id = b.player_id
      left join public.match_reports mr on mr.match_id = b.match_id and mr.player_id = b.player_id
  )
  select r.match_id, r.player_id, r.played_on, r.jornada, r.season_id, r.state, r.rating, r.goals, r.assists,
         r.rr, r.rg, r.ra, round(r.rr - r.rating, 2), r.rg - r.goals, r.ra - r.assists,
         public.humo_label(round(r.rr - r.rating, 2))
    from r
$$;
revoke execute on function public.humo_rows(uuid, uuid) from public, anon, authenticated;

-- Estadísticas de temporada (solo resueltos; goles/asistencias solo sobre filas con informe). bias = pronóstico - real.
create function public.humo_stats(p_season smallint)
returns table (player_id uuid, n int, bias numeric, mae numeric, "precision" numeric, within_pct numeric,
               g_n int, g_exact_pct numeric, g_mae numeric, g_pred int, g_real int,
               a_n int, a_exact_pct numeric, a_mae numeric, a_pred int, a_real int)
language sql stable security definer set search_path = '' as $$
  select h.player_id,
         count(h.real_rating)::int,
         round(avg(h.exp_rating - h.real_rating), 2),
         round(avg(abs(h.exp_rating - h.real_rating)), 2),
         round(least(100, greatest(0, 100 * (1 - avg(abs(h.exp_rating - h.real_rating)) / 12))), 2),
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
         sum(h.real_assists)::int
    from public.humo_rows() h
    join public.players p on p.id = h.player_id and p.active and not p.pending
   where h.state = 'resolved' and h.season_id = p_season
   group by h.player_id
$$;
revoke execute on function public.humo_stats(smallint) from public, anon, authenticated;


create function public.set_my_expectation(p_match uuid, p_rating numeric, p_goals int, p_assists int) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_m record;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_m from public.matches where id = p_match for update;  -- serializa con submit_ballot/retos
  if not found then raise exception 'Partido no encontrado.'; end if;
  if v_m.cancelled then raise exception 'El partido está cancelado.'; end if;
  if v_m.voting_opens_at is null then raise exception 'El partido aún no tiene hora de inicio.'; end if;
  -- clock_timestamp(): now() es el inicio de la transacción y pudo esperar al for update pasado el kickoff.
  if not public.challenge_open(p_match) or clock_timestamp() >= v_m.voting_opens_at - interval '1 hour' then raise exception 'El Humómetro se cierra al empezar el partido.'; end if;
  if not public.challenge_eligible(p_match, public.me()) then
    raise exception 'Solo pueden pronosticar los jugadores confirmados para jugar este partido.';
  end if;
  if p_rating is null or p_goals is null or p_assists is null then
    raise exception 'Confirma la nota, los goles y las asistencias.';
  end if;
  if p_rating < -2 or p_rating > 10 or p_rating * 2 <> trunc(p_rating * 2) then
    raise exception 'La nota debe estar entre -2 y 10 en pasos de 0,5.';
  end if;
  if p_goals not between 0 and 20 or p_assists not between 0 and 20 then
    raise exception 'Goles y asistencias: entre 0 y 20.';
  end if;
  insert into public.match_expectations (match_id, player_id, rating, goals, assists, rules_version)
  values (p_match, public.me(), p_rating, p_goals, p_assists, (public.humo_params()->>'rules_version')::smallint)
  on conflict (match_id, player_id) do update
     set rating = excluded.rating, goals = excluded.goals, assists = excluded.assists, rules_version = excluded.rules_version;
end $$;
revoke execute on function public.set_my_expectation(uuid, numeric, int, int) from public, anon;
grant execute on function public.set_my_expectation(uuid, numeric, int, int) to authenticated;

-- Solo lo propio (me()); sin fechas de escritura.
create function public.my_expectation(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  h record;
  v_calib jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into h from public.humo_rows(p_match, v_me) x limit 1;
  with cs as (select s.lo, s.hi from public.current_season() s),
  ps as (select p.score, p.ord from public.perf_rows() p, cs
          where p.player_id = v_me and p.played_on >= cs.lo and p.played_on < cs.hi),
  rp as (select mr.goals, mr.assists from public.match_reports mr
           join public.matches m on m.id = mr.match_id and m.finished and not m.cancelled
           join public.attendance a on a.match_id = mr.match_id and a.player_id = mr.player_id and a.role = 'played', cs
          where mr.player_id = v_me and m.played_on >= cs.lo and m.played_on < cs.hi)
  select jsonb_build_object(
           'last_scores', coalesce((select jsonb_agg(x.score order by x.ord desc)
                                      from (select ps.score, ps.ord from ps order by ps.ord desc limit 5) x), '[]'),
           'season_avg', (select round(avg(ps.score), 2) from ps),
           'goals_pm', (select round(sum(rp.goals)::numeric / nullif(count(*), 0), 2) from rp),
           'assists_pm', (select round(sum(rp.assists)::numeric / nullif(count(*), 0), 2) from rp))
    into v_calib;
  return jsonb_build_object(
    'state', h.state,
    'eligible', public.challenge_eligible(p_match, v_me),
    'open', public.challenge_open(p_match),
    'mine', case when h.match_id is not null then
              jsonb_build_object('rating', h.exp_rating, 'goals', h.exp_goals, 'assists', h.exp_assists) end,
    'result', case when h.state = 'resolved' then
                jsonb_build_object('real_rating', h.real_rating, 'real_goals', h.real_goals, 'real_assists', h.real_assists,
                                   'd_rating', h.d_rating, 'd_goals', h.d_goals, 'd_assists', h.d_assists,
                                   'label', h.label) end,
    'calib', v_calib);
end $$;
revoke execute on function public.my_expectation(uuid) from public, anon;
grant execute on function public.my_expectation(uuid) to authenticated;

-- Pronósticos del partido: null hasta partido terminado y results_visible (votación cerrada, k >= 3).
create function public.match_expectations(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.matches m where m.id = p_match and m.published and m.finished and not m.cancelled)
     or not public.results_visible(p_match) then
    return null;
  end if;
  with h as materialized (select * from public.humo_rows(p_match) x where x.state = 'resolved')
  select jsonb_build_object(
           'items', coalesce((select jsonb_agg(jsonb_build_object(
                                'player_id', h.player_id, 'exp_rating', h.exp_rating, 'exp_goals', h.exp_goals,
                                'exp_assists', h.exp_assists, 'real_rating', h.real_rating, 'real_goals', h.real_goals,
                                'real_assists', h.real_assists, 'd_rating', h.d_rating, 'd_goals', h.d_goals,
                                'd_assists', h.d_assists, 'label', h.label) order by h.d_rating nulls last, h.player_id)
                                from h), '[]'),
           'worst', coalesce((select jsonb_agg(h.player_id order by h.player_id) from h
                               where h.d_rating < 0 and h.d_rating = (select min(y.d_rating) from h y)), '[]'),
           'best', coalesce((select jsonb_agg(h.player_id order by h.player_id) from h
                              where h.d_rating > 0 and h.d_rating = (select max(y.d_rating) from h y)), '[]'))
    into v;
  return v;
end $$;
revoke execute on function public.match_expectations(uuid) from public, anon;
grant execute on function public.match_expectations(uuid) to authenticated;

-- Tarjeta de temporada actual (solo resueltos, ya públicos). Premios con n >= min_rank.
-- shortcut: humo_stats calcula a todos para los premios; aceptable con una plantilla, cachear si crece.
create function public.player_humometer(p_player uuid default null) returns jsonb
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
                                                                    'label', h.label) order by h.played_on desc, h.jornada desc)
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
revoke execute on function public.player_humometer(uuid) from public, anon;
grant execute on function public.player_humometer(uuid) to authenticated;


-- Contrato: + H (.05). Subir rules_version solo actualiza contract_state (los eventos la fijan al insertar).
create or replace function public.contract_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"rules_version":2,"weights":{"n":0.40,"f":0.30,"m":0.15,"a":0.10,"h":0.05},"min_matches":3,"clause_mult":2,"base_value":100,
    "bands":[[95,"patrimonio"],[85,"franquicia"],[75,"titular"],[65,"pieza"],[55,"rotacion"],[45,"fondo"],[35,"parche"],
             [25,"transferible"],[15,"cedido"],[5,"revision"],[0,"rescision"]],
    "transfer_f":25,"transfer_c":35,"vaya_n":2,"low_score":5,"top_f":85,"rehab_f":55,"mvp_n":2,
    "trend_gap":3,"trend_min":2,"cooldown":3}'::jsonb
$$;
revoke execute on function public.contract_params() from public, anon, authenticated;

-- Media ponderada de los componentes evaluables (nulos fuera, pesos renormalizados); todos nulos -> null.
create function public.contract_confidence(p_n numeric, p_f numeric, p_m numeric, p_a numeric, p_h numeric) returns numeric
language sql immutable security definer set search_path = '' as $$
  select round(sum(x.w * x.v) / nullif(sum(x.w), 0), 2)
    from (select public.contract_params()->'weights' wt) p
    cross join lateral (values ((p.wt->>'n')::numeric, p_n), ((p.wt->>'f')::numeric, p_f),
                               ((p.wt->>'m')::numeric, p_m), ((p.wt->>'a')::numeric, p_a),
                               ((p.wt->>'h')::numeric, p_h)) x(w, v)
   where x.v is not null
$$;
revoke execute on function public.contract_confidence(numeric, numeric, numeric, numeric, numeric) from public, anon, authenticated;

create or replace function public.contract_confidence(p_n numeric, p_f numeric, p_m numeric, p_a numeric) returns numeric
language sql immutable security definer set search_path = '' as $$
  select public.contract_confidence(p_n, p_f, p_m, p_a, null)
$$;
revoke execute on function public.contract_confidence(numeric, numeric, numeric, numeric) from public, anon, authenticated;

-- Redefinida: cuerpo de 0105 + SOLO hr/hh (precisión del Humómetro con >= min_contract resueltos) y la llamada de 5 args.
-- Serie del contrato por partido propio válido de la temporada (jugadores activos y no pendientes).
-- N, A acotados a la temporada; F y valor (M) oficiales sin acotar. Ausentarse no genera fila.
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
    ), hr as materialized (  -- 0111: pronósticos resueltos con nota (solo precisión: pronosticar bajo no sube nada)
      select h.player_id pid, h.played_on pon, h.exp_rating, h.real_rating from public.humo_rows() h
       where h.state = 'resolved' and h.real_rating is not null and h.played_on >= w.d_from and h.played_on <= w.d_to
    ), b as (
      select fs.*, v.value_after val,
             case when fs.sord >= (prm->>'min_matches')::int
                  then least(100, greatest(0, 100 * (fs.avg_score + 2) / 12)) end nn,
             least(100, greatest(0, 50 * coalesce(v.value_after, (prm->>'base_value')::numeric) / 100)) mm,
             (select 100.0 * count(*) filter (where att.played) / nullif(count(*), 0)
                from att where att.pid = fs.pid and att.pon <= fs.pon) aa,
             (select case when count(*) >= (public.humo_params()->>'min_contract')::int
                          then least(100, greatest(0, 100 * (1 - avg(abs(hr.exp_rating - hr.real_rating)) / 12))) end
                from hr where hr.pid = fs.pid and hr.pon <= fs.pon) hh
        from fs
        left join lateral (select ml.value_after from ml where ml.pid = fs.pid and ml.pon <= fs.pon
                            order by ml.pon desc, ml.jor desc nulls last limit 1) v on true
    ), c as (
      select b.*, public.contract_confidence(b.nn, b.f, b.mm, b.aa, b.hh) cc from b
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


-- Redefinida: cuerpo de 0108 + SOLO la noticia humo (0111).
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

  -- 0111: Humómetro, máximo una por partido con portada (prioridad promesas > humilde > plan).
  insert into pg_temp.press_gen
  select 'humo:' || x.match_id, 'humo', x.match_id, array[x.player_id],
         jsonb_build_object('type', x.t, 'exp', x.exp_rating, 'real', x.real_rating, 'd', x.d_rating, 'label', x.label)
    from (select distinct on (y.match_id) y.*
            from (select h.*, case when h.d_rating <= -5 then 'promesas' when h.d_rating >= 3 then 'humilde'
                                   when abs(h.d_rating) <= 0.25 and h.d_goals = 0 and h.d_assists = 0 then 'plan' end t
                    from public.humo_rows() h
                   where h.state = 'resolved' and h.d_rating is not null
                     and h.match_id in (select ge.match_id from pg_temp.press_gen ge where ge.kind = 'portada')) y
           where y.t is not null
           order by y.match_id, case y.t when 'promesas' then 1 when 'humilde' then 2 else 3 end,
                    abs(y.d_rating) desc, y.player_id) x;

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
