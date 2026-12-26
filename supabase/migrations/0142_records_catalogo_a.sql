-- 0142 (v1.0.42): catálogo de récords A (spec 06 v2, F7): deporte, asistencia, portero, disciplina, DT y equipo.
-- * record_defs() y record_rows_calc() = 0141 + las claves nuevas. Portero solo por attendance.goalkeeper; goles
--   encajados solo con un único portero. Sin informe = sin dato. absence_reason y match_signups.reason NO se leen:
--   una ausencia es «no jugó» un partido con alineación, sin motivo.
-- * Rachas de rol (jugando, titular, suplente, ausente), de DT y de equipo: sin tolerancia; se cortan con la temporada.
-- * trophy_status_a8 (= 0122) toma la polaridad de record_defs(). month_awards (= 0138) activa «recordman»;
--   phase_c_freeze (= 0139) refresca antes la copia de récords.
-- * Ninguna tabla de votos ni nº de votos; media colectiva solo con 5 notas visibles.
-- * Al migrar no nacen noticias ni sobres (bloques inicial y final, como 0141).
set local statement_timeout = 0; -- db push: el recálculo no debe cortarse

-- Foto con el catálogo anterior: al final solo se silencia la diferencia.
do $$
declare
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and not p.pending and p.user_id is not null
                  order by p.created_at limit 1);
begin
  create temp table f142_old (k text primary key, v numeric) on commit drop;
  create temp table f142_trophies (player_id uuid, key text) on commit drop;
  if v_uid is null then return; end if;
  perform pg_advisory_xact_lock(hashtext('press_generate'));
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  update public.records_cache set j = public.records_book(), at = now() where id = 1;
  insert into pg_temp.f142_old
  select e->>'key', (e->>'value')::numeric from public.records_cache c cross join jsonb_array_elements(c.j) e where c.id = 1;
  insert into pg_temp.f142_trophies
  select p.id, v.key from public.players p cross join lateral public.trophy_status_a8(p.id) v
   where p.active and not p.pending and v.ok
     and v.key in ('hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros');
  perform set_config('request.jwt.claims', '{}', true);
end $$;

create or replace function public.records_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":3,"note_hi":8,"note_lo":5,"note_min_ratings":5,"team_note_min_players":5,"dt_pct_min":5}'::jsonb
$$;
revoke execute on function public.records_params() from public, anon, authenticated;

create or replace function public.record_defs()
returns table (key text, dir int, neg boolean, section text, grain text, minor boolean)
language sql immutable set search_path = '' as $$
  values
    ('goles_partido', 1, false, 'partido', 'P', false),
    ('asistencias_partido', 1, false, 'partido', 'P', false),
    ('ga_partido', 1, false, 'partido', 'P', false),
    ('nota_max', 1, false, 'partido', 'P', false),
    ('nota_min', -1, true, 'partido', 'P', false),
    ('chapas_pos', 1, false, 'partido', 'P', false),
    ('chapas_neg', 1, true, 'partido', 'P', false),
    ('goles_total', 1, false, 'acumulado', 'H', false),
    ('asistencias_total', 1, false, 'acumulado', 'H', false),
    ('partidos_total', 1, false, 'acumulado', 'H', false),
    ('mvp_total', 1, false, 'acumulado', 'H', false),
    ('dandy_total', 1, false, 'acumulado', 'H', false),
    ('nvp_total', 1, true, 'acumulado', 'H', false),
    ('racha_goles', 1, false, 'racha', 'R', false),
    ('racha_asistencias', 1, false, 'racha', 'R', false),
    ('racha_nota_alta', 1, false, 'racha', 'R', false),
    ('racha_nota_baja', 1, true, 'racha', 'R', false),
    ('racha_mvp', 1, false, 'racha', 'R', false),
    ('racha_nvp', 1, true, 'racha', 'R', false),
    ('racha_victorias', 1, false, 'racha', 'R', false),
    ('victoria_max', 1, false, 'equipo', 'P', false),
    ('derrota_max', 1, true, 'equipo', 'P', false),
    ('goles_favor', 1, false, 'equipo', 'P', false),
    ('goles_contra', 1, true, 'equipo', 'P', false),
    ('mercado_max', 1, false, 'mercado', 'P', false),
    ('mercado_min', -1, true, 'mercado', 'P', false),
    ('mercado_subida', 1, false, 'mercado', 'P', false),
    ('mercado_caida', -1, true, 'mercado', 'P', false),
    ('mercado_subida_sport', 1, false, 'mercado', 'P', false),
    ('mercado_caida_sport', -1, true, 'mercado', 'P', false),
    ('retos_ganados', 1, false, 'retos', 'H', false),
    ('retos_balance', 1, false, 'retos', 'H', false),
    ('forma_max', 1, false, 'forma', 'P', false),
    ('ga_total', 1, false, 'acumulado', 'H', false),
    ('chapas_neg_total', 1, true, 'acumulado', 'H', false),
    ('propias_total', 1, true, 'acumulado', 'H', false),
    ('penaltis_fallados_total', 1, true, 'acumulado', 'H', false),
    ('racha_dandy', 1, false, 'racha', 'R', false),
    ('racha_derrotas', 1, true, 'racha', 'R', false),
    ('racha_sin_gol', 1, true, 'racha', 'R', false),
    ('racha_sin_asistencia', 1, true, 'racha', 'R', false),
    ('racha_con_negativa', 1, true, 'racha', 'R', false),
    ('racha_sin_positiva', 1, true, 'racha', 'R', false),
    ('racha_jugando', 1, false, 'asistencia', 'R', false),
    ('racha_titular', 1, false, 'asistencia', 'R', false),
    ('racha_suplente', 1, true, 'asistencia', 'R', false),
    ('racha_ausente', 1, true, 'asistencia', 'R', false),
    ('ausencias_temporada', 1, true, 'asistencia', 'R', false),
    ('regreso_ausencias', 1, false, 'asistencia', 'P', false),
    ('espectador_total', 1, false, 'asistencia', 'H', false),
    ('porterias_cero_total', 1, false, 'portero', 'H', false),
    ('racha_porteria_cero', 1, false, 'portero', 'R', false),
    ('encajados_partido', 1, true, 'portero', 'P', false),
    ('encajados_temporada', 1, true, 'portero', 'R', false),
    ('penaltis_parados_total', 1, false, 'portero', 'H', false),
    ('goles_portero_total', 1, false, 'portero', 'H', false),
    ('asistencias_portero_total', 1, false, 'portero', 'H', false),
    ('amarillas_total', 1, true, 'disciplina', 'H', false),
    ('rojas_total', 1, true, 'disciplina', 'H', false),
    ('rojas_hablar_total', 1, true, 'disciplina', 'H', false),
    ('rojas_patada_total', 1, true, 'disciplina', 'H', false),
    ('penaltis_cometidos_total', 1, true, 'disciplina', 'H', false),
    ('penaltis_provocados_total', 1, false, 'disciplina', 'H', false),
    ('racha_sin_tarjeta', 1, false, 'disciplina', 'R', false),
    ('dt_victorias', 1, false, 'dt', 'H', false),
    ('dt_derrotas', 1, true, 'dt', 'H', false),
    ('dt_racha_victorias', 1, false, 'dt', 'R', false),
    ('dt_racha_derrotas', 1, true, 'dt', 'R', false),
    ('dt_mejor_diferencia', 1, false, 'dt', 'P', false),
    ('dt_peor_diferencia', 1, true, 'dt', 'P', false),
    ('dt_pct_victorias', 1, false, 'dt', 'H', false),
    ('dt_dif_favor_total', 1, false, 'dt', 'H', false),
    ('dt_dif_contra_total', 1, true, 'dt', 'H', false),
    ('dt_porterias_cero', 1, false, 'dt', 'H', false),
    ('goles_total_partido', 1, false, 'equipo', 'P', false),
    ('equipo_racha_victorias', 1, false, 'equipo', 'R', false),
    ('equipo_racha_derrotas', 1, true, 'equipo', 'R', false),
    ('equipo_racha_invicto', 1, false, 'equipo', 'R', false),
    ('equipo_racha_sin_encajar', 1, false, 'equipo', 'R', false),
    ('media_max', 1, false, 'equipo', 'P', false),
    ('media_min', -1, true, 'equipo', 'P', false),
    ('chapas_pos_equipo', 1, false, 'equipo', 'P', false),
    ('chapas_neg_equipo', 1, true, 'equipo', 'P', false),
    ('jugadores_max', 1, false, 'equipo', 'P', false),
    ('jugadores_min', -1, true, 'equipo', 'P', false)
