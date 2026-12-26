-- 0143 (v1.0.43): catálogo de récords B (spec 06 v2, F8): temporada, mercado, módulos y chapas.
-- * Grano 'T' (temporada): provisional en la temporada en curso hasta season_over(); sin historial ni trofeos hasta
--   entonces. Grano 'A' (medias y porcentajes vigentes, con mínimo de muestra): sin historial.
-- * Chapas por id ('chapa:<key>:partido|total') = minor: se ven, pero no cuentan para trofeos, noticias ni Récordman.
-- * Solo lo ya visible o revelado: Museo con revealed_at, misiones desclasificadas, pronósticos resueltos, premios del
--   mes congelados. Ninguna tabla de votos; nunca sale cuántos votos o partidos hay detrás de una media.
-- * press_records_forma (= 0108) no publica mejoras propias ni chapas.
-- * trophy_status_a8 (= 0142) ignora las chapas y la temporada sin certificar.
-- * phase_c_freeze (= 0142) recalcula los récords sin esperar al TTL antes de congelar un mes.
-- * Al migrar no nacen noticias ni sobres (bloques inicial y final, como 0142).
set local statement_timeout = 0; -- db push: el recálculo no debe cortarse

-- Foto con el catálogo anterior: al final solo se silencia la diferencia.
do $$
declare
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and not p.pending and p.user_id is not null
                  order by p.created_at limit 1);
begin
  create temp table f143_old (k text primary key, v numeric) on commit drop;
  create temp table f143_trophies (player_id uuid, key text) on commit drop;
  if v_uid is null then return; end if;
  perform pg_advisory_xact_lock(hashtext('press_generate'));
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  update public.records_cache set j = public.records_book(), at = now() where id = 1;
  insert into pg_temp.f143_old
  select e->>'key', (e->>'value')::numeric from public.records_cache c cross join jsonb_array_elements(c.j) e where c.id = 1;
  insert into pg_temp.f143_trophies
  select p.id, v.key from public.players p cross join lateral public.trophy_status_a8(p.id) v
   where p.active and not p.pending and v.ok
     and v.key in ('hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros');
  perform set_config('request.jwt.claims', '{}', true);
end $$;

create or replace function public.records_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":4,"note_hi":8,"note_lo":5,"note_min_ratings":5,"team_note_min_players":5,"dt_pct_min":5,
   "note_min_matches":10,"retos_pct_min":5,"mission_pct_min":10,"humo_min":5,"form_hi":75,"form_lo":35}'::jsonb
$$;
revoke execute on function public.records_params() from public, anon, authenticated;

