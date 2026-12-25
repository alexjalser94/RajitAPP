-- 0119 (v1.0.19): 26 trofeos secretos (20 del Humómetro y 6 de El Rajitas) y corrección de 3 de cartas con v2 activa.
-- Anonimato: solo agregados ya publicables (humo_rows, match_award_winners sin votación en vivo); ninguna tabla de votos.
set local statement_timeout = 0;  -- db push: el backfill no debe cortarse

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable, secret, negative) values
  -- Humómetro (20; humo_bano va al final)
  ('humo_primera',       'Mi primera promesa',        '🗣️', 'Resolver tu primer pronóstico del Humómetro.', 287, false, false, true, false),
  ('humo_calculadora',   'La calculadora humana',     '🧮', 'Acertar tu nota con un error de 0,25 o menos.', 288, false, false, true, false),
  ('humo_bola',          'En mi bola de cristal',     '🔮', 'Clavar goles, asistencias y nota (error de 0,25 o menos) en un partido.', 289, false, false, true, false),
  ('humo_nostradamus',   'Nostradamus de sí mismo',   '📜', 'Clavar goles, asistencias y nota en 3 partidos.', 290, false, false, true, false),
  ('humo_realista',      'El realista',               '⚖️', '5 pronósticos seguidos con un error de 0,5 o menos.', 291, false, false, true, false),
  ('humo_promesas',      'Legislatura perdida',       '🗳️', 'Pronosticar al menos 5 puntos más de los que sacaste.', 292, false, false, true, true),
  ('humo_vendedor',      'Deberes sin entregar',      '💨', 'Pasarte al menos 2 puntos en 5 pronósticos seguidos.', 293, false, false, true, true),
  ('humo_industrial',    'Humo industrial',           '🏭', 'Pasarte 3 puntos de media en una temporada (mínimo 10 pronósticos).', 294, false, false, true, true),
  ('humo_perfil_bajo',   'Perfil bajo',               '🥷', 'Quedarte corto al menos 3 puntos en 5 pronósticos.', 295, false, false, true, false),
  ('humo_pinocho',       'Se te ve la nariz',         '🪵', 'Pasarte al menos 3 puntos en 5 pronósticos seguidos.', 296, false, false, true, true),
  ('humo_mercadillo',    'El profeta de mercadillo',  '🧿', '3 pronósticos seguidos con un error de 3 puntos o más.', 297, false, false, true, true),
  ('humo_discurso',      'El del discurso',           '🎤', 'Anunciar 3 goles o más y no marcar ninguno.', 298, false, false, true, true),
  ('humo_silencio',      'Silencio en el área',       '🤫', 'Anunciar 2 asistencias o más y no dar ninguna.', 299, false, false, true, true),
  ('humo_resurreccion',  'La resurrección del humo',  '🧟', 'Acertar tu nota (error de 0,5 o menos) tras pasarte 2 puntos 3 veces seguidas.', 300, false, false, true, false),
  ('humo_personalidad',  'Cambio de personalidad',    '🎭', 'Pasarte 3 puntos en un pronóstico y quedarte corto 3 en el siguiente.', 301, false, false, true, false),
  ('humo_archivo',       'El archivo no olvida',      '🗃️', 'Resolver 25 pronósticos del Humómetro.', 302, false, false, true, false),
  ('humo_oraculo',       'Oráculo de precisión',      '🦉', 'Acabar una temporada con un error medio inferior a 0,75 (mínimo 10 pronósticos).', 303, false, false, true, false),
  ('humo_bocas',         'Cerrando bocas',            '🤭', 'Pronosticarte menos de un 5 y acabar MVP.', 304, false, false, true, false),
  ('humo_globo',         'El globo se desinfla',      '🎈', 'Acertar tu nota (error de 0,25 o menos) tras pasarte al menos 1 punto 5 veces seguidas.', 305, false, false, true, false),
  -- El Rajitas (6)
  ('prensa_momento',     'Hombre del momento',        '📸', 'Salir en la portada de 3 números seguidos de El Rajitas.', 306, false, true, true, false),
  ('prensa_rosa',        'Prensa rosa',               '💋', 'Protagonizar 10 noticias de retos.', 307, false, true, true, false),
  ('prensa_mourinho',    'Mourinho',                  '🧥', 'Responder 5 ruedas de prensa como DT.', 308, false, false, true, false),
  ('prensa_mala',        'Mala prensa',               '🗞️', 'Protagonizar 10 noticias negativas.', 309, false, true, true, true),
  ('prensa_estrella',    'Estrella mediática',        '🌟', 'Acabar una temporada como el que más sale en El Rajitas.', 310, false, true, true, false),
  ('prensa_protegido',   'Protegido de la prensa',    '🛡️', 'Protagonizar 10 noticias positivas.', 311, false, true, true, false),
  ('humo_bano',          'Baño de realidad',          '🛁', 'Pronosticar que serías MVP y acabar siendo el ÑVP del partido.', 312, false, false, true, true);

