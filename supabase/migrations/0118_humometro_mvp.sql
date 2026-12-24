-- 0118 (v1.0.18): el pronóstico del Humómetro incluye «¿Seré MVP?».
-- * match_expectations.mvp: true/false declarado; null = no declarado (filas anteriores, sin retroactividad).
-- * set_my_expectation: + p_mvp (default null: el cliente anterior sigue funcionando; omitirlo no borra lo declarado).
-- * my_expectation / match_expectations (= 0111) + la declaración y si fue MVP, solo de match_award_winners(p, false)
--   (exige results_visible) y solo resuelto. Nunca award_votes/ratings/ballots.
-- * Sin cambios en humo_rows, precisión, etiquetas, estadísticas, contrato ni prensa.

alter table public.match_expectations add column mvp boolean;

drop function public.set_my_expectation(uuid, numeric, int, int);
create function public.set_my_expectation(p_match uuid, p_rating numeric, p_goals int, p_assists int, p_mvp boolean default null) returns void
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
  insert into public.match_expectations as e (match_id, player_id, rating, goals, assists, mvp, rules_version)
  values (p_match, public.me(), p_rating, p_goals, p_assists, p_mvp, (public.humo_params()->>'rules_version')::smallint)
  on conflict (match_id, player_id) do update
     set rating = excluded.rating, goals = excluded.goals, assists = excluded.assists,
         mvp = coalesce(excluded.mvp, e.mvp), rules_version = excluded.rules_version;
end $$;
revoke execute on function public.set_my_expectation(uuid, numeric, int, int, boolean) from public, anon;
grant execute on function public.set_my_expectation(uuid, numeric, int, int, boolean) to authenticated;

-- Solo lo propio (me()); sin fechas de escritura.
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
    'mine', case when h.match_id is not null then
              jsonb_build_object('rating', h.exp_rating, 'goals', h.exp_goals, 'assists', h.exp_assists,
                                 'mvp', (select e.mvp from public.match_expectations e
                                          where e.match_id = h.match_id and e.player_id = h.player_id)) end,
    'result', case when h.state = 'resolved' then
                jsonb_build_object('real_rating', h.real_rating, 'real_goals', h.real_goals, 'real_assists', h.real_assists,
                                   'd_rating', h.d_rating, 'd_goals', h.d_goals, 'd_assists', h.d_assists,
                                   'label', h.label,
                                   'real_mvp', exists (select 1 from public.match_award_winners(p_match, false) w
                                                        where w.award = 'mvp' and w.target_id = v_me)) end,
    'calib', v_calib);
end $$;
revoke execute on function public.my_expectation(uuid) from public, anon;
grant execute on function public.my_expectation(uuid) to authenticated;

-- Pronósticos del partido: null hasta partido terminado y results_visible (votación cerrada, k >= 3).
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
                                'exp_mvp', h.exp_mvp, 'real_mvp', h.real_mvp) order by h.d_rating nulls last, h.player_id)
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