create or replace function public.record_defs()
returns table (key text, dir int, neg boolean, section text, grain text, minor boolean)
language sql stable security definer set search_path = '' as $$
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
    ('jugadores_min', -1, true, 'equipo', 'P', false),
    ('goles_temporada', 1, false, 'temporada', 'T', false),
    ('asistencias_temporada', 1, false, 'temporada', 'T', false),
    ('ga_temporada', 1, false, 'temporada', 'T', false),
    ('mvp_temporada', 1, false, 'temporada', 'T', false),
    ('dandy_temporada', 1, false, 'temporada', 'T', false),
    ('nvp_temporada', 1, true, 'temporada', 'T', false),
    ('chapas_pos_temporada', 1, false, 'temporada', 'T', false),
    ('chapas_neg_temporada', 1, true, 'temporada', 'T', false),
    ('nota_media_temporada_max', 1, false, 'temporada', 'T', false),
    ('nota_media_temporada_min', -1, true, 'temporada', 'T', false),
    ('nota_media_historica_max', 1, false, 'acumulado', 'A', false),
    ('nota_media_historica_min', -1, true, 'acumulado', 'A', false),
    ('mercado_inversor_sport', 1, false, 'mercado', 'T', false),
    ('mercado_inversor_total', 1, false, 'mercado', 'T', false),
    ('mercado_lehman_sport', 1, true, 'mercado', 'T', false),
    ('mercado_lehman_total', 1, true, 'mercado', 'T', false),
    ('mercado_racha_subida', 1, false, 'mercado', 'R', false),
    ('mercado_racha_bajada', 1, true, 'mercado', 'R', false),
    ('mercado_recuperacion', 1, false, 'mercado', 'P', false),
    ('mercado_drawdown', 1, true, 'mercado', 'P', false),
    ('mercado_jornadas_top', 1, false, 'mercado', 'H', false),
    ('mercado_jornadas_bottom', 1, true, 'mercado', 'H', false),
    ('retos_derrotas', 1, true, 'retos', 'H', false),
    ('retos_racha_victorias', 1, false, 'retos', 'R', false),
    ('retos_racha_derrotas', 1, true, 'retos', 'R', false),
    ('retos_perdida', 1, true, 'retos', 'H', false),
    ('retos_pct_max', 1, false, 'retos', 'A', false),
    ('retos_pct_min', -1, true, 'retos', 'A', false),
    ('misiones_total', 1, false, 'misiones', 'H', false),
    ('misiones_legendarias', 1, false, 'misiones', 'H', false),
    ('misiones_xp', 1, false, 'misiones', 'H', false),
    ('misiones_racha_exito', 1, false, 'misiones', 'R', false),
    ('misiones_racha_fallos', 1, true, 'misiones', 'R', false),
    ('misiones_pct_max', 1, false, 'misiones', 'A', false),
    ('misiones_pct_min', -1, true, 'misiones', 'A', false),
    ('carta_max', 1, false, 'cartas', 'P', false),
    ('carta_min', -1, true, 'cartas', 'P', false),
    ('cartas_tipos_total', 1, false, 'cartas', 'H', false),
    ('portadas_total', 1, false, 'club', 'H', false),
    ('trofeos_total', 1, false, 'club', 'H', false),
    ('forma_min', -1, true, 'forma', 'P', false),
    ('racha_forma_alta', 1, false, 'forma', 'R', false),
    ('racha_forma_baja', 1, true, 'forma', 'R', false),
    ('humo_error_min', -1, false, 'humometro', 'P', false),
    ('humo_error_max', 1, true, 'humometro', 'P', false),
    ('humo_mae_min', -1, false, 'humometro', 'A', false),
    ('humo_mae_max', 1, true, 'humometro', 'A', false),
    ('premios_mes_pos', 1, false, 'premios', 'H', false),
    ('premios_mes_neg', 1, true, 'premios', 'H', false),
    ('premios_museo_pos', 1, false, 'premios', 'H', false),
    ('premios_museo_neg', 1, true, 'premios', 'H', false),
    ('balones_oro', 1, false, 'premios', 'H', false)
  union all
  -- Chapas por id: se ven en el libro, pero no cuentan para trofeos, noticias, avisos ni Récordman.
  select 'chapa:' || b.key || ':' || x.suf, 1, b.kind = 'negative', 'chapas', x.g, true
    from public.badges b cross join (values ('partido', 'P'), ('total', 'H')) x(suf, g)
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
  ), hid as (
    -- Pagos de objetivos de temporadas sin liquidar: secretos, ningún récord puede revelarlos.
    select p.player_id, p.match_id, sum(p.amount) amount from public.season_goal_payments p
     where not exists (select 1 from public.season_goal_settlements s where s.season_id = p.season_id)
     group by p.player_id, p.match_id
  ), lx as materialized (
    -- Cierres de partido de cada jugador: d = variación sin los pagos que no son del partido (0103); v = valor sin los
    -- pagos aún secretos.
    -- shortcut: si el suelo 0 actuó tras un pago secreto, v queda por debajo del real; exacto exigiría repetir market_run.
    select l.player_id, l.match_id, ms.mo, ms.sseg, l.delta - coalesce(gx.delta, 0) d,
           greatest(l.value_after
             - coalesce(sum(hid.amount) over (partition by l.player_id, ms.sseg order by ms.mo), 0), 0) v
      from led l join ms on ms.match_id = l.match_id
      left join gx on gx.player_id = l.player_id and gx.match_id = l.match_id
      left join hid on hid.player_id = l.player_id and hid.match_id = l.match_id
  ), grid as (
    -- Valor vigente de cada jugador tras cada partido de la temporada (quien no tiene fila conserva el anterior).
    select g.player_id, g.match_id, g.mo,
           max(g.v) over (partition by g.player_id, g.sseg, g.grp) v
      from (select p.player_id, ms.match_id, ms.mo, ms.sseg, lx.v,
                   count(lx.v) over (partition by p.player_id, ms.sseg order by ms.mo) grp
              from (select distinct lx.player_id, lx.sseg from lx) p
              join ms on ms.sseg = p.sseg
              left join lx on lx.player_id = p.player_id and lx.match_id = ms.match_id) g
     where g.grp > 0
  ), top as (
    select z.player_id, z.match_id, z.v, max(z.v) over (partition by z.mo) mx, min(z.v) over (partition by z.mo) mn
      from grid z join public.players p on p.id = z.player_id and p.active and not p.pending
  ), mi as materialized (
    select r.player_id, r.match_id, ms.mo, ms.sseg, r.difficulty, r.xp, r.state
      from public.mission_results(null) r join ms on ms.match_id = r.match_id
     where r.revealed and r.state in ('completed', 'failed') and public.results_visible(r.match_id)
  ), seq as (
    -- Retos y misiones resueltos, en orden: un empate corta las rachas de retos.
    select u.k, cr.player_id, cr.match_id, ms.mo, ms.sseg, cr.challenge_id ord, u.flag
      from cr join ms on ms.match_id = cr.match_id
      cross join lateral (values ('retos_racha_victorias', cr.result = 'win'), ('retos_racha_derrotas', cr.result = 'loss')) u(k, flag)
     where cr.result in ('win', 'draw', 'loss')
    union all
    select u.k, mi.player_id, mi.match_id, mi.mo, mi.sseg, null, u.flag
      from mi cross join lateral (values ('misiones_racha_exito', mi.state = 'completed'),
                                         ('misiones_racha_fallos', mi.state = 'failed')) u(k, flag)
  ), seqr as (
    select y.k, y.player_id, y.match_id, max(y.n) n
      from (select x.*, row_number() over (partition by x.k, x.player_id, x.sseg, x.isl order by x.mo, x.ord) n
              from (select s.*, count(*) filter (where not s.flag)
                             over (partition by s.k, s.player_id, s.sseg order by s.mo, s.ord) isl from seq s) x
             where x.flag) y
     group by y.k, y.player_id, y.match_id
  ), hm as materialized (
    select h.player_id, h.match_id, ms.mo, abs(h.d_rating) e
      from public.humo_rows(null, null) h join ms on ms.match_id = h.match_id
     where h.state = 'resolved' and h.d_rating is not null
  ), bg as materialized (select * from public.badge_rows()
  ), lm as (
    -- Partido al que se apunta algo con fecha pero sin partido: el último jugado hasta entonces (o el primero).
    select x.d, coalesce((select ms.match_id from ms where ms.played_on <= x.d order by ms.mo desc limit 1),
                         (select ms.match_id from ms order by ms.mo limit 1)) match_id
      from (select (t.unlocked_at at time zone 'Europe/Madrid')::date d from public.player_trophies t
            union select i.week_start + 6 from public.press_issues i where i.week_start is not null) x
  ), cnt as (
    select 'mercado_jornadas_top' k, top.player_id, top.match_id, 1::numeric d from top where top.v = top.mx and top.mx <> top.mn
    union all
    select 'mercado_jornadas_bottom', top.player_id, top.match_id, 1 from top where top.v = top.mn and top.mx <> top.mn
    union all
    select 'cartas_tipos_total', c.player_id, c.match_id, 1
      from (select distinct on (e.player_id, e.edition) e.player_id, e.match_id
              from public.card_editions_from(public.card_series_json()) e join ms on ms.match_id = e.match_id
             order by e.player_id, e.edition, ms.mo) c
    union all
    -- Sin los trofeos de récords: un récord no puede alimentarse de su propio premio.
    select 'trofeos_total', t.player_id, lm.match_id, 1
      from public.player_trophies t join lm on lm.d = (t.unlocked_at at time zone 'Europe/Madrid')::date
     where t.trophy_key not in ('hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros',
                                -- Derivados del voto propio (y metas sobre el total): el recuento delataría cómo votó.
                                'chupapollas', 'saco_boxeo', 'diana', 'caza_tesoros', 'cristobal_colon', 'el_antiheroe')
    union all
    select 'portadas_total', u.pid, coalesce((select ms.match_id from ms where ms.match_id = n.match_id), lm.match_id), 1
      from public.press_issues i
      join public.press_issue_items it on it.issue_id = i.id and it.ord = 1
      join public.news n on n.id = it.news_id and n.status = 'published'
      join lm on lm.d = i.week_start + 6
      cross join lateral unnest(n.player_ids) u(pid)
     where i.issue_type = 'ordinaria' and i.state = 'published'
    union all
    -- Premios del mes ya congelados.
    select case when c.neg then 'premios_mes_neg' else 'premios_mes_pos' end, (h->>'player_id')::uuid, r.last_match, 1
      from public.month_award_results r
      cross join lateral jsonb_array_elements(r.awards) a
      cross join lateral jsonb_array_elements(a->'holders') h
      join (select x->>'key' k, (x->>'neg')::boolean neg from jsonb_array_elements(public.month_params()->'catalog') x) c
        on c.k = a->>'key'
    union all
    -- Museo y gala: SOLO premios ya revelados.
    select u.k, w.pid, sw.last_match, 1
      from public.season_award_results r
      cross join lateral unnest(r.winner_ids) w(pid)
      cross join lateral public.season_window(r.season_id) sw
      cross join lateral (select (public.museum_params()->'shame') ? r.award_key
                                 or (public.gala_params()->'shame') ? r.award_key neg) q
      cross join lateral (values (case when q.neg then 'premios_museo_neg' else 'premios_museo_pos' end),
                                 (case when r.award_key = 'balon_oro' then 'balones_oro' end)) u(k)
     where r.revealed_at is not null and u.k is not null
  ), tv as (
    -- Lo que aporta cada partido a la temporada.
    select u.k, pl.player_id, pl.match_id, pl.mo, pl.sseg, u.d
      from pl left join fs on fs.match_id = pl.match_id and fs.player_id = pl.player_id
      cross join lateral (values ('goles_temporada', pl.goals::numeric), ('asistencias_temporada', pl.assists),
        ('ga_temporada', pl.goals + pl.assists), ('mvp_temporada', fs.mvp::int), ('dandy_temporada', fs.dandy::int),
        ('nvp_temporada', fs.vaya::int), ('chapas_pos_temporada', fs.pos), ('chapas_neg_temporada', fs.neg)) u(k, d)
     where u.d <> 0
    union all
    select u.k, mvs.player_id, mvs.match_id, ms.mo, ms.sseg, u.d
      from mvs join ms on ms.match_id = mvs.match_id
      cross join lateral (values ('mercado_inversor_sport', mvs.delta), ('mercado_lehman_sport', -mvs.delta)) u(k, d)
     where u.d <> 0
    union all
    select u.k, lx.player_id, lx.match_id, lx.mo, lx.sseg, u.d
      from lx cross join lateral (values ('mercado_inversor_total', lx.d), ('mercado_lehman_total', -lx.d)) u(k, d)
     where u.d <> 0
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
    union all
    select u.k, lx.player_id, lx.match_id, lx.mo, lx.sseg, u.flag
      from lx cross join lateral (values ('mercado_racha_subida', lx.d > 0), ('mercado_racha_bajada', lx.d < 0)) u(k, flag)
    union all
    select u.k, fs.player_id, fs.match_id, ms.mo, ms.sseg, u.flag
      from fs join ms on ms.match_id = fs.match_id cross join prm
      cross join lateral (values ('racha_forma_alta', round(fs.f) >= (prm.p->>'form_hi')::numeric),
                                 ('racha_forma_baja', round(fs.f) < (prm.p->>'form_lo')::numeric)) u(k, flag)
     where fs.f is not null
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
      cross join lateral (values ('retos_ganados', (cr.result = 'win')::int::numeric), ('retos_balance', cr.delta),
        ('retos_derrotas', (cr.result = 'loss')::int), ('retos_perdida', -cr.delta)) u(k, d)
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
    union all
    select u.k, mi.player_id, mi.match_id, mi.mo, sum(u.d)
      from mi cross join lateral (values ('misiones_total', 1::numeric),
        ('misiones_legendarias', (mi.difficulty = 'legendaria')::int), ('misiones_xp', mi.xp)) u(k, d)
     where mi.state = 'completed'
     group by u.k, mi.player_id, mi.match_id, mi.mo
    having sum(u.d) <> 0
    union all
    select c.k, c.player_id, c.match_id, ms.mo, sum(c.d)
      from cnt c join ms on ms.match_id = c.match_id
     group by c.k, c.player_id, c.match_id, ms.mo
    union all
    select 'chapa:' || bg.badge_key || ':total', bg.target_id, bg.match_id, ms.mo, sum(bg.n)
      from bg join ms on ms.match_id = bg.match_id
     group by bg.badge_key, bg.target_id, bg.match_id, ms.mo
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
                                 ('forma_max', round(fs.f), fs.f is not null), ('forma_min', round(fs.f), fs.f is not null)) u(k, v, ok)
     where u.ok
    union all
    select 'chapa:' || bg.badge_key || ':partido', bg.target_id, bg.match_id, bg.n from bg
    union all
    select tv.k, tv.player_id, tv.match_id, sum(tv.d) over (partition by tv.k, tv.player_id, tv.sseg order by tv.mo) from tv
    union all
    -- Medias de nota: de la temporada e históricas, solo con el mínimo de partidos; nunca sale cuántos fueron.
    select u.k, z.player_id, z.match_id, u.v
      from (select fs.player_id, fs.match_id, round(avg(fs.score) over s, 2) sv, count(*) over s sn,
                   round(avg(fs.score) over h, 2) hv, count(*) over h hn
              from fs join ms on ms.match_id = fs.match_id
             where fs.score is not null
            window s as (partition by fs.player_id, ms.sseg order by ms.mo), h as (partition by fs.player_id order by ms.mo)) z
      cross join prm
      cross join lateral (values ('nota_media_temporada_max', z.sv, z.sn >= (prm.p->>'note_min_matches')::int),
        ('nota_media_temporada_min', z.sv, z.sn >= (prm.p->>'note_min_matches')::int),
        ('nota_media_historica_max', z.hv, z.hn >= (prm.p->>'note_min_matches')::int),
        ('nota_media_historica_min', z.hv, z.hn >= (prm.p->>'note_min_matches')::int)) u(k, v, ok)
     where u.ok
    union all
    select u.k, z.player_id, z.match_id, u.v
      from (select lx.player_id, lx.match_id, lx.v - min(lx.v) over w up, max(lx.v) over w - lx.v down
              from lx window w as (partition by lx.player_id, lx.sseg order by lx.mo
                                   rows between unbounded preceding and 1 preceding)) z
      cross join lateral (values ('mercado_recuperacion', z.up), ('mercado_drawdown', z.down)) u(k, v)
     where u.v > 0
    union all
    select seqr.k, seqr.player_id, seqr.match_id, seqr.n from seqr
    union all
    select distinct u.k, z.player_id, z.match_id, u.v
      from (select cr.player_id, cr.match_id, count(*) over w n, count(*) filter (where cr.result = 'win') over w wins
              from cr join ms on ms.match_id = cr.match_id
             where cr.result in ('win', 'draw', 'loss')
            window w as (partition by cr.player_id order by ms.mo)) z
      cross join prm
      cross join lateral (values ('retos_pct_max'), ('retos_pct_min')) k(k)
      cross join lateral (select k.k, round(100.0 * z.wins / z.n, 1) v) u
     where z.n >= (prm.p->>'retos_pct_min')::int
    union all
    select u.k, z.player_id, z.match_id, round(100.0 * z.wins / z.n, 1)
      from (select mi.player_id, mi.match_id, count(*) over w n, count(*) filter (where mi.state = 'completed') over w wins
              from mi window w as (partition by mi.player_id order by mi.mo)) z
      cross join prm
      cross join lateral (values ('misiones_pct_max'), ('misiones_pct_min')) u(k)
     where z.n >= (prm.p->>'mission_pct_min')::int
    union all
    select u.k, c.player_id, c.match_id, round(c.m)
      from public.card_v2_rows() c cross join lateral (values ('carta_max'), ('carta_min')) u(k)
     where c.match_id is not null
    union all
    select u.k, hm.player_id, hm.match_id, hm.e
      from hm cross join lateral (values ('humo_error_min'), ('humo_error_max')) u(k)
    union all
    select u.k, z.player_id, z.match_id, z.v
      from (select hm.player_id, hm.match_id, round(avg(hm.e) over w, 2) v, count(*) over w n
              from hm window w as (partition by hm.player_id order by hm.mo)) z
      cross join prm
      cross join lateral (values ('humo_mae_min'), ('humo_mae_max')) u(k)
     where z.n >= (prm.p->>'humo_min')::int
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
    select u.k, lx.player_id, lx.match_id, u.v
      from lx cross join lateral (values ('mercado_max', lx.v, true), ('mercado_min', lx.v, true),
                                         ('mercado_subida', lx.d, lx.d > 0), ('mercado_caida', lx.d, lx.d < 0)) u(k, v, ok)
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

