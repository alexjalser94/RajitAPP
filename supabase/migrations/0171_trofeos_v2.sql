-- 0171: 39 trofeos secretos de forma (11), récords (12), premios mensuales (5) y Museo (11). Sort 340-378.
-- * Solo fuentes visibles o congeladas: form_series/form_rust, record_events, month_award_results, season_award_results
--   YA revelados, legend_unlocks y gala_speeches. Ninguna tabla de votos ni recibos, ni recuentos: no salen por ninguna RPC.
-- * Únicos (un hito no se vuelve a conceder, spec 06 §17) y no revocables. 0 €, sin noticias.
-- * Interna nueva trophy_status_v2026, sumada en trophy_status_v5 (= 0119 más una línea).
-- * «Magnífico» = los_elegidos; Renacimiento/Decadencia ya existían. Dos nombres de la spec chocaban con trofeos de 0086:
--   «Montaña rusa» -> «Carrusel de emociones» y «El pueblo ha hablado» -> «Sentencia popular».
set local statement_timeout = 0; -- db push: el backfill no debe cortarse

-- 1. Catálogo. colon = false en los que obligan a fallar, a faltar o a no ganar.
insert into public.trophies (key, label, emoji, descripcion, sort, rarity, xp_policy, negative, colon, season, revocable, secret, mode)
select v.key, v.label, v.emoji, v.descripcion, v.sort, v.rarity, v.xp, v.neg, v.colon, false, false, true, 'unique'
  from (values
    ('forma_carrusel', 'Carrusel de emociones', '🎠', 'Pasar por 5 niveles de forma distintos en 10 partidos.', 340, 'rare', 'ELIGIBLE', false, false),
    ('forma_inmutable', 'Hombre inmutable', '🗿', 'Estar 10 partidos seguidos en el mismo nivel de forma.', 341, 'rare', 'ELIGIBLE', false, true),
    ('forma_por_encima', 'Por encima de tus posibilidades', '🚀', 'Sacar 5 veces una nota al menos 2 puntos por encima de tu media habitual.', 342, 'rare', 'ELIGIBLE', false, true),
    ('forma_se_busca', 'Se busca', '🔎', 'Sacar 5 veces una nota al menos 2 puntos por debajo de tu media habitual.', 343, 'rare', 'UNSPORTING_ZERO', true, true),
    ('forma_regreso_rey', 'El regreso del rey', '👑', 'Ser MVP en tu primer partido tras faltar a 5 o más seguidos.', 344, 'epic', 'UNVERIFIED_ZERO', false, false),
    ('forma_regreso_cono', 'El regreso del cono', '🚧', 'Ser ÑVP en tu primer partido tras faltar a 5 o más seguidos.', 345, 'epic', 'UNSPORTING_ZERO', true, true),
    ('forma_mil_caras', 'Hombre de las mil caras', '🎭', 'Pasar por los 11 niveles de forma.', 346, 'legendary', 'ELIGIBLE', false, false),
    ('forma_momento', 'Futbolista del momento', '🌠', 'Ser el jugador más en forma durante 5 partidos seguidos del equipo.', 347, 'epic', 'ELIGIBLE', false, true),
    ('forma_farolillo', 'Farolillo rojo', '🏮', 'Ser el jugador menos en forma durante 5 partidos seguidos del equipo.', 348, 'epic', 'UNSPORTING_ZERO', true, true),
    ('forma_desempolvado', 'Desempolvado', '🧹', 'Recuperar jugando toda la forma perdida por faltar (10 puntos o más).', 349, 'uncommon', 'UNVERIFIED_ZERO', false, false),
    ('forma_pieza_museo', 'Pieza de museo', '🏺', 'Perder 25 puntos de forma por no jugar.', 350, 'uncommon', 'UNSPORTING_ZERO', true, true),
    ('record_guinness', 'Guinness', '📖', 'Batir por primera vez un récord del club.', 351, 'uncommon', 'ELIGIBLE', false, true),
    ('record_patrimonio', 'Patrimonio del récord', '🏰', 'Conservar un récord durante 30 partidos.', 352, 'rare', 'ELIGIBLE', false, true),
    ('record_inamovible', 'Récord inamovible', '🪨', 'Conservar un récord durante una temporada entera.', 353, 'epic', 'ELIGIBLE', false, true),
    ('record_reconquista', 'La reconquista', '🏇', 'Recuperar un récord que habías perdido.', 354, 'rare', 'ELIGIBLE', false, false),
    ('record_inmejorable', 'Mejorando lo inmejorable', '📈', 'Superar tu propio récord del club.', 355, 'rare', 'ELIGIBLE', false, true),
    ('record_destructor', 'Destructor de mitos', '🔨', 'Quitarles un récord a 5 personas distintas.', 356, 'rare', 'ELIGIBLE', false, true),
    ('record_usurpador', 'Usurpador', '🦹', 'Quitarle 3 récords distintos al mismo jugador.', 357, 'uncommon', 'ELIGIBLE', false, true),
    ('record_destronado', 'Rey destronado', '♟️', 'Perder 3 récords en un mismo partido.', 358, 'uncommon', 'UNSPORTING_ZERO', true, true),
    ('record_historica', 'Jornada histórica', '🗞️', 'Batir 3 récords positivos en un mismo partido.', 359, 'epic', 'ELIGIBLE', false, true),
    ('record_olvidar', 'Día para olvidar', '🌧️', 'Batir 3 récords negativos en un mismo partido.', 360, 'epic', 'UNSPORTING_ZERO', true, true),
    ('record_fuera_libros', 'Fuera de los libros', '🚮', 'Quedarte sin ningún récord después de haber tenido 5 a la vez.', 361, 'epic', 'UNSPORTING_ZERO', true, true),
    ('record_historia_viva', 'Historia viva', '🏟️', 'Batir 25 récords distintos.', 362, 'legendary', 'ELIGIBLE', false, true),
    ('mes_ultimo_baile', 'El último baile', '🕺', 'Ser Mejor puntuación del último mes de la temporada.', 363, 'epic', 'ELIGIBLE', false, true),
    ('mes_vacaciones', 'Vacaciones merecidas', '🏖️', 'Ser Paquete del último mes de la temporada.', 364, 'epic', 'UNSPORTING_ZERO', true, true),
    ('mes_aspirante', 'Eterno aspirante', '🪜', 'Quedar 5 meses entre los 3 mejores sin ganar.', 365, 'rare', 'ELIGIBLE', false, false),
    ('mes_maldicion', 'La maldición del segundo', '🥈', 'Quedar segundo del mes 3 veces seguidas en una temporada.', 366, 'epic', 'ELIGIBLE', false, false),
    ('mes_ano_vida', 'El año de mi vida', '📆', 'Ser Mejor puntuación en al menos la mitad de los meses de una temporada.', 367, 'legendary', 'ELIGIBLE', false, true),
    ('museo_promesa', 'Eterna promesa', '🌱', 'Ser nominado 5 veces al Balón de Oro sin ganarlo nunca.', 368, 'legendary', 'ELIGIBLE', false, false),
    ('museo_finalista', 'Siempre finalista', '🎗️', 'Quedarte 10 veces en la nominación a un premio del Museo.', 369, 'epic', 'ELIGIBLE', false, false),
    ('museo_casa', 'El Museo es mi casa', '🏠', 'Conseguir 5 distinciones de la Galería de leyendas.', 370, 'legendary', 'ELIGIBLE', false, true),
    ('museo_discurso', 'Discurso eterno', '🎙️', 'Publicar 10 discursos de ganador.', 371, 'rare', 'UNVERIFIED_ZERO', false, true),
    ('museo_discurso_blanco', 'Discurso en blanco', '📄', 'Dejar 5 premios sin discurso una semana después de la gala.', 372, 'uncommon', 'UNSPORTING_ZERO', false, false),
    ('museo_academia', 'Favorito de la Academia', '🎬', 'Ganar 5 premios votados distintos de la gala.', 373, 'epic', 'VOTING_MANIPULATION_ZERO', false, true),
    ('museo_sentencia', 'Sentencia popular', '⚖️', 'Ganar 3 premios votados de la vergüenza en una gala.', 374, 'epic', 'UNSPORTING_ZERO', true, true),
    ('museo_reivindicacion', 'Reivindicación de oro', '💛', 'Ganar Infravalorado y Balón de Oro en la misma temporada.', 375, 'legendary', 'ELIGIBLE', false, true),
    ('museo_humo', 'El humo se disipa', '💨', 'Ganar Rey del humo y Balón de Plomo en la misma temporada.', 376, 'legendary', 'UNSPORTING_ZERO', true, true),
    ('museo_apocalipsis', 'Apocalipsis', '🐎', 'Entrar en Los 7 Jinetes de una temporada.', 377, 'epic', 'UNSPORTING_ZERO', true, true),
    ('museo_cambio_bando', 'Cambio de bando', '🔀', 'Pasar de Los 7 Jinetes a Los 7 Magníficos en la temporada siguiente.', 378, 'legendary', 'ELIGIBLE', false, false)
  ) v(key, label, emoji, descripcion, sort, rarity, xp, neg, colon);

