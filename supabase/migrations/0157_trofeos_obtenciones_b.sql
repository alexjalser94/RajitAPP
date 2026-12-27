-- 0157: obtenciones de 118 trofeos de módulos (gancho trophy_occ_b de 0154), cron de obtenciones, vitrina y backfill.
-- Condiciones copiadas de trophy_status_v4 (0138), a8 (0143), humo (0123), prensa (0119) y extra (0134): cambiarlas a la vez.
-- Sin lecturas de votos nuevas ni excepciones de anonimato. Como trophy_occ_a, necesita sesión de miembro.

-- 1. Obtenciones de módulos, de una pasada para todos (p_player null) o para uno.
create or replace function public.trophy_occ_b(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = ''
set enable_nestloop = off as $$
  with sw as materialized (
    select s.id, s.lo, s.hi, (row_number() over (order by s.starts_on))::int si from public.season_windows() s
  ), mm as materialized (
    -- o = orden canónico de partidos.
    select m.id, m.played_on d, w.id sid, row_number() over (order by m.played_on, m.jornada nulls last, m.id) o
      from public.matches m left join sw w on m.played_on >= w.lo and m.played_on < w.hi
  ), so as materialized (select public.season_over() ok

  -- Misiones fijadas.
  ), mr as materialized (
    select a.player_id pid, a.role, a.difficulty, a.reward, a.settled_status = 'completed' c,
           coalesce(a.params->>'_sk', a.mission_key) sk, a.params->>'_k' k,
           x.id mid, x.sid, x.d, x.o, row_number() over (partition by a.player_id order by x.o) n
      from public.mission_assignments a join mm x on x.id = a.match_id
     where a.settled_status in ('completed', 'failed') and (p_player is null or a.player_id = p_player)
  ), mx as materialized (
    select mr.*, count(*) filter (where not c) over (partition by pid order by o rows between 5 preceding and 1 preceding) f5,
           count(*) filter (where not (c and difficulty = 'legendaria')) over (partition by pid order by o) gl
      from mr

  -- Retos: una sola llamada, sin mercado, y solo si hay algún reto aceptado.
  ), cc as materialized (
    select c.* from (select null::uuid m where exists (select 1 from public.challenges y
             where y.status = 'accepted' and (p_player is null or p_player in (y.sender_id, y.receiver_id)))) g
      cross join lateral public.challenge_results_core(g.m) c
     where c.state in ('win', 'draw')
  ), cr as materialized (
    select u.pid, u.rival, u.mine, c.stake, h.parent_id is not null rematch,
           case when c.state = 'draw' then 'd' when c.winner_id = u.pid then 'w' else 'l' end res,
           x.id mid, x.sid, x.d, row_number() over (partition by u.pid order by x.o, c.challenge_id) o
      from cc c join public.challenges h on h.id = c.challenge_id join mm x on x.id = c.match_id
      cross join lateral (values (c.sender_id, c.receiver_id, true), (c.receiver_id, c.sender_id, false)) u(pid, rival, mine)
     where p_player is null or u.pid = p_player
  ), prev as materialized ( -- derrotas previas contra el mismo rival
    select cr.*, count(*) filter (where res = 'l') over (partition by pid, rival order by o
             rows between unbounded preceding and 1 preceding) pl from cr
  ), rsp as materialized ( -- respuestas a retos: got = recibidas por pid
    select u.pid, u.got, c.status, x.id mid, x.sid, x.d,
           row_number() over (partition by u.pid, u.got order by c.decided_at, c.id) i
      from public.challenges c join mm x on x.id = c.match_id
      cross join lateral (values (c.receiver_id, true), (c.sender_id, false)) u(pid, got)
     where c.status in ('accepted', 'rejected') and (p_player is null or u.pid = p_player)

  -- Forma.
  ), fd as materialized (
    select s.player_id pid, round(s.f) v, s.ord, s.match_id mid, x.sid, x.d,
           row_number() over w i, lag(round(s.f)) over w pv
      from public.form_series() s join mm x on x.id = s.match_id
     where s.f is not null and (p_player is null or s.player_id = p_player)
    window w as (partition by s.player_id order by s.ord)

  -- Humómetro.
  ), h as materialized (
    select x.player_id pid, x.match_id mid, x.season_id sid, x.played_on d, x.exp_rating, x.d_rating dr, abs(x.d_rating) e,
           x.exp_goals eg, x.real_goals rg, x.exp_assists ea, x.real_assists ra,
           case when x.rules_version >= 2 then x.x_ok = 2 else x.d_goals = 0 and x.d_assists = 0 end clavo,
           row_number() over w o, lag(x.d_rating) over w pd,
           count(*) filter (where x.d_rating <= -2) over (w rows between 3 preceding and 1 preceding) p2,
           count(*) filter (where x.d_rating <= -1) over (w rows between 5 preceding and 1 preceding) p1,
           count(*) over (partition by x.player_id, x.season_id order by x.played_on, x.jornada nulls last, x.match_id rows unbounded preceding) sn,
           avg(-x.d_rating) over (partition by x.player_id, x.season_id order by x.played_on, x.jornada nulls last, x.match_id rows unbounded preceding) sh
      from public.humo_rows(null, p_player) x
     where x.state = 'resolved' and x.d_rating is not null
    window w as (partition by x.player_id order by x.played_on, x.jornada nulls last, x.match_id)
  ), aw as materialized (select w.* from public.match_award_winners() w where exists (select 1 from h)

  -- Prensa.
  ), nw as materialized (
    select n.id, n.kind, n.params q, n.player_ids, n.match_id mid, x.sid,
           coalesce(x.d, (n.created_at at time zone 'Europe/Madrid')::date) d
      from public.news n left join mm x on x.id = n.match_id where n.status = 'published'
  ), mia as materialized (
    select u.pid, nw.*, row_number() over (partition by u.pid order by nw.d, nw.id) o,
           (select count(*) from public.news_reactions r where r.news_id = nw.id) tot,
           (select count(*) from public.news_reactions r where r.news_id = nw.id and r.emoji = 'haha') haha
      from nw cross join lateral unnest(nw.player_ids) u(pid)
     where p_player is null or u.pid = p_player
  ), tono as (
    select mia.*,
           (z.u in (q#>>'{awards,mvp,id}', q#>>'{awards,dandy,id}') and kind = 'portada'
              or kind = 'mercado' and q#>>'{up,id}' = z.u
              or kind = 'gala' and q->'awards'->'balon_oro' ? z.u
              or kind = 'mensual' and exists (select 1 from jsonb_array_elements(q->'awards') a, jsonb_array_elements(a->'holders') t
                                               where a->>'key' = 'mejor_puntuacion' and t->>'player_id' = z.u)) pos,
           (kind = 'portada' and q#>>'{awards,vaya_dia,id}' = z.u
              or kind = 'mercado' and q#>>'{down,id}' = z.u
              or kind = 'gala' and q->'awards'->'balon_plomo' ? z.u
              or kind = 'mensual' and exists (select 1 from jsonb_array_elements(q->'awards') a, jsonb_array_elements(a->'holders') t
                                               where a->>'key' = 'paquete' and t->>'player_id' = z.u)) neg
      from mia cross join lateral (select mia.pid::text u) z
  ), iv as materialized (
    select i.player_id pid, i.match_id mid, x.sid, x.d, i.status,
           i.status = 'expired' or (i.status = 'pending' and now() >= i.deadline) ex,
           row_number() over (partition by i.player_id order by i.deadline, i.id) o
      from public.press_interviews i left join mm x on x.id = i.match_id
     where p_player is null or i.player_id = p_player
  ), iss as materialized ( -- números ordinarios publicados y su portada (primera noticia publicada)
    select row_number() over (order by i.week_start) o, i.week_start d, i.season_id sid,
           (select nw.player_ids from public.press_issue_items it join nw on nw.id = it.news_id
             where it.issue_id = i.id and it.ord is not null order by it.ord limit 1) ids
      from public.press_issues i where i.issue_type = 'ordinaria' and i.state = 'published' and not i.backfill
  ), pst as ( -- más apariciones en cada temporada terminada (empate compartido)
    select s.id sid, u.p pid, rank() over (partition by s.id order by count(distinct nw.id) desc) pos
      from nw cross join lateral unnest(nw.player_ids) u(p) join sw s on nw.d >= s.lo and nw.d < s.hi cross join so
     where s.hi <= current_date or (current_date >= s.lo and so.ok)
     group by s.id, u.p

  -- Museo (solo revelados), cartas y mensuales.
  ), sa as materialized (
    select u.pid, r.season_id sid, r.award_key k, r.shame, r.revealed_at::date d,
           r.award_key in ('los_7_magnificos', 'los_7_jinetes') grp
      from public.season_award_results r cross join lateral unnest(r.winner_ids) u(pid)
     where r.revealed_at is not null and (p_player is null or u.pid = p_player)
  ), sag as (
    select pid, sid, max(d) d,
           count(*) filter (where not grp and not shame) fame, count(*) filter (where not grp and shame) mal,
           bool_or(k = 'balon_oro') and bool_or(k = 'bota_oro') and bool_or(k = 'rey_mvp') tri,
           bool_or(k = 'balon_plomo') and bool_or(k = 'cono_oro') and bool_or(k = 'wallapop') anti,
           bool_or(k = 'los_7_magnificos') eleg
      from sa group by pid, sid
  ), ce as materialized (
    -- El álbum exige balon_oro, que solo tiene un ganador revelado: sin él no se calculan las ediciones (caras).
    select e.player_id pid, e.edition, e.played_on
      from (select null::text x where exists (select 1 from sa where sa.k = 'balon_oro')) g
      cross join lateral public.card_editions_from(coalesce(public.card_series_json(), g.x::jsonb)) e
     where p_player is null or e.player_id = p_player
  ), alb as (
    select ce.pid, s.id sid, max(ce.played_on) d
      from ce join sw s on ce.played_on >= s.lo and ce.played_on < s.hi
     where ce.edition = any (array['mvp', 'dandy', 'modo_dios', 'on_fire', 'winter', 'redencion', 'heroe',
                                   'potm', 'tots', 'futuras', 'balon_oro'])
     group by ce.pid, s.id having count(distinct ce.edition) = 11
  ), mo as materialized (
    select r.month, a->>'key' k, (t->>'player_id')::uuid pid
      from public.month_award_results r
      cross join lateral jsonb_array_elements(r.awards) a
      cross join lateral jsonb_array_elements(a->'holders') t
  ), mi as (  -- posición del mes entre los meses en que se entregó ese premio («seguidos»)
    select z.k, z.month, row_number() over (partition by z.k order by z.month) rn
      from (select distinct mo.k, mo.month from mo) z
  ), gi as (select r.month, row_number() over (order by r.month) n from public.month_award_results r
  ), mes as materialized (
    select mo.pid, mo.k, mo.month, mi.rn, gi.n, s.id sid,
           mo.k in (select c->>'key' from jsonb_array_elements(public.month_params()->'catalog') c
                     where (c->>'neg')::boolean) neg
      from mo join mi on mi.k = mo.k and mi.month = mo.month join gi on gi.month = mo.month
      left join sw s on mo.month >= s.lo and mo.month < s.hi
     where p_player is null or mo.pid = p_player

  -- Objetivos: solo temporadas liquidadas.
  ), gl as materialized (
    select g.player_id pid, g.season_id sid, s.si, g.slot, g.status, g.difficulty, g.template_key, g.result, g.mid_state,
           g.pre_last_value, (g.params->>'t')::numeric t, coalesce(g.params->>'cmp', '>=') cmp, c.kind,
           z.match_id mid, x.d, z.completed, z.valid, z.grade
      from public.season_goals g
      join public.season_goal_settlements z on z.season_id = g.season_id and z.player_id = g.player_id
      join sw s on s.id = g.season_id
      left join mm x on x.id = z.match_id
      left join public.goal_catalog() c on c.key = g.template_key
     where g.result is not null and (p_player is null or g.player_id = p_player)
  ), gg as (
    select pid, sid, (array_agg(mid))[1] mid, max(d) d,
           bool_or(slot = 5 and result = 'completed') palabra, bool_or(slot = 5 and result = 'failed') humo,
           bool_or(grade = 'matricula') and bool_and(difficulty is distinct from 'trivial') matricula,
           bool_or(completed = 0 and valid >= 3) repite,
           count(*) filter (where result = 'completed' and mid_state = 'completado') >= 3 aventajado,
           bool_or(result = 'completed' and kind in ('count', 'fixed') and cmp = '>=' and pre_last_value < t) suspiro,
           count(*) filter (where result = 'failed') >= 4 deberes,
           bool_or(difficulty = 'legendaria' and result = 'completed' and mid_state = 'en_peligro') contra,
           count(*) filter (where mid_state = 'completado') = 0 and count(*) filter (where result = 'completed') >= 4 remontada
      from gl group by pid, sid
  ), gp as (  -- compromisos firmados, en orden de temporada
    select pid, result = 'completed' c, mid, sid, d, row_number() over (partition by pid order by si) o
      from gl where slot = 5 and status = 'signed' and result in ('completed', 'failed')

  -- Contrato.
  ), ct as materialized (
    select e.player_id pid, e.season_id sid, e.event_type, e.new_role, e.new_status, e.match_id mid, x.d,
           row_number() over (partition by e.player_id order by x.d, x.o, e.created_at, e.id) o
      from public.contract_events e left join mm x on x.id = e.match_id
     where e.voided_at is null and (p_player is null or e.player_id = p_player)
  ), cs as (
    select pid, sid, (array_agg(mid order by o desc))[1] mid, max(d) d,
           bool_or(new_role = 'franquicia') franquicia, bool_or(new_role = 'patrimonio') patrimonio,
           bool_or(new_status in ('revision', 'ultima_oportunidad', 'transferible', 'rescision_recomendada')) expediente,
           bool_or(event_type = 'rehabilitado') segunda,
           count(distinct new_role) >= 5 ascensor, count(*) filter (where event_type = 'rehabilitado') >= 2 despacho
      from ct group by pid, sid
  ), tramo as (  -- vigencia de cada estado / rol hasta el siguiente cambio de la misma temporada
    select 'estado' k, ct.pid, ct.sid, ct.new_status v, ct.d, ct.o,
           lead(ct.d) over (partition by ct.pid, ct.sid order by ct.o) hasta
      from ct where ct.event_type = 'estado'
    union all
    select 'rol', ct.pid, ct.sid, ct.new_role, ct.d, ct.o, lead(ct.d) over (partition by ct.pid, ct.sid order by ct.o)
      from ct where ct.event_type in ('emitido', 'rol')
  ), dur as (
    select t.pid, case t.k when 'rol' then 'contrato_estable' else 'contrato_intocable' end k,
           case t.k when 'rol' then 10 else 5 end len, t.o::text part, x.id mid, x.sid, x.d, x.o
      from tramo t
      join public.attendance a on a.player_id = t.pid and a.role = 'played'
      join public.matches m on m.id = a.match_id and m.published and m.finished and not m.cancelled
      join mm x on x.id = m.id and x.sid = t.sid and x.d >= t.d and (t.hasta is null or x.d < t.hasta)
     where t.k = 'rol' or t.v in ('intocable', 'intransferible')

  -- Sucesos y periodos: clave de obtención directa.
  ), ev as (
    select mx.pid, 'operacion_rescate' k, mx.mid::text occ, mx.mid, mx.sid, mx.d from mx where mx.c and mx.f5 = 5
    union all
    select p.pid, 'la_venganza', p.mid::text, p.mid, p.sid, p.d from prev p where p.res = 'w' and p.pl >= 3
    union all
    select fd.pid, v.k, fd.mid::text, fd.mid, fd.sid, fd.d
      from fd cross join lateral (values
        ('esta_pasando', fd.v >= 75 and coalesce(fd.pv, -1) < 75), ('modo_dios', fd.v >= 85 and coalesce(fd.pv, -1) < 85),
        ('forma_elegido', fd.v >= 95 and coalesce(fd.pv, -1) < 95), ('perfeccion_forma', fd.v >= 100 and coalesce(fd.pv, -1) < 100),
        ('codigo_rojo', fd.v < 25 and coalesce(fd.pv, 101) >= 25), ('desahuciado', fd.v < 15 and coalesce(fd.pv, 101) >= 15),
        ('ultimo_aliento', fd.v < 5 and coalesce(fd.pv, 101) >= 5),
        ('resurreccion_divina', fd.v > 85 and fd.pv <= 85 and exists (select 1 from fd a
            where a.pid = fd.pid and a.ord < fd.ord and fd.ord - a.ord <= 10 and a.v < 15)),
        ('heroe_villano', fd.v < 15 and fd.pv >= 15 and exists (select 1 from fd a
            where a.pid = fd.pid and a.ord < fd.ord and fd.ord - a.ord <= 10 and a.v > 85))) v(k, ok)
     where v.ok
    union all -- una por temporada, en el primer partido en que se sube y baja 25
    select f.pid, 'termometro_roto', 's' || f.sid, null, f.sid, null
      from fd f
     where f.sid is not null
       and exists (select 1 from fd a join fd b on b.pid = a.pid and b.sid = a.sid and b.ord > a.ord and b.v - a.v >= 25
                    where a.pid = f.pid and a.sid = f.sid)
       and exists (select 1 from fd c join fd d on d.pid = c.pid and d.sid = c.sid and d.ord > c.ord and c.v - d.v >= 25
                    where c.pid = f.pid and c.sid = f.sid)
     group by f.pid, f.sid
    union all
    select h.pid, v.k, h.mid::text, h.mid, h.sid, h.d
      from h cross join lateral (values
        ('humo_calculadora', h.e <= 0.25), ('humo_bola', h.e <= 0.25 and h.clavo), ('humo_promesas', h.dr <= -5),
        ('humo_discurso', h.eg >= 3 and h.rg = 0), ('humo_silencio', h.ea >= 2 and h.ra = 0),
        ('humo_resurreccion', h.e <= 0.5 and h.p2 = 3), ('humo_personalidad', h.dr >= 3 and h.pd <= -3),
        ('humo_globo', h.e <= 0.25 and h.p1 = 5)) v(k, ok)
     where v.ok
    union all
    select h.pid, 'humo_bocas', h.mid::text, h.mid, h.sid, h.d
      from h join aw w on w.match_id = h.mid and w.award = 'mvp' and w.target_id = h.pid where h.exp_rating < 5
    union all
    select h.pid, 'humo_bano', h.mid::text, h.mid, h.sid, h.d
      from h join public.match_expectations e on e.match_id = h.mid and e.player_id = h.pid and e.mvp
      join aw w on w.match_id = h.mid and w.award = 'vaya_dia' and w.target_id = h.pid
     where public.results_visible(h.mid)
    union all -- primer partido de la temporada con media de exceso >= 3 y 10 o más pronósticos
    (select distinct on (h.pid, h.sid) h.pid, 'humo_industrial', 's' || h.sid, h.mid, h.sid, h.d
       from h where h.sn >= 10 and h.sh >= 3 order by h.pid, h.sid, h.o)
    union all
    select h.pid, 'humo_oraculo', 's' || h.sid, null, h.sid, max(h.d)
      from h join sw s on s.id = h.sid cross join so
     where s.hi <= current_date or (current_date >= s.lo and so.ok)
     group by h.pid, h.sid having count(*) >= 10 and avg(h.e) < 0.75
    union all
    select t.pid, 'viral', coalesce(t.mid::text || ':', '') || t.id, t.mid, t.sid, t.d from mia t where t.tot >= 20
    union all
    select pst.pid, 'prensa_estrella', 's' || pst.sid, null, pst.sid, null from pst
     where pst.pos = 1 and (p_player is null or pst.pid = p_player)
    union all
    select sag.pid, v.k, 's' || sag.sid, null, sag.sid, sag.d
      from sag cross join lateral (values
        ('noche_gloria', sag.fame >= 3), ('noche_pesadilla', sag.mal >= 3), ('alfombra_mia', sag.fame >= 5),
        ('acaparador_gala', sag.fame >= 10), ('triplete', sag.tri), ('antitriplete', sag.anti), ('los_elegidos', sag.eleg)) v(k, ok)
     where v.ok
    union all
    select alb.pid, 'album_completo', 's' || alb.sid, null, alb.sid, alb.d from alb
    union all
    select gg.pid, v.k, 's' || gg.sid, gg.mid, gg.sid, gg.d
      from gg cross join lateral (values
        ('hombre_palabra', gg.palabra), ('vendedor_humo', gg.humo), ('matricula_honor', gg.matricula),
        ('repite_curso', gg.repite), ('alumno_aventajado', gg.aventajado), ('ultimo_suspiro', gg.suspiro),
        ('deberes_verano', gg.deberes), ('contra_pronostico', gg.contra), ('remontada_academica', gg.remontada)) v(k, ok)
     where v.ok
    union all
    select m.pid, v.k, 'm' || to_char(m.month, 'YYYY-MM'), null, m.sid, m.month
      from (select mes.pid, mes.month, mes.sid,
                   bool_or(mes.k = 'mejor_puntuacion') mejor, bool_or(mes.k = 'paquete') paq, bool_or(mes.k = 'bota') bota,
                   bool_or(mes.k = 'camarero') cam, bool_or(mes.k = 'cono') cono, bool_or(mes.k = 'iman') iman,
                   bool_or(mes.k = 'revelacion') rev, count(distinct mes.k) filter (where not mes.neg) buenos
              from mes group by mes.pid, mes.month, mes.sid) m
      cross join lateral (values
        ('mes_perfecto', m.mejor and m.bota and m.cam), ('mes_maldito', m.paq and m.cono and m.iman),
        ('acaparador_mensual', m.buenos >= 5), ('mesias_navidad', m.mejor and extract(month from m.month) = 12),
        ('grinch', m.paq and extract(month from m.month) = 12),
        ('propositos_ano_nuevo', m.rev and extract(month from m.month) = 1)) v(k, ok)
     where v.ok
    union all
    select b.pid, case a.k when 'paquete' then 'cambio_turno' else 'despido_improcedente' end,
           'm' || to_char(b.month, 'YYYY-MM'), null, b.sid, b.month
      from mes a join mes b on b.pid = a.pid and b.n = a.n + 1
     where (a.k, b.k) in (('paquete', 'mejor_puntuacion'), ('mejor_puntuacion', 'paquete'))
    union all
    select mes.pid, 'dos_caras_mes', 's' || mes.sid, null, mes.sid, max(mes.month)
      from mes where mes.sid is not null group by mes.pid, mes.sid
    having bool_or(mes.k = 'mejor_puntuacion') and bool_or(mes.k = 'paquete')
    union all
    select o.player_id, 'contrato_blindado', 's' || o.season_id, null, o.season_id, o.responded_at::date
      from public.contract_offers o
     where o.status = 'accepted' and o.offer_type = 'blindado' and (p_player is null or o.player_id = p_player)
    union all
    select cs.pid, v.k, 's' || cs.sid, cs.mid, cs.sid, cs.d
      from cs cross join lateral (values
        ('contrato_franquicia', cs.franquicia), ('contrato_patrimonio', cs.patrimonio), ('contrato_expediente', cs.expediente),
        ('contrato_segunda', cs.segunda), ('contrato_ascensor', cs.ascensor), ('contrato_despacho', cs.despacho),
        ('contrato_resurreccion', exists (select 1 from ct a join ct b on b.pid = a.pid and b.sid = a.sid and b.o > a.o
           where a.pid = cs.pid and a.sid = cs.sid and a.new_status = 'transferible'
             and b.new_status in ('intocable', 'intransferible')))) v(k, ok)
     where v.ok
    union all
    -- Estado actual sin histórico: la concesión (trophy_grant) es la condición.
    -- shortcut: los no revocables solo dan una obtención en total, como los de trophy_status_v2 en 0154.
    select pt.player_id, pt.trophy_key, 's' || s.id, null, s.id, null
      from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
     cross join public.current_season() s cross join so
     where so.ok and (p_player is null or pt.player_id = p_player)
       and pt.trophy_key in ('rey_vestuario', 'oveja_negra', 'su_majestad', 'objetivo_cumplido', 'agente_desautorizado')
       and (t.revocable or not exists (select 1 from public.trophy_occurrences o
              where o.player_id = pt.player_id and o.trophy_key = pt.trophy_key and o.occ_key <> 's' || s.id
                and o.occ_key <> 'legacy' and o.voided_at is null))

  -- Rachas: SOLO las filas que suman; n = posición sin huecos en su serie (part separa series).
  ), hit (pid, k, len, part, n, mid, sid, d, o) as (
    select mx.pid, v.k, v.len, v.part, mx.n, mx.mid, mx.sid, mx.d, mx.o
      from mx cross join lateral (values
        ('agente_perfecto', 5, '', mx.c), ('mortadelo', 5, '', not mx.c),
        ('agente_elegido', 3, mx.gl::text, mx.c and mx.difficulty = 'legendaria')) v(k, len, part, ok)
     where v.ok
    union all
    select cr.pid, case cr.res when 'w' then 'invicto_retos' else 'saco_retos' end, 5, '', cr.o, cr.mid, cr.sid, cr.d, cr.o
      from cr where cr.res in ('w', 'l')
    union all
    select y.pid, 'mucho_ruido', 5, '', y.i, y.mid, y.sid, y.d, y.i
      from (select cr.*, row_number() over (partition by cr.pid order by cr.o) i from cr where cr.mine) y where y.res = 'l'
    union all
    select rsp.pid, 'sin_miedo_exito', 10, '', rsp.i, rsp.mid, rsp.sid, rsp.d, rsp.i from rsp where rsp.got and rsp.status = 'accepted'
    union all
    select fd.pid, v.k, v.len, '', fd.i, fd.mid, fd.sid, fd.d, fd.i
      from fd cross join lateral (values
        ('ave_fenix', 5, fd.v > fd.pv), ('titanic', 5, fd.v < fd.pv), ('fuego_eterno', 10, fd.v >= 85),
        ('edad_hielo', 10, fd.v < 25), ('incombustible', 20, fd.v >= 65), ('cuesta_abajo', 10, fd.v < 35)) v(k, len, ok)
     where v.ok
    union all
    select h.pid, v.k, v.len, '', h.o, h.mid, h.sid, h.d, h.o
      from h cross join lateral (values
        ('humo_realista', 5, h.e <= 0.5), ('humo_vendedor', 5, h.dr <= -2), ('humo_pinocho', 5, h.dr <= -3),
        ('humo_mercadillo', 3, h.e >= 3)) v(k, len, ok)
     where v.ok
    union all
    select iv.pid, 'censurado', 5, '', iv.o, iv.mid, iv.sid, iv.d, iv.o from iv where iv.ex
    union all
    select u.pid, 'prensa_momento', 3, '', iss.o, null, iss.sid, iss.d, iss.o
      from iss cross join lateral unnest(iss.ids) u(pid) where p_player is null or u.pid = p_player
    union all
    select gp.pid, case when gp.c then 'palabra_honor' else 'promesas_electorales' end, 3, '', gp.o, gp.mid, gp.sid, gp.d, gp.o from gp
    union all
    select z.pid, case z.k when 'revelacion' then 'revelacion_permanente' else 'decepcion_permanente' end, 3, '',
           z.rn, null, z.sid, z.month, z.rn
      from mes z where z.k in ('revelacion', 'decepcion')
    union all
    select dur.pid, dur.k, dur.len, dur.part, row_number() over (partition by dur.pid, dur.k, dur.part order by dur.o),
           dur.mid, dur.sid, dur.d, dur.o
      from dur

  -- Totales: qty sucesos por fila; part = rival (sus restos no se mezclan).
  ), tally (pid, k, len, part, qty, mid, sid, d, o) as (
    select mx.pid, v.k, v.len, '', v.qty, mx.mid, mx.sid, mx.d, mx.o
      from mx cross join lateral (values
        ('filemon', 10, 1, not mx.c and mx.difficulty = 'facil'), ('la_tia', 20, 1, not mx.c),
        ('agente_millonario', 50, mx.reward::int, mx.c), ('contra_viento', 5, 1, mx.c and mx.k = '2'),
        ('especialista_redencion', 5, 1, mx.c and (mx.sk like 'corrige:%' or mx.sk = 'redencion'))) v(k, len, qty, ok)
     where v.ok
    union all
    select cr.pid, v.k, v.len, v.part, v.qty, cr.mid, cr.sid, cr.d, cr.o
      from cr cross join lateral (values
        ('maximo_decimo_meridio', 10, '', 1, cr.res = 'w'), ('el_pacificador', 5, '', 1, cr.res = 'd'),
        ('tu_padre', 3, cr.rival::text, 1, cr.res = 'w'), ('complejo_inferioridad', 5, cr.rival::text, 1, cr.res = 'l'),
        ('cobrador_frac', 100, '', cr.stake::int, cr.res = 'w'), ('hacienda_me_persigue', 100, '', cr.stake::int, cr.res = 'l'),
        ('john_wick', 3, '', 1, cr.res = 'w' and cr.rematch)) v(k, len, part, qty, ok)
     where v.ok
    union all
    select rsp.pid, case when rsp.got then 'el_cobarde' else 'nadie_me_quiere' end, 10, '', 1, rsp.mid, rsp.sid, rsp.d, rsp.i
      from rsp where rsp.status = 'rejected'
    union all
    select h.pid, v.k, v.len, '', 1, h.mid, h.sid, h.d, h.o
      from h cross join lateral (values ('humo_perfil_bajo', 5, h.dr >= 3), ('humo_archivo', 25, true)) v(k, len, ok)
     where v.ok
    union all
    select t.pid, v.k, v.len, '', v.qty, t.mid, t.sid, t.d, t.o
      from tono t cross join lateral (values
        ('portadista', 5, 1, t.kind = 'portada'), ('prensa_rosa', 10, 1, t.kind = 'reto'),
        ('prensa_mala', 10, 1, t.neg), ('prensa_protegido', 10, 1, t.pos),
        ('bufon_mediatico', 30, t.haha::int, t.haha > 0)) v(k, len, qty, ok)
     where v.ok
    union all
    select iv.pid, case iv.status when 'answered' then 'el_tertuliano' else 'sin_comentarios' end,
           case iv.status when 'answered' then 10 else 5 end, '', 1, iv.mid, iv.sid, iv.d, iv.o
      from iv where iv.status in ('answered', 'declined')
    union all
    select c.pid, 'prensa_mourinho', 5, '', 1, c.mid, x.sid, x.d, x.o
      from (select distinct q.player_id pid, q.match_id mid from public.press_coach_questions q
             where q.status = 'answered' and (p_player is null or q.player_id = p_player)) c
      join mm x on x.id = c.mid
    union all
    select z.pid, case z.k when 'mejor_puntuacion' then 'empleado_mes' else 'funcionario_fracaso' end, 5, '', 1,
           null, z.sid, z.month, z.rn
      from mes z where z.k in ('mejor_puntuacion', 'paquete')
    union all
    select gl.pid, v.k, v.len, '', 1, gl.mid, gl.sid, gl.d, gl.si * 10 + gl.slot
      from gl cross join lateral (values
        ('coleccionista_excusas', 10, gl.result = 'failed'),
        ('rehabilitado', 3, gl.result = 'completed' and gl.template_key like 'chapa\_%')) v(k, len, ok)
     where v.ok

  ), block as (
    -- Bloques completos sin solape, en la fila que los completa: floor(longitud / len) por tramo y floor(total / len).
    select r.pid, r.k, r.part, r.mid, r.sid, r.d, r.o, 1 i
      from (select x.*, row_number() over (partition by x.pid, x.k, x.part, x.isle order by x.n) pos
              from (select hit.*, hit.n - row_number() over (partition by hit.pid, hit.k, hit.part order by hit.n) isle from hit) x) r
     where r.pos % r.len = 0
    union all
    select t.pid, t.k, t.part, t.mid, t.sid, t.d, t.o, i::int
      from (select tally.*, sum(tally.qty) over (partition by tally.pid, tally.k, tally.part order by tally.o, tally.mid
                     rows unbounded preceding) c from tally) t
      cross join lateral generate_series(div(t.c - t.qty, t.len) + 1, div(t.c, t.len)) i
  )
  select ev.pid, ev.k, ev.occ, ev.mid, ev.sid::smallint, ev.d::date from ev
  union all
  select b.pid, b.k, 'b' || row_number() over (partition by b.pid, b.k order by b.o, b.part, b.i), b.mid, b.sid::smallint, b.d
    from block b
$$;
revoke all on function public.trophy_occ_b(uuid) from public, anon, authenticated;

-- 2. Reconciliación separada de la concesión: el cron las reparte en dos llamadas (cada una bajo los 8 s de la API).
alter table public.player_progress add column grant_at timestamptz; -- última concesión hecha por el cron

-- = la parte de trophies_sync de 0154 posterior a trophy_grant; las temporadas pasadas de los 5 de estado actual no se anulan.
create function public.trophies_reconcile(p_player uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_season constant smallint := (select id from public.current_season());
  -- trophy_status: se deciden al acabar la temporada, no por año natural.
  v_closers constant text[] := array['goat', 'el_elegido', 'omnipresente', 'tu_quien_eres', 'la_12'];
  -- trophy_status_v2: las únicas que miran solo la temporada actual (0109).
  v_windowed constant text[] := array['nuevo_messi', 'clausula_antijeques', 'fichaje_del_siglo', 'black_friday', 'todo_a_cien',
                                      'producto_descatalogado', 'wallapop', 'activo_toxico', 'el_bitcoin', 'lehman_brothers',
                                      'florentino_perez', 'la_gran_estafa', 'club_27'];
begin
  -- Sin sesión de miembro las fuentes salen vacías y se anularía todo.
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('trophy_grant:' || p_player, 0));
  with ys as materialized (
    select ts.key, yr.y
      from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
           lateral public.trophy_status(p_player, yr.y) ts
      join public.trophies t on t.key = ts.key and t.mode = 'period'
     where ts.ok
  ), past as materialized ( -- temporadas anteriores: ya no se pueden recalcular, no se anulan
    select o.trophy_key, o.occ_key
      from public.trophy_occurrences o join public.trophies t on t.key = o.trophy_key
     where o.player_id = p_player and o.voided_at is null and t.mode = 'period'
       and (t.sort <= 155 or t.key in ('rey_vestuario', 'oveja_negra', 'su_majestad', 'objetivo_cumplido', 'agente_desautorizado'))
       and o.occ_key like 's%' and o.season_id is distinct from v_season
  ), ses as (
    -- shortcut: salvo las de mercado, estas reglas cuentan TODAS las temporadas, así que solo dan una obtención en
    -- total; quitar el límite cuando trophy_status(_v2) las acote a la temporada (antes de empezar la 2.ª).
    select q.key
      from (select ys.key from ys where ys.key = any (v_closers)
            union
            select v.key from public.trophy_status_v2(p_player) v join public.trophies t on t.key = v.key and t.mode = 'period'
             where v.ok) q
     where v_season is not null
       and (q.key = any (v_windowed) or not exists (select 1 from past where past.trophy_key = q.key))
  ), real as materialized (
    select distinct on (q.trophy_key, q.occ_key) q.*
      from (
        select pt.trophy_key, 'u' occ_key, null::uuid match_id, null::smallint season_id, null::date effective_on
          from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
         where pt.player_id = p_player and t.mode = 'unique'
        union all select ys.key, 'y' || ys.y, null, null, null from ys where ys.key <> all (v_closers)
        union all select ses.key, 's' || v_season, null, v_season, null from ses
        union all select a.trophy_key, a.occ_key, a.match_id, a.season_id, a.effective_on from public.trophy_occ_a(p_player) a
        union all select b.trophy_key, b.occ_key, b.match_id, b.season_id, b.effective_on from public.trophy_occ_b(p_player) b
        union all select r.trophy_key, r.occ_key, r.match_id, r.season_id, r.effective_on from public.trophy_occ_rajadas(p_player) r
        union all select v.trophy_key, v.occ_key, v.match_id, v.season_id, v.effective_on from public.trophy_occ_votos(p_player) v) q
     order by q.trophy_key, q.occ_key
  ), expected as materialized (
    select * from real
    union all -- poseído sin ninguna obtención conocida
    select pt.trophy_key, 'legacy', null, null, null
      from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
     where pt.player_id = p_player and t.mode <> 'unique'
       and not exists (select 1 from real where real.trophy_key = pt.trophy_key)
       and not exists (select 1 from past where past.trophy_key = pt.trophy_key)
  ), up as (
    insert into public.trophy_occurrences as o (player_id, trophy_key, occ_key, match_id, season_id, effective_on)
    select p_player, e.trophy_key, e.occ_key, e.match_id, e.season_id, e.effective_on from expected e
    on conflict (player_id, trophy_key, occ_key) do update
      set match_id = excluded.match_id, season_id = excluded.season_id, effective_on = excluded.effective_on, voided_at = null
      where (o.match_id, o.season_id, o.effective_on, o.voided_at)
            is distinct from (excluded.match_id, excluded.season_id, excluded.effective_on, null::timestamptz)
  )
  update public.trophy_occurrences o set voided_at = now()
   where o.player_id = p_player and o.voided_at is null
     and not exists (select 1 from expected e where e.trophy_key = o.trophy_key and e.occ_key = o.occ_key)
     and not exists (select 1 from past p where p.trophy_key = o.trophy_key and p.occ_key = o.occ_key);
end $$;

create or replace function public.trophies_sync(p_player uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.trophy_grant(p_player);
  perform public.trophies_reconcile(p_player);
  insert into public.player_progress (player_id, trophies_at) values (p_player, clock_timestamp())
  on conflict (player_id) do update set trophies_at = excluded.trophies_at;
end $$;

-- 3. Cron. Las fases siguientes redefinen xp_sync, adn_sync y rajadas_freeze.
create function public.xp_sync() returns void language sql volatile security definer set search_path = '' as $$ select $$;
create function public.adn_sync() returns void language sql volatile security definer set search_path = '' as $$ select $$;
create function public.rajadas_freeze() returns void language sql volatile security definer set search_path = '' as $$ select $$;

-- true = queda trabajo de 'trofeos' para hoy. Cada llamada hace UNA cosa: el libro de récords, la concesión de un
-- jugador o sus obtenciones. Un fallo marca al jugador como hecho hoy y no para al resto.
create function public.progress_cron(p_step text) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_admin uuid;
  v_p uuid;
  v_done timestamptz;
  v_grant timestamptz;
  v_today constant timestamptz := date_trunc('day', now());
begin
  if p_step is null or p_step not in ('trofeos', 'rajadas', 'adn', 'xp') then
    raise exception 'paso desconocido' using errcode = '22023';
  end if;
  -- Como press_cron: sesión de un admin activo SOLO en esta transacción.
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return false; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('progress_cron', 0)) then return false; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);

  if p_step = 'xp' then perform public.xp_sync(); return false; end if;
  if p_step = 'adn' then perform public.adn_sync(); return false; end if;
  if p_step = 'rajadas' then perform public.rajadas_freeze(); return false; end if;

  select p.id, g.trophies_at, g.grant_at into v_p, v_done, v_grant
    from public.players p left join public.player_progress g on g.player_id = p.id
   where p.active and not p.pending and (g.trophies_at is null or g.trophies_at < v_today)
   order by g.trophies_at nulls first, p.id limit 1;
  if v_p is null then return false; end if;

  -- Los trofeos de récords leen la caché: sin visitas puede llevar días sin refrescarse.
  if exists (select 1 from public.records_cache c where c.id = 1 and c.at < v_today) then
    begin
      perform public.records_cache_refresh();
      return true;
    exception when others or query_canceled then
      raise warning 'progress_cron records_cache_refresh: % %', sqlstate, sqlerrm;
    end;
  end if;

  begin
    if v_grant is null or v_grant <= coalesce(v_done, '-infinity') then
      perform public.trophy_grant(v_p);
      insert into public.player_progress (player_id, grant_at) values (v_p, clock_timestamp())
      on conflict (player_id) do update set grant_at = excluded.grant_at;
      return true;
    end if;
    perform public.trophies_reconcile(v_p);
  exception when others or query_canceled then
    raise warning 'progress_cron trofeos %: % %', v_p, sqlstate, sqlerrm;
  end;
  insert into public.player_progress (player_id, trophies_at) values (v_p, clock_timestamp())
  on conflict (player_id) do update set trophies_at = excluded.trophies_at;
  return exists (select 1 from public.players p left join public.player_progress g on g.player_id = p.id
                  where p.active and not p.pending and (g.trophies_at is null or g.trophies_at < v_today));
end $$;

-- 4. Vitrina. Grado de cada trofeo poseído: nº de obtenciones vigentes (mínimo la del propio desbloqueo).
create function public.trophy_owned()
returns table (player_id uuid, trophy_key text, unlocked_at timestamptz, grade int, n int)
language sql stable security definer set search_path = '' as $$
  select pt.player_id, pt.trophy_key, pt.unlocked_at, public.trophy_grade(greatest(1, coalesce(o.c, 0)), t.scale),
         greatest(1, coalesce(o.c, 0))
    from public.player_trophies pt
    join public.trophies t on t.key = pt.trophy_key
    left join (select y.player_id, y.trophy_key, count(*)::int c from public.trophy_occurrences y
                where y.voided_at is null group by y.player_id, y.trophy_key) o
      on o.player_id = pt.player_id and o.trophy_key = pt.trophy_key
$$;

-- Hitos propios, sin partido. effective_on null = sin fecha.
create function public.trophy_history(p_key text)
returns table (grade int, n int, effective_on date, season_id smallint)
language sql stable security definer set search_path = '' as $$
  select m.grade, m.n, m.effective_on, m.season_id from public.trophy_milestones() m
   where public.is_member() and m.player_id = public.me() and m.trophy_key = p_key
   order by m.n
$$;

-- % de cuentas activas con grado >= grade. Sin fila = 0 %. pct null = privado o menos de 5 elegibles (una fila fija por
-- clave, haya o no quien lo tenga). Los secretos que no tienes no salen.
-- shortcut: una fila por (clave, grado con titulares); paginar si pasa de las 1000 filas de la API.
create function public.trophy_exclusivity()
returns table (key text, grade int, pct numeric)
language sql stable security definer set search_path = '' as $$
  with el as materialized (
    select p.id from public.players p where p.active and not p.pending and p.user_id is not null and public.is_member()
  ), tot as (select count(*) c from el
  ), own as materialized (
    select o.trophy_key, o.grade from public.trophy_owned() o join el on el.id = o.player_id
  ), vis as (
    select t.key, t.private, t.mode from public.trophies t
     where public.is_member() and (not t.secret or exists (select 1 from public.player_trophies pt
              where pt.player_id = public.me() and pt.trophy_key = t.key))
  )
  select v.key, null::int, null::numeric from vis v cross join tot where v.private or tot.c < 5
  union all
  select v.key, g.grade, round(100.0 * count(*) / tot.c, 1)
    from vis v cross join tot
    join own on own.trophy_key = v.key
    cross join lateral generate_series(case when v.mode = 'unique' then 0 else 1 end, own.grade) g(grade)
   where not v.private and tot.c >= 5
   group by v.key, g.grade, tot.c
$$;

-- Vitrina de un jugador. A terceros: sin privados (D5) ni descripción de los secretos.
create function public.trophy_showcase(p_player uuid)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz,
               rarity text, mode text, grade int, n int)
