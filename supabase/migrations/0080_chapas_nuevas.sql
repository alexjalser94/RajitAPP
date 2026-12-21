-- 0080: 14 chapas nuevas en el catálogo (10 negativas y 4 positivas). Solo datos: la validación de
-- ratings_check_badges (0020) y submit_ballot leen el catálogo, y las RPC de estadísticas hacen join
-- con badges, así que no hay que tocar funciones. Siguen valiendo hasta 3 chapas por valoración.
insert into public.badges (key, label, emoji, kind) values
  ('cono_botas',            'Cono con botas',          '🚧', 'negative'),
  ('asistencia_rival',      'Asistencia al rival',     '🎁', 'negative'),
  ('gps_averiado',          'GPS averiado',            '📡', 'negative'),
  ('chupon',                'Chupón profesional',      '🧲', 'negative'),
  ('alergico_defender',     'Alérgico a defender',     '🤧', 'negative'),
  ('control_hormigon',      'Control de hormigón',     '🪨', 'negative'),
  ('francotirador_palomas', 'Francotirador de palomas', '🕊️', 'negative'),
  ('fichaje_fraudulento',   'Fichaje fraudulento',     '💸', 'negative'),
  ('modo_espectador',       'En modo espectador',      '🍿', 'negative'),
  ('enemigo_contragolpe',   'Enemigo del contragolpe', '🛑', 'negative'),
  ('arquitecto',            'Arquitecto del juego',    '📐', 'positive'),
  ('guante_pie',            'Guante en el pie',        '🥿', 'positive'),
  ('dueno_banda',           'Dueño de la banda',       '🚩', 'positive'),
  ('bombero',               'Bombero del equipo',      '🚒', 'positive')
on conflict (key) do nothing;
