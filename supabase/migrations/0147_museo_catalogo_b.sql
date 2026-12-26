-- RajitAPP 0147 (v1.0.47): Museo v2, catálogo B (spec 08 §11, fase F12): 16 premios de módulos, todos honoríficos.
-- * Retos, misiones (solo desclasificadas), trofeos, cartas, prensa, Humómetro, objetivos (solo liquidados) y récords.
-- * Sin excepción de anonimato: ninguna tabla de votos ni nº de votos. Coleccionista no cuenta los trofeos derivados
--   del voto propio (chupapollas, saco_boxeo, diana) ni los meta (caza_tesoros, cristobal_colon, el_antiheroe).
-- * Fuera: Nostradamus, Pitonisa y Fantasy (sin módulo), Mala Prensa (sin polaridad), Rey del Vestuario y Enemigo Público
--   (ya son trofeos).
-- * No mueve dinero ni toca temporadas ya certificadas.
-- * Redefinidas (cuerpo de 0146): museum_params, museum_compute y certify_season. Mismas firmas y grants.

create or replace function public.museum_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"version":3,"min_pct":0.5,"min_matches":5,"podium":3,"group":7,"max_nominees":5,"dt_min":5,"half_min":5,"form_min":5,"ch_min":5,"mi_min":10,"humo_min":5,"goal_min":3,"goal_full":5,
    "regular_note":6,"cards":{"yellow":1,"red":3},
    "off":{"turista_ano":"No se publica quién falta por viaje."},
    "pairs":["el_diamante","wallapop","carta_oro","carta_carton","oraculo_ano","humo_ano","matricula_honor","repetidor_ano","pizarra_oro","pizarra_carton","hombre_moda_ano","congelado_ano","metronomo","montana_rusa"],
    "badge_awards":{"killer_oro":"killer","mago_oro":"mago","muro_oro":"muro","guardiola_oro":"masterclass","pulmon_oro":"pulmon",
      "mesias":"salvador","companero_ideal":"equipo","pulpo_oro":"pulpo","manos_oro":"manos_hierro",
      "animador_ano":"animador","mediocentro_decorativo":"inofensivo","bota_hormigon":"dos_zurdos",
      "coladero_oro":"coladero","fantasma_oro":"desaparecido","escopeta_oro":"escopeta","bateria_chino":"fundido",
      "guante_mantequilla":"mantequilla","bocachancla_oro":"turra","mecha_oro":"mecha_corta",
      "desastre_ano":"vaya_dia_chapa"},
    "fame":["balon_oro","balon_plata","balon_bronce","bota_oro","guante_seda","rey_mvp","dandy_oro","el_diamante",
      "pelotazo_anual","el_regular","el_incondicional","fair_play","pizarra_oro","revelacion","iman_oro","killer_oro",
      "mago_oro","muro_oro","guardiola_oro","pulmon_oro","mesias","companero_ideal","pulpo_oro","manos_oro",
      "animador_ano","hombre_moda_ano","fenix_forma","metronomo","milagro_forma","enchufado","los_7_magnificos",
      "campeon_retos","cara_a_cara","agente_ano","maestro_legendarias","coleccionista_ano","carta_oro","album_ano","portada_ano",
      "oraculo_ano","matricula_honor","rey_records"],
    "shame":["balon_plomo","balon_madera","balon_carton","cono_oro","wallapop","crack_temporada","fraude_anual",
      "calientabanquillos","carnicero_ano","bocazas","agente_doble_ano","punto_fuga","el_generoso","ruleta_rusa",
      "pizarra_carton","intermitente","iman_mierda","mediocentro_decorativo","bota_hormigon","coladero_oro",
      "fantasma_oro","escopeta_oro","bateria_chino","guante_mantequilla","bocachancla_oro","mecha_oro","desastre_ano",
      "congelado_ano","titanic_forma","montana_rusa","paciente_cronico","los_7_jinetes",
      "diana_retos","agente_practicas","carta_carton","humo_ano","repetidor_ano"],
    "sort":["bota_oro","guante_seda","rey_mvp","dandy_oro","el_diamante","pelotazo_anual","el_regular","el_incondicional",
      "fair_play","pizarra_oro","revelacion","cono_oro","wallapop","crack_temporada","fraude_anual","calientabanquillos",
      "carnicero_ano","bocazas","agente_doble_ano","punto_fuga","el_generoso","ruleta_rusa","pizarra_carton",
      "intermitente","killer_oro","mago_oro","muro_oro","guardiola_oro","pulmon_oro","mesias","companero_ideal",
      "pulpo_oro","manos_oro","animador_ano","iman_oro","mediocentro_decorativo","bota_hormigon","coladero_oro",
      "fantasma_oro","escopeta_oro","bateria_chino","guante_mantequilla","bocachancla_oro","mecha_oro","desastre_ano",
      "iman_mierda","hombre_moda_ano","fenix_forma","metronomo","milagro_forma","enchufado","congelado_ano",
      "titanic_forma","montana_rusa","paciente_cronico","campeon_retos","diana_retos","cara_a_cara","agente_ano","agente_practicas",
      "maestro_legendarias","coleccionista_ano","carta_oro","carta_carton","album_ano","portada_ano","oraculo_ano","humo_ano",
      "matricula_honor","repetidor_ano","rey_records","los_7_magnificos","los_7_jinetes","balon_carton","balon_madera",
      "balon_bronce","balon_plata","balon_plomo","balon_oro"],
    "finale":["los_7_magnificos","los_7_jinetes","balon_carton","balon_madera","balon_bronce","balon_plata","balon_plomo",
      "balon_oro"],
    "legends":{"leyenda_club":100,"bicentenario":200,"centenario_gol":100,"maestro_pase":100,"elegido_eterno":25,"dandy_legendario":25,
      "leyenda_banquillo":25,"dinastia_oro":3,"patrimonio_club":5,"inmortal":10,"cono_honorifico":25,"patrimonio_fracaso":3,
      "antifutbolista":250,"agente_doble":10,"enemigo_penalti":10,"carnicero":10,"maldicion_eterna":10},
    "legend_shame":["cono_honorifico","patrimonio_fracaso","antifutbolista","agente_doble","enemigo_penalti","carnicero","maldicion_eterna"]}'::jsonb