-- 2. Condiciones. Necesita sesión de miembro (form_series) y la caché de récords al día (my_trophies y el cron la refrescan).
create function public.trophy_status_v2026(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with sw as materialized (
    select s.id, s.lo, s.hi, (row_number() over (order by s.starts_on))::int si,
           -- acabada = sin ningún partido por jugar o votar, también en las temporadas pasadas
           (s.hi <= current_date or (current_date >= s.lo and public.season_over()))
             and not exists (select 1 from public.matches m where not m.cancelled and m.played_on >= s.lo and m.played_on < s.hi
                                and (not m.finished or coalesce(m.voting_closes_at > now(), false))) ended
      from public.season_windows() s
  ), ms as materialized ( -- mo = el de record_rows_calc
    select m.id, m.played_on d, sw.id sid, m.voting_closes_at <= now() closed,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id)::int mo
      from public.matches m left join sw on m.played_on >= sw.lo and m.played_on < sw.hi
     where m.published and m.finished and not m.cancelled

  -- Forma.
  ), prm as (select public.form_params() p
  ), fs as materialized (
    select s.player_id pid, s.match_id mid, s.ord, round(s.f) v, s.score, s.mvp, s.vaya, s.b, s.k from public.form_series() s
  ), ru as materialized (select * from public.form_rust()
  ), bd as materialized ( -- las 11 bandas de LEVELS (lib/form.ts), solo forma consolidada
    select row_number() over (order by fs.ord) i, width_bucket(fs.v, array[5, 15, 25, 35, 45, 55, 65, 75, 85, 95]::numeric[]) band
      from fs where fs.pid = p_player and fs.v is not null
  ), hab as ( -- habitual ANTES del partido, como player_form: sin las 5 notas previas y con 5 más por detrás
    select fs.score, avg(fs.score) over w ref, count(*) over w n
      from fs join ms on ms.id = fs.mid where fs.pid = p_player
    window w as (partition by ms.sid order by fs.ord rows between unbounded preceding and 6 preceding)
  ), mine as (
    select ru.*, lag(ru.misses) over w pm, count(*) filter (where ru.pen = 0) over (w rows between unbounded preceding and 1 preceding) g
      from ru where ru.player_id = p_player window w as (partition by ru.season_id order by ru.mo)
  ), back as (select fs.mvp, fs.vaya from mine join fs on fs.pid = p_player and fs.mid = mine.match_id where mine.played and mine.pm >= 5
  ), tl as ( -- = form_timeline sin volver a calcular form_series
    select x.*, max(x.b) over (partition by x.player_id, x.season_id, x.g) cb, max(x.k) over (partition by x.player_id, x.season_id, x.g) ck
      from (select ru.player_id, ru.season_id, ru.mo, ru.misses, ru.pen, fs.b, fs.k,
                   count(fs.b) over (partition by ru.player_id, ru.season_id order by ru.mo) g
              from ru left join fs on fs.pid = ru.player_id and fs.mid = ru.match_id) x
  ), rk as ( -- ranking tras cada partido: forma consolidada y menos de 4 ausencias seguidas
    select x.*, max(x.f) over (partition by x.mo) hi, min(x.f) over (partition by x.mo) lo
      from (select tl.player_id, tl.season_id, tl.mo, round(least(100, greatest(0, tl.cb - tl.pen))) f
              from tl cross join prm
             where tl.ck >= (prm.p->>'consolidated')::int and tl.misses < (prm.p->>'rusty_team_matches')::int) x
  ), rkrun as (
    select y.top, count(*) n
      from (select z.top, z.season_id, z.mo - row_number() over (partition by z.top, z.season_id order by z.mo) isl
              from (select rk.f = rk.hi top, rk.season_id, rk.mo from rk
                     where rk.player_id = p_player and rk.hi <> rk.lo and rk.f in (rk.hi, rk.lo)) z) y
     group by y.top, y.season_id, y.isl
  ), frm as (
    select
      exists (select 1 from bd a where (select count(distinct b.band) from bd b where b.i between a.i - 9 and a.i) >= 5) carrusel,
      exists (select 1 from (select bd.band, bd.i - row_number() over (partition by bd.band order by bd.i) isl from bd) y
               group by y.band, y.isl having count(*) >= 10) inmutable,
      (select count(distinct bd.band) from bd) = 11 caras,
      (select count(*) from hab where hab.n >= 5 and hab.score - hab.ref >= 2) >= 5 encima,
      (select count(*) from hab where hab.n >= 5 and hab.score - hab.ref <= -2) >= 5 busca,
      exists (select 1 from back where back.mvp) rey, exists (select 1 from back where back.vaya) cono,
      exists (select 1 from rkrun where rkrun.top and rkrun.n >= 5) momento,
      exists (select 1 from rkrun where not rkrun.top and rkrun.n >= 5) farol,
      -- cada grupo g acaba en su único pen = 0, así que el máximo es siempre anterior
      exists (select 1 from mine group by mine.season_id, mine.g
               having max(mine.pen) >= 10 and bool_or(mine.pen = 0 and mine.played)) polvo,
      exists (select 1 from mine where mine.pen >= 25) pieza

  -- Récords: solo partidos con la votación cerrada. Sin chapas, marcas del equipo ni los totales de trofeos y cartas
  -- (circulares), como xp_record (0158).
  ), ev as materialized (
    select x.* from (
      select e.key, e.mo, e.match_id, e.type, e.owners, e.displaced, d.neg, d.grain, d.grain <> 'T' and d.section <> 'premios' jor,
             coalesce(lag(e.owners) over (partition by e.key order by e.mo), '{}') prev
        from public.record_events e join public.record_defs() d on d.key = e.key
       where not d.minor and d.section <> 'equipo' and e.key not in ('trofeos_total', 'cartas_tipos_total')) x
     where exists (select 1 from ms where ms.id = x.match_id and ms.closed)
  ), won as ( -- marcas batidas; mejorar la propia solo cuenta en las de un partido (spec 06 §13.4)
    select ev.*, p_player = any (ev.prev) own from ev
     where ev.type <> 'ESTABLISHED' and ev.type <> 'TIED' and p_player = any (ev.owners)
       and (ev.grain = 'P' or p_player <> all (ev.prev))
  ), lost as (select ev.key, ev.mo, ev.jor from ev where p_player = any (ev.displaced)
  ), took as (
    select ev.key, u.p from ev cross join lateral unnest(ev.displaced) u(p) where p_player = any (ev.owners)
  ), gain as (select ev.key, ev.mo from ev where p_player = any (ev.owners) and p_player <> all (ev.prev)
  ), span as ( -- [desde, hasta): hasta = partido en que lo pierde
    select gain.mo a, (select min(lost.mo) from lost where lost.key = gain.key and lost.mo > gain.mo) z from gain
  ), held as (
    select x.mo, sum(x.n) over (order by x.mo) n
      from (select y.mo, sum(y.v) n from (select gain.mo, 1 v from gain union all select lost.mo, -1 from lost) y group by y.mo) x
  ), full_season as (
    select min(ms.mo) a, max(ms.mo) z from ms join sw on sw.id = ms.sid where sw.ended and ms.closed group by ms.sid having count(*) >= 5
  ), rec as (
    select
      exists (select 1 from won) guinness,
      exists (select 1 from span where coalesce(span.z, (select max(ms.mo) + 1 from ms where ms.closed)) - span.a >= 30) patrimonio,
      exists (select 1 from span join full_season f on span.a <= f.a and (span.z is null or span.z > f.z)) inamovible,
      exists (select 1 from won join lost on lost.key = won.key and lost.mo < won.mo where not won.own) reconquista,
      exists (select 1 from won where won.own) inmejorable,
      (select count(distinct took.p) from took) >= 5 destructor,
      exists (select 1 from took group by took.p having count(distinct took.key) >= 3) usurpador,
      exists (select 1 from lost where lost.jor group by lost.mo having count(*) >= 3) destronado,
      exists (select 1 from won where won.jor and not won.neg group by won.mo having count(*) >= 3) historica,
      exists (select 1 from won where won.jor and won.neg group by won.mo having count(*) >= 3) olvidar,
      exists (select 1 from held x join held y on y.mo > x.mo where x.n >= 5 and y.n = 0) fuera,
      (select count(distinct won.key) from won) >= 25 viva

  -- Mensuales congelados. Mes válido = con Mejor puntuación entregada. La temporada solo cuenta acabada y con TODOS sus
  -- meses congelados: si no, el penúltimo pasaría por último.
  ), cal as ( -- meses competibles (spec 10): con menos de 2 partidos ni suman ni rompen
    select c.sid, c.month, row_number() over (partition by c.sid order by c.month) o
      from (select distinct x.sid, x.month
              from (select (select s.id from public.season_of(m.played_on) s) sid, date_trunc('month', m.played_on)::date as month,
                           count(*) over (partition by date_trunc('month', m.played_on)) n
                      from public.matches m where not m.cancelled) x
             where x.n >= (public.month_params()->>'main_min_team_matches')::int) c
  ), mes as materialized (
    select x.*, row_number() over (partition by x.sid order by x.month) n, count(*) over (partition by x.sid) tot,
           coalesce(sw.ended and not exists (select 1 from ms where ms.sid = x.sid
              and not exists (select 1 from public.month_award_results r where r.month = date_trunc('month', ms.d)::date)), false) fin
      from (select r.month, coalesce(l.sid, (select s.id from public.season_of(r.month) s)) sid,
                   r.awards @> jsonb_build_array(jsonb_build_object('key', 'mejor_puntuacion', 'holders', h.j)) jdm,
                   r.awards @> jsonb_build_array(jsonb_build_object('key', 'paquete', 'holders', h.j)) paq,
                   (select (t->>'rank')::int from jsonb_array_elements(r.top3) t where t->>'player_id' = p_player::text) pos
              from public.month_award_results r left join ms l on l.id = r.last_match
              cross join (select jsonb_build_array(jsonb_build_object('player_id', p_player)) j) h
             where r.awards @> '[{"key":"mejor_puntuacion"}]') x
      left join sw on sw.id = x.sid
  ), mon as (
    select
      exists (select 1 from mes where mes.fin and mes.n = mes.tot and mes.jdm) baile,
      exists (select 1 from mes where mes.fin and mes.n = mes.tot and mes.paq) vacas,
      (select count(*) from mes where mes.pos <= 3 and not mes.jdm) >= 5 aspirante,
      exists (select 1 from (select mes.sid, cal.o - row_number() over (partition by mes.sid order by mes.month) isl
                                from mes join cal on cal.sid = mes.sid and cal.month = mes.month where mes.pos = 2) y
               group by y.sid, y.isl having count(*) >= 3) maldicion,
      exists (select 1 from mes where mes.fin and mes.tot >= 4 group by mes.sid, mes.tot
              having 2 * count(*) filter (where mes.jdm) >= mes.tot) ano

  -- Museo y gala: SOLO premios revelados. Las selecciones de 7 no son premios.
  ), sa as materialized (
    select r.season_id sid, sw.si, r.award_key k, r.source, r.shame, r.revealed_at, r.award_key in ('los_7_magnificos', 'los_7_jinetes') grp,
           p_player = any (r.winner_ids) win
      from public.season_award_results r join sw on sw.id = r.season_id
     where r.revealed_at is not null and (p_player = any (r.winner_ids) or p_player = any (r.nominee_ids))
  ), sp as (
    select sa.revealed_at, g.body is not null said, not coalesce(g.hidden, true) shown
      from sa left join public.gala_speeches g on g.season_id = sa.sid and g.award_key = sa.k and g.player_id = p_player
     where sa.win and not sa.grp
  ), mus as (
    select
      (select count(*) from sa where sa.k = 'balon_oro' and not sa.win) >= 5
        and not exists (select 1 from sa where sa.k = 'balon_oro' and sa.win) promesa,
      (select count(*) from sa where not sa.win and not sa.grp) >= 10 finalista,
      (select count(distinct l.legend_key) from public.legend_unlocks l where l.player_id = p_player) >= 5 casa,
      (select count(*) from sp where sp.shown) >= 10 discurso,
      -- shortcut: gala_speech no caduca; el plazo de la spec (7 días) solo cuenta aquí. Moverlo a gala_params si se limita.
      (select count(*) from sp where not sp.said and sp.revealed_at + interval '7 days' < now()) >= 5 blanco,
      (select count(distinct sa.k) from sa where sa.win and sa.source = 'vote') >= 5 academia,
      exists (select 1 from sa where sa.win and sa.source = 'vote' and sa.shame group by sa.sid having count(*) >= 3) sentencia,
      exists (select 1 from sa a join sa b on b.sid = a.sid where a.win and b.win and a.k = 'infravalorado' and b.k = 'balon_oro') reivindica,
      exists (select 1 from sa a join sa b on b.sid = a.sid where a.win and b.win and a.k = 'rey_del_humo' and b.k = 'balon_plomo') humo,
      exists (select 1 from sa where sa.win and sa.k = 'los_7_jinetes') jinetes,
      exists (select 1 from sa a join sa b on b.si = a.si + 1
               where a.win and b.win and a.k = 'los_7_jinetes' and b.k = 'los_7_magnificos') bando
  )
  select v.k, coalesce(v.ok, false)
    from frm, rec, mon, mus cross join lateral (values
      ('forma_carrusel', frm.carrusel), ('forma_inmutable', frm.inmutable), ('forma_por_encima', frm.encima),
      ('forma_se_busca', frm.busca), ('forma_regreso_rey', frm.rey), ('forma_regreso_cono', frm.cono),
      ('forma_mil_caras', frm.caras), ('forma_momento', frm.momento), ('forma_farolillo', frm.farol),
      ('forma_desempolvado', frm.polvo), ('forma_pieza_museo', frm.pieza),
      ('record_guinness', rec.guinness), ('record_patrimonio', rec.patrimonio), ('record_inamovible', rec.inamovible),
      ('record_reconquista', rec.reconquista), ('record_inmejorable', rec.inmejorable), ('record_destructor', rec.destructor),
      ('record_usurpador', rec.usurpador), ('record_destronado', rec.destronado), ('record_historica', rec.historica),
      ('record_olvidar', rec.olvidar), ('record_fuera_libros', rec.fuera), ('record_historia_viva', rec.viva),
      ('mes_ultimo_baile', mon.baile), ('mes_vacaciones', mon.vacas), ('mes_aspirante', mon.aspirante),
      ('mes_maldicion', mon.maldicion), ('mes_ano_vida', mon.ano),
      ('museo_promesa', mus.promesa), ('museo_finalista', mus.finalista), ('museo_casa', mus.casa),
      ('museo_discurso', mus.discurso), ('museo_discurso_blanco', mus.blanco), ('museo_academia', mus.academia),
      ('museo_sentencia', mus.sentencia), ('museo_reivindicacion', mus.reivindica), ('museo_humo', mus.humo),
      ('museo_apocalipsis', mus.jinetes), ('museo_cambio_bando', mus.bando)) v(k, ok)
