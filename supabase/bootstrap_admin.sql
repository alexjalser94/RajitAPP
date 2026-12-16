-- RajitAPP: alta del PRIMER admin. NO es migracion: ejecutar UNA vez en el SQL Editor de Supabase
-- (rol postgres) despues de aplicar las migraciones.
--
-- 1. Cambia 'rajit' / 'Rajit' abajo (username: ^[a-z0-9_]{3,20}$, debe ser EXACTAMENTE el que usaras
--    al registrarte en /invite: complete_profile exige email = username@<synthetic_domain()>).
-- 2. Ejecuta todo el script. El select final muestra el codigo y la ruta /invite/<codigo> (7 dias).
-- 3. Abre https://<tu-app>/invite/<codigo>, crea la cuenta con ese MISMO username y contrasena
--    (redeem_invite vincula la cuenta al jugador) y completa el perfil (posiciones + foto):
--    is_member() exige profile_completed, asi que hasta entonces el admin no ve nada.
-- Si falla con "duplicate key ... username": ese jugador ya existe; no lo repitas.

with cfg as (
  select 'rajit'::text as username, 'Rajit'::text as display_name
), p as (
  -- Perfil sin completar (positions '{}' y avatar null); is_admin desde el inicio.
  insert into public.players (username, display_name, is_admin, profile_completed)
  select username, display_name, true, false from cfg
  returning id, username
), i as (
  -- 12 bytes aleatorios -> 16 caracteres base64url.
  insert into public.invites (code, player_id, expires_at)
  select translate(encode(extensions.gen_random_bytes(12), 'base64'), '+/', '-_'), p.id, now() + interval '7 days'
    from p
  returning code, player_id, expires_at
)
select p.username, i.code, '/invite/' || i.code as path, i.expires_at
  from i join p on p.id = i.player_id;
