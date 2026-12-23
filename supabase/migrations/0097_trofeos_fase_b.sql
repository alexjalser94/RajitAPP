-- RajitAPP 0097 (v1.0.1, Fase B): 42 trofeos secretos nuevos (sort 157-198) de afinidades (0093), cartas (0094),
-- misiones (0095) y prensa (0096). Reglas en la interna trophy_status_v3 (sin grant), que SOLO lee funciones y
-- tablas ya derivadas de datos visibles: affinity_pairs (sin votos), card_series/card_editions (stat_rows, k, votación
-- cerrada), mission_results (solo revealed = results_visible), news/press_interviews/news_reactions (recuentos, nunca
-- quién reacciona). Jamás ratings, award_votes, month_votes, ballots ni private.*.
-- Descartados: afinidades por votos cruzados (Guerra Civil, Boda de conveniencia, La cobra, Pagafantas, Judas,
-- Rencoroso, Abogado del diablo), Divorcio exprés/Borrón y cuenta nueva y las "5 observaciones" (sin histórico del
-- índice), Niño de papá (= trofeo existente de titulares con el mismo DT); cartas de Museo/selecciones (Indiscutible,
-- Los elegidos, Icono del club, Álbum completo -> 0103); prensa sin datos (Prensa rosa, Mala prensa, Protegido, sin
-- tono en news; Mourinho, las entrevistas no son de DT; Estrella mediática y Hombre del momento ~ premios existentes).
-- my_trophies (misma firma y grants) = 0086 + trophy_status_v3. cristobal_colon (decisión del dueño) exige todos los
-- no honoríficos y NO negativos (los pares excluyentes son negativo/positivo); se retira a quien lo tenía hasta
-- conseguir los nuevos (lo hace el propio my_trophies). Backfill con seen = true para no abrir sobres en cascada.

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable, secret, negative) values
  -- Afinidades (índice público de affinity_pairs, >= min_pairs partidos juntos; actual, revocables)
  ('romeo_julieta',       'Romeo y Julieta',          '💘', 'Química superior a 95 con un compañero tras al menos 10 partidos juntos.', 157, false, true, true, false),
  ('tom_jerry',           'Tom y Jerry',              '🐭', 'Química inferior a 15 con un compañero tras al menos 10 partidos juntos.', 158, false, true, true, true),
  ('relaciones_publicas', 'El relaciones públicas',   '🤝', 'Química superior a 75 con 5 compañeros.', 159, false, true, true, false),
  ('el_solitario',        'El solitario',             '🏝️', 'Química inferior a 40 con todos los compañeros evaluables (mínimo 5).', 160, false, true, true, true),
  ('triangulo_amoroso',   'El triángulo amoroso',     '🔺', 'Química superior a 90 con dos compañeros que entre ellos no llegan a 20.', 161, false, true, true, false),
  ('el_mediador',         'El mediador',              '🕊️', 'Química superior a 75 con los dos protagonistas de la mayor rivalidad (por debajo de 40).', 162, false, true, true, false),
  ('rey_vestuario',       'Rey del vestuario',        '👑', 'Acaba la temporada con la mayor química media (mínimo 5 compañeros).', 163, false, true, true, false),
  ('oveja_negra',         'La oveja negra',           '🐑', 'Acaba la temporada con la menor química media (mínimo 5 compañeros).', 164, false, true, true, true),
  -- Cartas (card_series / card_editions)
  ('panini',              'Panini',                   '📒', 'Conseguir 5 tipos distintos de edición especial de carta.', 165, false, false, true, false),
  ('coleccionista_compulsivo', 'Coleccionista compulsivo', '🗂️', 'Conseguir 15 ediciones especiales de carta.', 166, false, false, true, false),
  ('carton_a_galactico',  'De cartón a galáctico',    '🚀', 'Pasar de una carta por debajo de 40 a una por encima de 85.', 167, false, false, true, false),
  ('nino_de_oro',         'Niño de oro',              '🥇', 'Tener una carta oro (75 o más).', 168, false, false, true, false),
  ('carta_galactica',     'El galáctico',             '🌌', 'Tener una carta de 95 o más.', 169, false, false, true, false),
  ('hombre_perfecto',     'El hombre perfecto',       '💯', 'Tener una carta de 99.', 170, false, false, true, false),
  ('madera_futbolista',   'Madera de futbolista',     '🪵', 'Tener una carta de madera (40-49).', 171, false, false, true, true),
  ('reciclable',          'Reciclable',               '♻️', 'Tener una carta de cartón (menos de 40).', 172, false, false, true, true),
  ('promesa_incumplida',  'Promesa incumplida',       '📉', 'Tener la carta actual 20 puntos por debajo de tu máximo.', 173, false, true, true, true),
  ('otra_epoca',          'Futbolista de otra época', '📼', 'Tener la carta actual 10 puntos por debajo de tu mejor carta.', 174, false, true, true, true),
  -- Misiones (solo desclasificadas; anuladas fuera de rachas y porcentajes)
  ('licencia_para_jugar', 'Licencia para jugar',      '🪪', 'Cumplir tu primera misión secreta.', 175, false, false, true, false),
  ('agente_007',          'Agente 007',               '🔫', 'Cumplir 7 misiones secretas.', 176, false, false, true, false),
  ('ethan_hunt',          'Ethan Hunt',               '🧗', 'Cumplir tu primera misión legendaria.', 177, false, false, true, false),
  ('mision_imposible',    'Misión imposible',         '💣', 'Cumplir 5 misiones legendarias.', 178, false, false, true, false),
  ('infiltrado',          'Infiltrado',               '🕶️', 'Cumplir 25 misiones secretas.', 179, false, false, true, false),
  ('agente_profesional',  'Profesional',              '💼', 'Cumplir 50 misiones secretas.', 180, false, false, true, false),
  ('agente_perfecto',     'Agente perfecto',          '🎯', 'Cumplir 5 misiones seguidas.', 181, false, false, true, false),
  ('mortadelo',           'Mortadelo',                '🥸', 'Fallar 5 misiones seguidas.', 182, false, false, true, true),
  ('filemon',             'Filemón',                  '🤦', 'Fallar 10 misiones fáciles.', 183, false, false, true, true),
  ('la_tia',              'La T.I.A.',                '🏚️', 'Fallar 20 misiones.', 184, false, false, true, true),
  ('agente_expediente',   'Expedientes X',            '🗄️', 'Cumplir una misión de cada nivel.', 185, false, false, true, false),
  ('operacion_rescate',   'Operación rescate',        '🛟', 'Cumplir una misión justo después de fallar 5 seguidas.', 186, false, false, true, false),
  ('agente_millonario',   'Agente millonario',        '💰', 'Ganar 50 € acumulados con misiones.', 187, false, false, true, false),
  ('agente_elegido',      'Elegido por la agencia',   '🛸', 'Cumplir 3 misiones legendarias seguidas.', 188, false, false, true, false),
  ('objetivo_cumplido',   'Objetivo cumplido',        '✅', 'Acaba la temporada con más del 80 % de misiones cumplidas (mínimo 15).', 189, false, false, true, false),
  ('agente_desautorizado','Agente desautorizado',     '🚷', 'Acaba la temporada con menos del 20 % de misiones cumplidas (mínimo 15).', 190, false, false, true, true),
  ('su_majestad',         'Al servicio de su majestad', '🫅', 'Acaba la temporada 1.º del ranking de misiones.', 191, false, false, true, false),
  ('agente_todoterreno',  'Agente todoterreno',       '🦎', 'Cumplir misiones como jugador de campo, como portero y como DT.', 192, false, false, true, false),
  -- Prensa (noticias publicadas y zona mixta)
  ('portadista',          'Portadista',               '📰', 'Salir en 5 portadas.', 193, false, true, true, false),
  ('el_tertuliano',       'El tertuliano',            '🎙️', 'Responder 10 entrevistas.', 194, false, false, true, false),
  ('sin_comentarios',     'Sin comentarios',          '🤐', 'Declinar 5 entrevistas.', 195, false, false, true, true),
  ('censurado',           'Censurado',                '⛔', 'Dejar caducar 5 entrevistas seguidas.', 196, false, false, true, true),
  ('viral',               'Viral',                    '📲', 'Protagonizar una noticia con 20 reacciones.', 197, false, true, true, false),
  ('bufon_mediatico',     'Bufón mediático',          '🤡', 'Acumular 30 reacciones de risa en noticias que protagonizas.', 198, false, true, true, true);

