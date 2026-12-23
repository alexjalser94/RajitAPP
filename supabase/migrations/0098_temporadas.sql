-- 0098 Temporadas con fechas del admin.
-- * Tabla `seasons` (RLS sin políticas ni grants): solo se lee por RPC y solo la escribe admin_upsert_season.
--   Sin solapes (exclusion constraint sobre daterange, nativo) ni etiquetas repetidas. No se borran.
-- * Pertenencia: un partido es de la temporada con mayor starts_on <= played_on; la primera se extiende hacia
--   atrás y la última hacia delante (ventana [lo, hi)). ends_on es el fin previsto: informativo y para solapes.
--   Con UNA temporada todo es idéntico a antes.
-- * Internas (sin grant): season_windows, season_of, current_season. RPC: season_list (miembros),
--   admin_upsert_season (admin).
-- * Redefinidas (mismas firmas y grants): season_over, season_closed, report_edit_closed miran solo la
--   temporada actual; trophy_status (= 0088) cambia solo `closed`.
-- * NO restringe todavía los acumulados (rankings, wrapped, mercado, forma, cartas, récords...): migración aparte
--   antes del primer partido jugado de la siguiente temporada.

create table public.seasons (
  id smallint generated always as identity primary key,
  label text not null unique check (label ~ '^\d{4}/\d{2}$'),
  starts_on date not null,
  ends_on date not null,
  check (ends_on > starts_on),
  constraint seasons_no_overlap exclude using gist (daterange(starts_on, ends_on, '[]') with &&)
);
alter table public.seasons enable row level security;
revoke all on public.seasons from public, anon, authenticated;

-- Siembra: 2026/27 desde el primer partido, fin previsto el 30 de junio siguiente.
insert into public.seasons (label, starts_on, ends_on)
select y || '/' || lpad(((y + 1) % 100)::text, 2, '0'), s, make_date(y + 1, 6, 30)
  from (select s, extract(year from s)::int - (extract(month from s) < 7)::int y
          from (select coalesce((select min(played_on) from public.matches), date '2026-08-01') s) a) b;

create function public.season_windows()
returns table (id smallint, label text, starts_on date, ends_on date, lo date, hi date)
language sql stable security definer set search_path = '' as $$
  select s.id, s.label, s.starts_on, s.ends_on,
         case when row_number() over w = 1 then '-infinity'::date else s.starts_on end,
         coalesce(lead(s.starts_on) over w, 'infinity'::date)
    from public.seasons s
  window w as (order by s.starts_on)
$$;
revoke execute on function public.season_windows() from public, anon, authenticated;

create function public.season_of(p date)
returns table (id smallint, label text, starts_on date, ends_on date, lo date, hi date)
language sql stable security definer set search_path = '' as $$
  select w.id, w.label, w.starts_on, w.ends_on, w.lo, w.hi
    from public.season_windows() w where p >= w.lo and p < w.hi
$$;
revoke execute on function public.season_of(date) from public, anon, authenticated;

create function public.current_season()
returns table (id smallint, label text, starts_on date, ends_on date, lo date, hi date)
language sql stable security definer set search_path = '' as $$
  select * from public.season_of(current_date)
$$;
revoke execute on function public.current_season() from public, anon, authenticated;

create function public.season_list()
returns table (id smallint, label text, starts_on date, ends_on date, is_current boolean, matches int)
language sql stable security definer set search_path = '' as $$
  select w.id, w.label, w.starts_on, w.ends_on, current_date >= w.lo and current_date < w.hi,
         (select count(*)::int from public.matches m
           where not m.cancelled and m.played_on >= w.lo and m.played_on < w.hi)
    from public.season_windows() w
   where public.is_member()
   order by w.starts_on desc
$$;
revoke execute on function public.season_list() from public, anon, authenticated;
grant execute on function public.season_list() to authenticated;