$$;
revoke all on function public.record_defs() from public, anon, authenticated;

create or replace function public.record_rows_calc()
returns table (key text, player_id uuid, match_id uuid, mo int, season_id smallint, value numeric)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.records_params() p),
  ms as materialized (
    select m.id match_id, m.goals_for gf, m.goals_against ga, w.id sid, m.played_on, m.coach_player_id cp,
           coalesce(w.id, 0)::bigint sseg,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id)::int mo
      from public.matches m
      left join public.season_windows() w on m.played_on >= w.lo and m.played_on < w.hi
     where m.published and m.finished and not m.cancelled
  ), led as materialized (select * from public.market_ledger(null)
  ), mvs as materialized (select * from public.market_moves_sport(null)
  ), gx as materialized (select * from public.goal_extras()
  ), fs as materialized (select * from public.form_series()  -- trae las columnas de perf_rows
  ), cr as materialized (select * from public.challenge_player_rows()
  ), att as materialized (
    select a.match_id, a.player_id, a.starter, a.goalkeeper from public.attendance a where a.role = 'played'
  ), mt as materialized (
    -- Partidos con alineación: sin ella no hay ausencias (dato desconocido).
    select att.match_id, bool_or(att.starter) lineup, count(*) np, count(*) filter (where att.goalkeeper) nk
      from att group by att.match_id
  ), pl as materialized (
    select att.player_id, att.starter, att.goalkeeper, mt.nk, ms.*, r.goals, r.assists, r.yellow_cards yc,
           r.red_card red, r.red_reason, r.pen_committed, r.pen_won, r.pen_missed, r.pen_saved, r.own_goals
      from att
      join ms on ms.match_id = att.match_id
      join mt on mt.match_id = att.match_id
      left join public.match_reports r on r.match_id = att.match_id and r.player_id = att.player_id
  ), sg as (
    -- Tramo sin cortes: dos ausencias seguidas o un cambio de temporada abren otro.
    select x.*, count(*) filter (where x.cut) over (partition by x.player_id order by x.mo) seg
      from (select pl.*, pl.mo - lag(pl.mo) over w > 2 or pl.sid is distinct from lag(pl.sid) over w cut
              from pl window w as (partition by pl.player_id order by pl.mo)) x
  ), el as materialized (
    -- Partidos elegibles de cada jugador (desde el alta o su primer partido); g = jugados hasta él en la temporada.
    select z.*, count(*) filter (where z.played) over (partition by z.player_id, z.sseg order by z.mo) g
      from (select p.id player_id, ms.match_id, ms.mo, ms.sseg, pl.match_id is not null played, pl.starter, mt.lineup
              from public.players p
              cross join ms
              join mt on mt.match_id = ms.match_id
              left join pl on pl.match_id = ms.match_id and pl.player_id = p.id
             where p.active and not p.pending
               and ms.played_on >= least((p.created_at at time zone 'Europe/Madrid')::date,
                                         (select min(q.played_on) from pl q where q.player_id = p.id))) z
  ), dt as materialized (
    select ms.cp player_id, ms.* from ms where ms.cp is not null
  ), fl as (
    select u.k, sg.player_id, sg.match_id, sg.mo, sg.seg, u.flag
      from sg cross join prm
      left join fs on fs.match_id = sg.match_id and fs.player_id = sg.player_id
      cross join lateral (values
        ('racha_goles', sg.goals > 0), ('racha_asistencias', sg.assists > 0), ('racha_victorias', sg.gf > sg.ga),
        ('racha_nota_alta', fs.score >= (prm.p->>'note_hi')::numeric),
        ('racha_nota_baja', fs.score < (prm.p->>'note_lo')::numeric),
        ('racha_mvp', fs.mvp), ('racha_nvp', fs.vaya), ('racha_dandy', fs.dandy),
        ('racha_derrotas', sg.gf < sg.ga), ('racha_sin_gol', sg.goals = 0), ('racha_sin_asistencia', sg.assists = 0),
        ('racha_con_negativa', fs.neg > 0), ('racha_sin_positiva', fs.pos = 0),
        ('racha_sin_tarjeta', sg.yc = 0 and not sg.red),
        ('racha_porteria_cero', case when sg.goalkeeper then sg.ga = 0 end)) u(k, flag)
     where u.flag is not null  -- sin dato: ni suma ni rompe
    union all
    select u.k, el.player_id, el.match_id, el.mo, el.sseg, u.flag
      from el cross join lateral (values
        ('racha_jugando', el.played), ('racha_ausente', not el.played),
        ('racha_titular', case when el.lineup then el.played and el.starter end),
        ('racha_suplente', case when el.lineup then el.played and not el.starter end)) u(k, flag)
     where u.flag is not null
    union all
    select u.k, dt.player_id, dt.match_id, dt.mo, dt.sseg, u.flag
      from dt cross join lateral (values ('dt_racha_victorias', dt.gf > dt.ga), ('dt_racha_derrotas', dt.gf < dt.ga)) u(k, flag)
    union all
    select u.k, null, ms.match_id, ms.mo, ms.sseg, u.flag
      from ms cross join lateral (values ('equipo_racha_victorias', ms.gf > ms.ga), ('equipo_racha_derrotas', ms.gf < ms.ga),
        ('equipo_racha_invicto', ms.gf >= ms.ga), ('equipo_racha_sin_encajar', ms.ga = 0)) u(k, flag)
  ), fr as (
    select fl.*, row_number() over (partition by fl.k, fl.player_id, fl.seg order by fl.mo) rn from fl
  ), tr as (
    select fr.*, fr.rn - row_number() over (partition by fr.k, fr.player_id, fr.seg order by fr.mo) isl from fr where fr.flag
  ), inc as (
    -- Acumulados: lo que suma cada partido; una fila solo cuando el total cambia.
    select u.k, pl.player_id, pl.match_id, pl.mo, u.d
      from pl left join fs on fs.match_id = pl.match_id and fs.player_id = pl.player_id
      cross join lateral (values ('goles_total', pl.goals::numeric), ('asistencias_total', pl.assists), ('partidos_total', 1),
        ('mvp_total', fs.mvp::int), ('dandy_total', fs.dandy::int), ('nvp_total', fs.vaya::int),
        ('ga_total', pl.goals + pl.assists), ('chapas_neg_total', fs.neg), ('propias_total', pl.own_goals),
        ('penaltis_fallados_total', pl.pen_missed), ('amarillas_total', pl.yc), ('rojas_total', pl.red::int),
        ('rojas_hablar_total', (pl.red and pl.red_reason = 'hablar')::int),
        ('rojas_patada_total', (pl.red and pl.red_reason = 'patada')::int),
        ('penaltis_cometidos_total', pl.pen_committed), ('penaltis_provocados_total', pl.pen_won),
        ('porterias_cero_total', (pl.goalkeeper and pl.ga = 0)::int),
        ('penaltis_parados_total', case when pl.goalkeeper then pl.pen_saved end),
        ('goles_portero_total', case when pl.goalkeeper then pl.goals end),
        ('asistencias_portero_total', case when pl.goalkeeper then pl.assists end)) u(k, d)
     where u.d <> 0
    union all
    select u.k, cr.player_id, cr.match_id, ms.mo, sum(u.d)
      from cr join ms on ms.match_id = cr.match_id
      cross join lateral (values ('retos_ganados', (cr.result = 'win')::int::numeric), ('retos_balance', cr.delta)) u(k, d)
     where cr.result in ('win', 'draw', 'loss')
     group by u.k, cr.player_id, cr.match_id, ms.mo
    having sum(u.d) <> 0
    union all
    select 'espectador_total', s.player_id, s.match_id, ms.mo, 1
      from public.match_signups s join ms on ms.match_id = s.match_id
     where s.signup_role = 'spectator' and s.status = 'attended'
    union all
    select u.k, dt.player_id, dt.match_id, dt.mo, 1
      from dt cross join lateral (values ('dt_victorias', dt.gf > dt.ga), ('dt_derrotas', dt.gf < dt.ga),
                                         ('dt_porterias_cero', dt.ga = 0)) u(k, ok)
     where u.ok
  ), ev as (
    select u.k, pl.player_id, pl.match_id, u.v
      from pl cross join lateral (values ('goles_partido', pl.goals::numeric), ('asistencias_partido', pl.assists),
                                         ('ga_partido', pl.goals + pl.assists),
                                         ('encajados_partido', case when pl.goalkeeper and pl.nk = 1 then pl.ga end)) u(k, v)
     where u.v > 0
    union all
    select 'encajados_temporada', z.player_id, z.match_id, z.v
      from (select pl.player_id, pl.match_id, pl.ga, sum(pl.ga) over (partition by pl.player_id, pl.sseg order by pl.mo) v
              from pl where pl.goalkeeper and pl.nk = 1) z
     where z.ga > 0
    union all
    select 'ausencias_temporada', el.player_id, el.match_id,
           count(*) over (partition by el.player_id, el.sseg order by el.mo)
      from el where not el.played
    union all
    -- Ausencias seguidas justo antes de volver (hace falta haber jugado antes en la temporada).
    select 'regreso_ausencias', el.player_id, el.match_id, a.n
      from el join (select el.player_id, el.sseg, el.g, count(*) n from el where not el.played
                     group by el.player_id, el.sseg, el.g) a
        on a.player_id = el.player_id and a.sseg = el.sseg and a.g = el.g - 1
     where el.played and el.g > 1
    union all
    select u.k, z.player_id, z.match_id, u.v
      from (select dt.player_id, dt.match_id, dt.gf - dt.ga d, count(*) over w n,
                   count(*) filter (where dt.gf > dt.ga) over w wins, sum(dt.gf - dt.ga) over w acc
              from dt window w as (partition by dt.player_id order by dt.mo)) z
      cross join prm
      cross join lateral (values ('dt_mejor_diferencia', z.d::numeric, z.d > 0), ('dt_peor_diferencia', -z.d, z.d < 0),
        ('dt_dif_favor_total', z.acc, true), ('dt_dif_contra_total', -z.acc, true),
        ('dt_pct_victorias', round(100.0 * z.wins / z.n, 1), z.n >= (prm.p->>'dt_pct_min')::int)) u(k, v, ok)
     where u.ok
    union all
    select u.k, fs.player_id, fs.match_id, u.v
      from fs cross join prm
      cross join lateral (values ('nota_max', fs.score, fs.n >= (prm.p->>'note_min_ratings')::int),
                                 ('nota_min', fs.score, fs.n >= (prm.p->>'note_min_ratings')::int),
                                 ('chapas_pos', fs.pos::numeric, fs.pos > 0), ('chapas_neg', fs.neg::numeric, fs.neg > 0),
                                 ('forma_max', round(fs.f), fs.f is not null)) u(k, v, ok)
     where u.ok
    union all
    select tr.k, tr.player_id, tr.match_id, row_number() over (partition by tr.k, tr.player_id, tr.seg, tr.isl order by tr.mo)
      from tr
    union all
    select inc.k, inc.player_id, inc.match_id, sum(inc.d) over (partition by inc.k, inc.player_id order by inc.mo) from inc
    union all
    select u.k, null, ms.match_id, u.v
      from ms cross join lateral (values ('victoria_max', (ms.gf - ms.ga)::numeric), ('derrota_max', ms.ga - ms.gf),
                                         ('goles_favor', ms.gf), ('goles_contra', ms.ga),
                                         ('goles_total_partido', ms.gf + ms.ga)) u(k, v)
     where u.v > 0
    union all
    select u.k, null, z.match_id, u.v
      from (select fs.match_id, round(avg(fs.score), 2) note, count(fs.score) n, sum(fs.pos) pos, sum(fs.neg) neg
              from fs group by fs.match_id) z
      cross join prm
      cross join lateral (values ('media_max', z.note, z.n >= (prm.p->>'team_note_min_players')::int),
        ('media_min', z.note, z.n >= (prm.p->>'team_note_min_players')::int),
        ('chapas_pos_equipo', z.pos::numeric, z.pos > 0), ('chapas_neg_equipo', z.neg::numeric, z.neg > 0)) u(k, v, ok)
     where u.ok
    union all
    select u.k, null, mt.match_id, mt.np
      from mt cross join (values ('jugadores_max'), ('jugadores_min')) u(k)
    union all
    -- 0103: subidas/caídas sin los pagos que no son del partido; máximo y mínimo con el valor real.
    select u.k, led.player_id, led.match_id, u.v
      from led left join gx on gx.player_id = led.player_id and gx.match_id = led.match_id
      cross join lateral (select led.delta - coalesce(gx.delta, 0) d) q
      cross join lateral (values ('mercado_max', led.value_after, true), ('mercado_min', led.value_after, true),
                                 ('mercado_subida', q.d, q.d > 0), ('mercado_caida', q.d, q.d < 0)) u(k, v, ok)
     where u.ok
    union all
    select case when mvs.delta > 0 then 'mercado_subida_sport' else 'mercado_caida_sport' end, mvs.player_id, mvs.match_id, mvs.delta
      from mvs where mvs.delta <> 0
  )
  select ev.k, ev.player_id, ev.match_id, ms.mo, ms.sid, ev.v
    from ev join ms on ms.match_id = ev.match_id
   -- Dueños válidos: jugadores activos y no pendientes.
   where ev.player_id is null or ev.player_id in (select p.id from public.players p where p.active and not p.pending)