$$;
revoke all on function public.trophy_status_v2026(uuid) from public, anon, authenticated, service_role;

-- = 0119 con v2026 al final.
create or replace function public.trophy_status_v5(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with act as (select public.card_activation() is not null v2),
  c as materialized (select round(r.m) o, r.ord from act cross join lateral public.card_v2_rows() r where act.v2 and r.player_id = p_player),
  l as (select (select c.o from c order by c.ord desc limit 1) o, (select max(c.o) from c) mx)
  select v.key, v.ok from public.trophy_status_v4(p_player) v, act
   where not act.v2 or v.key not in ('promesa_incumplida', 'otra_epoca', 'carton_a_galactico')
  union all
  select x.k, coalesce(x.ok, false) from act, l cross join lateral (values
      ('promesa_incumplida', l.o <= l.mx - 20), ('otra_epoca', l.o <= l.mx - 10),
      ('carton_a_galactico', exists (select 1 from c a join c b on b.ord > a.ord where a.o < 40 and b.o > 85))) x(k, ok)
   where act.v2
  union all select a.key, a.ok from public.trophy_status_a8(p_player) a
  union all select h.key, h.ok from public.trophy_status_humo(p_player) h
  union all select p.key, p.ok from public.trophy_status_prensa(p_player) p
  union all select n.key, n.ok from public.trophy_status_v2026(p_player) n
$$;
revoke execute on function public.trophy_status_v5(uuid) from public, anon, authenticated;

-- 3. Backfill: lo ya cierto (y las metas que cruza) entra visto y fechado al inicio de la temporada, para no contar en el
-- Coleccionista del mes. Sin handler a propósito: si falla, la migración se deshace entera.
do $$
declare
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1);
  v_at timestamptz := coalesce((select (s.starts_on + time '12:00') at time zone 'Europe/Madrid' from public.current_season() s), now());
  v_old numeric;
  v_new numeric;