create or replace function public.record_events_calc()
returns table (key text, mo int, match_id uuid, season_id smallint, type text, value numeric, prev_value numeric,
               owners uuid[], displaced uuid[])
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  r record;
  v_key text;
  v_best numeric;
  v_own uuid[];
  v_past uuid[];  -- todos los que han sido dueños
  v_team boolean;
begin
  for r in
    with rw as materialized (
      select rr.*, d.dir, d.grain from public.record_rows rr join public.record_defs() d on d.key = rr.key
    ), ends as materialized (
      select distinct on (q.season_id) q.season_id, q.mo, q.match_id from rw q order by q.season_id, q.mo desc
    )
    select z.key k, z.mo, z.match_id mid, z.season_id sid, z.dir, z.sv,
           coalesce(array_agg(z.player_id order by z.player_id) filter (where z.player_id is not null), '{}') who
      from (select x.*, max(x.sv) over (partition by x.key, x.mo) top
              from (select rr.key, rr.player_id, rr.match_id, rr.mo, rr.season_id, rr.dir, rr.value * rr.dir sv
                      -- Un acumulado a 0 o negativo no es marca. Las medias vigentes ('A') no tienen historial.
                      from rw rr where rr.grain in ('P', 'R') or (rr.grain = 'H' and rr.value > 0)
                    union all
                    -- Temporada: solo las ya cerradas, con el total de cada jugador en su último partido.
                    select t.key, t.player_id, e.match_id, e.mo, t.season_id, t.dir, t.value * t.dir
                      from (select distinct on (rr.key, rr.player_id, rr.season_id) rr.* from rw rr where rr.grain = 'T'
                             order by rr.key, rr.player_id, rr.season_id, rr.mo desc) t
                      join ends e on e.season_id = t.season_id
                     where (t.dir = -1 or t.value > 0)
                       and (t.season_id is distinct from (select c.id from public.current_season() c)
                            or (select public.season_over()))) x) z
     where z.sv = z.top
     group by z.key, z.mo, z.match_id, z.season_id, z.dir, z.sv
     order by z.key, z.mo
  loop
    if v_key is distinct from r.k then v_key := r.k; v_best := null; v_own := '{}'; v_past := '{}'; end if;
    v_team := cardinality(r.who) = 0;
    prev_value := v_best * r.dir;
    displaced := '{}';
    if v_best is null then
      type := 'ESTABLISHED';
      v_own := r.who;
    elsif r.sv > v_best then
      type := case when v_team then 'BROKEN'
                   when r.who <@ v_own then 'SELF_IMPROVED'
                   when exists (select 1 from unnest(r.who) u(p) where u.p = any (v_past) and u.p <> all (v_own)) then 'RECAPTURED'
                   else 'BROKEN' end;
      displaced := array(select u.p from unnest(v_own) u(p) where u.p <> all (r.who) order by 1);
      v_own := r.who;
    elsif r.sv = v_best and (v_team or not r.who <@ v_own) then
      type := 'TIED';
      v_own := array(select u.p from unnest(v_own || r.who) u(p) group by 1 order by 1);
    else
      continue;
    end if;
    v_best := r.sv;
    v_past := v_past || v_own;
    key := r.k; mo := r.mo; match_id := r.mid; season_id := r.sid; value := r.sv * r.dir; owners := v_own;
    return next;
  end loop;