$$;
revoke all on function public.record_rows_calc() from public, anon, authenticated;

-- = 0122 salvo la polaridad de los récords, que sale de record_defs().
create or replace function public.trophy_status_a8(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with cr as materialized (
    select c.challenge_id, c.modality, c.stake,
           case when c.sender_id = p_player then c.receiver_id else c.sender_id end rival,
           case when c.state = 'draw' then 'd' when c.winner_id = p_player then 'w' else 'l' end res,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id, c.challenge_id) o
      from public.challenge_results(null) c join public.matches m on m.id = c.match_id
     where p_player in (c.sender_id, c.receiver_id) and c.state in ('win', 'draw')
  ), crun as (
    select z.res, max(z.n) best
      from (select y.res, count(*) n
              from (select cr.res, cr.o - row_number() over (partition by cr.res order by cr.o) g from cr) y
             group by y.res, y.g) z
     group by z.res
  ), ret as (
    select
      (select count(*) from cr) dis,
      (select count(*) from cr where res = 'w') wins,
      (select count(*) from cr where res = 'd') draws,
      coalesce((select best from crun where res = 'w'), 0) rw,
      coalesce((select best from crun where res = 'l'), 0) rl,
      coalesce((select max(n) from (select count(*) n from cr where res = 'w' group by rival) z), 0) wr,
      coalesce((select max(n) from (select count(*) n from cr where res = 'l' group by rival) z), 0) lr,
      coalesce((select sum(case res when 'w' then stake when 'l' then -stake else 0 end) from cr), 0) net,
      (select count(distinct modality) from cr where res = 'w') >= 10 colec,
      exists (select 1 from cr w where w.res = 'w'
               and (select count(*) from cr l where l.rival = w.rival and l.res = 'l' and l.o < w.o) >= 3) venganza,
      (select count(*) from public.challenges c where c.receiver_id = p_player and c.status = 'rejected') rej_given,
      (select count(*) from public.challenges c where c.sender_id = p_player and c.status = 'rejected') rej_got
  ), fs as materialized (
    select round(s.f) v, s.ord, s.played_on, row_number() over (order by s.ord) i
      from public.form_series() s where s.player_id = p_player and s.f is not null
  ), fd as (select fs.*, lag(fs.v) over (order by fs.i) pv from fs
  ), fl as (
    select 'up' k, i from fd where v > pv
    union all select 'down', i from fd where v < pv
    union all select 'h85', i from fd where v >= 85
    union all select 'l25', i from fd where v < 25
    union all select 'h65', i from fd where v >= 65
    union all select 'l35', i from fd where v < 35
  ), frun as (
    select z.k, max(z.n) best
      from (select y.k, count(*) n from (select fl.k, fl.i - row_number() over (partition by fl.k order by fl.i) g from fl) y
             group by y.k, y.g) z
     group by z.k
  ), sw as materialized (select s.id, s.lo, s.hi from public.season_windows() s
  ), fsw as materialized (select fs.*, sw.id sid from fs join sw on fs.played_on >= sw.lo and fs.played_on < sw.hi
  ), frm as (
    select
      coalesce(max(v), 0) mx, coalesce(min(v), 100) mn,
      exists (select 1 from fs a join fs b on b.ord > a.ord and b.ord - a.ord <= 10 where a.v < 15 and b.v > 85) resu,
      exists (select 1 from fs a join fs b on b.ord > a.ord and b.ord - a.ord <= 10 where a.v > 85 and b.v < 15) villano,
      exists (select 1 from fs b where b.ord > 20 and b.v > (select max(a.v) from fs a where a.ord < b.ord)) mejor,
      exists (select 1 from fsw a join fsw b on b.sid = a.sid and b.ord > a.ord and b.v - a.v >= 25
               where exists (select 1 from fsw c join fsw d on d.sid = c.sid and d.ord > c.ord and c.v - d.v >= 25
                              where c.sid = a.sid)) termo
      from fs
  ), fr as (
    select coalesce((select best from frun where frun.k = 'up'), 0) up,
           coalesce((select best from frun where frun.k = 'down'), 0) down,
           coalesce((select best from frun where frun.k = 'h85'), 0) h85,
           coalesce((select best from frun where frun.k = 'l25'), 0) l25,
           coalesce((select best from frun where frun.k = 'h65'), 0) h65,
           coalesce((select best from frun where frun.k = 'l35'), 0) l35
  ), rb as materialized (select c.j from public.records_cache c where c.id = 1
  ), rh as (
    -- Negativos = record_defs() (0142).
    select distinct e->>'key' k,
           e->>'key' in (select d.key from public.record_defs() d where d.neg) neg
      from rb cross join lateral jsonb_array_elements(rb.j) e cross join lateral jsonb_array_elements(e->'holders') h
     where h->>'player_id' = p_player::text
  ), rec as (
    select count(*) n, count(*) filter (where not neg) pos, count(*) filter (where neg) neg from rh
  )
  select v.k, coalesce(v.ok, false)
    from ret, frm, fr, rec cross join lateral (values
      ('gladiador', ret.dis >= 1), ('espartaco', ret.wins >= 1), ('maximo_decimo_meridio', ret.wins >= 10),
      ('invicto_retos', ret.rw >= 5), ('saco_retos', ret.rl >= 5), ('tu_padre', ret.wr >= 3),
      ('paternidad_confirmada', ret.wr >= 5), ('complejo_inferioridad', ret.lr >= 5), ('el_cobarde', ret.rej_given >= 10),
      ('nadie_me_quiere', ret.rej_got >= 10), ('el_pacificador', ret.draws >= 5), ('el_atracador', ret.net >= 50),
      ('la_ruina', ret.net <= -50), ('coleccionista_retos', ret.colec), ('la_venganza', ret.venganza),
      ('esta_pasando', frm.mx >= 75), ('modo_dios', frm.mx >= 85), ('forma_elegido', frm.mx >= 95),
      ('perfeccion_forma', frm.mx >= 100), ('codigo_rojo', frm.mn < 25), ('desahuciado', frm.mn < 15),
      ('ultimo_aliento', frm.mn < 5), ('resurreccion_divina', frm.resu), ('heroe_villano', frm.villano),
      ('ave_fenix', fr.up >= 5), ('titanic', fr.down >= 5), ('fuego_eterno', fr.h85 >= 10), ('edad_hielo', fr.l25 >= 10),
      ('incombustible', fr.h65 >= 20), ('cuesta_abajo', fr.l35 >= 10), ('mi_mejor_version', frm.mejor),
      ('termometro_roto', frm.termo),
      ('hombre_record', rec.n >= 5), ('dueno_historia', rec.n >= 10), ('orgullo_libros', rec.pos >= 5),
      ('verguenza_libros', rec.neg >= 5), ('jekyll_libros', rec.pos >= 3 and rec.neg >= 3)) v(k, ok)
