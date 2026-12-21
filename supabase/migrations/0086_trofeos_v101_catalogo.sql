-- RajitAPP 0086 (v1.0.1): catálogo de 86 trofeos nuevos (sort 71-156), trofeos secretos y negativos.
-- Las reglas viven en la interna trophy_status_v2 (aquí un stub con todo en false; cuerpo en 0087).
-- my_trophies (misma firma) integra v2, las metas cristobal_colon y el_antiheroe, y enmascara los
-- secretos no conseguidos. Sin lectura de votos fuera de funciones security definer.

alter table public.trophies
  add column secret boolean not null default false,
  add column negative boolean not null default false;

-- Solo (match_id, target_id): sin autor. Acelera las agregaciones por objetivo de trophy_status_v2.
create index on public.ratings (match_id, target_id);

update public.trophies set label = 'Stormtrooper',
       descripcion = 'Recibir 30 chapas Escopeta de feria (histórico).'
 where key = 'punteria_feria';

update public.trophies set negative = true where key in (
  'torpe', 'metepatas', 'sergio_ramos', 'deja_intentarlo', 'rajado', 'puchimbol', 'mala_epoca', 'vaya_dia_1',
  'vaya_dia_3', 'juanma_miranda', 'bocas', 'rompepiernas', 'rey_tangana', 'pablo_alfaro', 'nirafa', 't_rex',
  'estatua', 'el_pupas', 'sinverguenza', 'tu_quien_eres', 'queso_suizo', 'punteria_feria', 'sturridge', 'tieso',
  'cerilla', 'flan', 'mal_dia', 'enemigo_casa', 'capucha_al_bus');

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable, secret, negative) values
  -- Rendimiento
  ('hat_trick',             'Hat-trick o trato',        '🎩', 'Marcar 3 goles en un partido.', 71, false, true, false, false),
  ('la_manita',             'La manita',                '🖐️', 'Marcar 5 goles en un partido.', 72, false, true, false, false),
  ('el_cartero',            'El cartero',               '📮', 'Dar 3 asistencias en un partido.', 73, false, true, false, false),
  ('cristiano_ronaldo',     'Cristiano Ronaldo',        '🥇', 'Marcar en 5 partidos consecutivos.', 74, false, true, false, false),
  ('mesut_ozil',            'Mesut Özil',               '🧵', 'Dar asistencia en 5 partidos consecutivos.', 75, false, true, false, false),
  ('hombre_orquesta',       'El hombre orquesta',       '🥁', 'Marcar y asistir en 3 partidos consecutivos.', 76, false, true, false, false),
  ('paquete_con_suerte',    'Paquete con suerte',       '🍀', 'Marcar un gol y ser ÑVP en el mismo partido.', 77, false, true, false, true),
  ('doble_personalidad',    'Doble personalidad',       '🎭', 'Marcar un gol y otro en propia en el mismo partido.', 78, false, true, false, true),
  ('el_mesias',             'El mesías',                '😇', 'Marcar 3 goles y ser MVP en el mismo partido.', 79, false, true, false, false),
  ('se_busca_delantero',    'Se busca delantero',       '🔎', 'Jugar 10 partidos consecutivos sin marcar.', 80, false, true, false, true),
  ('el_balon_es_mio',       'El balón es mío',          '🔒', 'Marcar 10 goles sin dar ninguna asistencia en la temporada.', 81, false, true, false, false),
  ('ong_futbolistica',      'ONG futbolística',         '🎗️', 'Dar 10 asistencias sin marcar ningún gol en la temporada.', 82, false, true, false, false),
  -- Votaciones
  ('el_pueblo_ha_hablado',  'El pueblo ha hablado',     '🗳️', 'Recibir un 10 de todos los votantes en un partido.', 83, false, false, false, false),
  ('persona_non_grata',     'Persona non grata',        '🚫', 'Recibir una nota inferior a 5 de todos los votantes en un partido.', 84, false, false, false, true),
  ('montana_rusa',          'La montaña rusa',          '🎢', 'Ser MVP y ÑVP en dos partidos consecutivos, en cualquier orden.', 85, false, false, false, false),
  ('flor_de_un_dia',        'Flor de un día',           '🌼', 'Ser MVP después de 3 partidos consecutivos con media inferior a 5.', 86, false, false, false, false),
  ('guatemala_guatepeor',   'De Guatemala a Guatepeor', '📉', 'Empeorar la nota media durante 4 partidos consecutivos.', 87, false, false, false, true),
  ('el_resucitado',         'El resucitado',            '⚰️', 'Pasar de una nota media inferior a 3 a una superior a 8 en partidos consecutivos.', 88, false, false, false, false),
  ('el_incomprendido',      'El incomprendido',         '🎨', 'Recibir un 10 y una nota negativa en el mismo partido.', 89, false, false, false, false),
  -- Valor de mercado
  ('nuevo_messi',           'El nuevo Messi',           '🐐', 'Alcanzar un valor de mercado de 150 €.', 90, false, true, false, false),
  ('clausula_antijeques',   'Cláusula antijeques',      '🏦', 'Alcanzar un valor de mercado de 200 €.', 91, false, true, false, false),
  ('fichaje_del_siglo',     'El fichaje del siglo',     '💸', 'Alcanzar un valor de mercado de 250 €.', 92, false, true, false, false),
  ('black_friday',          'Black Friday',             '🏷️', 'Bajar de los 50 € de valor de mercado.', 93, false, true, false, true),
  ('todo_a_cien',           'Todo a cien',              '🪙', 'Volver a los 100 € después de haber bajado de 50 €.', 94, false, true, false, false),
  ('producto_descatalogado','Producto descatalogado',   '📦', 'Bajar de los 25 € de valor de mercado.', 95, false, true, false, true),
  ('wallapop',              'Wallapop',                 '🛍️', 'Bajar de los 10 € de valor de mercado.', 96, false, true, false, true),
  ('activo_toxico',         'Activo tóxico',            '☢️', 'Llegar a un valor de mercado de 0 €.', 97, false, true, false, true),
  ('el_bitcoin',            'El Bitcoin',               '🚀', 'Subir 25 € de valor en 5 partidos consecutivos.', 98, false, true, false, false),
  ('lehman_brothers',       'Lehman Brothers',          '📦', 'Perder 25 € de valor en 5 partidos consecutivos.', 99, false, true, false, true),
  ('florentino_perez',      'Florentino Pérez',         '👑', 'Acaba la temporada siendo el jugador más valioso.', 100, true, true, false, false),
  ('la_gran_estafa',        'La gran estafa',           '🎩', 'Acaba la temporada siendo el jugador menos valioso.', 101, true, true, false, true),
  -- Chapas
  ('arbol_de_navidad',      'Árbol de Navidad',         '🎄', 'Recibir 5 chapas diferentes en un partido.', 102, false, false, false, false),
  ('album_panini',          'El álbum de Panini',       '📒', 'Recibir todas las chapas disponibles a lo largo de la temporada.', 103, false, false, false, false),
  ('jekyll_hyde',           'Doctor Jekyll y Mr. Hyde', '🧪', 'Recibir 3 chapas positivas y 3 negativas en un mismo partido.', 104, false, false, false, false),
  ('expediente_x',          'Expediente X',             '👽', 'Recibir 5 chapas de Desaparecido en un partido.', 105, false, false, false, true),
  ('forrest_gump',          'Forrest Gump',             '🏃', 'Acumular 30 chapas de Pulmón infinito.', 106, false, false, false, false),
  ('el_encantador_de_serpientes', 'El encantador de serpientes', '🐍', 'Acumular 30 chapas de Turra mítica.', 107, false, false, false, true),
  ('el_espantapajaros',     'El espantapájaros',        '🌾', 'Acumular 30 chapas de Mediocentro inofensivo.', 108, false, false, false, true),
  ('pinocho',               'Pinocho',                  '🤥', 'Acumular 30 chapas de Dos pies izquierdos.', 109, false, false, false, true),
  ('muralla_china',         'La muralla china',         '🧱', 'Acumular 30 chapas de Muro infranqueable.', 110, false, false, false, false),
  ('payaso_de_la_clase',    'El payaso de la clase',    '🤡', 'Acumular 30 chapas de Animador.', 111, false, false, false, false),
  ('el_calvario',           'El calvario',              '✝️', 'Recibir todas las chapas negativas diferentes durante la temporada.', 112, false, false, false, true),
  ('el_nino_perfecto',      'El niño perfecto',         '📗', 'Recibir todas las chapas positivas diferentes durante la temporada.', 113, false, false, false, false),
  ('sospechoso_habitual',   'El sospechoso habitual',   '🚨', 'Recibir la misma chapa negativa en 5 partidos consecutivos.', 114, false, false, false, true),
  ('coleccionista_desgracias','Coleccionista de desgracias','🗄️', 'Acumular 100 chapas negativas.', 115, false, false, false, true),
  ('nino_mimado',           'El niño mimado',           '🍼', 'Acumular 100 chapas positivas.', 116, false, false, false, false),
  -- Entrenador (DT)
  ('el_cholo',              'El Cholo',                 '✊', 'Ganar 3 partidos como DT por un solo gol de diferencia.', 117, false, true, false, false),
  ('ancelotti',             'Ancelotti',                '🤨', 'Ganar 5 partidos como DT sin perder ninguno.', 118, false, true, false, false),
  ('gary_neville',          'Gary Neville',             '🌧️', 'Perder 5 partidos consecutivos como DT.', 119, false, true, false, true),
  ('el_enchufado',          'El enchufado',             '🔌', 'Ser titular en 5 partidos con el mismo DT.', 120, false, true, false, false),
  ('veto_presidencial',     'Veto presidencial',        '⛔', 'Ser suplente en 3 partidos con el mismo DT.', 121, false, true, false, false),
  ('amiguismo_institucional','Amiguismo institucional', '🤝', 'Repetir exactamente el mismo siete titular en 3 partidos como DT.', 122, false, true, false, false),
  ('el_experimento',        'El experimento',           '⚗️', 'Perder por 5 goles o más siendo DT.', 123, false, true, false, true),
  ('mano_de_dios',          'La mano de Dios',          '🙌', 'Ganar por 5 goles o más siendo DT.', 124, false, true, false, false),
  ('vestuario_contigo',     'El vestuario está contigo','👕', 'Ganar un partido como DT y que todos los jugadores tengan una media superior a 7.', 125, false, true, false, false),
  ('haz_las_maletas',       'Haz las maletas',          '🧳', 'Perder un partido como DT y que todos los jugadores tengan una media inferior a 5.', 126, false, true, false, true),
  -- Asistencia y compromiso
  ('funcionario_futbol',    'Funcionario del fútbol',   '🗂️', 'Jugar 10 partidos consecutivos.', 127, false, true, false, false),
  ('socio_fundador',        'Socio fundador',           '🎫', 'Jugar 20 partidos consecutivos.', 128, false, true, false, false),
  ('matrimonio_perfecto',   'El matrimonio perfecto',   '💍', 'Acaba la temporada habiendo jugado todos los partidos.', 129, true, true, false, false),
  ('jugador_de_temporada',  'Jugador de temporada',     '🏖️', 'Faltar a 3 partidos consecutivos.', 130, false, true, false, true),
  ('hijo_prodigo',          'El hijo pródigo',          '🎒', 'Volver a jugar después de faltar a 5 partidos consecutivos.', 131, false, true, false, false),
  ('turista_deportivo',     'Turista deportivo',        '📸', 'Ir a más partidos como espectador que como jugador, con un mínimo de 5 como espectador.', 132, false, true, false, false),
  ('mejor_desde_grada',     'Mejor desde la grada',     '🔭', 'Ser ÑVP en el primer partido después de ir como espectador a 3 jornadas consecutivas.', 133, false, true, false, false),
  ('eterno_suplente',       'El eterno suplente',       '🪑', 'Empezar 5 partidos consecutivos en el banquillo.', 134, false, true, false, true),
  -- Porteros y disciplina
  ('casillas',              'Casillas',                 '🧤', 'Dejar la portería a cero en 3 partidos consecutivos.', 135, false, true, false, false),
  ('cajero_automatico',     'El cajero automático',     '🏧', 'Encajar 10 goles en un partido.', 136, false, true, false, true),
  ('el_7_1',                'El 7-1',                   '😵', 'Encajar 7 goles en un partido.', 137, false, true, false, true),
  ('neuer_mercadillo',      'Neuer de mercadillo',      '🛒', 'Marcar un gol y encajar 5 o más en el mismo partido como portero.', 138, false, true, false, true),
  ('san_iker',              'San Iker',                 '🕯️', 'Ser MVP dejando la portería a cero como portero.', 139, false, true, false, false),
  ('pepe',                  'Pepe',                     '🟨', 'Recibir 5 tarjetas amarillas en la temporada.', 140, false, true, false, true),
  ('coleccionista_cromos',  'Coleccionista de cromos',  '📔', 'Recibir 10 tarjetas amarillas en la temporada.', 141, false, true, false, true),
  ('el_abogado',            'El abogado',               '⚖️', 'Recibir 3 amarillas por protestar.', 142, false, true, false, true),
  ('ciudadano_ejemplar',    'Ciudadano ejemplar',       '🕊️', 'Jugar 15 partidos consecutivos sin recibir ninguna tarjeta.', 143, false, true, false, false),
  ('servicio_comunitario',  'Servicio comunitario',     '🦺', 'Recibir una roja y ser ÑVP en el mismo partido.', 144, false, true, false, true),
  -- Secretos y especiales
  ('club_27',               'El club de los 27',        '🎸', 'Tener exactamente 27 € de valor de mercado.', 145, false, true, true, false),
  ('seis_seis_seis',        '666',                      '😈', 'Obtener una nota media de 6,66 en un partido.', 146, false, false, true, false),
  ('numero_bestia',         'El número de la bestia',   '🐐', 'Recibir tres notas de −2 en el mismo partido.', 147, false, false, true, true),
  ('james_bond',            'James Bond',               '🕶️', 'Empezar la temporada con 7 partidos jugados sin goles ni asistencias.', 148, false, true, true, false),
  ('neo',                   'Neo',                      '💊', 'Ser MVP con exactamente un 10 de media.', 149, false, false, true, false),
  ('el_innombrable',        'El innombrable',           '⚡', 'Ser ÑVP con una media inferior a 0.', 150, false, false, true, true),
  ('el_multiverso',         'El multiverso',            '🌀', 'Ser MVP, ÑVP y Dandy en distintos partidos de la temporada.', 151, false, false, true, false),
  ('santisima_trinidad',    'La Santísima Trinidad',    '🔺', 'Marcar, asistir y ver una tarjeta roja en el mismo partido.', 152, false, true, true, false),
  ('circulo_de_la_vida',    'El círculo de la vida',    '♻️', 'Dar una asistencia a un compañero que también te asiste en ese mismo partido.', 153, false, true, true, false),
  ('amor_no_correspondido', 'Amor no correspondido',    '💔', 'Dar tres asistencias al mismo compañero sin recibir ninguna suya en la temporada.', 154, false, true, true, false),
  ('encefalograma_plano',   'Encefalograma plano',      '📈', 'Obtener exactamente la misma nota media en 3 partidos consecutivos.', 155, false, false, true, false),
  ('el_antiheroe',          'El antihéroe',             '🦹', 'Conseguir 10 trofeos negativos diferentes.', 156, false, false, true, false);

-- Stub: todas las reglas nuevas en false. El cuerpo real llega en 0087 (misma firma).
-- Interna (sin grant): solo la llama my_trophies. No incluye las metas (el_antiheroe).
create function public.trophy_status_v2(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  select t.key, false from public.trophies t where t.sort between 71 and 155
$$;
revoke all on function public.trophy_status_v2(uuid) from public, anon, authenticated;

-- = 0031 + trophy_status_v2 (una sola llamada), meta el_antiheroe, cristobal_colon sobre los no
-- honoríficos y máscara de los secretos no conseguidos (sin nombre, emoji ni regla).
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
                  where not t.honorary and t.key <> 'cristobal_colon'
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
