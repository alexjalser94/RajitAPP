-- RajitAPP 0123 (v1.0.23): Humómetro v2. Nota + 2 categorías según la posición; la precisión de la nota paga de -2 a +2 €.
-- * match_expectations.rules_version: 1 = todo lo ya guardado (nota, goles y asistencias): se resuelve igual y NUNCA
--   paga; 2 = lo que guarda set_my_expectation desde ahora. Editar un pronóstico v1 abierto lo pasa a v2.
-- * v2: extras = {clave: valor} con exactamente 2 claves de humo_cats(); goals/assists/mvp solo si se eligieron.
--   Las categorías nunca cambian el importe; se comparan exactas (real null = no evaluable).
-- * El pago se deriva (market_extras, rama 'humo'): sin tabla propia, las correcciones se reflejan solas y no hay
--   duplicados. market_moves_sport no cambia (Duelo de millonarios, forma y cartas no lo ven); el suelo 0 sigue en
--   market_ledger.
-- * Fuentes: perf_rows (nota, chapas y premios; k >= 3, votación cerrada), match_reports, attendance.goalkeeper y
--   matches.goals_against (portería a cero = criterio del mercado). Nunca votos, autores ni recibos.
-- * humo_rows y humo_stats cambian de retorno (drop + create). press_generate = 0111 + SOLO la condición de 'plan'.
-- * lib/humometro.ts repite el catálogo y los tramos: cambiarlos a la vez.

alter table public.match_expectations
  alter column goals drop not null,
  alter column assists drop not null,
  add column position text check (position in ('POR', 'DEF', 'MED', 'DEL')),
  add column extras jsonb check (jsonb_typeof(extras) = 'object'),
  add constraint match_expectations_rules check (
    case rules_version when 1 then goals is not null and assists is not null and position is null and extras is null
                       when 2 then position is not null and extras is not null
                       else false end);

create or replace function public.humo_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"rules_version":2,"max":20,"tol":0.5,"min_stats":3,"min_rank":5,"min_contract":5,"w_h":0.05}'::jsonb
$$;
revoke execute on function public.humo_params() from public, anon, authenticated;

-- Las 14 categorías. pos null = todas las posiciones; top = máximo de las numéricas (tarjetas: lo que admite el informe).
create function public.humo_cats()
returns table (key text, ord int, kind text, top int, pos text[])
language sql immutable security definer set search_path = '' as $$
  values ('goles', 1, 'int', 20, array['DEF', 'MED', 'DEL']),
         ('asistencias', 2, 'int', 20, null),
         ('encajados', 3, 'int', 30, array['POR']),
         ('porteria_cero', 4, 'bool', null, array['POR']),
         ('pen_parados', 5, 'int', 10, array['POR']),
         ('amarillas', 6, 'int', 2, null),
         ('rojas', 7, 'int', 1, null),
         ('propia', 8, 'int', 10, null),
         ('pen_cometidos', 9, 'int', 10, null),
         ('chapas_pos', 10, 'int', 99, null),
         ('chapas_neg', 11, 'int', 99, null),
         ('mvp', 12, 'bool', null, null),
         ('nvp', 13, 'bool', null, null),
         ('dandy', 14, 'bool', null, null)
$$;
revoke execute on function public.humo_cats() from public, anon, authenticated;

-- Euros por error de nota (con o sin signo), sobre la cifra a 2 decimales. Límites inclusivos.
create function public.humo_delta(p_error numeric) returns numeric
language sql immutable security definer set search_path = '' as $$
  select case when p_error is null then null
              when round(abs(p_error), 2) <= 0.25 then 2
              when round(abs(p_error), 2) <= 0.5 then 1
              when round(abs(p_error), 2) <= 1 then 0.5
              when round(abs(p_error), 2) <= 2 then 0
              when round(abs(p_error), 2) <= 3 then -0.5
              when round(abs(p_error), 2) <= 4 then -1
              else -2 end
$$;
revoke execute on function public.humo_delta(numeric) from public, anon, authenticated;

