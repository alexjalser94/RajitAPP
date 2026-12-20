-- RajitAPP 0066: endurecimiento tras la auditoria previa al primer partido, sin cambiar el uso.
-- 1) Avatares: solo imagenes raster (la app ya sube webp/jpeg); sin SVG (puede llevar script).
update storage.buckets set allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'] where id = 'avatars';

-- 2) El nombre real (full_name, 0063) no se muestra a nadie: los miembros ya no pueden leer esa columna.
--    Lectura por columnas; cualquier columna nueva de players necesita su grant explicito.
revoke select on public.players from authenticated;
grant select (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, active, created_at, pending)
  on public.players to authenticated;