begin
  if v_uid is null then
    if not exists (select 1 from public.players p where p.user_id is not null) then return; end if; -- BD vacía
    raise exception '0171: hay jugadores con cuenta pero ningún administrador activo con el perfil completo; el backfill no puede ejecutarse';
  end if;
  -- Los dos con espera y antes de tocar filas: press_generate y xp_sync usan try y, ocupados, vuelven sin hacer nada. En
  -- este orden, el de press_cron. progress_events_sync no usa ninguno.
  perform pg_advisory_xact_lock(hashtext('press_generate'));
  perform pg_advisory_xact_lock(hashtextextended('xp_sync', 0));
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_uid::text, true);
  -- Los ascensos de rango pendientes se anotan antes, con su aviso; los que traiga la XP de este lote, en silencio.
  update public.xp_state set at = '-infinity' where id;
  perform public.xp_sync();
  perform public.progress_events_sync();
  update public.records_cache set at = '-infinity' where id = 1;
  perform public.records_cache_refresh();
  select (e->>'value')::numeric into v_old from public.records_cache c cross join jsonb_array_elements(c.j) e
   where c.id = 1 and e->>'key' = 'trofeos_total';

  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
  select p.id, v.key, true, v_at
    from public.players p cross join lateral public.trophy_status_v2026(p.id) v
   where p.active and not p.pending and v.ok
  on conflict do nothing;
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
  select c.player_id, k.key, true, v_at
    from (select pt.player_id, count(*) n, count(*) filter (where t.negative) neg
            from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
           where t.key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe')
             and pt.player_id in (select x.player_id from public.player_trophies x join public.trophies y on y.key = x.trophy_key
                                   where y.sort between 340 and 378)
           group by pt.player_id) c
    cross join lateral (values ('caza_tesoros', c.n >= 25), ('el_antiheroe', c.neg >= 10)) k(key, ok)
   where k.ok
  on conflict do nothing;
  insert into public.trophy_occurrences (player_id, trophy_key, occ_key)
  select pt.player_id, pt.trophy_key, 'u' from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
   where t.sort between 340 and 378 or t.key in ('caza_tesoros', 'el_antiheroe')
  on conflict do nothing;

  -- El récord de trofeos sube solo por este lote: nueva línea base, sin noticia.
  update public.records_cache set at = '-infinity' where id = 1;
  perform public.records_cache_refresh();
  select (e->>'value')::numeric into v_new from public.records_cache c cross join jsonb_array_elements(c.j) e
   where c.id = 1 and e->>'key' = 'trofeos_total';
  if v_new is distinct from v_old then
    update public.press_state ps set record_base = ps.record_base || jsonb_build_object('trofeos_total', v_new) where ps.id;
  end if;
  update public.xp_state set at = '-infinity' where id;
  perform public.xp_sync();
  perform public.progress_events_sync(true);
  perform set_config('request.jwt.claims', '{}', true);
  perform set_config('request.jwt.claim.sub', '', true);
end $$;