-- = 0111 + reglas v2: real_goals/real_assists solo si se pronosticaron; extras = [{key, exp, real, ok}];
-- x_n/x_ok = categorías evaluables/exactas; delta = euros (null en v1 o sin nota real).
drop function public.humo_rows(uuid, uuid);
create function public.humo_rows(p_match uuid default null, p_player uuid default null)
returns table (match_id uuid, player_id uuid, played_on date, jornada smallint, season_id smallint, state text,
               exp_rating numeric, exp_goals int, exp_assists int, real_rating numeric, real_goals int, real_assists int,
               d_rating numeric, d_goals int, d_assists int, label text,
               rules_version smallint, "position" text, extras jsonb, x_n int, x_ok int, delta numeric)
language sql stable security definer set search_path = '' as $$
  with pr as materialized (
    select p.player_id, p.match_id, p.score, p.mvp, p.dandy, p.vaya, p.pos, p.neg from public.perf_rows() p
     where (p_match is null or p.match_id = p_match) and (p_player is null or p.player_id = p_player)
  ), b as materialized (  -- el estado (results_visible) se calcula una vez por pronóstico
    select e.match_id, e.player_id, m.played_on, m.jornada, (select s.id from public.season_of(m.played_on) s) season_id,
           case when m.cancelled or not m.published then 'void'
                when not m.finished and (m.voting_opens_at is null or public.challenge_open(m.id)) then 'open'
                when not m.finished then 'locked'
                when not public.results_visible(m.id) then 'pending'
                when not exists (select 1 from public.attendance a where a.match_id = e.match_id
                                    and a.player_id = e.player_id and a.role = 'played') then 'void'
                else 'resolved' end state,
           e.rating, e.goals::int goals, e.assists::int assists, e.rules_version, e.position, e.extras, m.goals_against
      from public.match_expectations e join public.matches m on m.id = e.match_id
     where (p_match is null or e.match_id = p_match) and (p_player is null or e.player_id = p_player)
  ), r as (
    select b.*, case when b.state = 'resolved' then pr.score end rr,
           case when b.state = 'resolved' and b.goals is not null then mr.goals::int end rg,
           case when b.state = 'resolved' and b.assists is not null then mr.assists::int end ra,
           x.j, x.x_n, x.x_ok
      from b
      left join pr on pr.match_id = b.match_id and pr.player_id = b.player_id
      left join public.match_reports mr on mr.match_id = b.match_id and mr.player_id = b.player_id
      left join public.attendance t on t.match_id = b.match_id and t.player_id = b.player_id
      -- Sin fuente (sin informe, sin k valoraciones o métrica de portero sin serlo) real = null: no evaluable.
      left join lateral (
        select jsonb_agg(jsonb_build_object('key', c.key, 'exp', e.value, 'real', v.real, 'ok', v.real = e.value) order by c.ord) j,
               count(v.real)::int x_n, (count(*) filter (where v.real = e.value))::int x_ok
          from jsonb_each(b.extras) e join public.humo_cats() c on c.key = e.key
          cross join lateral (select case when b.state = 'resolved' then case c.key
            when 'goles' then to_jsonb(mr.goals)
            when 'asistencias' then to_jsonb(mr.assists)
            when 'encajados' then case when t.goalkeeper then to_jsonb(mr.goals_conceded) end
            when 'porteria_cero' then case when t.goalkeeper then to_jsonb(b.goals_against = 0) end
            when 'pen_parados' then case when t.goalkeeper then to_jsonb(mr.pen_saved) end
            when 'amarillas' then to_jsonb(mr.yellow_cards)
            when 'rojas' then to_jsonb(mr.red_card::int)
            when 'propia' then to_jsonb(mr.own_goals)
            when 'pen_cometidos' then to_jsonb(mr.pen_committed)
            when 'chapas_pos' then to_jsonb(pr.pos)
            when 'chapas_neg' then to_jsonb(pr.neg)
            when 'mvp' then to_jsonb(pr.mvp)
            when 'nvp' then to_jsonb(pr.vaya)
            when 'dandy' then to_jsonb(pr.dandy) end end real) v) x on b.extras is not null
  )
  select r.match_id, r.player_id, r.played_on, r.jornada, r.season_id, r.state, r.rating, r.goals, r.assists,
         r.rr, r.rg, r.ra, round(r.rr - r.rating, 2), r.rg - r.goals, r.ra - r.assists,
         public.humo_label(round(r.rr - r.rating, 2)), r.rules_version, r.position, r.j, r.x_n, r.x_ok,
         case when r.rules_version >= 2 then public.humo_delta(r.rr - r.rating) end
    from r
