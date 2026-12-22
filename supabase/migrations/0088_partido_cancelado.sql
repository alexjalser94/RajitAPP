-- 0088 (decidido por el dueño): partido cancelado. Hoy se despublicaba; ahora `matches.cancelled`.
-- * Invariante: cancelado => no terminado (CHECK) y sin recibos (trigger en ballots y set_match_cancelled).
--   Así stat_rows, results_visible (>= k recibos), matches_with_summary y match_wrapped (parten de finished /
--   recibos) lo ignoran sin redefinirlos; los agregados por asistencia sí se redefinen (ver abajo).
-- * Redefinidas (misma firma y grants): market_moves (sin -3 € ni movimientos en cancelados), season_over y
--   season_closed (un cancelado no bloquea el cierre de temporada) y close_match_if_complete.
-- * Agregados por asistencia (cancelado con alineación, sin recibos): season_rankings, season_rankings_live,
--   season_wrapped (PJ, informes, asistencias, años) y submit_month_vote excluyen `cancelled`.
-- * RPC set_match_cancelled(p_match, p_cancelled): solo admin, bloquea el partido; con recibos o terminado, error.
alter table public.matches add column cancelled boolean not null default false;
alter table public.matches add constraint matches_cancelled_not_finished check (not (cancelled and finished));

create function public.ballots_block_cancelled() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.matches m where m.id = new.match_id and m.cancelled) then
    raise exception 'El partido está cancelado.';
  end if;
  return new;
end $$;
revoke execute on function public.ballots_block_cancelled() from public, anon, authenticated;
create trigger ballots_block_cancelled before insert on public.ballots
  for each row execute function public.ballots_block_cancelled();

-- Convocatoria de un cancelado congelada: un único guard cubre confirm_attendance, admin_add_signup,
-- apply_whatsapp_roster, review_signup (y signup_match/set_my_attendance) sin redefinirlas (mismas firmas y grants).
create function public.signups_block_cancelled() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.matches m where m.id = new.match_id and m.cancelled) then
    raise exception 'El partido está cancelado: no admite cambios en la convocatoria.';
  end if;
  return new;
end $$;
revoke execute on function public.signups_block_cancelled() from public, anon, authenticated;
create trigger signups_block_cancelled before insert or update on public.match_signups
  for each row execute function public.signups_block_cancelled();

create function public.set_match_cancelled(p_match uuid, p_cancelled boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_match public.matches%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Solo el administrador puede cancelar partidos.';
  end if;
  select * into v_match from public.matches where id = p_match for update;
  if not found then
    raise exception 'Partido no encontrado.';
  end if;
  if p_cancelled is null then
    raise exception 'Indica si el partido se cancela o se reactiva.';
  end if;
  if p_cancelled and (v_match.finished or exists (select 1 from public.ballots b where b.match_id = p_match)) then
    raise exception 'No se puede cancelar un partido terminado o con votos emitidos.';
  end if;
  update public.matches set cancelled = p_cancelled where id = p_match;
end $$;
revoke execute on function public.set_match_cancelled(uuid, boolean) from public, anon, authenticated;
grant execute on function public.set_match_cancelled(uuid, boolean) to authenticated;

-- Un UPDATE directo (política matches_admin) no se salta la regla: sin recibos ni terminado, aunque no pase por la RPC.
create function public.matches_block_cancel_with_ballots() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.cancelled and not old.cancelled
     and (new.finished or exists (select 1 from public.ballots b where b.match_id = new.id)) then
    raise exception 'No se puede cancelar un partido terminado o con votos emitidos.';
  end if;
  return new;
end $$;
revoke execute on function public.matches_block_cancel_with_ballots() from public, anon, authenticated;
create trigger matches_block_cancel_with_ballots before update of cancelled on public.matches
  for each row execute function public.matches_block_cancel_with_ballots();

create or replace function public.season_over()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.matches where not cancelled)
     and not exists (select 1 from public.matches m
                      where not m.cancelled
                        and (not m.finished or m.played_on > current_date
                         or coalesce(m.voting_closes_at > now(), false)))
$$;
revoke execute on function public.season_over() from public, anon, authenticated;

create or replace function public.season_closed(p_year int) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.matches where not cancelled and extract(year from played_on) = p_year)
     and public.season_over()
$$;
revoke execute on function public.season_closed(int) from public, anon, authenticated;
grant execute on function public.season_closed(int) to authenticated;

