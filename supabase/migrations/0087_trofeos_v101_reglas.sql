-- Trofeos v1.0.1: cuerpo real de la interna trophy_status_v2 (misma firma que el stub de 0086).
-- Temporada completa (0078), sin año. Interna: sin grant, solo la llama my_trophies.
-- Anonimato: no lee ballots, award_votes ni private.*; los premios salen de stat_rows()
-- (k >= 3, votación cerrada). Nada de en vivo. ratings solo se lee en el CTE rt: notas y chapas
-- recibidas por p_player (kind player) en partidos de sr (k >= 3, votación cerrada), sin autor,
-- id, comment_key ni orden, y a la lógica solo salen agregados por partido.
--
-- Orden canónico de "consecutivos": played_on, jornada nulls last, id, sobre partidos publicados y
-- terminados. Rachas: run = posición - última posición sin la condición (una pasada de ventana).
-- Informe que falta = 0.
--
-- Patrón para las siguientes tandas: añadir un CTE de familia (que lea de sr/pm/rep/led) y sus
-- pares ('key', bool) al bloque values. Las keys que no estén en values salen ok = false.
create or replace function public.trophy_status_v2(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with sr as materialized (
    select * from public.stat_rows()
  ), led as materialized (
    -- Mercado (tanda 5). Sin referencias no se evalúa.
    select * from public.market_ledger(null) l where l.player_id = p_player
  ), gm as (
    -- Partidos de la temporada en orden canónico; lineup = hay alguien que jugó.
    select m.id, m.goals_for, m.goals_against,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id) rn,
           exists (select 1 from public.attendance a where a.match_id = m.id and a.role = 'played') lineup,
           exists (select 1 from public.attendance a where a.match_id = m.id and a.starter) has_starters
      from public.matches m where m.published and m.finished
  ), rep as (
    -- Informes propios en partidos publicados y terminados.
    select r.* from public.match_reports r join gm on gm.id = r.match_id where r.player_id = p_player
  ), pm as (
    -- Partidos jugados por el jugador, en orden, con informe (0 si falta) y premios de stat_rows.
    select gm.id match_id, gm.rn, gm.goals_against, gm.has_starters, a.goalkeeper, a.starter,
           row_number() over (order by gm.rn) prn,
           coalesce(rep.goals, 0) goals, coalesce(rep.assists, 0) assists, coalesce(rep.own_goals, 0) own_goals,
           coalesce(rep.yellow_cards, 0) yellows, coalesce(rep.red_card, false) red,
           coalesce(rep.goals_conceded, 0) conceded,
           coalesce(s.mvp, false) mvp, coalesce(s.vaya_dia, false) vaya_dia
      from gm join public.attendance a on a.match_id = gm.id and a.player_id = p_player and a.role = 'played'
      left join rep on rep.match_id = gm.id
      left join sr s on s.match_id = gm.id and s.target_id = p_player
  ), pm_run as (
    -- Racha que acaba en cada partido jugado para cada condición.
    select pm.*,
           pm.prn - coalesce(max(pm.prn) filter (where pm.goals = 0) over w, 0) run_goal,
           pm.prn - coalesce(max(pm.prn) filter (where pm.assists = 0) over w, 0) run_assist,
           pm.prn - coalesce(max(pm.prn) filter (where pm.goals = 0 or pm.assists = 0) over w, 0) run_both,
           pm.prn - coalesce(max(pm.prn) filter (where pm.goals > 0) over w, 0) run_dry,
           pm.prn - coalesce(max(pm.prn) filter (where pm.yellows > 0 or pm.red) over w, 0) run_clean,
           pm.prn - coalesce(max(pm.prn) filter (where not (pm.goalkeeper and pm.goals_against = 0)) over w, 0) run_gk0
      from pm window w as (order by pm.prn rows unbounded preceding)
  ), bench as (
    -- Eterno suplente: solo partidos jugados con alineación de titulares.
    select q.n - coalesce(max(q.n) filter (where q.starter) over (order by q.n rows unbounded preceding), 0) run
      from (select pm.starter, row_number() over (order by pm.prn) n from pm where pm.has_starters) q
  ), seq as (
    -- Asistencia: partidos con alineación desde el primero que jugó; faltar = no jugar.
    select q.*, q.n - coalesce(max(q.n) filter (where not q.played) over w, 0) run_play,
           q.n - coalesce(max(q.n) filter (where q.played) over w, 0) run_miss
      from (select gm.rn, pm.match_id is not null played, row_number() over (order by gm.rn) n
              from gm left join pm on pm.match_id = gm.id
             where gm.lineup and gm.rn >= (select min(pm.rn) from pm)) q
    window w as (order by q.n rows unbounded preceding)
  ), spec as (
    -- Espectador (attended) en partidos de la temporada.
    select gm.rn from gm join public.match_signups ms on ms.match_id = gm.id and ms.player_id = p_player
     where ms.signup_role = 'spectator' and ms.status = 'attended'
  ), grada as (
    -- Racha como espectador que acaba en cada partido global.
    select gm.rn, gm.rn - coalesce(max(gm.rn) filter (where spec.rn is null) over (order by gm.rn rows unbounded preceding), 0) run
      from gm left join spec on spec.rn = gm.rn
  ), tot as (
    select coalesce(sum(goals), 0) goals, coalesce(sum(assists), 0) assists,
           coalesce(sum(yellow_cards), 0) yellows, coalesce(sum(yellow_talk), 0) talk
      from rep
  ), perf as (
    select coalesce(bool_or(goals >= 3), false) hat, coalesce(bool_or(goals >= 5), false) manita,
           coalesce(bool_or(assists >= 3), false) cartero,
           coalesce(max(run_goal), 0) run_goal, coalesce(max(run_assist), 0) run_assist,
           coalesce(max(run_both), 0) run_both, coalesce(max(run_dry), 0) run_dry,
           coalesce(max(run_clean), 0) run_clean, coalesce(max(run_gk0), 0) run_gk0,
           coalesce(bool_or(goals >= 1 and vaya_dia), false) paquete,
           coalesce(bool_or(goals >= 1 and own_goals >= 1), false) doble,
           coalesce(bool_or(goals >= 3 and mvp), false) mesias,
           coalesce(bool_or(goalkeeper and conceded >= 10), false) cajero,
           coalesce(bool_or(goalkeeper and conceded >= 7), false) siete,
           coalesce(bool_or(goalkeeper and goals >= 1 and conceded >= 5), false) neuer,
           coalesce(bool_or(goalkeeper and goals_against = 0 and mvp), false) iker,
           coalesce(bool_or(red and vaya_dia), false) servicio,
           count(*) played
      from pm_run
  ), att as (
    select coalesce(max(run_play), 0) run_play, coalesce(max(run_miss), 0) run_miss,
           coalesce(bool_or(prev_miss >= 5 and played), false) prodigo,
           (select count(*) from gm where gm.lineup) lineups,
           (select count(*) from spec) spectator,
           (select coalesce(max(run), 0) from bench) run_bench,
           exists (select 1 from pm join grada g on g.rn = pm.rn - 1 where pm.vaya_dia and g.run >= 3) grada
      from (select seq.*, lag(seq.run_miss) over (order by seq.n) prev_miss from seq) s
  ), dtm as (
    -- Entrenador: partidos de la temporada dirigidos por p_player (matches.coach_player_id), en orden.
    -- grp = derrotas acumuladas: un "tramo" de Ancelotti es la racha de partidos dirigidos entre dos
    -- derrotas (los empates no la cortan).
    select q.*, q.n - coalesce(max(q.n) filter (where not q.loss) over w, 0) run_loss,
           count(*) filter (where q.loss) over w grp
      from (select gm.id, gm.goals_for - gm.goals_against diff, gm.goals_against > gm.goals_for loss,
                   row_number() over (order by gm.rn) n
              from gm join public.matches m on m.id = gm.id where m.coach_player_id = p_player) q
    window w as (order by q.n rows unbounded preceding)
  ), dt as (
    -- Medias de stat_rows (solo jugadores, k >= 3, votación cerrada); vestuario/maletas exigen >= 3 filas
    -- y TODAS las medias del partido > 7 (< 5).
    select count(*) filter (where diff = 1) >= 3 cholo,
           coalesce((select max(w) from (select count(*) filter (where d.diff > 0) w from dtm d where not d.loss group by d.grp) g), 0) >= 5 ancelotti,
           coalesce(max(run_loss), 0) >= 5 neville,
           coalesce(bool_or(diff <= -5), false) experimento,
           coalesce(bool_or(diff >= 5), false) mano,
           coalesce(bool_or(diff > 0 and s.n >= 3 and s.all_hi), false) vestuario,
           coalesce(bool_or(diff < 0 and s.n >= 3 and s.all_lo), false) maletas
      from dtm left join lateral (select count(*) n, bool_and(sr.avg_score > 7) all_hi, bool_and(sr.avg_score < 5) all_lo
                                    from sr where sr.match_id = dtm.id) s on true
  ), dtp as (
    -- Como jugador, agrupado por el DT del partido (sin DT no cuenta). Suplente = jugó y no fue titular,
    -- solo en partidos con alineación de titulares.
    select coalesce(bool_or(c.starts >= 5), false) enchufado, coalesce(bool_or(c.bench >= 3), false) veto
      from (select count(*) filter (where pm.starter) starts, count(*) filter (where pm.has_starters and not pm.starter) bench
              from pm join public.matches m on m.id = pm.match_id
             where m.coach_player_id is not null group by m.coach_player_id) c
  ), xi as (
    -- Amiguismo: mismo conjunto exacto de 7 titulares (ordenado por player_id) en >= 3 partidos de p_player como DT.
    select coalesce(max(c), 0) >= 3 amiguismo
      from (select count(*) c from (
              select array_agg(a.player_id order by a.player_id) s
                from dtm join public.attendance a on a.match_id = dtm.id and a.starter
               group by dtm.id having count(*) = 7) x group by x.s) y
  ), sp as (
    -- Filas de stat_rows del jugador (k >= 3, votación cerrada) en orden canónico.
    select s.match_id, s.avg_score, s.mvp, s.vaya_dia, s.pos_badges, s.neg_badges, row_number() over (order by gm.rn) n
      from sr s join gm on gm.id = s.match_id where s.target_id = p_player
  ), rt as materialized (
    -- Única lectura de ratings: notas crudas (sin filtro 0084) y chapas recibidas en partidos de sp.
    select r.match_id, r.score, r.badges
      from sp join public.ratings r on r.match_id = sp.match_id and r.target_id = p_player and r.kind = 'player'
  ), rm as (
    select match_id, min(score) lo, max(score) hi, bool_or(score < 0) neg from rt group by match_id
  ), bc as (
    -- Recuento por partido y chapa.
    select rt.match_id, b.key, b.kind, count(*) n
      from rt cross join unnest(rt.badges) k join public.badges b on b.key = k group by rt.match_id, b.key, b.kind
  ), spw as (
    select sp.*, lead(sp.mvp) over w nmvp, lead(sp.vaya_dia) over w nvd, lead(sp.avg_score) over w navg,
           count(*) filter (where sp.avg_score < 5) over (order by sp.n rows between 3 preceding and 1 preceding) low3,
           coalesce(sp.avg_score < lag(sp.avg_score) over w, false) drop_
      from sp window w as (order by sp.n)
  ), vot as (
    select coalesce(bool_or(rm.lo = 10), false) pueblo, coalesce(bool_or(rm.hi < 5), false) non_grata,
           coalesce(bool_or(rm.hi = 10 and rm.neg), false) incomprendido,
           (select coalesce(bool_or((mvp and nvd) or (vaya_dia and nmvp)), false) from spw) montana,
           (select coalesce(bool_or(mvp and low3 = 3), false) from spw) flor,
           (select coalesce(max(n - mx), 0) >= 4 from (select n, coalesce(max(n) filter (where not drop_) over (order by n rows unbounded preceding), 0) mx from spw) d) guatemala,
           (select coalesce(bool_or(avg_score < 3 and navg > 8), false) from spw) resucitado
      from rm
  ), chp as (
    select (select coalesce(max(c), 0) from (select count(*) c from bc group by match_id) x) >= 5 arbol,
           (select coalesce(bool_or(pos_badges >= 3 and neg_badges >= 3), false) from sp) jekyll,
           coalesce(bool_or(key = 'desaparecido' and n >= 5), false) expediente,
           coalesce(sum(n) filter (where key = 'pulmon'), 0) pulmon, coalesce(sum(n) filter (where key = 'turra'), 0) turra,
           coalesce(sum(n) filter (where key = 'inofensivo'), 0) inofensivo, coalesce(sum(n) filter (where key = 'dos_zurdos'), 0) zurdos,
           coalesce(sum(n) filter (where key = 'muro'), 0) muro, coalesce(sum(n) filter (where key = 'animador'), 0) animador,
           count(distinct key) = (select count(*) from public.badges) panini,
           count(distinct key) filter (where kind = 'negative') = (select count(*) from public.badges where kind = 'negative') calvario,
           count(distinct key) filter (where kind = 'positive') = (select count(*) from public.badges where kind = 'positive') perfecto,
           (select coalesce(sum(neg_badges), 0) from sp) >= 100 desgracias,
           (select coalesce(sum(pos_badges), 0) from sp) >= 100 mimado,
           -- Misma chapa negativa en 5 filas consecutivas de sp (islas por chapa).
           (select coalesce(max(c), 0) >= 5 from (select count(*) c from (
              select bc.key, sp.n - row_number() over (partition by bc.key order by sp.n) g
                from bc join sp on sp.match_id = bc.match_id where bc.kind = 'negative') i group by i.key, i.g) y) sospechoso
      from bc
  )
  select t.key, coalesce(v.ok, false)
    from public.trophies t
    left join (select v.k, v.ok from perf, tot, att, dt, dtp, xi, vot, chp, lateral (values
      -- Rendimiento
      ('hat_trick', perf.hat), ('la_manita', perf.manita), ('el_cartero', perf.cartero),
      ('cristiano_ronaldo', perf.run_goal >= 5), ('mesut_ozil', perf.run_assist >= 5),
      ('hombre_orquesta', perf.run_both >= 3), ('paquete_con_suerte', perf.paquete),
      ('doble_personalidad', perf.doble), ('el_mesias', perf.mesias),
      ('se_busca_delantero', perf.run_dry >= 10),
      ('el_balon_es_mio', tot.goals >= 10 and tot.assists = 0),
      ('ong_futbolistica', tot.assists >= 10 and tot.goals = 0),
      -- Asistencia
      ('funcionario_futbol', att.run_play >= 10), ('socio_fundador', att.run_play >= 20),
      ('matrimonio_perfecto', public.season_over() and att.lineups > 0 and perf.played = att.lineups),
      ('jugador_de_temporada', att.run_miss >= 3), ('hijo_prodigo', att.prodigo),
      ('turista_deportivo', att.spectator >= 5 and att.spectator > perf.played),
      ('mejor_desde_grada', att.grada), ('eterno_suplente', att.run_bench >= 5),
      -- Porteros y disciplina
      ('casillas', perf.run_gk0 >= 3), ('cajero_automatico', perf.cajero), ('el_7_1', perf.siete),
      ('neuer_mercadillo', perf.neuer), ('san_iker', perf.iker),
      ('pepe', tot.yellows >= 5), ('coleccionista_cromos', tot.yellows >= 10),
      ('el_abogado', tot.talk >= 3), ('ciudadano_ejemplar', perf.run_clean >= 15),
      ('servicio_comunitario', perf.servicio),
      -- Entrenador
      ('el_cholo', dt.cholo), ('ancelotti', dt.ancelotti), ('gary_neville', dt.neville),
      ('el_experimento', dt.experimento), ('mano_de_dios', dt.mano),
      ('vestuario_contigo', dt.vestuario), ('haz_las_maletas', dt.maletas),
      ('el_enchufado', dtp.enchufado), ('veto_presidencial', dtp.veto),
      ('amiguismo_institucional', xi.amiguismo),
      -- Votaciones
      ('el_pueblo_ha_hablado', vot.pueblo), ('persona_non_grata', vot.non_grata),
      ('el_incomprendido', vot.incomprendido), ('montana_rusa', vot.montana),
      ('flor_de_un_dia', vot.flor), ('guatemala_guatepeor', vot.guatemala), ('el_resucitado', vot.resucitado),
      -- Chapas
      ('arbol_de_navidad', chp.arbol), ('jekyll_hyde', chp.jekyll), ('expediente_x', chp.expediente),
      ('forrest_gump', chp.pulmon >= 30), ('el_encantador_de_serpientes', chp.turra >= 30),
      ('el_espantapajaros', chp.inofensivo >= 30), ('pinocho', chp.zurdos >= 30),
      ('muralla_china', chp.muro >= 30), ('payaso_de_la_clase', chp.animador >= 30),
      ('album_panini', chp.panini), ('el_calvario', chp.calvario), ('el_nino_perfecto', chp.perfecto),
      ('sospechoso_habitual', chp.sospechoso), ('coleccionista_desgracias', chp.desgracias),
      ('nino_mimado', chp.mimado)
    ) v(k, ok)) v on v.k = t.key
   where t.sort between 71 and 155
$$;
revoke all on function public.trophy_status_v2(uuid) from public, anon, authenticated;