$$;
revoke execute on function public.humo_rows(uuid, uuid) from public, anon, authenticated;

-- = 0111 + categorías v2 y euros netos.
drop function public.humo_stats(smallint);
create function public.humo_stats(p_season smallint)
returns table (player_id uuid, n int, bias numeric, mae numeric, "precision" numeric, within_pct numeric,
               g_n int, g_exact_pct numeric, g_mae numeric, g_pred int, g_real int,
               a_n int, a_exact_pct numeric, a_mae numeric, a_pred int, a_real int,
               x_n int, x_ok int, eur numeric)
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
         sum(h.real_assists)::int,
         coalesce(sum(h.x_n), 0)::int, coalesce(sum(h.x_ok), 0)::int, coalesce(sum(h.delta), 0)
    from public.humo_rows() h
    join public.players p on p.id = h.player_id and p.active and not p.pending
   where h.state = 'resolved' and h.season_id = p_season
   group by h.player_id
$$;
revoke execute on function public.humo_stats(smallint) from public, anon, authenticated;

-- Mismo bloqueo del partido y mismo plazo que 0118.
drop function public.set_my_expectation(uuid, numeric, int, int, boolean);
create function public.set_my_expectation(p_match uuid, p_rating numeric, p_position text, p_extras jsonb) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_m record;
  v_x record;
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
  if p_rating is null then raise exception 'Confirma la nota.'; end if;
  if p_rating < -2 or p_rating > 10 or p_rating * 2 <> trunc(p_rating * 2) then
    raise exception 'La nota debe estar entre -2 y 10 en pasos de 0,5.';
  end if;
  if p_position is null or not public.challenge_has_pos(public.me(), p_position) then
    raise exception 'Elige una de tus posiciones registradas.';
  end if;
  if jsonb_typeof(p_extras) is distinct from 'object' then raise exception 'Elige exactamente dos categorías distintas.'; end if;
  select count(*) n, count(c.key) fit,
         bool_and(case when c.kind = 'bool' then jsonb_typeof(e.value) = 'boolean'
                       when jsonb_typeof(e.value) = 'number' then e.value::numeric between 0 and c.top
                                                                  and e.value::numeric = trunc(e.value::numeric)
                       else false end) good
    into v_x
    from jsonb_each(p_extras) e
    left join public.humo_cats() c on c.key = e.key and (c.pos is null or p_position = any (c.pos));
  if v_x.n <> 2 then raise exception 'Elige exactamente dos categorías distintas.'; end if;
  if v_x.fit <> 2 then raise exception 'Alguna categoría no está disponible para tu posición.'; end if;
  if not v_x.good then raise exception 'Confirma un valor válido en las dos categorías.'; end if;
  if p_extras ?& array['encajados', 'porteria_cero'] or p_extras @> '{"mvp":true,"nvp":true}'
     or p_extras @> '{"dandy":true,"nvp":true}' then
    raise exception 'Esas dos categorías no se pueden combinar.';
  end if;
  -- goals/assists/mvp repiten lo elegido: los leen los trofeos y las estadísticas.
  insert into public.match_expectations (match_id, player_id, rating, goals, assists, mvp, position, extras, rules_version)
  values (p_match, public.me(), p_rating, (p_extras->>'goles')::numeric, (p_extras->>'asistencias')::numeric,
          (p_extras->>'mvp')::boolean, p_position, p_extras, (public.humo_params()->>'rules_version')::smallint)
  on conflict (match_id, player_id) do update
     set rating = excluded.rating, goals = excluded.goals, assists = excluded.assists, mvp = excluded.mvp,
         position = excluded.position, extras = excluded.extras, rules_version = excluded.rules_version;
end $$;
revoke execute on function public.set_my_expectation(uuid, numeric, text, jsonb) from public, anon;
grant execute on function public.set_my_expectation(uuid, numeric, text, jsonb) to authenticated;