create or replace function public.close_match_if_complete(p_match uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.matches m set finished = true
   where m.id = p_match and m.published and not m.finished and not m.cancelled
     and exists (select 1 from public.attendance a where a.match_id = p_match)
     and not exists (select 1 from public.attendance a
                      where a.match_id = p_match
                        and not exists (select 1 from public.ballots b
                                         where b.match_id = p_match and b.voter_id = a.player_id));
end $$;
revoke execute on function public.close_match_if_complete(uuid) from public, anon, authenticated;

create or replace function public.market_moves(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, avg_score numeric)
language sql stable security definer set search_path = '' as $$
  select a.player_id, m.id, m.jornada::int, m.played_on,
    (case
       when s.avg_score is null then 0
       when s.avg_score < 1 then -5 when s.avg_score < 3 then -3 when s.avg_score < 5 then -1
       when s.avg_score <= 6 then 0 when s.avg_score < 7 then 1 when s.avg_score < 8 then 2
       when s.avg_score < 9 then 3 when s.avg_score < 10 then 5 else 10 end
     + case when coalesce(s.mvp, false) then 4 else 0 end
     - case when coalesce(s.vaya_dia, false) then 4 else 0 end
     + case when coalesce(s.dandy, false) then 2 else 0 end
     + case when a.goalkeeper and m.goals_against = 0 then 2
            when m.goals_against > 3 then case when a.goalkeeper then -2 else -1 end
            else 0 end
     + 15 * coalesce(r.bicycle_goals, 0)
     + case when a.goalkeeper then 3 * g.n
            when g.n >= 3 then 6 + 1.5 * (g.n - 3)
            when g.n = 2 then 3.5
            when g.n = 1 then case when r.pen_scored >= 1 then 1 else 1.5 end
            else 0 end
     + 0.2 * coalesce(r.assists, 0)
     + 5 * coalesce(r.pen_saved, 0)
     - case when r.red_card and r.red_reason = 'hablar' then 10
            when r.red_card then 7
            when r.yellow_cards >= 2 then 5
            when r.yellow_cards = 1 then case when r.yellow_talk = 1 then 2 else 1 end
            else 0 end)::numeric(10,2),
    s.avg_score
  from public.matches m
  join public.attendance a on a.match_id = m.id and a.role = 'played'
  left join public.stat_rows() s on s.match_id = m.id and s.target_id = a.player_id
                                and public.results_visible(m.id)
  left join public.match_reports r on r.match_id = m.id and r.player_id = a.player_id
  cross join lateral (select coalesce(r.goals - r.bicycle_goals, 0) as n) g
  where m.published and m.finished and not m.cancelled
    and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  select p.id, m.id, m.jornada::int, m.played_on, (-3)::numeric(10,2), null::numeric
  from public.matches m
  join public.players p on p.active and (p.pending or (p.profile_completed and p.user_id is not null))
                       and p.created_at::date <= m.played_on
  where m.published and m.finished and not m.cancelled
    and (p_year is null or extract(year from m.played_on) = p_year)
    and exists (select 1 from public.attendance x where x.match_id = m.id and x.role = 'played')
    and not exists (select 1 from public.attendance x where x.match_id = m.id and x.player_id = p.id)
    and m.coach_player_id is distinct from p.id
    and not exists (select 1 from public.match_signups ms
                     where ms.match_id = m.id and ms.player_id = p.id and ms.signup_role = 'spectator' and ms.status <> 'absent')
$$;
revoke execute on function public.market_moves(int) from public, anon, authenticated;

-- Huecos: inscripción, asistencia y alineación rechazan partidos cancelados (misma firma y grants).
create or replace function public.signup_match(p_match uuid, p_signup_role text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_signup_role is null or p_signup_role not in ('player', 'coach', 'spectator') then
    raise exception 'Elige Jugador, DT o Espectador.';
  end if;
  perform 1 from public.matches
   where id = p_match and played_on >= current_date and not finished and not cancelled for update;
  if not found then
    raise exception 'El partido no admite inscripciones (cancelado, terminado o pasado).';
  end if;
  if exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'ya estás en la alineación';
  end if;
  insert into public.match_signups (match_id, player_id, signup_role)
  values (p_match, v_me, p_signup_role)
  on conflict do nothing;
end $$;
revoke execute on function public.signup_match(uuid, text) from public, anon, authenticated;
grant execute on function public.signup_match(uuid, text) to authenticated;

create or replace function public.set_my_attendance(p_match uuid, p_going boolean, p_reason text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_role text;
  v_status text;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform 1 from public.matches
   where id = p_match and played_on >= current_date and not finished and not cancelled for update;
  if not found then raise exception 'El partido no admite asistencia (cancelado, terminado o pasado).'; end if;
  if p_going is null then raise exception 'respuesta no válida'; end if;
  if p_reason is not null and (p_going or p_reason not in ('viaje', 'lesion', 'familia', 'trabajo', 'otro')) then
    raise exception 'motivo de ausencia no válido';
  end if;
  if exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'ya estás en la alineación';
  end if;
  select signup_role, status into v_role, v_status from public.match_signups
   where match_id = p_match and player_id = v_me for update;
  if v_status = 'attended' then raise exception 'ya estás en la alineación'; end if;
  if p_going and v_role = 'coach' then raise exception 'El DT lo confirma el admin.'; end if;
  insert into public.match_signups as s (match_id, player_id, signup_role, status, absence_reason)
  values (p_match, v_me, 'player', case when p_going then 'approved' else 'absent' end, p_reason)
  on conflict (match_id, player_id) do update
    set status = excluded.status, absence_reason = excluded.absence_reason,
        signup_role = case when p_going and s.signup_role = 'spectator' then 'player' else s.signup_role end;
end $$;
revoke execute on function public.set_my_attendance(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.set_my_attendance(uuid, boolean, text) to authenticated;

create or replace function public.set_match_lineup(p_match uuid, p_slots jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_match public.matches;
  v_n int;
begin
  if not public.is_admin() then
    raise exception 'Solo el admin puede editar la alineación.';
  end if;
  -- Bloqueo del partido primero (patrón 0056).
  select * into v_match from public.matches where id = p_match for update;
  if not found or not v_match.published then
    raise exception 'Partido no encontrado o sin publicar.';
  end if;
  if v_match.cancelled then
    raise exception 'El partido está cancelado.';
  end if;
  if p_slots is null or jsonb_typeof(p_slots) <> 'array' then
    raise exception 'Alineación no válida.';
  end if;
  v_n := jsonb_array_length(p_slots);
  if v_n > 7 then
    raise exception 'La alineación admite como máximo 7 titulares.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where jsonb_typeof(e) <> 'object' or jsonb_typeof(e->'player_id') <> 'string'
                 or jsonb_typeof(e->'x') <> 'number' or jsonb_typeof(e->'y') <> 'number') then
    raise exception 'Alineación no válida.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where (e->>'x')::numeric not between 0 and 100 or (e->>'y')::numeric not between 0 and 100) then
    raise exception 'Posición fuera del campo.';
  end if;
  if (select count(distinct e->>'player_id') from jsonb_array_elements(p_slots) e) <> v_n then
    raise exception 'Jugador repetido en la alineación.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where not exists (select 1 from public.attendance a
                                 where a.match_id = p_match and a.role = 'played'
                                   and a.player_id::text = e->>'player_id')
                and not exists (select 1 from public.match_signups s
                                 where s.match_id = p_match and s.signup_role = 'player'
                                   and s.status in ('approved', 'attended')
                                   and s.player_id::text = e->>'player_id')) then
    raise exception 'Solo pueden ser titulares los jugadores de la alineación.';
  end if;

  delete from public.match_lineup_positions where match_id = p_match;
  insert into public.match_lineup_positions (match_id, player_id, x, y)
  select p_match, (e->>'player_id')::uuid, round((e->>'x')::numeric)::smallint, round((e->>'y')::numeric)::smallint
    from jsonb_array_elements(p_slots) e;

  -- attendance_frozen (0025) permite cambiar starter aun con votos.
  update public.attendance a
     set starter = exists (select 1 from jsonb_array_elements(p_slots) e where e->>'player_id' = a.player_id::text)
   where a.match_id = p_match and a.role = 'played';
end $$;
revoke execute on function public.set_match_lineup(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.set_match_lineup(uuid, jsonb) to authenticated;

-- Informes: trofeos sin partidos cancelados (= 0076, solo `not m.cancelled`) y set_match_report (= 0070) rechaza cancelados.
create or replace function public.trophy_status(p_player uuid, p_year int)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with sr as (
    select * from public.stat_rows() where extract(year from played_on) = p_year
  ), s as (
    select * from sr where target_id = p_player
  ), streak as (
    select min(avg_score) over (order by played_on, match_id rows between 2 preceding and current row) mn,
           count(*) over (order by played_on, match_id rows between 2 preceding and current row) c
      from s
  ), ym as (
    select * from public.matches m where m.published and not m.cancelled and extract(year from m.played_on) = p_year
  ), pl as (
    select a.player_id, count(*) n from public.attendance a join ym on ym.id = a.match_id
     where a.role = 'played' group by a.player_id
  ), agg as (
    select target_id, count(*) rated, avg(avg_score) a, count(*) filter (where mvp) mvps
      from sr group by target_id
  ), spec as (
    select ms.player_id, count(*) n from public.match_signups ms join ym on ym.id = ms.match_id
     where ms.signup_role = 'spectator' and ms.status = 'attended' group by ms.player_id
  ), league as (
    select ym.id, row_number() over (order by ym.played_on, ym.id) rn
      from ym where ym.jornada is not null and ym.finished
  ), pl_all as (
    select a.player_id, count(*) n from public.attendance a join public.matches m on m.id = a.match_id and m.published and not m.cancelled
     where a.role = 'played' group by a.player_id
  ), agg_all as (
    select target_id, count(*) rated, avg(avg_score) a, count(*) filter (where mvp) mvps
      from public.stat_rows() group by target_id
  ), spec_all as (
    select ms.player_id, count(*) n from public.match_signups ms join public.matches m on m.id = ms.match_id and m.published and not m.cancelled
     where ms.signup_role = 'spectator' and ms.status = 'attended' group by ms.player_id
  ), lp as (
    -- gaps-and-islands: partidos de liga jugados consecutivos comparten grp.
    select l.rn - row_number() over (order by l.rn) grp
      from league l join public.attendance a on a.match_id = l.id and a.player_id = p_player and a.role = 'played'
  ), rt as (
    -- Solo valoraciones de filas visibles de stat_rows (k >= umbral); se devuelven agregadas.
    select count(*) filter (where r.score < 0) neg,
           count(*) filter (where r.score = 10) tens,
           coalesce(sum((select count(*) from unnest(r.badges) k where k = 'mecha_corta')), 0) mecha
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
  ), career as (
    -- Contadores históricos solo a partir de filas visibles de stat_rows (partido cerrado y umbral k).
    select count(distinct s_all.match_id) filter (where s_all.avg_score < 5) low_matches,
           coalesce(sum(cardinality(array_positions(r.badges, 'coladero'))), 0)::bigint coladero,
           coalesce(sum(cardinality(array_positions(r.badges, 'escopeta'))), 0)::bigint escopeta,
           coalesce(sum(cardinality(array_positions(r.badges, 'desaparecido'))), 0)::bigint desaparecido,
           coalesce(sum(cardinality(array_positions(r.badges, 'salvador'))), 0)::bigint salvador,
           coalesce(sum(cardinality(array_positions(r.badges, 'manos_hierro'))), 0)::bigint manos_hierro,
           coalesce(sum(cardinality(array_positions(r.badges, 'mago'))), 0)::bigint mago,
           coalesce(sum(cardinality(array_positions(r.badges, 'fundido'))), 0)::bigint fundido,
           coalesce(sum(cardinality(array_positions(r.badges, 'mecha_corta'))), 0)::bigint mecha_corta,
           coalesce(sum(cardinality(array_positions(r.badges, 'mantequilla'))), 0)::bigint mantequilla
      from public.stat_rows() s_all
      left join public.ratings r on r.match_id = s_all.match_id and r.target_id = s_all.target_id and r.kind = 'player'
     where s_all.target_id = p_player
  ), rep as (    select coalesce(sum(r.goals), 0) goals, coalesce(sum(r.assists), 0) assists,
           count(*) filter (where r.red_card) reds,
           count(*) filter (where r.red_reason = 'hablar') hablar,
           count(*) filter (where r.red_reason = 'patada') patada,
           coalesce(sum(r.pen_committed), 0) pc, coalesce(sum(r.pen_missed), 0) pm,
           coalesce(sum(r.pen_scored), 0) ps, coalesce(sum(r.pen_won), 0) pw,
           coalesce(sum(r.fk_goals), 0) fk, coalesce(sum(r.bicycle_goals), 0) bi,
           coalesce(sum(r.own_goals), 0) og,
           coalesce(sum(r.goals) filter (where a.goalkeeper), 0) gkg,
           coalesce(sum(r.goals_conceded) filter (where a.goalkeeper), 0) conc,
           -- Juan Palomo: goles sin asistencia recibida en ese partido (penaltis cuentan; propia no).
           coalesce(sum(greatest(r.goals - coalesce((select sum(x.counted) from public.match_assists x
                                                      where x.match_id = r.match_id and x.scorer_id = p_player), 0), 0)), 0) solo
      from public.match_reports r join ym on ym.id = r.match_id
      left join public.attendance a using (match_id, player_id) -- left: informes sin fila de alineación siguen contando como en 0023
     where r.player_id = p_player
  ), mx as (
    -- Asistencias que he dado por goleador: en el año y en toda la historia (partidos publicados).
    select coalesce(max(ny), 0) year_max, coalesce(max(nt), 0) all_max from (
      select sum(ma.counted) filter (where extract(year from m.played_on) = p_year) ny, sum(ma.counted) nt
        from public.match_assists ma join public.matches m on m.id = ma.match_id and m.published and not m.cancelled
       where ma.assister_id = p_player group by ma.scorer_id) q
  ), ab as (
    -- Ausencias propias en partidos terminados del año (motivo solo del propio jugador).
    -- 'sinm' (El Sinvergüenza) cuenta todas las faltas, sea cual sea el motivo o sin motivo;
    -- las de lesión y viaje suman también a 'les' y 'via'.
    select count(*) filter (where ms.absence_reason = 'lesion') les,
           count(*) filter (where ms.absence_reason = 'viaje') via,
           count(*) sinm
      from public.match_signups ms join public.matches m on m.id = ms.match_id
     where m.finished and extract(year from m.played_on) = p_year
       and ms.player_id = p_player and ms.status = 'absent'
  ), st as (
    select (select count(*) from s) rated,
           coalesce((select n from pl where player_id = p_player), 0) played,
           (select avg(avg_score) from s) avg,
           (select count(*) from s where mvp) mvps,
           (select count(*) from s where vaya_dia) vds,
           exists (select 1 from streak where c = 3 and mn >= 7) racha,
           exists (select 1 from public.stat_rows() r where r.target_id = p_player and r.avg_score < 0) rajado,
           exists (select 1 from lp group by grp having count(*) >= 5) constante,
           (select count(*) from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
             where a.role = 'played' and a.goalkeeper and ym.finished and ym.goals_against = 0) porterias0,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where a.role = 'played' and a.goalkeeper and ym.finished and ym.goals_against >= 6) nirafa,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where a.role = 'played' and ym.finished and ym.goals_against - ym.goals_for >= 6) capucha,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player) dt,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for > ym.goals_against) dt_w,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for < ym.goals_against) dt_l,
           public.season_closed(p_year)
             and p_year = (select max(extract(year from m.played_on))::int from public.matches m where not m.cancelled) closed,
           exists (select 1 from agg_all where target_id = p_player and rated >= 5
                     and a = (select max(a) from agg_all where rated >= 5)) goat,
           exists (select 1 from agg_all g where g.target_id = p_player and g.mvps > 0
                     and g.mvps = (select max(mvps) from agg_all)
                     and g.a = (select max(a) from agg_all where mvps = g.mvps)) elegido,
           exists (select 1 from pl_all where player_id = p_player and n = (select max(n) from pl_all)) omni,
           exists (select 1 from pl_all where player_id = p_player and n = (select min(n) from pl_all)
                     and (select min(n) from pl_all) < (select max(n) from pl_all)) quien,
           exists (select 1 from spec_all where player_id = p_player and n = (select max(n) from spec_all)) la12,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where ym.finished and a.starter and ym.coach_player_id is not null
                    group by ym.coach_player_id having count(*) >= 2) bronco,
           -- Histórico (sin año): solo se sabe si ha dado 3 dieces a una misma persona.
           exists (select 1 from private.ten_counts tc where tc.voter_id = p_player and tc.n = 3) chupa
  )
  select t.k, coalesce(t.ok, false) from st, rt, rep, ab, mx, career, lateral (values
    ('debutante', st.rated >= 1), ('fijo_5', st.played >= 5), ('fijo_10', st.played >= 10),
    ('fijo_20', st.played >= 20), ('notable', coalesce(st.avg, 0) >= 8), ('mvp_1', st.mvps >= 1),
    ('mvp_3', st.mvps >= 3), ('racha_7', st.racha), ('vaya_dia_1', st.vds >= 1), ('rajado', st.rajado),
    ('constante', st.constante), ('bocas', rep.hablar >= 1), ('rompepiernas', rep.patada >= 1),
    ('rey_tangana', rt.mecha >= 10),
    ('saco_boxeo', exists (select 1 from private.rajador_counts rc where rc.voter_id = p_player and rc.negative_count = 10)),
    ('diana', exists (select 1 from private.rajador_counts rc where rc.voter_id = p_player and rc.low_count = 10)),
    ('mis_amigos', st.dt >= 5), ('pep_guardiola', st.dt_w >= 3), ('juanma_miranda', st.dt_l >= 3),
    ('pitichi', rep.goals >= 15), ('pablo_alfaro', rep.reds >= 2), ('jirafa', st.porterias0 >= 3),
    ('nirafa', st.nirafa), ('metela_tu', rep.assists >= 10), ('vaya_dia_3', st.vds >= 3),
    ('goat', st.goat and st.closed), ('el_elegido', st.elegido and st.closed),
    ('omnipresente', st.omni and st.closed), ('tu_quien_eres', st.quien and st.closed),
    ('la_12', st.la12 and st.closed),
    ('torpe', rep.pc >= 1), ('metepatas', rep.pc >= 3), ('sergio_ramos', rep.pm >= 1),
    ('deja_intentarlo', rep.pm >= 3), ('nueve_mm', rep.ps >= 1), ('triple_20', rep.ps >= 3),
    ('pillo', rep.pw >= 1), ('salmonete', rep.pw >= 3), ('francotirador', rep.fk >= 1),
    ('juninho', rep.fk >= 3), ('puskas', rep.bi >= 1), ('rogerio_ceni', rep.gkg >= 1),
    ('puchimbol', rt.neg >= 5), ('amigos_bronco', st.bronco), ('t_rex', rep.conc >= 15),
    ('estatua', rep.conc >= 30), ('el_pupas', ab.les >= 5), ('willy_fog', ab.via >= 5),
    ('sinverguenza', ab.sinm >= 10),
    ('mejor_amigo', mx.year_max >= 5), ('hermanos_otra_madre', mx.all_max >= 10),
    ('juan_palomo', rep.solo >= 5), ('impecable', rt.tens >= 1), ('chupapollas', st.chupa),
    ('mala_epoca', career.low_matches >= 3),
    ('queso_suizo', career.coladero >= 30), ('punteria_feria', career.escopeta >= 30),
    ('sturridge', career.desaparecido >= 30), ('dali', career.salvador >= 30),
    ('terminator', career.manos_hierro >= 30), ('oliver_y_benji', career.mago >= 30),
    ('tieso', career.fundido >= 30), ('cerilla', career.mecha_corta >= 30),
    ('flan', career.mantequilla >= 30),
    ('mal_dia', rep.og >= 1), ('enemigo_casa', rep.og >= 3), ('capucha_al_bus', st.capucha)
  ) t(k, ok)