update public.trophies set descripcion = 'Consigue todos los demás trofeos (salvo honoríficos, negativos y El antihéroe).'
 where key = 'cristobal_colon';

-- Recuento ligero para la franja de la home: solo los trofeos ya concedidos al propio jugador (no concede ni retira;
-- eso lo hacen my_trophies en /perfil y trophy-actions).
create function public.my_trophy_count() returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when public.me() is not null and public.is_member() then jsonb_build_object(
    'unlocked', (select count(*) from public.player_trophies pt where pt.player_id = public.me()),
    'total', (select count(*) from public.trophies)) end
$$;
revoke all on function public.my_trophy_count() from public, anon, authenticated;
grant execute on function public.my_trophy_count() to authenticated;

-- Interna (sin grant): solo la llama my_trophies. Sin metas.
-- card_series se calcula una vez (card_series_json) y mission_results lee las misiones ya fijadas (mission_settle).
create function public.trophy_status_v3(p_player uuid)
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
  ), ce as materialized (select e.edition from sj, public.card_editions_from(sj.j) e where e.player_id = p_player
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
  )
  select v.k, coalesce(v.ok, false)
    from aff, crd, mis, prm, prs cross join lateral (values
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
      ('censurado', prs.cens), ('viral', prs.viral), ('bufon_mediatico', prs.bufon)) v(k, ok)
$$;
revoke all on function public.trophy_status_v3(uuid) from public, anon, authenticated;

-- = 0086 + trophy_status_v3 (una línea). cristobal_colon ignora los trofeos negativos y la meta el_antiheroe.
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
  select coalesce(array_agg(distinct ts.key), '{}') into v_ok
    from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
         lateral public.trophy_status(v_me, yr.y) ts
   where ts.ok;
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v2(v_me) v where v.ok), '{}');
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v3(v_me) v where v.ok), '{}');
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
                  where not t.honorary and not t.negative and t.key not in ('cristobal_colon', 'el_antiheroe')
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

-- Backfill: quien ya cumple un trofeo nuevo lo recibe visto (sin sobre). results_visible exige sesión de miembro,
-- así que se simula la de cada jugador con cuenta. cristobal_colon se ajusta en su próximo my_trophies.
do $$
declare r record;
begin
  for r in select p.id, p.user_id from public.players p where p.active and not p.pending and p.user_id is not null loop
    perform set_config('request.jwt.claims', json_build_object('sub', r.user_id, 'role', 'authenticated')::text, true);
    insert into public.player_trophies (player_id, trophy_key, seen)
    select r.id, v.key, true from public.trophy_status_v3(r.id) v where v.ok
    on conflict do nothing;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
