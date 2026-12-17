-- Catalogo de chapas del partido actualizado (dato de referencia, tambien en produccion).
-- Altas, renombrado de 'fundido' y baja de 'pies_madera' (sustituida por 'dos_zurdos').
insert into public.badges (key, label, emoji, kind) values
  ('vaya_dia_chapa', '¡VAYA DÍA!',          '🤩', 'positive'),
  ('equipo',         'Jugador de equipo',   '🤝', 'positive'),
  ('pulpo',          'Pulpo',               '🐙', 'positive'),
  ('manos_hierro',   'Manos de hierro',     '🧤', 'positive'),
  ('animador',       'Animador',            '📣', 'positive'),
  ('inofensivo',     'Mediocentro inofensivo', '🥱', 'negative'),
  ('dos_zurdos',     'Dos pies izquierdos', '🦶', 'negative'),
  ('turra',          'Turra mítica',        '🗣️', 'negative'),
  ('mecha_corta',    'Mecha corta',         '🧨', 'negative')
on conflict (key) do update set label = excluded.label, emoji = excluded.emoji, kind = excluded.kind;

update public.badges set label = 'Fundido al minuto 2' where key = 'fundido';

-- Solo se borra si ninguna valoracion la usa (la FK de ratings lo impediria).
delete from public.badges b
 where b.key = 'pies_madera'
   and not exists (select 1 from public.ratings r where r.pos_badge = b.key or r.neg_badge = b.key);