create function public.admin_upsert_season(p_id smallint, p_label text, p_starts date, p_ends date)
returns smallint language plpgsql security definer set search_path = '' as $$
declare v_id smallint; v_old date; v_cert_hi date;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  -- Temporadas certificadas (museum_certifications, 0100; plpgsql resuelve la tabla al ejecutar): no se editan ni
  -- se mueve ningún inicio que cambie de temporada sus partidos. Se calcula ANTES del cambio. Lock: certify_season
  -- bloquea su fila de seasons; aquí se bloquea la tabla (lecturas sí) para que nadie certifique a la vez.
  lock table public.seasons in exclusive mode;  -- choca con el FOR UPDATE (row share) de certify_season
  if p_id is not null then
    if exists (select 1 from public.museum_certifications c where c.season_id = p_id) then
      raise exception 'Esa temporada ya está certificada y no se puede editar.';
    end if;
    select s.starts_on into v_old from public.seasons s where s.id = p_id;
  end if;
  select max(w.hi) into v_cert_hi
    from public.season_windows() w join public.museum_certifications c on c.season_id = w.id;
  if v_cert_hi is not null and p_starts is distinct from v_old
     and least(p_starts, coalesce(v_old, p_starts)) <= v_cert_hi then
    raise exception 'Ese inicio cambiaría partidos de una temporada certificada.';
  end if;
  if p_label is null or p_label !~ '^\d{4}/\d{2}$' then
    raise exception 'La etiqueta debe tener el formato 2026/27.';
  end if;
  if p_starts is null or p_ends is null or p_ends <= p_starts then
    raise exception 'La fecha de fin debe ser posterior al inicio.';
  end if;
  begin
    if p_id is null then
      insert into public.seasons (label, starts_on, ends_on) values (p_label, p_starts, p_ends)
      returning public.seasons.id into v_id;
    else
      update public.seasons s set label = p_label, starts_on = p_starts, ends_on = p_ends
       where s.id = p_id returning s.id into v_id;
      if v_id is null then raise exception 'Esa temporada no existe.'; end if;
    end if;
  exception
    when exclusion_violation then raise exception 'Las fechas se solapan con otra temporada.';
    when unique_violation then raise exception 'Ya existe una temporada con esa etiqueta.';
  end;
  return v_id;
end $$;
revoke execute on function public.admin_upsert_season(smallint, text, date, date) from public, anon, authenticated;
grant execute on function public.admin_upsert_season(smallint, text, date, date) to authenticated;

-- = 0088, solo con los partidos de la temporada actual.
create or replace function public.season_over()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.matches m, public.current_season() cs
                  where not m.cancelled and m.played_on >= cs.lo and m.played_on < cs.hi)
     and not exists (select 1 from public.matches m, public.current_season() cs
                      where not m.cancelled and m.played_on >= cs.lo and m.played_on < cs.hi
                        and (not m.finished or m.played_on > current_date
                         or coalesce(m.voting_closes_at > now(), false)))
$$;
revoke execute on function public.season_over() from public, anon, authenticated;

create or replace function public.season_closed(p_year int) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.matches m, public.current_season() cs
                  where not m.cancelled and m.played_on >= cs.lo and m.played_on < cs.hi
                    and extract(year from m.played_on) = p_year)
     and public.season_over()
$$;
revoke execute on function public.season_closed(int) from public, anon, authenticated;
grant execute on function public.season_closed(int) to authenticated;

-- = 0076: temporada anterior cerrada siempre; la actual 14 días tras su último partido terminado; futura abierta.
create or replace function public.report_edit_closed(p_match uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select case
             when m.played_on < cs.lo then true
             when m.played_on >= cs.hi then false
             else public.season_over()
                  and current_date >= (select max(x.played_on) from public.matches x
                                        where x.finished and x.played_on >= cs.lo and x.played_on < cs.hi) + 14
           end
      from public.matches m, public.current_season() cs where m.id = p_match), false)
$$;
revoke execute on function public.report_edit_closed(uuid) from public, anon, authenticated;

-- trophy_status: = 0088 salvo `closed` (último año con partidos de la temporada ACTUAL).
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
             and p_year = (select max(extract(year from m.played_on))::int from public.matches m, public.current_season() cs
                           where not m.cancelled and m.played_on >= cs.lo and m.played_on < cs.hi) closed,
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