-- Interna (sin grant). Válido = resolved con nota real (k >= 3, votación cerrada). d = real - pronóstico (d < 0 = pasarse).
create function public.trophy_status_humo(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with h as materialized (
    select x.match_id, x.season_id sid, x.exp_rating, x.d_rating d, abs(x.d_rating) e, x.d_goals dg, x.d_assists da,
           x.exp_goals eg, x.real_goals rg, x.exp_assists ea, x.real_assists ra,
           row_number() over w o, lag(x.d_rating) over w pd,
           count(*) filter (where x.d_rating <= -2) over (order by x.played_on, x.jornada nulls last, x.match_id rows between 3 preceding and 1 preceding) p2,
           count(*) filter (where x.d_rating <= -1) over (order by x.played_on, x.jornada nulls last, x.match_id rows between 5 preceding and 1 preceding) p1,
           count(*) over (partition by x.season_id order by x.played_on, x.jornada nulls last, x.match_id rows unbounded preceding) sn,
           avg(-x.d_rating) over (partition by x.season_id order by x.played_on, x.jornada nulls last, x.match_id rows unbounded preceding) sh
      from public.humo_rows(null, p_player) x
     where x.state = 'resolved' and x.d_rating is not null
    window w as (order by x.played_on, x.jornada nulls last, x.match_id)
  ), fl as (
    select f.k, h.o from h cross join lateral (values
      ('e05', h.e <= 0.5), ('s2', h.d <= -2), ('s3', h.d <= -3), ('e3', h.e >= 3)) f(k, ok) where f.ok
  ), run as (
    select z.k, max(z.n) best
      from (select y.k, count(*) n from (select fl.k, fl.o - row_number() over (partition by fl.k order by fl.o) g from fl) y
             group by y.k, y.g) z
     group by z.k
  ), so as (  -- temporadas terminadas con >= 10 válidos
    select avg(h.e) mae from h join public.season_windows() sw on sw.id = h.sid
     where sw.hi <= current_date or (current_date >= sw.lo and public.season_over())
     group by h.sid having count(*) >= 10
  ), a as (
    select count(*) n, count(*) filter (where e <= 0.25) calc, count(*) filter (where e <= 0.25 and dg = 0 and da = 0) bola,
           count(*) filter (where d <= -5) prom, count(*) filter (where d >= 3) bajo,
           coalesce(bool_or(sn >= 10 and sh >= 3), false) ind,
           coalesce(bool_or(eg >= 3 and rg = 0), false) disc, coalesce(bool_or(ea >= 2 and ra = 0), false) sil,
           coalesce(bool_or(e <= 0.5 and p2 = 3), false) resu, coalesce(bool_or(d >= 3 and pd <= -3), false) pers,
           coalesce(bool_or(e <= 0.25 and p1 = 5), false) globo
      from h
  )
  select v.k, coalesce(v.ok, false) from a cross join lateral (values
    ('humo_primera', a.n >= 1), ('humo_calculadora', a.calc >= 1), ('humo_bola', a.bola >= 1), ('humo_nostradamus', a.bola >= 3),
    ('humo_realista', (select best from run where run.k = 'e05') >= 5), ('humo_promesas', a.prom >= 1),
    ('humo_vendedor', (select best from run where run.k = 's2') >= 5), ('humo_industrial', a.ind),
    ('humo_perfil_bajo', a.bajo >= 5), ('humo_pinocho', (select best from run where run.k = 's3') >= 5),
    ('humo_mercadillo', (select best from run where run.k = 'e3') >= 3), ('humo_discurso', a.disc), ('humo_silencio', a.sil),
    ('humo_resurreccion', a.resu), ('humo_personalidad', a.pers), ('humo_archivo', a.n >= 25),
    ('humo_oraculo', exists (select 1 from so where so.mae < 0.75)),
    ('humo_bocas', exists (select 1 from h cross join lateral public.match_award_winners(h.match_id, false) w
                            where h.exp_rating < 5 and w.award = 'mvp' and w.target_id = p_player)),
    ('humo_bano', exists (select 1 from h join public.match_expectations e on e.match_id = h.match_id and e.player_id = p_player and e.mvp
                            cross join lateral public.match_award_winners(h.match_id, false) w
                           where public.results_visible(h.match_id) and w.award = 'vaya_dia' and w.target_id = p_player)),
    ('humo_globo', a.globo)) v(k, ok)
$$;
revoke execute on function public.trophy_status_humo(uuid) from public, anon, authenticated;

-- Interna (sin grant). Solo noticias publicadas, ejemplares ordinarios numerados y ruedas del DT (declaración propia).
-- Tono: positiva = MVP/Dandy, mayor subida, Mejor puntuación del mes, Balón de Oro; negativa = Vaya día, mayor caída,
-- Paquete del mes, Balón de Plomo. El resto es neutral (los retos solo cuentan para Prensa rosa).
create function public.trophy_status_prensa(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with nw as materialized (
    select n.id, n.kind, n.params q, n.player_ids, coalesce(m.played_on, (n.created_at at time zone 'Europe/Madrid')::date) dia
      from public.news n left join public.matches m on m.id = n.match_id where n.status = 'published'
  ), mia as (select nw.* from nw where p_player = any (nw.player_ids)
  ), tono as (
    select
      count(*) filter (where p_player::text in (q#>>'{awards,mvp,id}', q#>>'{awards,dandy,id}') and kind = 'portada'
                          or kind = 'mercado' and q#>>'{up,id}' = p_player::text
                          or kind = 'gala' and q->'awards'->'balon_oro' ? p_player::text
                          or kind = 'mensual' and exists (select 1 from jsonb_array_elements(q->'awards') a, jsonb_array_elements(a->'holders') t
                                                           where a->>'key' = 'mejor_puntuacion' and t->>'player_id' = p_player::text)) pos,
      count(*) filter (where kind = 'portada' and q#>>'{awards,vaya_dia,id}' = p_player::text
                          or kind = 'mercado' and q#>>'{down,id}' = p_player::text
                          or kind = 'gala' and q->'awards'->'balon_plomo' ? p_player::text
                          or kind = 'mensual' and exists (select 1 from jsonb_array_elements(q->'awards') a, jsonb_array_elements(a->'holders') t
                                                           where a->>'key' = 'paquete' and t->>'player_id' = p_player::text)) neg,
      count(*) filter (where kind = 'reto') rosa
      from mia
  ), pi as (  -- números ordinarios publicados; los omitidos y ocultos no cortan la racha
    select row_number() over (order by i.week_start) o,
           -- Portada = primera noticia publicada por ord, como press_issues() (0114): si se anula la primera, cuenta la siguiente.
           (select p_player = any (nw.player_ids) from public.press_issue_items it join nw on nw.id = it.news_id
             where it.issue_id = i.id and it.ord is not null order by it.ord limit 1) si
      from public.press_issues i where i.issue_type = 'ordinaria' and i.state = 'published' and not i.backfill
  ), st as (  -- apariciones por temporada terminada; empate en cabeza compartido
    select sw.id, u.p, rank() over (partition by sw.id order by count(distinct nw.id) desc) pos
      from nw cross join lateral unnest(nw.player_ids) u(p) join public.season_windows() sw on nw.dia >= sw.lo and nw.dia < sw.hi
     where sw.hi <= current_date or (current_date >= sw.lo and public.season_over())
     group by sw.id, u.p
  )
  select v.k, coalesce(v.ok, false) from tono cross join lateral (values
    ('prensa_momento', exists (select 1 from (select pi.o - row_number() over (order by pi.o) g from pi where pi.si) y group by y.g having count(*) >= 3)),
    ('prensa_rosa', tono.rosa >= 10),
    ('prensa_mourinho', (select count(distinct c.match_id) from public.press_coach_questions c
                          where c.player_id = p_player and c.status = 'answered') >= 5),
    ('prensa_mala', tono.neg >= 10),
    ('prensa_estrella', exists (select 1 from st where st.p = p_player and st.pos = 1)),
    ('prensa_protegido', tono.pos >= 10)) v(k, ok)
$$;
revoke execute on function public.trophy_status_prensa(uuid) from public, anon, authenticated;

-- Interna (sin grant): v4 + A8 + Humómetro + prensa. Con cartas v2 activas, los 3 trofeos que COMPARAN medias solo miran la
-- serie v2: mezclar escalas v1/v2 daría «Promesa incumplida», «Otra época» o «De cartón a galáctico» falsos al activar.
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
$$;
revoke execute on function public.trophy_status_v5(uuid) from public, anon, authenticated;

-- = my_trophies de 0110 con 4 exclusiones más en Colón.
create or replace function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_ok text[];
  v_meta constant text[] := array['caza_tesoros', 'cristobal_colon', 'el_antiheroe'];
  v_meta_ok text[] := '{}';
  v_n int;
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  -- 0107: caché de records_book (trofeos de récords). Un fallo no tumba el resto de trofeos.
  begin
    perform public.records_cache_refresh();
  exception when others or query_canceled then
    raise warning 'my_trophies records_cache_refresh: % %', sqlstate, sqlerrm;
  end;
  select coalesce(array_agg(distinct ts.key), '{}') into v_ok
    from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
         lateral public.trophy_status(v_me, yr.y) ts
   where ts.ok;
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v2(v_me) v where v.ok), '{}');
  -- 0119: v5 = v4 (0103) + A8 + Humómetro + prensa.
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v5(v_me) v where v.ok), '{}');
  v_ok := v_ok || coalesce((select array_agg(distinct h.trophy_key) from public.honorary_trophies h
                             where h.player_id = v_me), '{}');
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   using public.trophies t
   where pt.player_id = v_me and t.key = pt.trophy_key and t.revocable
     and not (pt.trophy_key = any (v_ok)) and not (pt.trophy_key = any (v_meta));
  -- Meta: se calculan sobre los demás trofeos ya concedidos.
  select count(*) into v_n from public.player_trophies pt
   where pt.player_id = v_me and not (pt.trophy_key = any (v_meta));
  if v_n >= 25 then v_meta_ok := array['caza_tesoros']; end if;
  if (select count(*) from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
       where pt.player_id = v_me and t.negative) >= 10 then
    v_meta_ok := v_meta_ok || array['el_antiheroe'];
  end if;
  if not exists (select 1 from public.trophies t
                  -- Sin negativos ni el_antiheroe (meta de negativos): decisión del dueño.
                  -- 0103: tampoco los que exigen un premio negativo (dos_caras_mes, amado_odiado, renacimiento, cambio_turno).
                  -- 0107: tampoco los 5 de récords (revocables) ni perfeccion_forma.
                  -- 0119: tampoco los del Humómetro que obligan a pronosticar mal a propósito.
                  where not t.honorary and not t.negative
                    and t.key not in ('cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes', 'amado_odiado', 'renacimiento', 'cambio_turno',
                                      'hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros',
                                      'perfeccion_forma',
                                      'humo_resurreccion', 'humo_personalidad', 'humo_globo', 'humo_perfil_bajo')
                    and not (t.key = any (v_meta_ok))
                    and not exists (select 1 from public.player_trophies pt
                                     where pt.player_id = v_me and pt.trophy_key = t.key
                                       and not (pt.trophy_key = any (v_meta)))) then
    v_meta_ok := v_meta_ok || array['cristobal_colon'];
  end if;
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_meta_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   where pt.player_id = v_me and pt.trophy_key = any (v_meta) and not (pt.trophy_key = any (v_meta_ok));
  return query
  -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
  -- Secreto no conseguido: sin key real, nombre, emoji ni regla.
  select case when t.secret and pt.unlocked_at is null then 'secreto_' || t.sort else t.key end,
         case when t.secret and pt.unlocked_at is null then 'Trofeo secreto' else t.label end,
         case when t.secret and pt.unlocked_at is null then '❓' else t.emoji end,
         case when t.secret and pt.unlocked_at is null then '' else t.descripcion end,
         case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                    where r.target_id = v_me and r.avg_score < 0)
              then null else pt.unlocked_at end
    from public.trophies t
    left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
   order by t.sort;
end $$;

-- Backfill: lo ya cumplido entra visto (sin sobres). Sesión simulada: perf_rows/results_visible exigen miembro.
do $$
declare r record;
begin
  for r in select p.id, p.user_id from public.players p where p.active and not p.pending and p.user_id is not null loop
    perform set_config('request.jwt.claims', json_build_object('sub', r.user_id, 'role', 'authenticated')::text, true);
    insert into public.player_trophies (player_id, trophy_key, seen)
    select r.id, v.key, true from (select * from public.trophy_status_humo(r.id) union all select * from public.trophy_status_prensa(r.id)) v
     where v.ok
    on conflict do nothing;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
