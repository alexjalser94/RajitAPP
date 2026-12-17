# Supabase

This directory holds the local configuration for your Supabase project, along with the migrations, functions, and seed data you add over time. Commit it to version control, but leave out local CLI state such as `.temp/` and any file with secrets, like `functions/.env`.

Run `supabase --help` to see what the CLI can do, or read the [local development guide](https://supabase.com/docs/guides/local-development).

[Supabase](https://supabase.com) is an open source Postgres development platform.

## Anonimato y seguridad

- Umbral k = `public.anon_threshold()` (3), en `migrations/0003_rpc.sql`: resultados y comentarios solo con votacion cerrada, >= k recibos, y por objetivo (jugador/DT) >= k ratings; si no, se suprime su fila/comentarios.
- Avatares (`avatars`): lectura para miembros o la propia carpeta; escritura solo en la propia carpeta y con jugador vinculado. Path traversal probado contra Storage local (2026-12-16): sin escapes de la carpeta propia; repetir al subir de version de Storage.
- `ratings`, `award_votes` y `month_votes` tienen RLS activado SIN politicas a proposito: ningun rol accede directamente (deny por defecto); solo se leen/escriben via funciones `security definer` (`submit_ballot`, `submit_month_vote`, `stat_rows()` y derivadas). No añadir politicas de select: romperian el anonimato.
- Tests: `supabase test db` (pgTAP, `tests/voting_test.sql`).
- Estadisticas (`migrations/0004_stats.sql`): ranking, candidatos y votacion del mes, wrapped y resumen salen de `stat_rows()` (interna), que solo usa partidos con `results_visible()` y jugadores con >= k ratings en ese partido. `month_results` exige votacion cerrada y >= k recibos.

## Primer admin (`bootstrap_admin.sql`)

No es una migracion. Tras aplicar las migraciones, abre el script en el SQL Editor de Supabase, cambia el `username`/`display_name` del `cfg` y ejecutalo una vez. Devuelve el codigo de invitacion (16 caracteres, 7 dias) y la ruta `/invite/<codigo>`. Abre esa ruta, registrate con el MISMO username y completa el perfil (posiciones + foto): hasta entonces `is_member()` es falso y no se ve nada. Desde el panel Admin se crean el resto de invitaciones.

## Migraciones

0001 esquema · 0002 seguridad/RLS · 0003 RPCs · 0004 estadisticas · 0005 candidatos del mes · 0006 dominio de email · 0007 calendario (jornada, hora, campo) · 0008 notas negativas, notificaciones y trofeos · 0009 nota del rival · 0010 revalidacion de la rajada · 0011 rol en invitaciones (admin/jugador), inscripciones y alineacion congelada · 0012 rol de inscripcion (jugador/DT) y convocatoria · 0013 apertura de votos 1 h tras el inicio y rol espectador. Las ya aplicadas no se editan.