language sql stable security definer set search_path = '' as $$
  select t.key, t.label, t.emoji, case when t.secret and p_player is distinct from public.me() then '' else t.descripcion end,
         o.unlocked_at, t.rarity, t.mode, o.grade, o.n
    from public.trophy_owned() o join public.trophies t on t.key = o.trophy_key
   where public.is_member() and o.player_id = p_player and (p_player = public.me() or not t.private)
     -- 'rajado' como en my_trophies: solo mientras haya una media negativa visible.
     and (t.key <> 'rajado' or exists (select 1 from public.stat_rows() r where r.target_id = p_player and r.avg_score < 0))
   order by t.sort
$$;

-- Coleccionistas (cuentas activas, sin privados). Con temporada: lo desbloqueado, obtenido y ascendido en ella.
-- shortcut: las obtenciones por año natural y las únicas no tienen temporada; solo cuentan en el histórico.
create function public.trophy_rankings(p_season smallint default null)
returns table (player_id uuid, families int, common int, uncommon int, rare int, epic int, legendary int,
               diamonds int, occurrences int, ascents int)
language sql stable security definer set search_path = '' as $$
  with el as materialized (
    select p.id from public.players p where p.active and not p.pending and p.user_id is not null and public.is_member()
  ), sw as (select s.lo, s.hi from public.season_windows() s where s.id = p_season
  ), own as materialized (
    select o.player_id, t.rarity, o.grade
      from public.trophy_owned() o join public.trophies t on t.key = o.trophy_key and not t.private
     where p_season is null or exists (select 1 from sw where (o.unlocked_at at time zone 'Europe/Madrid')::date >= sw.lo
                                                        and (o.unlocked_at at time zone 'Europe/Madrid')::date < sw.hi)
  ), mil as materialized (
    select m.player_id, m.grade from public.trophy_milestones() m
      join public.trophies t on t.key = m.trophy_key and not t.private
     where p_season is null or m.season_id = p_season
  ), occ as (
    select y.player_id, count(*)::int c from public.trophy_occurrences y
      join public.trophies t on t.key = y.trophy_key and not t.private
     where y.voided_at is null and (p_season is null or y.season_id = p_season) group by y.player_id
  )
  select el.id, count(own.rarity)::int,
         count(*) filter (where own.rarity = 'common')::int, count(*) filter (where own.rarity = 'uncommon')::int,
         count(*) filter (where own.rarity = 'rare')::int, count(*) filter (where own.rarity = 'epic')::int,
         count(*) filter (where own.rarity = 'legendary')::int,
         case when p_season is null then count(*) filter (where own.grade = 6)
              else (select count(*) from mil where mil.player_id = el.id and mil.grade = 6) end::int,
         coalesce((select occ.c from occ where occ.player_id = el.id), 0),
         (select count(*) from mil where mil.player_id = el.id and mil.grade >= 2)::int
    from el left join own on own.player_id = el.id
   group by el.id
   order by 2 desc, el.id
