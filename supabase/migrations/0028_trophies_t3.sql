-- RajitAPP 0028: 19 trofeos nuevos (penaltis, faltas, chilenas, portero, ausencias, titulares).
-- Las notas solo se cuentan vía rt (filas de stat_rows con k >= anon_threshold), como en 0023.
-- Las ausencias salen de match_signups (sin relación con votos ni recibos).

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable) values
  ('torpe',           'Torpe',                 '🤦', '', 31, false, true),
  ('metepatas',       'Metepatas',             '🦶', '', 32, false, true),
  ('sergio_ramos',    'Sergio Ramos',          '🚀', '', 33, false, true),
  ('deja_intentarlo', 'Deja de intentarlo',    '😩', '', 34, false, true),
  ('triple_20',       'Triple 20',             '🎯', '', 35, false, true),
  ('nueve_mm',        '9mm',                   '🔫', '', 36, false, true),
  ('pillo',           'Pillo',                 '🦊', '', 37, false, true),
  ('salmonete',       'Salmonete',             '🐟', '', 38, false, true),
  ('francotirador',   'Francotirador',         '🔭', '', 39, false, true),
  ('juninho',         'Juninho Pernambucano',  '🌀', '', 40, false, true),
  ('puskas',          'Puskas',                '🤸', '', 41, false, true),
  ('rogerio_ceni',    'Rogério Ceni',          '🧤', '', 42, false, true),
  ('puchimbol',       'Puchimbol',             '🥴', '', 43, false, false),
  ('amigos_bronco',   'Amigos de Bronco',      '🐴', '', 44, false, true),
  ('estatua',         'Estatua',               '🗿', '', 45, false, true),
  ('t_rex',           'T-Rex',                 '🦖', '', 46, false, true),
  ('el_pupas',        'El pupas',              '🤕', '', 47, false, true),
  ('sinverguenza',    'El Sinvergüenza',       '😏', '', 48, false, true),
  ('willy_fog',       'Willy Fog',             '🎈', '', 49, false, true);

-- Copia de 0023 con los nuevos agregados (rep, ab, bronco) y reglas. Sigue INTERNA (sin grant).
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
    select * from public.matches m where m.published and extract(year from m.played_on) = p_year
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
  ), lp as (
    -- gaps-and-islands: partidos de liga jugados consecutivos comparten grp.
    select l.rn - row_number() over (order by l.rn) grp
      from league l join public.attendance a on a.match_id = l.id and a.player_id = p_player and a.role = 'played'
  ), rt as (
    -- Solo valoraciones de filas visibles de stat_rows (k >= umbral); se devuelven agregadas.
    select count(*) filter (where r.score < 0) neg,
           count(*) filter (where r.score between 0 and 3) low,
           coalesce(sum((select count(*) from unnest(r.badges) k where k = 'mecha_corta')), 0) mecha
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
  ), rep as (
    select coalesce(sum(r.goals), 0) goals, coalesce(sum(r.assists), 0) assists,
           count(*) filter (where r.red_card) reds,
           count(*) filter (where r.red_reason = 'hablar') hablar,
           count(*) filter (where r.red_reason = 'patada') patada,
           coalesce(sum(r.pen_committed), 0) pc, coalesce(sum(r.pen_missed), 0) pm,
           coalesce(sum(r.pen_scored), 0) ps, coalesce(sum(r.pen_won), 0) pw,
           coalesce(sum(r.fk_goals), 0) fk, coalesce(sum(r.bicycle_goals), 0) bi,
           coalesce(sum(r.goals) filter (where a.goalkeeper), 0) gkg,
           coalesce(sum(r.goals_conceded) filter (where a.goalkeeper), 0) conc
      from public.match_reports r join ym on ym.id = r.match_id
      left join public.attendance a using (match_id, player_id) -- left: informes sin fila de alineación siguen contando como en 0023
     where r.player_id = p_player
  ), ab as (
    -- Ausencias propias en partidos terminados del año (motivo solo del propio jugador).
    select count(*) filter (where ms.absence_reason = 'lesion') les,
           count(*) filter (where ms.absence_reason = 'viaje') via,
           count(*) filter (where ms.absence_reason is null or ms.absence_reason = 'otro') sinm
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
             where a.role = 'played' and ym.finished and ym.goals_against = 0) porterias0,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where a.role = 'played' and ym.finished and ym.goals_against >= 6) nirafa,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player) dt,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for > ym.goals_against) dt_w,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for < ym.goals_against) dt_l,
           public.season_closed(p_year) closed,
           exists (select 1 from agg where target_id = p_player and rated >= 5
                     and a = (select max(a) from agg where rated >= 5)) goat,
           exists (select 1 from agg g where g.target_id = p_player and g.mvps > 0
                     and g.mvps = (select max(mvps) from agg)
                     and g.a = (select max(a) from agg where mvps = g.mvps)) elegido,
           exists (select 1 from pl where player_id = p_player and n = (select max(n) from pl)) omni,
           exists (select 1 from pl where player_id = p_player and n = (select min(n) from pl)
                     and (select min(n) from pl) < (select max(n) from pl)) quien,
           exists (select 1 from spec where player_id = p_player and n = (select max(n) from spec)) la12,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where ym.finished and a.starter and ym.coach_player_id is not null
                    group by ym.coach_player_id having count(*) >= 2) bronco
  )
  select t.k, coalesce(t.ok, false) from st, rt, rep, ab, lateral (values
    ('debutante', st.rated >= 1), ('fijo_5', st.played >= 5), ('fijo_10', st.played >= 10),
    ('fijo_20', st.played >= 20), ('notable', coalesce(st.avg, 0) >= 8), ('mvp_1', st.mvps >= 1),
    ('mvp_3', st.mvps >= 3), ('racha_7', st.racha), ('vaya_dia_1', st.vds >= 1), ('rajado', st.rajado),
    ('constante', st.constante), ('bocas', rep.hablar >= 1), ('rompepiernas', rep.patada >= 1),
    ('rey_tangana', rt.mecha >= 10), ('saco_boxeo', rt.neg >= 10), ('diana', rt.low >= 10),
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
    ('sinverguenza', ab.sinm >= 10)
  ) t(k, ok)
$$;

revoke execute on function public.trophy_status(uuid, int) from public, anon, authenticated;