$$;
revoke execute on function public.museum_params() from public, anon, authenticated;

-- Ganadores y nominados de los premios automáticos. Nominados ordenados por player_id (nunca por métrica).
create or replace function public.museum_compute(p_season int)
returns table (award_key text, winner_ids uuid[], nominee_ids uuid[], metric numeric)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.museum_params() p),
  w as materialized (select * from public.season_window(p_season)),
  ok as materialized (select pl.id from public.players pl where pl.active and not pl.pending and pl.user_id is not null),
  gs as materialized (
    select g.player_id, g.matches, g.avg_score, g.n, g.p, g.c, g.s
      from w cross join prm cross join lateral public.global_score(w.d_from, w.d_to) g
      join ok on ok.id = g.player_id
     where g.matches >= greatest((prm.p->>'min_matches')::int, ceil((prm.p->>'min_pct')::numeric * w.team_matches))
  ),
  pv as materialized (  -- temporada anterior con sus propias notas mínimas (vacío en la primera)
    select g.player_id, g.avg_score
      from w cross join prm cross join lateral public.season_window(w.prev_season) pw
      cross join lateral public.global_score(pw.d_from, pw.d_to) g
     where g.matches >= (prm.p->>'half_min')::int
  ),
  kk as (select least((prm.p->>'podium')::int, count(gs.player_id)::int / 2) k, least((prm.p->>'group')::int, count(gs.player_id)::int / 2) g,
                count(gs.player_id)::int / 2 h
           from prm left join gs on true group by prm.p),
  -- Clasificación única: cada extremo solo usa su mitad. e = último puesto del bloque empatado; el bloque que cruza la
  -- mitad (o no cabe en el grupo) queda fuera, así nadie está en los dos extremos y un empate total es desierto.
  fame as (
    select x.*, x.rk + count(*) over (partition by x.rk) - 1 e
      from (select gs.player_id, gs.s, rank() over (order by gs.s desc, gs.n desc, gs.p desc, gs.c desc) rk from gs) x),
  shame as (
    select x.*, x.rk + count(*) over (partition by x.rk) - 1 e
      from (select gs.player_id, gs.s, rank() over (order by gs.s, gs.n, gs.p, gs.c) rk from gs) x),
  mag as (select f.player_id from fame f, kk where f.e <= kk.g),
  jin as (select f.player_id from shame f, kk where f.e <= kk.g),
  tmw as materialized (
    select m.id, m.played_on,
           case when row_number() over (order by m.played_on, m.jornada nulls last, m.id) <= count(*) over () / 2 then 1 else 2 end half
      from public.matches m, w
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
       and m.played_on between w.d_from and w.d_to
  ),
  sr as materialized (select s.* from public.stat_rows() s join tmw on tmw.id = s.match_id join ok on ok.id = s.target_id),
  rep as materialized (select r.* from public.match_reports r join tmw on tmw.id = r.match_id join ok on ok.id = r.player_id),
  pr as materialized (select x.* from public.perf_rows() x join tmw on tmw.id = x.match_id),
  pj as materialized (
    select a.player_id, count(*)::int pj, min(tmw.played_on) first_on
      from public.attendance a join tmw on tmw.id = a.match_id
     where a.role = 'played' group by a.player_id
  ),
  ml as materialized (
    select distinct on (l.player_id) l.player_id, l.value_after
      from public.market_ledger(null) l, w
     where l.played_on <= w.d_to
     order by l.player_id, l.played_on desc, l.jornada desc nulls first, l.match_id desc
  ),
  ge as materialized (  -- objetivos de ESTA temporada ya pagados: fuera, para que recertificar no cambie la foto
    select g.player_id, sum(g.d) d from (
      select x.player_id, x.total d from public.season_goal_settlements x where x.season_id = p_season and not x.paid_separately
      union all
      select x.player_id, x.amount from public.season_goal_payments x where x.season_id = p_season) g
     group by g.player_id
  ),
  dt as materialized (
    select d.player_id, round(d.s, 6) s
      from w cross join prm cross join lateral public.dt_score(w.d_from, w.d_to, (prm.p->>'dt_min')::int) d
      join ok on ok.id = d.player_id
  ),
  br as materialized (select b.target_id, b.badge_key, b.n from public.badge_rows() b join tmw on tmw.id = b.match_id join ok on ok.id = b.target_id),
  ms as materialized (  -- solo mercado deportivo: sin retos, misiones, objetivos, Humómetro ni premios
    select x.player_id, sum(x.delta) v from public.market_moves_sport(null) x
      join tmw on tmw.id = x.match_id join ok on ok.id = x.player_id group by x.player_id
  ),
  -- Revelación y Fraude: mitades en la primera temporada; después, frente a la anterior. Nunca se mezclan.
  dn as (
    select z.player_id, round(z.b - z.a, 6) d from (
      select pr.player_id, avg(pr.score) filter (where tmw.half = 1) a, avg(pr.score) filter (where tmw.half = 2) b
        from pr join tmw on tmw.id = pr.match_id join gs on gs.player_id = pr.player_id cross join w cross join prm
       where w.prev_season is null
       group by pr.player_id, prm.p
      having count(*) filter (where tmw.half = 1) >= (prm.p->>'half_min')::int
         and count(*) filter (where tmw.half = 2) >= (prm.p->>'half_min')::int
      union all
      select gs.player_id, pv.avg_score, gs.avg_score from gs join pv on pv.player_id = gs.player_id) z
  ),
  -- Forma: solo snapshots consolidados (f no nula) de la temporada, mínimo form_min.
  fs as materialized (
    select x.player_id, x.ord, x.f, x.r, x.hab,
           count(*) over (partition by x.player_id) cnt
      from (select f.player_id, f.ord, f.f, f.r,
                   -- nivel habitual = media de R anterior a la ventana de 5, con 5 partidos (como habitual en 0137)
                   case when count(*) over prev >= 5 then avg(f.r) over prev end hab
              from public.form_series() f join tmw on tmw.id = f.match_id join gs on gs.player_id = f.player_id
            window prev as (partition by f.player_id order by f.ord rows between unbounded preceding and 5 preceding)) x
     where x.f is not null
  ),
  fa as (
    select fs.player_id, round(avg(fs.f), 6) af, round(stddev_pop(fs.r), 6) sr, round(max(fs.f - fs.hab), 6) up,
           round((array_agg(fs.f order by fs.ord desc))[1] - (array_agg(fs.f order by fs.ord))[1], 6) d
      from fs cross join prm where fs.cnt >= (prm.p->>'form_min')::int group by fs.player_id
  ),
  st as (  -- racha más larga de partidos seguidos con F alta o baja
    select q.k, q.player_id, max(q.n) n from (
      select z.k, z.player_id, count(*) n from (
        select x.k, fs.player_id, x.hit, fs.ord - row_number() over (partition by x.k, x.hit, fs.player_id order by fs.ord) isl
          from fs cross join prm
          cross join lateral (values ('enchufado', fs.f >= 75), ('paciente_cronico', fs.f < 35)) x(k, hit)
         where fs.cnt >= (prm.p->>'form_min')::int) z
       where z.hit group by z.k, z.player_id, z.isl) q
     group by q.k, q.player_id
  ),
  -- Módulos (F12). Ninguno lee votos: retos y Humómetro salen de agregados ya publicados; misiones, solo desclasificadas.
  cr as materialized (
    select c.player_id, c.result from public.challenge_player_rows() c
      join tmw on tmw.id = c.match_id join ok on ok.id = c.player_id
     where c.result in ('win', 'draw', 'loss')
  ),
  mi as materialized (
    select r.player_id, r.state, r.difficulty, r.xp from public.mission_results(null) r
      join tmw on tmw.id = r.match_id join ok on ok.id = r.player_id
     where r.revealed and r.state in ('completed', 'failed')
  ),
  csj as materialized (select public.card_series_json() j),  -- la serie de cartas es cara: una sola vez
  card as (  -- carta base al cierre: la última de la temporada
    select distinct on (c.player_id) c.player_id, c.overall
      from w cross join csj cross join lateral jsonb_to_recordset(csj.j) c(player_id uuid, played_on date, ord int, overall numeric)
      join gs on gs.player_id = c.player_id
     where c.played_on between w.d_from and w.d_to
     order by c.player_id, c.ord desc
  ),
  humo as materialized (
    select h.player_id, h.mae, h.n from prm cross join lateral public.humo_stats(p_season::smallint) h
      join ok on ok.id = h.player_id
     where h.n >= (prm.p->>'humo_min')::int
  ),
  goals as (  -- solo objetivos liquidados; mérito = cumplidos / válidos, nunca el dinero
    select s.player_id, s.completed, s.valid, s.completed::numeric / s.valid r
      from prm cross join public.season_goal_settlements s join ok on ok.id = s.player_id
     where s.season_id = p_season and s.valid >= (prm.p->>'goal_min')::int
  ),
  news as (  -- portadas de la prensa semanal
    select u.pid, i.id from w cross join public.press_issues i
      join public.press_issue_items it on it.issue_id = i.id and it.ord = 1
      join public.news n on n.id = it.news_id and n.status = 'published'
      cross join lateral unnest(n.player_ids) u(pid)
      join ok on ok.id = u.pid
     where i.issue_type = 'ordinaria' and i.state = 'published' and i.week_start between w.d_from and w.d_to
  ),
  -- (clave, jugador, orden: mayor gana, desempate: mayor gana, valor público)
  cnt (k, pid, x, tb, v) as (
    select 'bota_oro', rep.player_id, sum(rep.goals)::numeric, 0::numeric, sum(rep.goals)::numeric
      from rep group by rep.player_id having sum(rep.goals) > 0
    union all
    select 'guante_seda', rep.player_id, sum(rep.assists), 0, sum(rep.assists)
      from rep group by rep.player_id having sum(rep.assists) > 0
    union all
    select 'rey_mvp', sr.target_id, count(*) filter (where sr.mvp), 0, count(*) filter (where sr.mvp)
      from sr group by sr.target_id having count(*) filter (where sr.mvp) > 0
    union all
    select 'dandy_oro', sr.target_id, count(*) filter (where sr.dandy), 0, count(*) filter (where sr.dandy)
      from sr group by sr.target_id having count(*) filter (where sr.dandy) > 0
    union all
    select 'cono_oro', sr.target_id, count(*) filter (where sr.vaya_dia), 0, count(*) filter (where sr.vaya_dia)
      from sr group by sr.target_id having count(*) filter (where sr.vaya_dia) > 0
    union all
    select 'iman_oro', sr.target_id, sum(sr.pos_badges), 0, sum(sr.pos_badges)
      from sr group by sr.target_id having sum(sr.pos_badges) > 0
    union all
    select 'iman_mierda', sr.target_id, sum(sr.neg_badges), 0, sum(sr.neg_badges)
      from sr group by sr.target_id having sum(sr.neg_badges) > 0
    union all
    select 'el_regular', gs.player_id, round(100.0 * count(*) filter (where pr.score >= (prm.p->>'regular_note')::numeric) / count(*), 2),
           count(*), round(100.0 * count(*) filter (where pr.score >= (prm.p->>'regular_note')::numeric) / count(*), 2)
      from gs join pr on pr.player_id = gs.player_id cross join prm
     group by gs.player_id, prm.p having count(*) filter (where pr.score >= (prm.p->>'regular_note')::numeric) > 0
    union all
    select 'el_incondicional', gs.player_id, round(100.0 * pj.pj / d.n, 2), pj.pj, round(100.0 * pj.pj / d.n, 2)
      from gs join pj on pj.player_id = gs.player_id
      cross join lateral (select count(*) n from tmw where tmw.played_on >= pj.first_on) d
    union all
    select 'fair_play', gs.player_id, -round(sum(c.pts) / count(*), 6), count(*), round(sum(c.pts) / count(*), 2)
      from gs join rep on rep.player_id = gs.player_id cross join prm
      cross join lateral (select rep.yellow_cards * (prm.p#>>'{cards,yellow}')::numeric
                                 + rep.red_card::int * (prm.p#>>'{cards,red}')::numeric pts) c
     group by gs.player_id, prm.p having count(*) >= (prm.p->>'min_matches')::int
    union all
    select 'ruleta_rusa', gs.player_id, sum(c.pts), count(*), sum(c.pts)
      from gs join rep on rep.player_id = gs.player_id cross join prm
      cross join lateral (select rep.yellow_cards * (prm.p#>>'{cards,yellow}')::numeric
                                 + rep.red_card::int * (prm.p#>>'{cards,red}')::numeric pts) c
     group by gs.player_id, prm.p having count(*) >= (prm.p->>'min_matches')::int and sum(c.pts) > 0
    union all
    -- ponytail: restar lo pagado es aproximado si el ledger tocó el suelo de 0 €.
    select 'el_diamante', gs.player_id, v.x, 0, v.x
      from gs left join ml on ml.player_id = gs.player_id left join ge on ge.player_id = gs.player_id
      cross join lateral (select coalesce(ml.value_after, 100) - coalesce(ge.d, 0) x) v
    union all
    select 'wallapop', gs.player_id, -v.x, 0, v.x
      from gs left join ml on ml.player_id = gs.player_id left join ge on ge.player_id = gs.player_id
      cross join lateral (select coalesce(ml.value_after, 100) - coalesce(ge.d, 0) x) v
    union all
    select 'pizarra_oro', dt.player_id, dt.s, 0, round(dt.s, 2) from dt
    union all
    select 'pizarra_carton', dt.player_id, -dt.s, 0, round(dt.s, 2) from dt
    union all
    select 'revelacion', dn.player_id, dn.d, 0, round(dn.d, 2) from dn where dn.d > 0
    union all
    select 'fraude_anual', dn.player_id, -dn.d, 0, round(dn.d, 2) from dn where dn.d < 0
    union all
    select 'pelotazo_anual', ms.player_id, ms.v, 0, ms.v from ms where ms.v > 0
    union all
    select 'crack_temporada', ms.player_id, -ms.v, 0, ms.v from ms where ms.v < 0
    union all
    select 'calientabanquillos', a.player_id, count(*), 0, count(*)
      from public.attendance a join tmw on tmw.id = a.match_id join ok on ok.id = a.player_id
     where a.role = 'played' and not a.starter
       and exists (select 1 from public.attendance s where s.match_id = a.match_id and s.starter)
     group by a.player_id
    union all
    select u.k, rep.player_id, sum(u.n), 0, sum(u.n)
      from rep cross join lateral (values
        ('carnicero_ano', (rep.red_card and rep.red_reason is not distinct from 'patada')::int),
        ('bocazas', (rep.red_card and rep.red_reason is not distinct from 'hablar')::int),
        ('agente_doble_ano', rep.own_goals::int), ('punto_fuga', rep.pen_missed::int), ('el_generoso', rep.pen_committed::int)) u(k, n)
     group by u.k, rep.player_id having sum(u.n) > 0
    union all
    select 'intermitente', gs.player_id, round(stddev_pop(pr.score), 6), 0, round(stddev_pop(pr.score), 2)
      from gs join pr on pr.player_id = gs.player_id group by gs.player_id having round(stddev_pop(pr.score), 6) > 0
    union all
    select bk.key, br.target_id, sum(br.n), 0, sum(br.n)
      from prm cross join lateral jsonb_each_text(prm.p->'badge_awards') bk join br on br.badge_key = bk.value
     group by bk.key, br.target_id having sum(br.n) > 0
    union all  -- métricas de forma en enteros, como 0137: con decimales se podría despejar el nº de valoraciones
    select u.k, fa.player_id, u.x, 0, round(u.v)
      from fa cross join lateral (values ('hombre_moda_ano', fa.af, fa.af), ('congelado_ano', -fa.af, fa.af), ('fenix_forma', fa.d, fa.d),
        ('titanic_forma', -fa.d, fa.d), ('metronomo', -fa.sr, fa.sr), ('montana_rusa', fa.sr, fa.sr), ('milagro_forma', fa.up, fa.up)) u(k, x, v)
     where u.x > 0 or u.k in ('hombre_moda_ano', 'congelado_ano', 'metronomo', 'montana_rusa')
    union all
    select st.k, st.player_id, st.n, 0, st.n from st
    union all
    select u.k, cr.player_id, count(*), 0, count(*)
      from cr cross join lateral (values ('campeon_retos', 'win'), ('diana_retos', 'loss')) u(k, result)
     where cr.result = u.result group by u.k, cr.player_id
    union all
    select 'cara_a_cara', cr.player_id, round(100.0 * count(*) filter (where cr.result = 'win') / count(*), 2), count(*),
           round(100.0 * count(*) filter (where cr.result = 'win') / count(*), 2)
      from cr cross join prm group by cr.player_id, prm.p
     having count(*) >= (prm.p->>'ch_min')::int and count(*) filter (where cr.result = 'win') > 0
    union all
    select 'agente_ano', mi.player_id, sum(mi.xp), 0, sum(mi.xp)
      from mi where mi.state = 'completed' group by mi.player_id having sum(mi.xp) > 0
    union all
    select 'agente_practicas', mi.player_id, -round(100.0 * count(*) filter (where mi.state = 'completed') / count(*), 2), count(*),
           round(100.0 * count(*) filter (where mi.state = 'completed') / count(*), 2)
      from mi cross join prm group by mi.player_id, prm.p having count(*) >= (prm.p->>'mi_min')::int
    union all
    select 'maestro_legendarias', mi.player_id, count(*), 0, count(*)
      from mi where mi.state = 'completed' and mi.difficulty = 'legendaria' group by mi.player_id
    union all
    -- Sin trofeos derivados del voto propio ni metas sobre el total: el recuento delataría cómo votó.
    select 'coleccionista_ano', t.player_id, count(distinct t.trophy_key), 0, count(distinct t.trophy_key)
      from w cross join public.player_trophies t join ok on ok.id = t.player_id
     where (t.unlocked_at at time zone 'Europe/Madrid')::date between w.d_from and w.d_to
       and t.trophy_key not in ('chupapollas', 'saco_boxeo', 'diana', 'caza_tesoros', 'cristobal_colon', 'el_antiheroe')
     group by t.player_id
    union all
    select u.k, card.player_id, u.x, 0, round(card.overall)
      from card cross join lateral (values ('carta_oro', card.overall), ('carta_carton', -card.overall)) u(k, x)
    union all
    select 'album_ano', e.player_id, count(distinct e.edition), 0, count(distinct e.edition)
      from w cross join csj cross join lateral public.card_editions_from(csj.j) e join ok on ok.id = e.player_id
     where e.played_on between w.d_from and w.d_to group by e.player_id
    union all
    select 'portada_ano', news.pid, count(distinct news.id), 0, count(distinct news.id) from news group by news.pid
    union all
    select u.k, humo.player_id, u.x, 0, humo.mae
      from humo cross join lateral (values ('oraculo_ano', -humo.mae), ('humo_ano', humo.mae)) u(k, x)
    union all
    select 'matricula_honor', goals.player_id, goals.r, goals.completed, goals.completed
      from goals where goals.completed > 0
    union all
    select 'repetidor_ano', goals.player_id, -goals.completed, 0, goals.completed
      from goals cross join prm where goals.valid >= (prm.p->>'goal_full')::int
    union all
    -- = recordman mensual (0142): definiciones distintas batidas; sin primeras marcas, empates ni mejoras propias.
    select 'rey_records', u.pid, count(distinct x.key), 0, count(distinct x.key)
      from (select e.*, lag(e.owners) over (partition by e.key order by e.mo) old from public.record_events e) x
      join tmw on tmw.id = x.match_id
      join public.record_defs() d on d.key = x.key and not d.neg and not d.minor
      cross join lateral unnest(x.owners) u(pid)
      join ok on ok.id = u.pid
     where x.type in ('BROKEN', 'RECAPTURED') and u.pid <> all (coalesce(x.old, '{}'))
     group by u.pid
  ),
  -- Premios con reverso (pairs): si todos los candidatos empatan (o solo hay uno), los dos desiertos.
  rk as (
    select c.*, rank() over (partition by c.k order by c.x desc, c.tb desc) r
      from (select cnt.*, min(cnt.x) over (partition by cnt.k) lo, max(cnt.x) over (partition by cnt.k) hi from cnt) c cross join prm
     where c.lo <> c.hi or not (prm.p->'pairs') ? c.k
  ),
  agg as (
    select rk.k, count(*) filter (where rk.r = 1) nw, count(*) filter (where rk.r <= 3) nn,
           array_agg(rk.pid order by rk.pid) filter (where rk.r = 1) w1,
           array_agg(rk.pid order by rk.pid) filter (where rk.r <= 3) n3,
           max(rk.v) filter (where rk.r = 1) mv
      from rk group by rk.k
  ),
  res (k, w, nom, mv) as (
    select agg.k,
           agg.w1,
           case when agg.nn <= (prm.p->>'max_nominees')::int then agg.n3 end,
           agg.mv
      from agg cross join prm
    union all  -- balones de la fama: posición 1/2/3 si cabe en el podio k (con 1,1,3 la plata queda desierta)
    select b.k,
           array_agg(f.player_id order by f.player_id) filter (where f.rk = b.pos and b.pos <= kk.k and f.e <= kk.h),
           array_agg(f.player_id order by f.player_id) filter (where f.rk <= kk.k and f.e <= kk.h),
           round(max(f.s) filter (where f.rk = b.pos and b.pos <= kk.k and f.e <= kk.h))
      from (values ('balon_oro', 1), ('balon_plata', 2), ('balon_bronce', 3)) b(k, pos)
      cross join kk left join fame f on true
     group by b.k
    union all  -- balones de la vergüenza, sin el podio de la fama
    select b.k,
           array_agg(f.player_id order by f.player_id) filter (where f.rk = b.pos and b.pos <= kk.k and f.e <= kk.h),
           array_agg(f.player_id order by f.player_id) filter (where f.rk <= kk.k and f.e <= kk.h),
           round(max(f.s) filter (where f.rk = b.pos and b.pos <= kk.k and f.e <= kk.h))
      from (values ('balon_plomo', 1), ('balon_madera', 2), ('balon_carton', 3)) b(k, pos)
      cross join kk left join shame f on true
     group by b.k
    union all
    select 'los_7_magnificos', array_agg(mag.player_id order by mag.player_id), array_agg(mag.player_id order by mag.player_id), null::numeric
      from mag
    union all
    select 'los_7_jinetes', array_agg(jin.player_id order by jin.player_id), array_agg(jin.player_id order by jin.player_id), null::numeric
      from jin
  )
  -- Nominados que coinciden con los ganadores (o menos de 2) los adelantarían antes de la gala: '{}'.
  select k.key, coalesce(res.w, '{}'::uuid[]),
         case when cardinality(res.nom) >= 2 and res.nom is distinct from coalesce(res.w, '{}'::uuid[])
              then res.nom else '{}'::uuid[] end,
         case when cardinality(coalesce(res.w, '{}'::uuid[])) > 0 then res.mv end
    from prm cross join lateral jsonb_array_elements_text((prm.p->'fame') || (prm.p->'shame')) k(key)
    left join res on res.k = k.key
$$;
revoke execute on function public.museum_compute(int) from public, anon, authenticated;

create or replace function public.certify_season(p_season int) returns int
language plpgsql security definer set search_path = '' as $$
declare
  v_w record;
  v_n int;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  perform 1 from public.seasons s where s.id = p_season for update;
  if not found then raise exception 'Esa temporada no existe.'; end if;
  select * into v_w from public.season_window(p_season);
  -- La ventana debe estar cerrada: con la última temporada abierta (hasta infinity) los partidos futuros cambiarían
  -- el palmarés certificado. goal_settle (0102) usa el mismo criterio.
  if v_w.d_to = 'infinity'::date or v_w.d_to >= current_date then
    raise exception 'Crea antes la temporada siguiente.';
  end if;
  if v_w.ends_on >= current_date or exists (
       select 1 from public.matches m
        where not m.cancelled and m.played_on between v_w.d_from and v_w.d_to
          and (not m.finished or m.voting_closes_at > now())) then
    raise exception 'La temporada aún no ha terminado.';
  end if;
  if exists (select 1 from public.season_award_results r where r.season_id = p_season and r.revealed_at is not null) then
    raise exception 'El Museo de esa temporada ya está publicado.';
  end if;
  -- Último mes congelado (y pagado) antes de la foto de mercado. Si falla, no se certifica.
  perform public.phase_c_freeze();
  perform public.records_cache_refresh();
  -- Antes de calcular: el trigger de la certificación liquida los objetivos (matrícula y repetidor).
  insert into public.museum_certifications (season_id, certified_at, certified_by)
  values (p_season, now(), public.me())
  on conflict (season_id) do update set certified_at = excluded.certified_at, certified_by = excluded.certified_by;
  delete from public.season_award_results r where r.season_id = p_season and r.source = 'auto';
  insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, metric, sort, shame)
  -- Los votados van desde 510 (0101): el bloque final (finale) siempre detrás, con el Plomo y el Oro al cierre.
  select p_season, c.award_key, 'auto', c.winner_ids, c.nominee_ids, c.metric, coalesce(o.ord::int * 5, 999)
           + case when (public.museum_params()->'finale') ? c.award_key then 600 else 0 end,
         c.award_key in (select jsonb_array_elements_text(public.museum_params()->'shame'))
    from public.museum_compute(p_season) c
    left join jsonb_array_elements_text(public.museum_params()->'sort') with ordinality o(key, ord) on o.key = c.award_key;
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke execute on function public.certify_season(int) from public, anon, authenticated;
grant execute on function public.certify_season(int) to authenticated;