-- = 0118 + posiciones registradas y reglas v2. Solo lo propio (me()); sin fechas de escritura.
create or replace function public.my_expectation(p_match uuid) returns jsonb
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
    -- Posiciones registradas (grupos de card_pos), la favorita primero.
    'positions', (select coalesce(jsonb_agg(z.g order by z.o), '[]') from (
                    select public.card_pos(u.x::text) g, min(u.o) o from public.players p
                     cross join lateral unnest(p.positions) with ordinality u(x, o) where p.id = v_me group by 1) z),
    'mine', case when h.match_id is not null then
              jsonb_build_object('rating', h.exp_rating, 'goals', h.exp_goals, 'assists', h.exp_assists,
                                 'mvp', (select e.mvp from public.match_expectations e
                                          where e.match_id = h.match_id and e.player_id = h.player_id),
                                 'rules_version', h.rules_version, 'position', h.position,
                                 'extras', (select jsonb_object_agg(x->>'key', x->'exp') from jsonb_array_elements(h.extras) x)) end,
    'result', case when h.state = 'resolved' then
                jsonb_build_object('real_rating', h.real_rating, 'real_goals', h.real_goals, 'real_assists', h.real_assists,
                                   'd_rating', h.d_rating, 'd_goals', h.d_goals, 'd_assists', h.d_assists,
                                   'label', h.label, 'extras', h.extras, 'delta', h.delta,
                                   'real_mvp', exists (select 1 from public.match_award_winners(p_match, false) w
                                                        where w.award = 'mvp' and w.target_id = v_me)) end,
    'calib', v_calib);
end $$;
revoke execute on function public.my_expectation(uuid) from public, anon;
grant execute on function public.my_expectation(uuid) to authenticated;