$$;
revoke execute on function public.trophy_status(uuid, int) from public, anon, authenticated;

create or replace function public.set_match_report(p_match uuid, p_goals int, p_yellow int, p_red boolean,
                                        p_player uuid default null, p_own_goals int default 0,
                                        p_assists int default 0, p_red_reason text default null,
                                        p_pen_committed int default 0, p_pen_missed int default 0,
                                        p_pen_scored int default 0, p_pen_won int default 0,
                                        p_fk_goals int default 0, p_bicycle_goals int default 0,
                                        p_conceded int default 0, p_assists_to jsonb default null,
                                        p_normal_goals int default null, p_bicycle_revision int default null,
                                        p_pen_saved int default null, p_yellow_talk int default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_target uuid;
  v_role public.attendance_role;
  v_gk boolean;
  v_for int;
  v_against int;
  v_assists int;
  v_report public.match_reports;
  v_goals int;
  v_approved int;
  v_pending int;
  v_revision int;
  v_pc int := coalesce(p_pen_committed, 0);
  v_pm int := coalesce(p_pen_missed, 0);
  v_ps int := coalesce(p_pen_scored, 0);
  v_pw int := coalesce(p_pen_won, 0);
  v_fk int := coalesce(p_fk_goals, 0);
  v_bi int := coalesce(p_bicycle_goals, 0);
  v_conc int := coalesce(p_conceded, 0);
  v_sv int;
  v_yt int;
  v_cancelled boolean;
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  v_target := coalesce(p_player, v_me);
  if v_target <> v_me and not public.is_admin() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  -- Bloquea el partido: dos informes simultáneos no pueden saltarse los topes.
  select goals_for, goals_against, cancelled into v_for, v_against, v_cancelled from public.matches
   where id = p_match and published
     and (finished or (voting_opens_at is not null and now() >= voting_opens_at)) for update;
  if not found then raise exception 'partido no disponible'; end if;
  if v_cancelled then
    raise exception 'El partido está cancelado: no admite informes.';
  end if;
  if not public.is_admin() and public.report_edit_closed(p_match) then
    raise exception 'La temporada ha terminado: ya no se pueden editar los informes. Pide a un administrador que lo corrija.';
  end if;
  -- Retos (0090): pasado el plazo de los duelos con informe, ningún no admin cambia informes de ese partido.
  if not public.is_admin() and exists (
       select 1 from public.challenges c join public.matches m on m.id = c.match_id
        where c.match_id = p_match and c.status = 'accepted'
          and c.modality in ('killers', 'camareros', 'millonarios', 'protagonistas', 'lenadores')
          and now() >= m.voting_closes_at + public.challenge_report_grace()) then
    raise exception 'El plazo de los retos de este partido ha terminado: los informes ya no se pueden cambiar. Pide a un administrador que lo corrija.';
  end if;
  select a.role, a.goalkeeper into v_role, v_gk from public.attendance a
   where a.match_id = p_match and a.player_id = v_target;
  if not found then raise exception 'no estás en la alineación'; end if;

  select * into v_report from public.match_reports r
   where r.match_id = p_match and r.player_id = v_target;
  v_revision := coalesce(v_report.bicycle_revision, 0);
  v_sv := coalesce(p_pen_saved, v_report.pen_saved, 0);
  if v_sv not between 0 and 10 then raise exception 'Indica una cantidad válida de penaltis parados.'; end if;
  if v_sv > 0 and (v_role <> 'played' or not v_gk) then
    raise exception 'solo el portero que jugó anota penaltis parados';
  end if;
  if p_normal_goals is not null then
    if p_bicycle_revision is distinct from v_revision then
      raise exception 'La solicitud de chilena ha cambiado. Recarga el partido.';
    end if;
    if p_normal_goals not between 0 and 30 or v_ps not between 0 and 10
       or v_fk not between 0 and 10 or v_bi not between 0 and 10 then
      raise exception 'Indica una cantidad válida para cada tipo de gol.';
    end if;
    v_goals := p_normal_goals + v_ps + v_fk + v_bi;
  else
    v_goals := coalesce(p_goals, 0);
    if v_goals < v_ps + v_fk + v_bi then
      raise exception 'Los goles de penalti, falta y chilena superan tus goles.';
    end if;
    if v_revision > 0 and v_bi <> v_report.bicycle_goals + v_report.bicycle_pending then
      raise exception 'La solicitud de chilena ha cambiado. Recarga el partido.';
    end if;
  end if;
  v_approved := least(coalesce(v_report.bicycle_goals, 0), v_bi);
  v_pending := v_bi - v_approved;
  if v_bi <> coalesce(v_report.bicycle_goals + v_report.bicycle_pending, 0) then
    v_revision := v_revision + 1;
  end if;

  if p_assists_to is not null then
    if jsonb_typeof(p_assists_to) <> 'array' then
      raise exception 'formato de asistencias inválido';
    end if;
    if jsonb_array_length(p_assists_to) > 7 then
      raise exception 'Máximo 7 goleadores en las asistencias.';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e
                where jsonb_typeof(e) <> 'object'
                   or jsonb_typeof(e->'scorer') is distinct from 'string'
                   or jsonb_typeof(e->'n') is distinct from 'number'
                   or (e->>'scorer') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                   or (e->>'n')::numeric not between 1 and 30
                   or mod((e->>'n')::numeric, 1) <> 0) then
      raise exception 'formato de asistencias inválido';
    end if;
    if (select count(*) <> count(distinct (e->>'scorer')::uuid) from jsonb_array_elements(p_assists_to) e) then
      raise exception 'goleador repetido en las asistencias';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e where (e->>'scorer')::uuid = v_target) then
      raise exception 'no puedes asistirte a ti mismo';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e
                where not exists (select 1 from public.attendance a where a.match_id = p_match
                                    and a.player_id = (e->>'scorer')::uuid and a.role = 'played')) then
      raise exception 'el goleador no jugó el partido';
    end if;
    select coalesce(sum((e->>'n')::int), 0) into v_assists from jsonb_array_elements(p_assists_to) e;
  else
    -- Lo declarado: suma de enlaces (informes anteriores a 0029 sin enlaces: assists guardado).
    select coalesce((select sum(ma.n) from public.match_assists ma
                      where ma.match_id = p_match and ma.assister_id = v_target),
                    (select r.assists from public.match_reports r
                      where r.match_id = p_match and r.player_id = v_target), 0) into v_assists;
    if coalesce(p_assists, 0) <> v_assists then
      raise exception 'Indica a quién diste cada asistencia';
    end if;
  end if;

  if v_role <> 'played' and (v_goals > 0 or coalesce(p_own_goals, 0) > 0) then
    raise exception 'solo quien jugó anota goles';
  end if;
  if v_role <> 'played' and v_assists > 0 then
    raise exception 'solo quien jugó anota asistencias';
  end if;
  if v_role <> 'played' and (v_pc + v_pm + v_ps + v_pw + v_fk + v_bi + v_conc) > 0 then
    raise exception 'solo quien jugó anota penaltis, faltas, chilenas o encajados';
  end if;
  if v_conc > 0 and not v_gk then
    raise exception 'solo el portero anota goles encajados';
  end if;
  v_yt := least(coalesce(p_yellow_talk, v_report.yellow_talk, 0), coalesce(p_yellow, 0));
  if p_yellow_talk is not null and p_yellow_talk not between 0 and coalesce(p_yellow, 0) then
    raise exception 'Las amarillas por hablar no pueden superar tus amarillas.';
  end if;
  if coalesce(p_red, false) and p_red_reason is not null and p_red_reason not in ('hablar', 'patada', 'otra') then
    raise exception 'motivo de roja no válido';
  end if;
  insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card, own_goals, assists, red_reason,
                                    pen_committed, pen_missed, pen_scored, pen_won, fk_goals, bicycle_goals, bicycle_pending,
                                    bicycle_revision, goals_conceded, pen_saved, yellow_talk)
  values (p_match, v_target, v_goals, coalesce(p_yellow, 0), coalesce(p_red, false),
          coalesce(p_own_goals, 0), coalesce(v_report.assists, 0),
          case when coalesce(p_red, false) then p_red_reason end,
          v_pc, v_pm, v_ps, v_pw, v_fk, v_approved, v_pending, v_revision, v_conc, v_sv, v_yt)
  on conflict (match_id, player_id) do update
    set goals = excluded.goals, yellow_cards = excluded.yellow_cards, red_card = excluded.red_card,
        own_goals = excluded.own_goals, red_reason = excluded.red_reason,
        pen_committed = excluded.pen_committed, pen_missed = excluded.pen_missed,
        pen_scored = excluded.pen_scored, pen_won = excluded.pen_won, fk_goals = excluded.fk_goals,
        bicycle_goals = excluded.bicycle_goals, bicycle_pending = excluded.bicycle_pending,
        bicycle_revision = excluded.bicycle_revision, goals_conceded = excluded.goals_conceded,
        pen_saved = excluded.pen_saved, yellow_talk = excluded.yellow_talk;
  if p_assists_to is not null then
    delete from public.match_assists where match_id = p_match and assister_id = v_target;
    insert into public.match_assists (match_id, assister_id, scorer_id, n)
    select p_match, v_target, (e->>'scorer')::uuid, (e->>'n')::int from jsonb_array_elements(p_assists_to) e;
  end if;
  if (select sum(goals) from public.match_reports where match_id = p_match) > v_for then
    raise exception '%', case when v_for = 0 and v_against = 0
      then 'El marcador del partido aún es 0-0: guarda el informe sin goles y edítalo cuando se publique el resultado.'
      else format('Los goles de los jugadores superan el marcador (%s).', v_for) end;
  end if;
  if (select sum(own_goals) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles en propia superan los goles en contra (%).', v_against;
  end if;
  -- Recalcula lo que cuenta en todo el partido (cualquier informe puede habilitar o dejar
  -- pendientes asistencias de otros). Los informes sin enlaces conservan su assists (pre-0029).
  update public.match_assists ma set counted = e.counted
    from public.effective_assists(p_match) e
   where ma.match_id = p_match and ma.assister_id = e.assister_id and ma.scorer_id = e.scorer_id
     and ma.counted is distinct from e.counted;
  update public.match_reports r
     set assists = coalesce((select sum(ma.counted) from public.match_assists ma
                              where ma.match_id = r.match_id and ma.assister_id = r.player_id), 0)
   where r.match_id = p_match
     and (exists (select 1 from public.match_assists ma where ma.match_id = r.match_id and ma.assister_id = r.player_id)
          or (r.player_id = v_target and p_assists_to is not null));
  -- Tope global sobre lo EFECTIVO: las pendientes no bloquean a terceros.
  if (select sum(assists) from public.match_reports where match_id = p_match) > v_for then
    raise exception 'Las asistencias superan los goles del marcador (%).', v_for;
  end if;
  -- Tope, no igualdad: puede haber goles encajados sin portero informado.
  if (select sum(goals_conceded) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles encajados superan los goles en contra (%).', v_against;
  end if;
  perform public.close_match_if_complete(p_match);
end $$;
revoke execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int) from public, anon, authenticated;
grant execute on function public.set_match_report(uuid, int, int, boolean, uuid, int, int, text, int, int, int, int, int, int, int, jsonb, int, int, int, int) to authenticated;

-- Agregados por asistencia (0078): un cancelado con alineación no suma PJ, informes, asistencias ni años de la temporada.
-- season_rankings no tenía revoke/grant en 0078 (se conservan los existentes).
create or replace function public.season_rankings(p_year int)
returns table (player_id uuid, display_name text, avatar_path text, played bigint, rated bigint,
               avg_score numeric, mvp bigint, dandy bigint, vaya_dia bigint, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.stat_rows()
  ), pl as (
    select a.player_id, count(*) n
      from public.attendance a join public.matches m on m.id = a.match_id
     where a.role = 'played' and m.published and not m.cancelled
     group by a.player_id
  )
  select p.id, p.display_name, p.avatar_path, coalesce(pl.n, 0),
         count(s.match_id), round(avg(s.avg_score), 2),
         count(*) filter (where s.mvp), count(*) filter (where s.dandy), count(*) filter (where s.vaya_dia),
         coalesce(sum(s.pos_badges), 0)::bigint, coalesce(sum(s.neg_badges), 0)::bigint
    from public.players p
    left join pl on pl.player_id = p.id
    left join s on s.target_id = p.id
   where public.is_member() and (pl.n is not null or s.match_id is not null)
   group by p.id, p.display_name, p.avatar_path, pl.n
   order by 6 desc nulls last, 2
$$;
create or replace function public.season_rankings_live(p_year int)
returns table (player_id uuid, display_name text, avatar_path text, played bigint, rated bigint,
               avg_score numeric, mvp bigint, dandy bigint, vaya_dia bigint, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.live_stat_rows()
  ), pl as (
    select a.player_id, count(*) n
      from public.attendance a join public.matches m on m.id = a.match_id
     where a.role = 'played' and m.published and not m.cancelled
     group by a.player_id
  )
  select p.id, p.display_name, p.avatar_path, coalesce(pl.n, 0),
         count(s.match_id), round(avg(s.avg_score), 2),
         count(*) filter (where s.mvp), count(*) filter (where s.dandy), count(*) filter (where s.vaya_dia),
         coalesce(sum(s.pos_badges), 0)::bigint, coalesce(sum(s.neg_badges), 0)::bigint
    from public.players p
    left join pl on pl.player_id = p.id
    left join s on s.target_id = p.id
   where public.is_member() and (pl.n is not null or s.match_id is not null)
   group by p.id, p.display_name, p.avatar_path, pl.n
   order by 6 desc nulls last, 2
$$;
revoke execute on function public.season_rankings_live(int) from public, anon, authenticated;
grant execute on function public.season_rankings_live(int) to authenticated;

create or replace function public.season_wrapped(p_year int, p_player uuid default public.me()) returns jsonb
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.stat_rows() where target_id = p_player
  ), rk as (
    select r.player_id, rank() over (order by r.avg_score desc) pos
      from public.season_rankings(p_year) r where r.avg_score is not null
  ), bd as (
    select b.key, b.label, b.emoji, count(*) n
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
      cross join lateral unnest(r.badges) k
      join public.badges b on b.key = k
     group by b.key, b.label, b.emoji
     order by n desc, b.key
     limit 3
  ), mine as (
    select coalesce(p_player = public.me(), false) ok
  ), ym as (
    -- Partidos publicados y terminados de la temporada, en orden.
    select m.*, row_number() over (order by m.played_on, m.id) rn
      from public.matches m
     where m.published and m.finished
  ), rep as (
    select coalesce(sum(r.goals), 0) goals, coalesce(sum(r.own_goals), 0) own_goals,
           coalesce(sum(r.yellow_cards), 0) yellows, count(*) filter (where r.red_card) reds,
           count(*) filter (where r.red_reason = 'hablar') red_hablar,
           count(*) filter (where r.red_reason = 'patada') red_patada,
           count(*) filter (where r.red_card and (r.red_reason is null or r.red_reason = 'otra')) red_otra,
           coalesce(sum(r.pen_committed), 0) pen_committed, coalesce(sum(r.pen_missed), 0) pen_missed,
           coalesce(sum(r.pen_scored), 0) pen_scored, coalesce(sum(r.pen_won), 0) pen_won,
           coalesce(sum(r.fk_goals), 0) fk_goals, coalesce(sum(r.bicycle_goals), 0) bicycle_goals,
           coalesce(sum(r.goals_conceded) filter (where a.goalkeeper), 0) conceded,
           count(*) filter (where a.goalkeeper) gk_matches
      from public.match_reports r
      join public.matches m on m.id = r.match_id and m.published and not m.cancelled
      left join public.attendance a using (match_id, player_id)
     where r.player_id = p_player
  ), ast as (
    select coalesce(sum(ma.counted) filter (where ma.assister_id = p_player), 0) given,
           coalesce(sum(ma.counted) filter (where ma.scorer_id = p_player), 0) received
      from public.match_assists ma
      join public.matches m on m.id = ma.match_id and m.published and not m.cancelled
     where p_player in (ma.assister_id, ma.scorer_id)
  ), att as (
    -- gaps-and-islands sobre el orden de partidos terminados.
    select ym.rn - row_number() over (order by ym.rn) grp
      from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player and a.role = 'played'
  ), win as (
    select ym.rn - row_number() over (order by ym.rn) grp from ym where ym.goals_for > ym.goals_against
  ), riv as (
    select opponent, count(*) pj, sum(goals_for) gf, sum(goals_against) gc,
           sum(goals_for - goals_against) dif
      from ym group by opponent
  ), agg as (
    -- Mismo criterio que trophy_status (GOAT / El elegido).
    select target_id, count(*) rated, avg(avg_score) a, count(*) filter (where mvp) mvps
      from public.stat_rows() group by target_id
  ), goat as (
    select g.target_id from agg g where g.rated >= 5 and g.a = (select max(a) from agg where rated >= 5)
  ), elegido as (
    select g.target_id from agg g where g.mvps > 0 and g.mvps = (select max(mvps) from agg)
       and g.a = (select max(a) from agg where mvps = g.mvps)
  )
  select case when public.is_member() then jsonb_build_object(
    'year', p_year,
    'season', (select case when min(extract(year from played_on)) = max(extract(year from played_on))
                           then min(extract(year from played_on))::int::text
                           else min(extract(year from played_on))::int || '/' || lpad((max(extract(year from played_on))::int % 100)::text, 2, '0') end
                  from public.matches where published and not cancelled),
    'display_name', (select display_name from public.players where id = p_player),
    'played', (select count(*) from public.attendance a join public.matches m on m.id = a.match_id
                where a.player_id = p_player and a.role = 'played' and m.published and not m.cancelled
                 ),
    'rated', (select count(*) from s),
    'avg_score', (select round(avg(avg_score), 2) from s),
    'best', (select jsonb_build_object('played_on', played_on, 'opponent', opponent, 'score', avg_score)
               from s order by avg_score desc, played_on limit 1),
    'worst', (select jsonb_build_object('played_on', played_on, 'opponent', opponent, 'score', avg_score)
                from s order by avg_score, played_on limit 1),
    'badges', (select coalesce(jsonb_agg(jsonb_build_object('key', key, 'label', label, 'emoji', emoji, 'n', n)), '[]') from bd),
    'awards', (select jsonb_build_object('mvp', count(*) filter (where mvp), 'dandy', count(*) filter (where dandy),
                                         'vaya_dia', count(*) filter (where vaya_dia)) from s),
    'rank', (select pos from rk where player_id = p_player),
    'ranked', (select count(*) from rk)
  ) || jsonb_build_object(
    'team_record', (select jsonb_build_object('pj', count(*),
                      'g', count(*) filter (where goals_for > goals_against),
                      'e', count(*) filter (where goals_for = goals_against),
                      'p', count(*) filter (where goals_for < goals_against),
                      'gf', coalesce(sum(goals_for), 0), 'gc', coalesce(sum(goals_against), 0)) from ym),
    'toughest_rival', (select case when count(*) > 0 then jsonb_build_object(
                         'worst', (select jsonb_build_object('opponent', opponent, 'pj', pj, 'gf', gf, 'gc', gc)
                                     from riv order by dif, gc desc, opponent limit 1),
                         'best', (select jsonb_build_object('opponent', opponent, 'pj', pj, 'gf', gf, 'gc', gc)
                                    from riv order by dif desc, gf desc, opponent limit 1)) end from riv),
    'season_awards', jsonb_build_object(
       'goat', (select jsonb_build_object('names', jsonb_agg(p.display_name order by p.display_name),
                                          'me', bool_or(p.id = p_player))
                  from goat g join public.players p on p.id = g.target_id having count(*) > 0),
       'elegido', (select jsonb_build_object('names', jsonb_agg(p.display_name order by p.display_name),
                                             'me', bool_or(p.id = p_player))
                     from elegido g join public.players p on p.id = g.target_id having count(*) > 0)),
    'best_streak', jsonb_build_object(
       'attendance', case when (select ok from mine) then
                       (select coalesce(max(n), 0) from (select count(*) n from att group by grp) q) end,
       'wins', (select coalesce(max(n), 0) from (select count(*) n from win group by grp) q)),
    'reports', case when (select ok from mine) then (select to_jsonb(rep) || jsonb_build_object(
                  'assists_given', ast.given, 'assists_received', ast.received) from rep, ast) end,
    'coach', case when (select ok from mine) then (select jsonb_build_object('pj', count(*),
                  'g', count(*) filter (where goals_for > goals_against),
                  'e', count(*) filter (where goals_for = goals_against),
                  'p', count(*) filter (where goals_for < goals_against))
                from ym where coach_player_id = p_player) end,
    'spectator', case when (select ok from mine) then (select count(*) from public.match_signups ms
                  join ym on ym.id = ms.match_id
                 where ms.player_id = p_player and ms.signup_role = 'spectator' and ms.status = 'attended') end,
    -- Solo el número, y solo de partidos con umbral cumplido (filas de stat_rows).
    'comments', case when (select ok from mine) then
                  (select count(*) from s join public.ratings r on r.match_id = s.match_id
                     and r.target_id = p_player and r.kind = 'player'
                   where nullif(btrim(r.comment), '') is not null) end,
    -- Trofeos desbloqueados desde el primer partido de la temporada (player_trophies, sin recalcular ni descripción).
    'trophies', case when (select ok from mine) then
                  (select coalesce(jsonb_agg(jsonb_build_object('key', t.key, 'label', t.label, 'emoji', t.emoji)
                                             order by t.sort, t.key), '[]')
                     from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
                    where pt.player_id = p_player
                      and pt.unlocked_at >= (select min(played_on) from public.matches where published and not cancelled)) end
  ) end
