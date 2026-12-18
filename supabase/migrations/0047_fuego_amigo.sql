-- Chapa negativa "Fuego amigo": para quien da una asistencia al rival o marca en propia.
-- Dato de referencia del catalogo (como 0015). Se elige a mano al votar, no se deriva de informes.
insert into public.badges (key, label, emoji, kind) values
  ('fuego_amigo', 'Fuego amigo', '🔥', 'negative')
on conflict (key) do update set label = excluded.label, emoji = excluded.emoji, kind = excluded.kind;