-- = 0118 + reglas v2. Null hasta partido terminado y results_visible (votación cerrada, k >= 3).
create or replace function public.match_expectations(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.matches m where m.id = p_match and m.published and m.finished and not m.cancelled)
     or not public.results_visible(p_match) then
    return null;
  end if;
  with w as materialized (select a.target_id from public.match_award_winners(p_match, false) a where a.award = 'mvp'),
  h as materialized (
    select x.*, e.mvp exp_mvp, exists (select 1 from w where w.target_id = x.player_id) real_mvp
      from public.humo_rows(p_match) x
      join public.match_expectations e on e.match_id = x.match_id and e.player_id = x.player_id
     where x.state = 'resolved')
  select jsonb_build_object(
           'items', coalesce((select jsonb_agg(jsonb_build_object(
                                'player_id', h.player_id, 'exp_rating', h.exp_rating, 'exp_goals', h.exp_goals,
                                'exp_assists', h.exp_assists, 'real_rating', h.real_rating, 'real_goals', h.real_goals,
                                'real_assists', h.real_assists, 'd_rating', h.d_rating, 'd_goals', h.d_goals,
                                'd_assists', h.d_assists, 'label', h.label,
                                'exp_mvp', h.exp_mvp, 'real_mvp', h.real_mvp,
                                'rules_version', h.rules_version, 'position', h.position, 'extras', h.extras,
                                'delta', h.delta) order by h.d_rating nulls last, h.player_id)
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

-- = 0111 + H100, euros netos y categorías.
create or replace function public.player_humometer(p_player uuid default null) returns jsonb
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
           -- H100 sobre el sesgo mostrado: 50 = equilibrado, satura a ±4 puntos.
           'h100', (select round(least(100, greatest(0, 50 + 50 * me.bias / 4))) from me),
           -- Suma de los importes por partido (sin el suelo de 0 € de market_ledger).
           'eur', coalesce((select me.eur from me), 0),
           'extras', (select jsonb_build_object('n', me.x_n, 'ok', me.x_ok) from me),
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
                                                                    'label', h.label, 'delta', h.delta) order by h.played_on desc, h.jornada desc)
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

-- = 0103 + rama 'humo'.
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
revoke execute on function public.market_extras(int) from public, anon, authenticated;

-- = 0119; «bola» y «Nostradamus» en v2 piden las 2 categorías exactas.
create or replace function public.trophy_status_humo(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with h as materialized (
    select x.match_id, x.season_id sid, x.exp_rating, x.d_rating d, abs(x.d_rating) e,
           x.exp_goals eg, x.real_goals rg, x.exp_assists ea, x.real_assists ra,
           -- v1: goles y asistencias exactos; v2: las 2 categorías elegidas exactas.
           case when x.rules_version >= 2 then x.x_ok = 2 else x.d_goals = 0 and x.d_assists = 0 end clavo,
           row_number() over w o, lag(x.d_rating) over w pd,
           count(*) filter (where x.d_rating <= -2) over (order by x.played_on, x.jornada nulls last, x.match_id rows between 3 preceding and 1 preceding) p2,
           count(*) filter (where x.d_rating <= -1) over (order by x.played_on, x.jornada nulls last, x.match_id rows between 5 preceding and 1 preceding) p1,
           count(*) over (partition by x.season_id order by x.played_on, x.jornada nulls last, x.match_id rows unbounded preceding) sn,
           avg(-x.d_rating) over (partition by x.season_id order by x.played_on, x.jornada nulls last, x.match_id rows unbounded preceding) sh
      from public.humo_rows(null, p_player) x
     where x.state = 'resolved' and x.d_rating is not null
    window w as (order by x.played_on, x.jornada nulls last, x.match_id)
  ), fl as (
    select f.k, h.o from h cross join lateral (values
      ('e05', h.e <= 0.5), ('s2', h.d <= -2), ('s3', h.d <= -3), ('e3', h.e >= 3)) f(k, ok) where f.ok
  ), run as (
    select z.k, max(z.n) best
      from (select y.k, count(*) n from (select fl.k, fl.o - row_number() over (partition by fl.k order by fl.o) g from fl) y
             group by y.k, y.g) z
     group by z.k
  ), so as (  -- temporadas terminadas con >= 10 válidos
    select avg(h.e) mae from h join public.season_windows() sw on sw.id = h.sid
     where sw.hi <= current_date or (current_date >= sw.lo and public.season_over())
     group by h.sid having count(*) >= 10
  ), a as (
    select count(*) n, count(*) filter (where e <= 0.25) calc, count(*) filter (where e <= 0.25 and clavo) bola,
           count(*) filter (where d <= -5) prom, count(*) filter (where d >= 3) bajo,
           coalesce(bool_or(sn >= 10 and sh >= 3), false) ind,
           coalesce(bool_or(eg >= 3 and rg = 0), false) disc, coalesce(bool_or(ea >= 2 and ra = 0), false) sil,
           coalesce(bool_or(e <= 0.5 and p2 = 3), false) resu, coalesce(bool_or(d >= 3 and pd <= -3), false) pers,
           coalesce(bool_or(e <= 0.25 and p1 = 5), false) globo
      from h
  )
  select v.k, coalesce(v.ok, false) from a cross join lateral (values
    ('humo_primera', a.n >= 1), ('humo_calculadora', a.calc >= 1), ('humo_bola', a.bola >= 1), ('humo_nostradamus', a.bola >= 3),
    ('humo_realista', (select best from run where run.k = 'e05') >= 5), ('humo_promesas', a.prom >= 1),
    ('humo_vendedor', (select best from run where run.k = 's2') >= 5), ('humo_industrial', a.ind),
    ('humo_perfil_bajo', a.bajo >= 5), ('humo_pinocho', (select best from run where run.k = 's3') >= 5),
    ('humo_mercadillo', (select best from run where run.k = 'e3') >= 3), ('humo_discurso', a.disc), ('humo_silencio', a.sil),
    ('humo_resurreccion', a.resu), ('humo_personalidad', a.pers), ('humo_archivo', a.n >= 25),
    ('humo_oraculo', exists (select 1 from so where so.mae < 0.75)),
    ('humo_bocas', exists (select 1 from h cross join lateral public.match_award_winners(h.match_id, false) w
                            where h.exp_rating < 5 and w.award = 'mvp' and w.target_id = p_player)),
    ('humo_bano', exists (select 1 from h join public.match_expectations e on e.match_id = h.match_id and e.player_id = p_player and e.mvp
                            cross join lateral public.match_award_winners(h.match_id, false) w
                           where public.results_visible(h.match_id) and w.award = 'vaya_dia' and w.target_id = p_player)),
    ('humo_globo', a.globo)) v(k, ok)
$$;
revoke execute on function public.trophy_status_humo(uuid) from public, anon, authenticated;

update public.trophies set descripcion = 'Clavar tus dos categorías y la nota (error de 0,25 o menos) en un partido.' where key = 'humo_bola';
update public.trophies set descripcion = 'Clavar tus dos categorías y la nota en 3 partidos.' where key = 'humo_nostradamus';

-- = 0111; solo cambia la condición de la noticia 'plan' (v2: las 2 categorías exactas).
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
                                   when abs(h.d_rating) <= 0.25
                                    and case when h.rules_version >= 2 then h.x_ok = 2 else h.d_goals = 0 and h.d_assists = 0 end then 'plan' end t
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