$$;

-- Sobre de trofeo: también los ascensos de grado.
drop function public.unseen_trophies();
create function public.unseen_trophies()
returns table (key text, label text, emoji text, grade int, rarity text)
language sql stable security definer set search_path = '' as $$
  select t.key, t.label, t.emoji, g.grade, t.rarity
    from public.player_trophies pt
    join public.trophies t on t.key = pt.trophy_key
    cross join lateral (select public.trophy_grade(greatest(1, count(*)::int), t.scale) grade from public.trophy_occurrences o
                         where o.player_id = pt.player_id and o.trophy_key = pt.trophy_key and o.voided_at is null) g
   where pt.player_id = public.me() and public.is_member() and (not pt.seen or g.grade > greatest(pt.seen_grade, 1)) -- Madera ya la cubre `seen`
   order by pt.unlocked_at, t.sort
$$;

create or replace function public.mark_trophies_seen(p_keys text[])
returns void
language sql volatile security definer set search_path = '' as $$
  update public.player_trophies pt
     set seen = true,
         seen_grade = (select public.trophy_grade(greatest(1, count(o.occ_key)::int), t.scale)
                         from public.trophies t left join public.trophy_occurrences o
                           on o.trophy_key = t.key and o.player_id = pt.player_id and o.voided_at is null
                        where t.key = pt.trophy_key group by t.scale)
   where pt.player_id = public.me() and pt.trophy_key = any (p_keys);