end $$;
revoke all on function public.record_events_calc() from public, anon, authenticated;

create or replace function public.record_book_json(p_live boolean) returns jsonb
language sql stable security definer set search_path = '' as $$
  with raw as materialized (
    select x.key k, x.player_id, x.match_id, x.mo, x.season_id, x.value, x.value * d.dir sv, d.dir, d.grain, d.minor,
           m.played_on, m.jornada
      from (select * from public.record_rows_calc() where p_live
            union all select * from public.record_rows where not p_live) x
      join public.record_defs() d on d.key = x.key
      join public.matches m on m.id = x.match_id
  ), open as (
    select c.id from public.current_season() c where not public.season_over()
  ), e as materialized (
    select raw.* from raw where raw.grain in ('P', 'R')
    union all
    -- Acumulados, medias y temporada: el total vigente de cada jugador (en 'T', uno por temporada).
    select z.* from (select distinct on (raw.k, raw.player_id, case when raw.grain = 'T' then raw.season_id end) raw.*
                       from raw where raw.grain in ('H', 'A', 'T')
                      order by raw.k, raw.player_id, case when raw.grain = 'T' then raw.season_id end, raw.mo desc) z
     where z.dir = -1 or z.value > 0
  ), pv as (
    select y.k, y.b, max(y.b) over (partition by y.k order by y.mo rows between unbounded preceding and 1 preceding) prev
      from (select e.k, e.mo, max(e.sv) b from e where e.grain in ('P', 'R') group by e.k, e.mo) y
  ), broken as (
    select pv.k, count(*) filter (where pv.prev is not null and pv.b > pv.prev)::int n from pv group by pv.k
  ), best as (
    select e.k, max(e.sv) b from e group by e.k
  ), hold as (
    select distinct on (e.k, coalesce(e.player_id, e.match_id)) e.*
      from e join best on best.k = e.k and e.sv = best.b
     order by e.k, coalesce(e.player_id, e.match_id), e.mo
  )
  select coalesce(jsonb_agg(q.j order by q.j->>'key'), '[]'::jsonb) from (
    select jsonb_build_object('key', h.k, 'dir', case when h.dir = 1 then 'max' else 'min' end, 'value', best.b * h.dir,
             'times_broken', broken.n,
             'holders', jsonb_agg(
               case when h.grain in ('H', 'A') then jsonb_build_object('player_id', h.player_id)
                    else jsonb_build_object('player_id', h.player_id, 'match_id', h.match_id,
                                            'jornada', h.jornada, 'played_on', h.played_on) end
               -- Temporada en curso: provisional (no da trofeos hasta season_over()).
               || case when h.grain = 'T' and h.season_id in (select open.id from open)
                       then '{"provisional":true}'::jsonb else '{}' end
               order by h.mo, h.player_id))
           || case when h.minor then jsonb_build_object('minor', true, 'label', bd.label, 'emoji', bd.emoji) else '{}' end j
      from hold h join best on best.k = h.k
      left join broken on broken.k = h.k
      left join public.badges bd on h.minor and bd.key = split_part(h.k, ':', 2)
     group by h.k, h.dir, h.grain, h.minor, bd.label, bd.emoji, best.b, broken.n
  ) q