$$;
revoke all on function public.trophy_status_a8(uuid) from public, anon, authenticated;

-- = 0138 sin «recordman» en off.
create or replace function public.month_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":3,"min_floor":2,"min_share":0.5,"main_min_team_matches":2,"main_min_eligible":2,
   "regular_note":6,"dt_min":2,"humo_min":2,
   "badges":{"fantasma":"desaparecido","francotirador":"escopeta","bocachancla":"turra","mecha":"mecha_corta"},
   "off":{
    "nostradamus":"Todavía no hay porra.",
    "pitonisa":"Todavía no hay porra.",
    "fantasy_alto":"Todavía no hay Fantasy.",
    "fantasy_bajo":"Todavía no hay Fantasy.",
    "turista":"No se publica quién falta por viaje."},
   "catalog":[
    {"key":"mejor_puntuacion","neg":false,"empty":"Hacen falta 2 partidos y 2 jugadores con el mínimo, sin empate total."},
    {"key":"paquete","neg":true,"empty":"Hacen falta 2 partidos y 2 jugadores con el mínimo, sin empate total."},
    {"key":"bota","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"camarero","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"rey","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"dandy","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"pelotazo","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"revelacion","neg":false,"empty":"Sin mes anterior comparable o sin cambio en ese sentido."},
    {"key":"hombre_moda","neg":false,"empty":"Hacen falta 2 jugadores con forma consolidada y distinta."},
    {"key":"querido","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"regular","neg":false,"empty":"Nadie con el mínimo y una nota de 6 o más."},
    {"key":"incondicional","neg":false,"empty":"Nadie con el mínimo de partidos."},
    {"key":"guardiola","neg":false,"empty":"Hacen falta 2 DT con 2 partidos y distinta puntuación."},
    {"key":"cono","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"crack","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"decepcion","neg":true,"empty":"Sin mes anterior comparable o sin cambio en ese sentido."},
    {"key":"congelado","neg":true,"empty":"Hacen falta 2 jugadores con forma consolidada y distinta."},
    {"key":"iman","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"fantasma","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"francotirador","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"bocachancla","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"mecha","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"turista","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"banquillo","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"carnicero","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"pizarra_carton_mes","neg":true,"empty":"Hacen falta 2 DT con 2 partidos y distinta puntuación."},
    {"key":"nostradamus","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"pitonisa","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"gladiador","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"saco","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"agente","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"mortadelo","neg":true,"empty":"Nadie lo cumplió este mes."},
    {"key":"coleccionista","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"galactico","neg":false,"empty":"Ninguna carta base comparable ha subido."},
    {"key":"portadista","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"recordman","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"oraculo","neg":false,"empty":"Hacen falta 2 jugadores con 2 pronósticos resueltos y distinto error."},
    {"key":"humo_mes","neg":true,"empty":"Hacen falta 2 jugadores con 2 pronósticos resueltos y distinto error."},
    {"key":"fantasy_alto","neg":false,"empty":"Nadie lo cumplió este mes."},
    {"key":"fantasy_bajo","neg":true,"empty":"Nadie lo cumplió este mes."}]}'::jsonb
$$;
revoke execute on function public.month_params() from public, anon, authenticated;

-- = 0138 + recordman.
create or replace function public.month_awards(p_month date) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_prm jsonb := public.month_params();
  v_today date := (now() at time zone 'Europe/Madrid')::date;
  v_from date; v_to date; v_prev date;
  v_team int; v_pend int; v_open int; v_minm int; v_pteam int; v_pminm int;
  v_same boolean; v_main boolean; v_status text; v_res jsonb;
begin
  if not public.is_member() then return null; end if;
  if p_month is null or extract(day from p_month) <> 1 then
    raise exception 'El mes debe indicarse con su día 1.';
  end if;
  v_from := p_month;
  v_to := (p_month + interval '1 month')::date - 1;
  v_prev := (p_month - interval '1 month')::date;

  select count(*) filter (where m.published and m.finished),
         count(*) filter (where not m.finished or m.played_on > v_today or coalesce(m.voting_closes_at > now(), false)),
         count(*) filter (where not m.finished)
    into v_team, v_pend, v_open
    from public.matches m where not m.cancelled and m.played_on between v_from and v_to;
  select count(*) into v_pteam from public.matches m
   where m.published and m.finished and not m.cancelled and m.played_on between v_prev and v_from - 1;
  v_minm := greatest((v_prm->>'min_floor')::int, ceil(v_team * (v_prm->>'min_share')::numeric)::int);
  v_pminm := greatest((v_prm->>'min_floor')::int, ceil(v_pteam * (v_prm->>'min_share')::numeric)::int);
  v_same := (select s.id from public.season_of(v_from) s) is not distinct from (select s.id from public.season_of(v_prev) s);
  v_status := case when v_team = 0 and v_pend = 0 then 'empty'
                   when v_today > v_to and v_pend = 0 then 'final' else 'provisional' end;

  with ok as (select pl.id, pl.display_name, pl.avatar_path from public.players pl
               where pl.active and not pl.pending and pl.user_id is not null),
  tm as (select m.id from public.matches m
          where m.published and m.finished and not m.cancelled and m.played_on between v_from and v_to),
  gs as materialized (select g.*, g.matches >= v_minm eligible
                        from public.global_score(v_from, v_to) g join ok on ok.id = g.player_id),
  gp as (select g.* from public.global_score(v_prev, v_from - 1) g join ok on ok.id = g.player_id),
  fs as materialized (select f.* from public.form_series() f join ok on ok.id = f.player_id
                       where f.played_on between v_from and v_to),
  br as materialized (select b.* from public.badge_rows() b join tm on tm.id = b.match_id join ok on ok.id = b.target_id),
  -- Retos, misiones y Humómetro: solo partidos con resultados visibles.
  vm as materialized (select tm.id from tm where public.results_visible(tm.id)),
  ch as materialized (
    select r.winner_id w, case when r.winner_id = r.sender_id then r.receiver_id else r.sender_id end l
      from public.challenge_results(null) r join vm on vm.id = r.match_id where r.state = 'win'),
  mi as materialized (
    select r.player_id, r.xp, r.state from public.mission_results(null) r join vm on vm.id = r.match_id
     where r.revealed),
  -- Carta base: apertura = última fila anterior al mes (o la inicial), cierre = última del mes; misma posición.
  cv as materialized (select c.player_id, c.match_id, c.played_on, c.ord, c.pos, c.m from public.card_v2_rows() c
                       where c.played_on <= v_to),
  cz as (select distinct on (cv.player_id) cv.* from cv order by cv.player_id, cv.ord desc),
  ca as (select distinct on (cv.player_id) cv.* from cv where cv.played_on < v_from or cv.ord = 0
          order by cv.player_id, cv.ord desc),
  -- Principales: (s, n, p, c) a precisión completa; empates comparten; mejor = peor -> desiertos.
  mt as (select array[g.s, g.n, g.p, g.c] t, g.player_id from gs g
          where g.eligible and v_team >= (v_prm->>'main_min_team_matches')::int
            and (select count(*) from gs e where e.eligible) >= (v_prm->>'main_min_eligible')::int),
  mx as (select max(t) hi, min(t) lo from mt),
  main as (select 'mejor_puntuacion' k, mt.player_id, mt.t[1] v from mt, mx where mt.t = mx.hi and mx.hi <> mx.lo
           union all
           select 'paquete', mt.player_id, mt.t[1] from mt, mx where mt.t = mx.lo and mx.hi <> mx.lo),
  -- Acumulativos: desde 1 partido, valor > 0, gana el máximo.
  acc as (
    select 'bota' k, r.player_id, sum(r.goals)::numeric v
      from public.match_reports r join tm on tm.id = r.match_id join ok on ok.id = r.player_id group by r.player_id
    union all
    select 'camarero', r.player_id, sum(r.assists)::numeric
      from public.match_reports r join tm on tm.id = r.match_id join ok on ok.id = r.player_id group by r.player_id
    union all select 'rey', g.player_id, g.mvp::numeric from gs g
    union all select 'dandy', g.player_id, g.dandy::numeric from gs g
    union all select 'cono', g.player_id, g.vaya::numeric from gs g
    union all select 'querido', g.player_id, g.pos::numeric from gs g
    union all select 'iman', g.player_id, g.neg::numeric from gs g
    union all
    select bk.k, b.target_id, sum(b.n)::numeric
      from br b join jsonb_each_text(v_prm->'badges') bk(k, badge) on bk.badge = b.badge_key
     group by bk.k, b.target_id
    union all
    select 'banquillo', a.player_id, count(*)::numeric
      from public.attendance a join tm on tm.id = a.match_id join ok on ok.id = a.player_id
     where a.role = 'played' and not a.starter
       and exists (select 1 from public.attendance s where s.match_id = a.match_id and s.starter)
     group by a.player_id
    union all
    select 'carnicero', r.player_id, count(*)::numeric
      from public.match_reports r join tm on tm.id = r.match_id join ok on ok.id = r.player_id
     where r.red_card and r.red_reason = 'patada' group by r.player_id
    union all select 'gladiador', ch.w, count(*)::numeric from ch group by ch.w
    union all
    -- Récords (0142): definiciones distintas batidas; sin primeras marcas, empates, mejoras propias ni las negativas.
    select 'recordman', u.pid, count(distinct x.key)::numeric
      from (select e.*, lag(e.owners) over (partition by e.key order by e.mo) old from public.record_events e) x
      join tm on tm.id = x.match_id
      join public.record_defs() d on d.key = x.key and not d.neg and not d.minor
      cross join lateral unnest(x.owners) u(pid)
      join ok on ok.id = u.pid
     where x.type in ('BROKEN', 'RECAPTURED') and u.pid <> all (coalesce(x.old, '{}'))
     group by u.pid
    union all select 'saco', ch.l, count(*)::numeric from ch group by ch.l
    union all select 'agente', mi.player_id, sum(mi.xp)::numeric from mi where mi.state = 'completed' group by mi.player_id
    union all select 'mortadelo', mi.player_id, count(*)::numeric from mi where mi.state = 'failed' group by mi.player_id
    union all
    select 'coleccionista', t.player_id, count(*)::numeric from public.player_trophies t
     where (t.unlocked_at at time zone 'Europe/Madrid')::date between v_from and v_to
       -- Sin los derivados del voto propio ni los meta: el recuento delataría cómo votó.
       and t.trophy_key not in ('chupapollas', 'saco_boxeo', 'diana', 'caza_tesoros', 'cristobal_colon', 'el_antiheroe')
     group by t.player_id
    union all
    select 'portadista', u.pid, count(distinct i.id)::numeric
      from public.press_issues i
      join public.press_issue_items it on it.issue_id = i.id and it.ord = 1
      join public.news n on n.id = it.news_id and n.status = 'published'
      cross join lateral unnest(n.player_ids) u(pid)
     where i.issue_type = 'ordinaria' and i.state = 'published' and i.week_start between v_from and v_to
     group by u.pid
    union all
    select 'galactico', cz.player_id, round(cz.m) - round(ca.m)
      from cz join ca on ca.player_id = cz.player_id and ca.pos = cz.pos
     where cz.match_id is not null and cz.played_on >= v_from),
  accw as (select z.k, z.player_id, z.v from (select a.*, max(a.v) over (partition by a.k) top from acc a where a.v > 0) z
            where z.v = z.top),
  -- Mercado solo deportivo (sin retos, misiones, objetivos ni Humómetro).
  mk as (select x.player_id, sum(x.delta) v from public.market_moves_sport(null) x
          join ok on ok.id = x.player_id where x.played_on between v_from and v_to group by x.player_id),
  mkw as (select 'pelotazo' k, mk.player_id, mk.v from mk where mk.v > 0 and mk.v = (select max(q.v) from mk q)
          union all
          select 'crack', mk.player_id, mk.v from mk where mk.v < 0 and mk.v = (select min(q.v) from mk q)),
  -- Tasas: solo elegibles y con >= 2 partidos del equipo.
  rt as (
    select 'regular' k, f.player_id,
           100.0 * count(*) filter (where f.score >= (v_prm->>'regular_note')::numeric) / count(*) v, true hi
      from fs f join gs g on g.player_id = f.player_id and g.eligible
     where v_team >= 2 group by f.player_id
    union all
    select 'incondicional', g.player_id,
           100.0 * (select count(*) from public.attendance a join tm on tm.id = a.match_id
                     where a.player_id = g.player_id and a.role = 'played') / v_team, true
      from gs g where g.eligible and v_team >= 2),
  rtw as (select z.k, z.player_id, z.v from (
            select r.*, case when r.hi then max(r.v) over (partition by r.k) else min(r.v) over (partition by r.k) end top
              from rt r) z where z.v = z.top),
  -- Extremos comparables (forma, DT, Humómetro): con un solo candidato o todos iguales, desiertos.
  fm as (select f.player_id, avg(f.f) v from fs f join gs g on g.player_id = f.player_id and g.eligible
          where v_team >= 2 and f.f is not null group by f.player_id having count(*) >= v_minm),
  dts as materialized (select d.player_id, d.s v from public.dt_score(v_from, v_to, (v_prm->>'dt_min')::int) d
                        join ok on ok.id = d.player_id),
  hm as materialized (
    select h.player_id, avg(abs(h.d_rating)) v from public.humo_rows() h
      join vm on vm.id = h.match_id join ok on ok.id = h.player_id
     where h.state = 'resolved' and h.d_rating is not null
     group by h.player_id having count(*) >= (v_prm->>'humo_min')::int),
  ex as (
    select x.k, fm.player_id, fm.v, x.hi from fm cross join (values ('hombre_moda', true), ('congelado', false)) x(k, hi)
    union all
    select x.k, dts.player_id, dts.v, x.hi from dts
     cross join (values ('guardiola', true), ('pizarra_carton_mes', false)) x(k, hi)
    union all
    select x.k, hm.player_id, hm.v, x.hi from hm cross join (values ('humo_mes', true), ('oraculo', false)) x(k, hi)),
  exw as (select z.k, z.player_id, z.v
            from (select e.*, max(e.v) over w mx, min(e.v) over w mn from ex e window w as (partition by e.k)) z
           where z.mx <> z.mn and z.v = case when z.hi then z.mx else z.mn end),
  -- Carrera del Jugador del Mes (ranking de competición), solo cuando el premio es competible.
  top3 as (
    select coalesce(jsonb_agg(jsonb_build_object('player_id', y.player_id, 'rank', y.rk) order by y.rk, y.player_id),
                    '[]'::jsonb) j
      from (select mt.player_id, rank() over (order by mt.t desc) rk from mt, mx where mx.hi <> mx.lo) y
     where y.rk <= 3),
  -- Revelación / Decepción: mes natural anterior, misma temporada, ambos meses elegibles.
  rv as (select g.player_id, g.avg_score - q.avg_score d from gs g join gp q on q.player_id = g.player_id
          where v_same and g.eligible and q.matches >= v_pminm),
  rvw as (select 'revelacion' k, rv.player_id, rv.d v from rv where rv.d > 0 and rv.d = (select max(d) from rv)
          union all
          select 'decepcion', rv.player_id, rv.d from rv where rv.d < 0 and rv.d = (select min(d) from rv)),
  aw as (select * from main union all select * from accw union all select * from mkw
         union all select * from rtw union all select * from rvw union all select * from exw),
  awards as (
    select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', x.v, 'holders', x.h) order by x.k), '[]'::jsonb) j
      from (select a.k, max(a.v) v,
                   jsonb_agg(jsonb_build_object('player_id', o.id, 'display_name', o.display_name,
                                                'avatar_path', o.avatar_path) order by o.display_name, o.id) h
              from aw a join ok o on o.id = a.player_id
             where v_team > 0 and not ((v_prm->'off') ? a.k)
             group by a.k) x),
  st as (
    select jsonb_object_agg(c->>'key', case when (v_prm->'off') ? (c->>'key')
             then jsonb_build_object('status', 'inactivo', 'reason', v_prm->'off'->>(c->>'key'))
             else jsonb_build_object('status', 'desierto', 'reason', c->>'empty') end) j
      from awards, jsonb_array_elements(v_prm->'catalog') c
     where not exists (select 1 from jsonb_array_elements(awards.j) a where a->>'key' = c->>'key')),
  bt as (select b.badge_key, sum(b.n) tot from br b group by b.badge_key),
  topb as (select distinct on (c.kind) c.kind, c.key, c.label, c.emoji, bt.tot
             from bt join public.badges c on c.key = bt.badge_key
            order by c.kind, bt.tot desc, c.key),
  badges as (
    select jsonb_object_agg(t.kind::text, jsonb_build_object('key', t.key, 'label', t.label, 'emoji', t.emoji, 'total', t.tot,
             'holders', (select coalesce(jsonb_agg(jsonb_build_object('player_id', o.id, 'display_name', o.display_name,
                                                   'avatar_path', o.avatar_path) order by o.display_name, o.id), '[]'::jsonb)
                           from (select b.target_id, sum(b.n) n, max(sum(b.n)) over () top
                                   from br b where b.badge_key = t.key group by b.target_id) h
                           join ok o on o.id = h.target_id where h.n = h.top))) j
      from topb t),
  race as (
    select coalesce(jsonb_agg(jsonb_build_object('player_id', o.id, 'display_name', o.display_name,
             'avatar_path', o.avatar_path, 'matches', g.matches, 's', g.s, 'n', g.n, 'p', g.p, 'c', g.c,
             'eligible', g.eligible, 'can_reach', g.matches + v_open >= v_minm)
             order by g.s desc, o.display_name, o.id), '[]'::jsonb) j
      from gs g join ok o on o.id = g.player_id)
  select jsonb_build_object('month', to_char(v_from, 'YYYY-MM'), 'status', v_status, 'team_matches', v_team,
           'pending', v_pend, 'min_matches', v_minm, 'awards', awards.j, 'race', race.j,
           'status_by_key', st.j, 'top3', top3.j,
           'badges', jsonb_build_object('positive', badges.j->'positive', 'negative', badges.j->'negative'))
    into v_res
    from awards, race, badges, st, top3;
  return v_res;
end $$;
revoke execute on function public.month_awards(date) from public, anon, authenticated;
grant execute on function public.month_awards(date) to authenticated;

-- = 0139 + refresco de récords antes de congelar.
create or replace function public.phase_c_freeze() returns void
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
    perform public.records_cache_refresh(); -- Récordman sale de record_events (TTL de 3 min)
    v_j := public.month_awards(v_m);
    if v_j->>'status' = 'final' then
      insert into public.month_award_results (month, awards, top3, pay, last_match)
      values (v_m, coalesce(v_j->'awards', '[]'::jsonb), coalesce(v_j->'top3', '[]'::jsonb), public.month_pay(v_m),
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

-- Carga con el catálogo nuevo. Sin handler a propósito: si falla, la migración se deshace entera.
do $$
declare
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and not p.pending and p.user_id is not null
                  order by p.created_at limit 1);
  -- Como en 0137: inicio de temporada, para no contar en el Coleccionista del mes.
  v_at timestamptz := coalesce((select (s.starts_on + time '12:00') at time zone 'Europe/Madrid'
                                  from public.current_season() s), now());
begin
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  update public.records_cache set at = '-infinity' where id = 1;
  perform public.records_cache_refresh();
  -- Línea base de noticias: solo las claves cuyo valor cambia con las reglas; las demás conservan lo pendiente de publicar.
  with ch as (
    select coalesce(o.k, n.k) k, n.v, n.live
      from pg_temp.f142_old o
      full join (select e->>'key' k, (e->>'value')::numeric v, e->>'times_broken' is not null live
                   from public.records_cache c cross join jsonb_array_elements(c.j) e where c.id = 1) n on n.k = o.k
     where o.v is distinct from n.v
  )
  update public.press_state ps
     set record_base = coalesce((select jsonb_object_agg(b.key, b.value) from jsonb_each(ps.record_base) b
                                  where b.key not in (select ch.k from ch)), '{}')
                    || coalesce((select jsonb_object_agg(ch.k, ch.v) from ch where ch.live), '{}')
   where ps.id;
  -- Trofeos de récords que aparecen solo por el cambio de reglas (y sus metas): vistos, sin sobre.
  with nuevos as (
    insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
    select p.id, v.key, true, v_at
      from public.players p cross join lateral public.trophy_status_a8(p.id) v
     where p.active and not p.pending and p.user_id is not null and v.ok
       and v.key in ('hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros')
       and not exists (select 1 from pg_temp.f142_trophies x where x.player_id = p.id and x.key = v.key)
    on conflict do nothing
    returning player_id, trophy_key
  ), c as (
    select a.player_id, count(*) n, count(*) filter (where t.negative) neg
      from (select n.player_id, n.trophy_key from nuevos n
            union select pt.player_id, pt.trophy_key from public.player_trophies pt
                   where pt.player_id in (select n.player_id from nuevos n)) a
      join public.trophies t on t.key = a.trophy_key
     where a.trophy_key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe')
     group by a.player_id
  )
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
  select c.player_id, k.key, true, v_at
    from c cross join lateral (values ('caza_tesoros', c.n >= 25), ('el_antiheroe', c.neg >= 10)) k(key, ok)
   where k.ok
  on conflict do nothing;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
