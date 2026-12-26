-- 0155: obtenciones de 79 trofeos deportivos, de asistencia, votos recibidos y DT (gancho trophy_occ_a de 0154).
-- Condiciones copiadas de trophy_status (0098) y trophy_status_v2 (0109): cambiarlas a la vez. Quién tiene qué trofeo no cambia.
-- Anonimato: ratings solo agregado por objetivo y partido, en filas visibles de stat_rows (cerrado, >= k valoraciones).
-- Como trophy_status, necesita sesión de miembro (visible_match_ids); trophies_sync ya la exige.
create or replace function public.trophy_occ_a(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = ''
-- cruces por igualdad y estimaciones de 1 fila en las funciones, como en match_award_winners (0132)
set enable_nestloop = off as $$
  with m as materialized (
    -- rn/ln/lrn: orden entre los terminados, los que tienen alineación y los de liga del año (null en el resto).
    select x.*,
           case when x.finished then row_number() over (partition by x.finished order by x.ord) end rn,
           case when x.finished and x.lineup then row_number() over (partition by x.finished and x.lineup order by x.ord) end ln,
           case when x.finished and x.jornada is not null then
             row_number() over (partition by x.finished and x.jornada is not null, x.y order by x.played_on, x.id) end lrn
      from (select m.id, m.played_on, m.jornada, m.finished, m.goals_for gf, m.goals_against ga, m.coach_player_id coach,
                   extract(year from m.played_on)::int y, w.id season_id,
                   row_number() over (order by m.played_on, m.jornada nulls last, m.id) ord,
                   exists (select 1 from public.attendance a where a.match_id = m.id and a.role = 'played') lineup,
                   exists (select 1 from public.attendance a where a.match_id = m.id and a.starter) has_starters
              from public.matches m
              left join public.season_windows() w on m.played_on >= w.lo and m.played_on < w.hi
             where m.published and not m.cancelled) x
  ), sa as materialized (
    select s.*, m.rn, m.y from public.stat_rows() s join m on m.id = s.match_id
  ), sr as materialized (
    select * from sa where p_player is null or sa.target_id = p_player
  ), sp as materialized (
    -- Filas valoradas de partidos terminados, en orden canónico.
    select sr.*, row_number() over w n, lag(sr.mvp) over w p_mvp, lag(sr.vaya_dia) over w p_vaya, lag(sr.avg_score) over w p_avg,
           count(*) filter (where sr.avg_score < 5) over (partition by sr.target_id order by sr.rn rows between 3 preceding and 1 preceding) low3
      from sr where sr.rn is not null window w as (partition by sr.target_id order by sr.rn)
  ), rm as materialized (
    -- Única lectura de ratings: extremos y nº de -2 por objetivo y partido.
    select r.match_id, r.target_id, sr.rn, min(r.score) lo, max(r.score) hi, count(*) filter (where r.score = -2) n2
      from sr join public.ratings r on r.match_id = sr.match_id and r.target_id = sr.target_id and r.kind = 'player'
     group by r.match_id, r.target_id, sr.rn
  ), bc as materialized (
    select b.match_id, b.target_id, b.badge_key, b.n, g.kind, sr.rn
      from public.badge_rows() b
      join sr on sr.match_id = b.match_id and sr.target_id = b.target_id
      join public.badges g on g.key = b.badge_key
  ), rep as materialized (
    select r.*, m.rn, coalesce(a.goalkeeper, false) gk
      from public.match_reports r join m on m.id = r.match_id
      left join public.attendance a on a.match_id = r.match_id and a.player_id = r.player_id
     where p_player is null or r.player_id = p_player
  ), pm as materialized (
    -- Partidos terminados jugados, con informe (0 si falta) y premios. bn: orden entre los que tienen titulares.
    select a.player_id, a.match_id, m.rn, m.ln, m.lrn, m.y, m.gf, m.ga, m.has_starters, a.starter, a.goalkeeper gk,
           row_number() over w prn,
           row_number() over (partition by a.player_id, m.has_starters order by m.rn) bn,
           m.ln - lag(m.ln) over w - 1 missed,
           coalesce(rep.goals, 0) goals, coalesce(rep.assists, 0) assists, coalesce(rep.own_goals, 0) own_goals,
           coalesce(rep.yellow_cards, 0) yellows, coalesce(rep.red_card, false) red, coalesce(rep.goals_conceded, 0) conceded,
           coalesce(sr.mvp, false) mvp, coalesce(sr.vaya_dia, false) vaya
      from public.attendance a join m on m.id = a.match_id and m.finished
      left join rep on rep.match_id = a.match_id and rep.player_id = a.player_id
      left join sr on sr.match_id = a.match_id and sr.target_id = a.player_id
     where a.role = 'played' and (p_player is null or a.player_id = p_player)
    window w as (partition by a.player_id order by m.rn)
  ), dt as materialized (
    select m.coach, m.id, m.gf - m.ga diff, row_number() over (partition by m.coach order by m.rn) n
      from m where m.finished and m.coach is not null and (p_player is null or m.coach = p_player)
  ), ma as materialized (
    select a.match_id, a.assister_id, a.scorer_id, a.counted, m.rn
      from public.match_assists a join m on m.id = a.match_id
     where a.counted > 0
  ), ev as (
    -- Un suceso, una obtención.
    select rep.player_id pid, v.k, rep.match_id mid, ':' || i sfx
      from rep cross join lateral (values
        ('torpe', rep.pen_committed), ('sergio_ramos', rep.pen_missed), ('nueve_mm', rep.pen_scored), ('pillo', rep.pen_won),
        ('francotirador', rep.fk_goals), ('puskas', rep.bicycle_goals), ('mal_dia', rep.own_goals),
        ('rogerio_ceni', case when rep.gk then rep.goals else 0 end)) v(k, n)
      cross join lateral generate_series(1, v.n) i
    -- Un partido, una obtención.
    union all
    select rep.player_id, v.k, rep.match_id, ''
      from rep cross join lateral (values ('bocas', 'hablar'), ('rompepiernas', 'patada')) v(k, reason)
     where rep.red_reason = v.reason
    union all
    select pm.player_id, v.k, pm.match_id, ''
      from pm cross join lateral (values
        ('nirafa', pm.gk and pm.ga >= 6), ('capucha_al_bus', pm.ga - pm.gf >= 6),
        ('hat_trick', pm.goals >= 3), ('la_manita', pm.goals >= 5), ('el_cartero', pm.assists >= 3),
        ('paquete_con_suerte', pm.goals >= 1 and pm.vaya), ('doble_personalidad', pm.goals >= 1 and pm.own_goals >= 1),
        ('el_mesias', pm.goals >= 3 and pm.mvp), ('cajero_automatico', pm.gk and pm.conceded >= 10),
        ('el_7_1', pm.gk and pm.conceded >= 7), ('neuer_mercadillo', pm.gk and pm.goals >= 1 and pm.conceded >= 5),
        ('san_iker', pm.gk and pm.ga = 0 and pm.mvp), ('servicio_comunitario', pm.red and pm.vaya),
        ('santisima_trinidad', pm.goals >= 1 and pm.assists >= 1 and pm.red),
        ('hijo_prodigo', pm.missed >= 5)) v(k, ok)
     where v.ok
    union all -- ÑVP tras ir de espectador a los 3 partidos anteriores
    select pm.player_id, 'mejor_desde_grada', pm.match_id, ''
      from pm join public.match_signups ms on ms.player_id = pm.player_id and ms.signup_role = 'spectator' and ms.status = 'attended'
      join m on m.id = ms.match_id and m.rn between pm.rn - 3 and pm.rn - 1
     where pm.vaya group by pm.player_id, pm.match_id having count(*) = 3
    union all
    select a.assister_id, 'circulo_de_la_vida', a.match_id, ''
      from ma a join ma b on b.match_id = a.match_id and b.assister_id = a.scorer_id and b.scorer_id = a.assister_id
     where a.rn is not null and (p_player is null or a.assister_id = p_player)
     group by a.assister_id, a.match_id
    union all
    select sr.target_id, 'rajado', sr.match_id, '' from sr where sr.avg_score < 0
    union all
    select sp.target_id, v.k, sp.match_id, ''
      from sp cross join lateral (values
        ('montana_rusa', (sp.mvp and sp.p_vaya) or (sp.vaya_dia and sp.p_mvp)), ('flor_de_un_dia', sp.mvp and sp.low3 = 3),
        ('el_resucitado', sp.p_avg < 3 and sp.avg_score > 8), ('jekyll_hyde', sp.pos_badges >= 3 and sp.neg_badges >= 3),
        ('seis_seis_seis', sp.avg_score = 6.66), ('neo', sp.mvp and sp.avg_score = 10),
        ('el_innombrable', sp.vaya_dia and sp.avg_score < 0)) v(k, ok)
     where v.ok
    union all
    select rm.target_id, v.k, rm.match_id, ''
      from rm cross join lateral (values
        ('impecable', rm.hi = 10), ('el_pueblo_ha_hablado', rm.lo = 10 and rm.rn is not null),
        ('persona_non_grata', rm.hi < 5 and rm.rn is not null), ('el_incomprendido', rm.hi = 10 and rm.lo < 0 and rm.rn is not null),
        ('numero_bestia', rm.n2 >= 3 and rm.rn is not null)) v(k, ok)
     where v.ok
    union all
    select bc.target_id, 'arbol_de_navidad', bc.match_id, '' from bc where bc.rn is not null group by bc.target_id, bc.match_id having count(*) >= 5
    union all
    select bc.target_id, 'expediente_x', bc.match_id, '' from bc where bc.rn is not null and bc.badge_key = 'desaparecido' and bc.n >= 5
    union all
    select dt.coach, v.k, dt.id, ''
      from dt left join (select sa.match_id, count(*) >= 3 enough, min(sa.avg_score) lo, max(sa.avg_score) hi from sa group by sa.match_id) s on s.match_id = dt.id
      cross join lateral (values
        ('el_experimento', dt.diff <= -5), ('mano_de_dios', dt.diff >= 5),
        ('vestuario_contigo', dt.diff > 0 and s.enough and s.lo > 7), ('haz_las_maletas', dt.diff < 0 and s.enough and s.hi < 5)) v(k, ok)
     where v.ok
  ), hit as (
    -- Rachas: SOLO los partidos que suman, con n = posición sin huecos en su serie (part separa series). Seguidos = n consecutivos.
    select pm.player_id pid, v.k, v.len, v.part, v.n, pm.match_id mid
      from pm cross join lateral (values
        ('constante', 5, pm.y::text, pm.lrn, pm.lrn is not null),
        ('cristiano_ronaldo', 5, '', pm.prn, pm.goals > 0), ('mesut_ozil', 5, '', pm.prn, pm.assists > 0),
        ('hombre_orquesta', 3, '', pm.prn, pm.goals > 0 and pm.assists > 0), ('se_busca_delantero', 10, '', pm.prn, pm.goals = 0),
        ('ciudadano_ejemplar', 15, '', pm.prn, pm.yellows = 0 and not pm.red), ('casillas', 3, '', pm.prn, pm.gk and pm.ga = 0),
        ('eterno_suplente', 5, '', pm.bn, pm.has_starters and not pm.starter)) v(k, len, part, n, ok)
     where v.ok
    union all -- faltas a partidos con alineación desde el primero que jugó
    select f.player_id, 'jugador_de_temporada', 3, '', m.ln, m.id
      from (select pm.player_id, min(pm.rn) rn from pm group by pm.player_id) f join m on m.ln is not null and m.rn > f.rn
     where not exists (select 1 from pm where pm.player_id = f.player_id and pm.match_id = m.id)
    union all select dt.coach, 'gary_neville', 5, '', dt.n, dt.id from dt where dt.diff < 0
    union all
    select x.target_id, 'racha_7', 3, x.y::text, x.n, x.match_id
      from (select sr.*, row_number() over (partition by sr.target_id, sr.y order by sr.played_on, sr.match_id) n from sr) x where x.avg_score >= 7
    union all select sp.target_id, 'guatemala_guatepeor', 4, '', sp.n, sp.match_id from sp where sp.avg_score < sp.p_avg
    union all select sp.target_id, 'encefalograma_plano', 3, sp.avg_score::text, sp.n, sp.match_id from sp
    union all
    select bc.target_id, 'sospechoso_habitual', 5, bc.badge_key, sp.n, bc.match_id
      from bc join sp on sp.match_id = bc.match_id and sp.target_id = bc.target_id where bc.kind = 'negative'
  ), tally as (
    -- Totales: n sucesos por partido; part = compañero (sus restos no se mezclan).
    select ma.assister_id pid, 'hermanos_otra_madre' k, 10 len, ma.scorer_id::text part, ma.counted::bigint n, ma.match_id mid
      from ma where p_player is null or ma.assister_id = p_player
    union all select sr.target_id, 'mala_epoca', 3, '', 1, sr.match_id from sr where sr.avg_score < 5
    union all select sp.target_id, 'coleccionista_desgracias', 100, '', sp.neg_badges, sp.match_id from sp
    union all select sp.target_id, 'nino_mimado', 100, '', sp.pos_badges, sp.match_id from sp
    union all
    select bc.target_id, v.k, 30, '', bc.n, bc.match_id
      from bc join (values
        ('coladero', 'queso_suizo', false), ('escopeta', 'punteria_feria', false), ('desaparecido', 'sturridge', false),
        ('salvador', 'dali', false), ('manos_hierro', 'terminator', false), ('mago', 'oliver_y_benji', false),
        ('fundido', 'tieso', false), ('mecha_corta', 'cerilla', false), ('mantequilla', 'flan', false),
        ('pulmon', 'forrest_gump', true), ('turra', 'el_encantador_de_serpientes', true), ('inofensivo', 'el_espantapajaros', true),
        ('dos_zurdos', 'pinocho', true), ('muro', 'muralla_china', true), ('animador', 'payaso_de_la_clase', true)
      ) v(badge, k, done) on v.badge = bc.badge_key
     where bc.rn is not null or not v.done
  ), block as (
    -- Bloques completos sin solape, en el partido que los completa: floor(longitud / len) por tramo y floor(total / len).
    select r.pid, r.k, r.part, r.mid, 1 i
      from (select h.*, row_number() over (partition by h.pid, h.k, h.part, h.isle order by h.n) pos
              from (select hit.*, hit.n - row_number() over (partition by hit.pid, hit.k, hit.part order by hit.n) isle from hit) h) r
     where r.pos % r.len = 0
    union all
    select t.pid, t.k, t.part, t.mid, i::int
      from (select tally.*, sum(tally.n) over (partition by tally.pid, tally.k, tally.part order by m.ord) c
              from tally join m on m.id = tally.mid) t
      cross join lateral generate_series(div(t.c - t.n, t.len) + 1, div(t.c, t.len)) i
  ), occ as (
    select ev.pid, ev.k, ev.mid::text || ev.sfx occ, ev.mid from ev
    union all
    select b.pid, b.k, 'b' || row_number() over (partition by b.pid, b.k order by m.ord, b.part, b.i), b.mid
      from block b join m on m.id = b.mid
  )
  select o.pid, o.k, o.occ, o.mid, m.season_id, m.played_on from occ o join m on m.id = o.mid
$$;
revoke all on function public.trophy_occ_a(uuid) from public, anon, authenticated;