$$;
revoke execute on function public.season_wrapped(int, uuid) from public, anon, authenticated;
grant execute on function public.season_wrapped(int, uuid) to authenticated;

-- submit_month_vote (0067): la asistencia a un cancelado no da derecho a votar el mes. Mismo cuerpo, solo `not m.cancelled`.
create or replace function public.submit_month_vote(p_month date, p_target uuid, p_category text default 'mejor') returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_closes timestamptz;
begin
  if v_me is null or not public.is_member() then
    raise exception 'no eres miembro con perfil completo' using errcode = '42501';
  end if;
  if p_category is null or p_category not in ('mejor', 'trozo') then raise exception 'categoria invalida'; end if;
  select closes_at into v_closes from public.month_polls where month = p_month;
  if not found then raise exception 'no hay votacion para ese mes'; end if;
  if now() >= v_closes then raise exception 'votacion cerrada'; end if;
  if not exists (select 1 from public.attendance a join public.matches m on m.id = a.match_id
                  where a.player_id = v_me and m.published and not m.cancelled
                    and m.played_on >= p_month and m.played_on < (p_month + interval '1 month')::date) then
    raise exception 'no asististe a ningun partido del mes';
  end if;
  if p_target is null or p_target = v_me then raise exception 'no puedes votarte'; end if;
  if not exists (select 1 from public.month_candidates(p_month, p_category) c where c.player_id = p_target) then
    raise exception 'candidato no valido';
  end if;

  -- Recibo PRIMERO: la PK serializa votos concurrentes del mismo jugador y categoría.
  begin
    insert into public.month_ballots (month, voter_id, category) values (p_month, v_me, p_category);
  exception when unique_violation then
    raise exception 'ya votaste' using errcode = '23505';
  end;
  insert into public.month_votes (month, target_id, category) values (p_month, p_target, p_category);
end $$;