$$;

revoke all on function public.trophies_reconcile(uuid), public.trophies_sync(uuid), public.xp_sync(), public.adn_sync(),
  public.rajadas_freeze(), public.progress_cron(text), public.trophy_owned(), public.trophy_history(text),
  public.trophy_exclusivity(), public.trophy_showcase(uuid), public.trophy_rankings(smallint), public.unseen_trophies(),
  public.mark_trophies_seen(text[]) from public, anon, authenticated;
grant execute on function public.progress_cron(text) to service_role;
grant execute on function public.trophy_history(text), public.trophy_exclusivity(), public.trophy_showcase(uuid),
  public.trophy_rankings(smallint), public.unseen_trophies(), public.mark_trophies_seen(text[]) to authenticated;

-- 5. Backfill: obtenciones de cada cuenta activa. Nadie pierde trofeos (se restaura lo que la concesión retiraría), lo
-- nuevo queda visto y fechado en el primer partido de la temporada, sin avisos ni noticias.
set local statement_timeout = 0;
do $$
declare
  v_admin uuid;
  v_first timestamptz;
  v_had jsonb;
  r record;
begin
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  begin
    perform public.records_cache_refresh();
  exception when others or query_canceled then
    raise warning '0157 records_cache_refresh: % %', sqlstate, sqlerrm;
  end;
  select min(m.played_on)::timestamp at time zone 'Europe/Madrid' into v_first
    from public.matches m cross join public.current_season() s
   where m.published and not m.cancelled and m.played_on >= s.lo and m.played_on < s.hi;
  for r in select p.id from public.players p where p.active and not p.pending order by p.id loop
    select coalesce(jsonb_agg(to_jsonb(pt)), '[]') into v_had from public.player_trophies pt where pt.player_id = r.id;
    perform public.trophy_grant(r.id);
    update public.player_trophies pt set seen = true, unlocked_at = coalesce(v_first, pt.unlocked_at)
     where pt.player_id = r.id
       and not exists (select 1 from jsonb_array_elements(v_had) h where h->>'trophy_key' = pt.trophy_key);
    insert into public.player_trophies
    select * from jsonb_populate_recordset(null::public.player_trophies, v_had)
    on conflict do nothing;
    perform public.trophies_reconcile(r.id);
    update public.player_trophies pt set seen_grade = o.grade
      from public.trophy_owned() o
     where pt.player_id = r.id and o.player_id = r.id and o.trophy_key = pt.trophy_key;
    insert into public.player_progress (player_id, trophies_at) values (r.id, clock_timestamp())
    on conflict (player_id) do update set trophies_at = excluded.trophies_at;
  end loop;
end $$;
