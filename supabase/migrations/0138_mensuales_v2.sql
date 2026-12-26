-- RajitAPP 0138 (v1.0.38): premios mensuales v2 (spec 10, fase F3): catálogo de 40 categorías.
-- * Sin excepción de anonimato: perf_rows/form_series/badge_rows, datos públicos y resultados ya revelados (retos,
--   misiones, Humómetro, carta, trofeos, portadas). Ninguna tabla de votos, ni nº de votos o recibos. Los viajes
--   no se leen: Turista queda inactivo.
-- * month_awards (misma firma) añade status_by_key (desierto/inactivo + motivo) y top3; pelotazo/crack pasan a
--   mercado solo deportivo. Forma, DT y Humómetro exigen dos candidatos distintos.
-- * No mueve dinero. Los meses ya congelados no se recalculan (top3 vacío).
-- * Interna nueva dt_score; redefinidas month_params, month_awards, phase_c_freeze (= 0103 + top3) y
--   trophy_status_v4 (= 0130; la lista de negativos sale de month_params).
-- shortcut: retos y misiones sin resolver al congelar (plazo de informes) no cuentan; si molesta, esperar ese plazo.

create or replace function public.month_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":2,"min_floor":2,"min_share":0.5,"main_min_team_matches":2,"main_min_eligible":2,
   "regular_note":6,"dt_min":2,"humo_min":2,
   "badges":{"fantasma":"desaparecido","francotirador":"escopeta","bocachancla":"turra","mecha":"mecha_corta"},
   "off":{
    "nostradamus":"Todavía no hay porra.",
    "pitonisa":"Todavía no hay porra.",
    "fantasy_alto":"Todavía no hay Fantasy.",
    "fantasy_bajo":"Todavía no hay Fantasy.",
    "turista":"No se publica quién falta por viaje.",
    "recordman":"Llegará con los récords nuevos."},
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

-- S_DT = .50 PP + .25 DG + .15 V + .10 N en [0,100] (spec 08 / 10 §8.2) con los partidos dirigidos del periodo
-- (designación oficial: matches.coach_player_id). N = nota media del equipo por partido; sin notas, 50 neutral.
create function public.dt_score(p_from date, p_to date, p_min int)
returns table (player_id uuid, matches int, s numeric)
language sql stable security definer set search_path = '' as $$
  with nt as (select p.match_id, avg(p.score) note from public.perf_rows() p group by p.match_id)
  select m.coach_player_id, count(*)::int,
         0.50 * (100 * avg(case when m.goals_for > m.goals_against then 3
                                when m.goals_for = m.goals_against then 1 else 0 end) / 3)
         + 0.25 * least(100, greatest(0, 100 * (avg(m.goals_for - m.goals_against) + 5) / 10))
         + 0.15 * (100.0 * count(*) filter (where m.goals_for > m.goals_against) / count(*))
         + 0.10 * coalesce(100 * (avg(nt.note) + 2) / 12, 50)
    from public.matches m left join nt on nt.match_id = m.id
   where m.published and m.finished and not m.cancelled and m.coach_player_id is not null
     and m.goals_for is not null and m.goals_against is not null
     and m.played_on >= coalesce(p_from, '-infinity'::date) and m.played_on <= coalesce(p_to, 'infinity'::date)
   group by m.coach_player_id
  having count(*) >= p_min
$$;
revoke execute on function public.dt_score(date, date, int) from public, anon, authenticated;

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
    union all select 'saco', ch.l, count(*)::numeric from ch group by ch.l
    union all select 'agente', mi.player_id, sum(mi.xp)::numeric from mi where mi.state = 'completed' group by mi.player_id
    union all select 'mortadelo', mi.player_id, count(*)::numeric from mi where mi.state = 'failed' group by mi.player_id
    union all
    select 'coleccionista', t.player_id, count(*)::numeric from public.player_trophies t
     where (t.unlocked_at at time zone 'Europe/Madrid')::date between v_from and v_to group by t.player_id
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

alter table public.month_award_results add column top3 jsonb not null default '[]'::jsonb; -- [{player_id, rank}]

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
    v_j := public.month_awards(v_m);
    if v_j->>'status' = 'final' then
      insert into public.month_award_results (month, awards, top3, last_match)
      values (v_m, coalesce(v_j->'awards', '[]'::jsonb), coalesce(v_j->'top3', '[]'::jsonb),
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

create or replace function public.trophy_status_v4(p_player uuid)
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
    -- 0130: no hay matrícula (ni perfeccionista) si alguno de los objetivos es trivial.
    select x.season_id, sw.si, x.completed, x.valid,
           case when not exists (select 1 from gl where gl.season_id = x.season_id and gl.difficulty = 'trivial')
                then x.grade end grade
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
    -- neg = premios negativos del mes (month_params): no cuentan para acaparador/coleccionista.
    select mo.k, mo.month, mi.rn, gi.n, (select sw.id from sw where mo.month >= sw.lo and mo.month < sw.hi) sid,
           mo.k in (select c->>'key' from jsonb_array_elements(public.month_params()->'catalog') c
                     where (c->>'neg')::boolean) neg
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