$$;
revoke all on function public.record_book_json(boolean) from public, anon, authenticated;

-- = 0142 sin chapas ni temporada provisional.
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
       -- Ni las chapas (minor) ni la temporada sin certificar cuentan.
       and e->>'minor' is null and h->>'provisional' is null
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

-- = 0108 sin mejoras propias ni chapas.
create or replace function public.press_records_forma() returns void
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
     where c.id = 1 and e->>'times_broken' is not null and e->>'minor' is null
  loop
    if v_base->r.k is null then
      v_new := v_new || jsonb_build_object(r.k, r.v);  -- clave nueva: línea base sin noticia
    elsif (case when r.d = 'min' then r.v < (v_base->>r.k)::numeric else r.v > (v_base->>r.k)::numeric end) then
      -- Mejorar la marca propia no es noticia (spec §13.4): la base sube en silencio. Si por el camino hubo
      -- además un relevo (BROKEN/RECAPTURED) desde la última pasada, sí se publica.
      insert into public.news (event_key, kind, match_id, player_ids, params)
      select q.*
        from (values ('record:' || r.k || ':' || r.v, 'record', (r.h->0->>'match_id')::uuid,
              coalesce((select array_agg(distinct (x->>'player_id')::uuid) from jsonb_array_elements(r.h) x
                         where x->>'player_id' is not null), '{}'),
              jsonb_build_object('key', r.k, 'value', r.v, 'prev', (v_base->>r.k)::numeric, 'dir', r.d))
      ) q
       where not exists (select 1 from public.record_events s where s.key = r.k and s.type = 'SELF_IMPROVED'
                            and (case when r.d = 'min' then s.value < (v_base->>r.k)::numeric
                                      else s.value > (v_base->>r.k)::numeric end))
          or exists (select 1 from public.record_events s where s.key = r.k and s.type in ('BROKEN', 'RECAPTURED')
                        and (case when r.d = 'min' then s.value < (v_base->>r.k)::numeric
                                  else s.value > (v_base->>r.k)::numeric end))
      on conflict (event_key) do nothing;
      v_new := v_new || jsonb_build_object(r.k, r.v);
    end if;
  end loop;
  if v_new is distinct from v_base then
    update public.press_state set record_base = v_new where id; -- WHERE obligatorio (pg_safeupdate)
  end if;

  -- Forma: solo si se cerró algún partido desde la última pasada.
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

-- = 0142 forzando el recálculo de récords.
create or replace function public.phase_c_freeze() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_m date;
  v_j jsonb;
  v_fresh boolean := false;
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
    -- Récordman sale de record_events: se salta el TTL (el UPDATE toma el mismo bloqueo), o el mes quedaría congelado
    -- para siempre sin una marca recién batida. Una sola vez por llamada: el cálculo vale para todos los meses.
    if not v_fresh then
      update public.records_cache set at = '-infinity' where id = 1;
      perform public.records_cache_refresh();
      v_fresh := true;
    end if;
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
      from pg_temp.f143_old o
      full join (select e->>'key' k, (e->>'value')::numeric v, e->>'times_broken' is not null live
                   from public.records_cache c cross join jsonb_array_elements(c.j) e
                  where c.id = 1 and e->>'minor' is null) n on n.k = o.k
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
       and not exists (select 1 from pg_temp.f143_trophies x where x.player_id = p.id and x.key = v.key)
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
