-- RajitAPP: BORRADO DE DATOS DE PRUEBA PARA EL LANZAMIENTO. NO es migracion: ejecutar UNA vez a mano.
--
-- !!! DESTRUYE TODOS LOS DATOS DE USUARIO Y NO SE PUEDE DESHACER !!!
-- Borra: todas las cuentas (auth.users, con sus identidades y sesiones), todos los jugadores,
-- votos, recibos, informes, inscripciones, alineaciones, notificaciones, trofeos ganados,
-- honorificos, alias, sugerencias, encuestas del mes, instantaneas en vivo, private.ten_counts,
-- private.rajador_counts, TODAS las invitaciones y los partidos de las jornadas 1-7 (y los que no
-- tengan jornada). CONSERVA: catalogos (trophies, badges) y el calendario de la J8 en adelante,
-- limpio (sin terminar, sin publicar, marcador 0-0, sin DT ni creador).
--
-- Requisitos: migraciones aplicadas hasta 0057 (matches.created_by opcional).
-- Antes: haz una copia (Dashboard > Database > Backups, o `npx --no-install supabase db dump --linked`).
-- Ejecutar (rol postgres):
--   npx --no-install supabase db query --remote --yes -f supabase/ops/wipe_test_data.sql
-- o pegarlo en el SQL Editor. Todo va en una transaccion: si la comprobacion final falla, no
-- se borra nada. Cualquier tabla nueva con datos de usuario aborta el script hasta anadirla aqui.
--
-- FOTOS (bucket privado 'avatars'): Supabase prohibe borrar filas de storage.objects por SQL
-- (trigger storage.protect_delete) y ademas dejaria los ficheros fisicos huerfanos. Vaciar el
-- bucket por API: Dashboard > Storage > avatars > seleccionar todo > Delete, o con la service key
-- `supabase.storage.from('avatars').remove([...rutas])` (listar con `.list()` por carpeta).
-- La fila 'storage.objects (avatars)' del resultado muestra cuantas quedan.

begin;

-- 1. Votos y recibos primero: asi attendance_frozen deja borrar la alineacion sin desactivarlo.
delete from public.ratings;
delete from public.award_votes;
delete from public.rival_ratings;
delete from public.ballots;
delete from public.match_live_snapshots;
delete from public.month_votes;
delete from public.month_ballots;
delete from public.month_polls;
delete from private.ten_counts;
delete from private.rajador_counts;

-- 2. Datos de partido y de jugador.
delete from public.match_assists;
delete from public.match_reports;
delete from public.attendance;
delete from public.match_signups;
delete from public.notifications;
delete from public.player_trophies;
delete from public.honorary_trophies;
delete from public.player_aliases;
delete from public.suggestions;
delete from public.invites;

-- 3. Calendario: fuera J1-J7 (y sin jornada); J8+ limpio.
delete from public.matches where jornada is null or jornada < 8;
update public.matches
   set finished = false, published = false, goals_for = 0, goals_against = 0,
       coach_player_id = null, created_by = null;

-- 4. Jugadores y cuentas (auth.users arrastra identities, sessions, refresh_tokens...).
delete from public.players;
delete from auth.users;

-- 5. Comprobacion: cualquier tabla de public/private con filas (salvo catalogos y matches) aborta.
do $$
declare r record; n bigint;
begin
  if not exists (select 1 from public.matches) then
    raise exception 'no queda ningun partido J8+: revisa el calendario antes de lanzar';
  end if;
  for r in select table_schema s, table_name t from information_schema.tables
            where table_schema in ('public', 'private') and table_type = 'BASE TABLE'
              and table_name not in ('trophies', 'badges', 'matches') loop
    execute format('select count(*) from %I.%I', r.s, r.t) into n;
    if n > 0 then raise exception 'quedan % filas en %.%', n, r.s, r.t; end if;
  end loop;
  if exists (select 1 from auth.users) then raise exception 'quedan usuarios en auth.users'; end if;
end $$;

commit;

-- 6. Resultado legible (todo 0 salvo catalogos, matches J8+ y, hasta vaciar el bucket, avatars).
select tabla, filas from (
  select table_schema || '.' || table_name as tabla,
         (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', table_schema, table_name),
                                              false, true, '')))[1]::text::bigint as filas
    from information_schema.tables
   where table_schema in ('public', 'private') and table_type = 'BASE TABLE'
  union all select 'auth.users', count(*) from auth.users
  union all select 'auth.identities', count(*) from auth.identities
  union all select 'matches J8+ (jornadas ' || coalesce(min(jornada) || '-' || max(jornada), '-') || ')', count(*)
    from public.matches
  union all select 'storage.objects (avatars)', count(*) from storage.objects where bucket_id = 'avatars'
) t order by 1;
