<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

<!-- BEGIN:nextjs-agent-upgrade -->

## Next.js upgrade reminders

Upgrade reminders emitted by this project's installed Next.js CLI during `next dev` or `next build` are part of the `experimental.agentUpgrade` workflow. Follow these reminders' instructions while respecting user instructions declining upgrades.

<!-- END:nextjs-agent-upgrade -->

## Proyecto

RajitAPP: PWA móvil en español para que los miembros de un equipo de liga municipal valoren de forma anónima a jugadores y DT tras cada partido (notas 1-10 en pasos de 0,5, insignias, comentarios, premios MVP/Dandy/Vaya día, clasificaciones, jugador del mes, Wrapped). Stack: Next.js 16 (App Router) + React 19 + TypeScript + Tailwind 4 + Supabase (Postgres, Auth, Storage), desplegado en Vercel.

## Comandos

```bash
npm run dev -- -p 33033   # desarrollo (puerto 33033)
npm run build             # build de producción
npm run lint              # ESLint
npx tsc --noEmit          # tipos
supabase db push          # aplicar migraciones al proyecto vinculado
supabase test db          # tests pgTAP (supabase/tests/*.sql)
npm test                  # tests del parser de WhatsApp (lib/whatsapp.test.mjs, node --test)
```

## Convenciones

- Navegadores soportados: Safari/iOS 16.4+, Chrome 111+, Firefox 128+ (suelo de Tailwind 4: `color-mix`, `@property`, `:has`, `dvh`); por debajo no se da soporte. Entorno de instalación en `lib/browser.ts` (con tests).
- Server Components por defecto; `"use client"` solo cuando haga falta interactividad.
- `proxy.ts` sustituye a `middleware.ts` (renombrado en Next 16). Delega en `lib/supabase/middleware.ts`.
- `@supabase/ssr` con `cookies.getAll` / `cookies.setAll`. No usar `get`/`set`/`remove` sueltos. No insertar código entre `createServerClient` y `auth.getUser()`.
- Login con usuario + contraseña. El email es sintético: `usuario@rajitapp.vercel.app`. `SYNTHETIC_EMAIL_DOMAIN` (`lib/supabase/client.ts`) y `synthetic_domain()` (migración 0006) deben coincidir.
- Acceso a sesión y jugador: `getSession()` / `requireMember()` en `lib/session.ts`. Los avatares (bucket privado) se sirven con URLs firmadas (`signAvatars`).
- Texto de interfaz y comentarios en español.
- Rutas públicas: `/login`, `/invite/*`; el resto exige sesión (ver `proxy.ts`).

## Seguridad y anonimato (NO romper)

- Nunca leer `ratings`, `award_votes` ni `month_votes` directamente (ni con `.from()` ni con service key). Todo pasa por RPCs `security definer` con `set search_path = ''`.
- Esas tablas no guardan autor ni fecha. `ballots` y `month_ballots` son solo el recibo de que alguien votó; no añadir columnas ni vínculos que los relacionen con un voto.
- Umbral `anon_threshold()` = 3: resultados y comentarios solo con votación cerrada, al menos 3 recibos y, por objetivo, al menos 3 valoraciones. Estadísticas siempre desde `stat_rows()`.
- No editar migraciones ya aplicadas: crear una nueva (`0014_...`). Toda función nueva: `security definer`, `search_path = ''`, permisos con `grant execute` explícito (por defecto no hay ejecución para `anon`/`authenticated`).
- `match_live_snapshots` (0041): agregados sin autor que `submit_ballot` guarda cada 3 recibos; solo se leen con `match_live_results` y solo quien ya votó ese partido. Nunca guardar instantáneas de comentarios ni por votante.
- RLS activo en todas las tablas; no conceder permisos directos a `anon`/`authenticated`.
- `SUPABASE_SERVICE_ROLE_KEY` solo en servidor (Server Actions), jamás con prefijo `NEXT_PUBLIC_`. No commitear `.env.local`, claves, URLs de proyecto ni códigos de invitación reales.
- Excepción decidida por el dueño (0030): `private.ten_counts(voter_id, target_id, n ≤ 3)` cuenta los 10 que da cada jugador a cada persona, solo para Chupapollas. Sin partido, fecha, año, otras notas, chapas ni comentarios. Esquema `private` no expuesto, sin grants (ni `service_role`), RLS sin políticas. Solo la escribe `submit_ballot` y solo la lee `trophy_status` (interna). Ningún RPC, vista ni pantalla devuelve ese vínculo, ni al admin. El anonimato es frente a la app y los jugadores, no frente al propietario de la BD.
- Excepción decidida por el dueño (0035): `private.rajador_counts(voter_id, negative_count, low_count)` guarda dos acumulados hasta 10 para Rajador experto y Rajador novel desde esta actualización. Sin objetivo, partido, fecha, comentario ni nota individual. Mismo aislamiento y funciones que `ten_counts`; solo se devuelve al propio jugador el estado del trofeo. Está prohibido ampliar estas excepciones o añadir otras tablas con autor de voto.
- Excepción decidida por el dueño (0056), solo resultados EN VIVO (votación abierta y solo para quien ya votó ese partido): sin mínimo de votos. `submit_ballot` guarda una instantánea de `match_live_snapshots` con cada recibo y `match_live_results` devuelve `live` desde el primer voto; `mvp_winners`/`match_award_winners`/`match_results_core` con `p_live = true` usan k = 1 por objetivo. Consecuencia aceptada: la diferencia entre instantáneas consecutivas revela aproximadamente la nota y los premios del último votante. Sigue prohibido: comentarios en vivo, autor en instantáneas, devolver el nº de recibos y bajar k en resultados finales, rankings, wrapped, comentarios o estadísticas (`p_live = false`, k = 3 y votación cerrada).
- Excepción decidida por el dueño (0069), sustituye la prohibición de comentarios en vivo SOLO en este caso: con la votación abierta, quien ya tiene recibo de un partido con >= 3 recibos ve su resumen (`match_wrapped`), la clasificación con ese partido (`season_rankings_live`) y los comentarios (`match_comments`, `player_feedback`) de los objetivos con >= 3 valoraciones (y >= 3 comentarios para comentarios). Se leen en directo de `ratings` dentro del RPC: nunca instantáneas de comentarios, sin autor, orden aleatorio, sin nº de recibos. Consecuencia aceptada: el votante sabe que hay >= 3 recibos y, entre refrescos, un comentario o cambio de media nuevo aparece justo cuando vota alguien (acota su voto). Trofeos, Wrapped de temporada, mercado, jugador del mes y `stat_rows()` siguen solo con votación cerrada.
- `bootstrap_admin.sql` no es migración: se ejecuta una vez a mano.
- `supabase/ops/wipe_test_data.sql`: solo lanzamiento, destruye todos los datos de usuario (cuentas, jugadores, votos, invitaciones, partidos J1-J7); no es migración, se ejecuta una vez a mano.

## Mapa de la BD (`supabase/migrations/`)

| Migración | Contenido |
|---|---|
| 0001_schema | Tablas `players`, `invites`, `matches`, `attendance`, `ballots`, `badges` (catálogo), `ratings`, `award_votes`, `month_polls`, `month_ballots`, `month_votes`; trigger de insignias |
| 0002_security | RLS, revocación de permisos, `me()`, `is_member()`, `is_admin()`, bucket `avatars` y sus políticas |
| 0003_rpc | `submit_ballot`, `anon_threshold`, `results_visible`, `match_results`, `match_comments`, `redeem_invite`, `check_profile`, `check_avatar`, `complete_profile`, `update_profile` |
| 0004_stats | `stat_rows` (interna), `season_rankings`, `month_candidates`, `open_month_poll`, `submit_month_vote`, `month_results`, `season_wrapped`, `match_summary` |
| 0005 | `month_candidates` exige miembro |
| 0006 | `synthetic_domain()` = `rajitapp.vercel.app`; actualiza `redeem_invite` y `complete_profile` |
| 0007 | Calendario en `matches`: `jornada` (única), `kickoff`, `is_home`, `venue`, `finished` |
| 0008 | Notas de -2 a 10, notificaciones ("rajada", `my_notifications`) y trofeos (`my_trophies`) |
| 0009 | Nota opcional del rival: `rival_ratings` (sin autor) y `match_rival` (umbral k) |
| 0010 | La rajada se revalida en cada llamada |
| 0011 | `invites.is_admin` (rol en la invitación, `redeem_invite` nunca degrada); `match_signups`; `signup_match`, `review_signup`, `confirm_attendance`; miembros ven partidos próximos sin publicar; trigger `attendance_frozen` |
| 0012 | `match_signups.signup_role` (`player`/`coach`), un solo DT aprobado por partido; `signup_match(p_match, p_signup_role)`, `match_signup_roster` (convocatoria sin exponer recibos ni votos); `confirm_attendance` actualizado |
| 0013 | `matches.voting_opens_at` (inicio + 1 h, generada); rol `spectator` en la convocatoria; actualiza `signup_match`, `confirm_attendance` y `submit_ballot` |
| 0020 | `ratings.badges text[]` (hasta 3 chapas de cualquier tipo, sin repetir, DT sin chapas; trigger `ratings_check_badges`); `pos_badge`/`neg_badge` obsoletas (backfill, `submit_ballot` aún las acepta); redefine `submit_ballot`, `match_results`, `stat_rows`, `season_wrapped`, `match_summary`, `player_feedback` |
| 0014 | `match_reports` (goles, amarillas 0-2, roja por jugador de la alineación; sin fecha ni vínculo con votos; lectura como `attendance`); `set_match_report` (propio, o de otro si admin; solo partidos publicados y terminados; goles solo si `played`); `admin_add_signup` (admin inscribe aprobado, un DT por partido) |
| 0021 | `match_reports.own_goals` (goles en propia, 0-10, cuentan en `goals_against`); `set_match_report(..., p_own_goals)` bloquea el partido y falla si la suma de goles supera `goals_for` o la de propia supera `goals_against`; tests en `supabase/tests/match_reports_test.sql` |
| 0022 | `match_reports.assists` (0-30) y `red_reason` (`hablar`/`patada`/`otra`, solo con roja); `set_match_report(..., p_assists, p_red_reason)`: asistencias solo de quien jugó y su suma <= goles a favor |
| 0023 | `trophies.season`/`revocable` y 20 trofeos nuevos (por año natural); `season_closed(p_year)`; `trophy_status(p_player, p_year)` INTERNA (sin grant) con todas las reglas; `my_trophies` concede en cualquier año y retira los revocables (salen de `match_reports`) |
| 0032 | `player_trophies.seen` (backfill true, nuevos false; revocables/meta perdidos y recuperados vuelven a false); `unseen_trophies()` y `mark_trophies_seen(p_keys)` solo del jugador autenticado (sobre de trofeo en `(app)/trophy-envelope.tsx`) |
| 0029 | `match_assists` (asistente → goleador, n 1-30; FK a `attendance`); `set_match_report(..., p_assists_to jsonb)` de 16 args: `assists` = suma de n; sin `p_assists_to`, `p_assists` debe coincidir con lo guardado; ningún goleador con informe recibe más asistencias que goles |
| 0030 | Esquema `private` y `private.ten_counts` (ver excepción en Seguridad); `submit_ballot` = 0020 + recuento de dieces |
| 0031 | `trophies.honorary`, `honorary_trophies` (solo admin lee), `grant_honorary`/`revoke_honorary`; 8 trofeos (57 en total); `trophy_status` y `my_trophies` con asistencias, Impecable, Chupapollas, honoríficos y meta (`caza_tesoros`, `cristobal_colon`) |
| 0025 | `attendance.starter`/`goalkeeper` (solo con `played`); `attendance_frozen` permite con votos cambiar solo titular/portero (no rol, INSERT ni DELETE) |
| 0026 | `match_reports`: `pen_committed`, `pen_missed`, `pen_scored`, `pen_won`, `fk_goals`, `bicycle_goals` (0-10), `goals_conceded` (0-30, solo portero, suma <= `goals_against`); `set_match_report` de 15 args (los 8 primeros como 0022) |
| 0027 | `match_signups.absence_reason` (`viaje`/`lesion`/`familia`/`trabajo`/`otro`, solo lo ven el jugador y el admin); `player_aliases` (lectura solo admin); `apply_whatsapp_roster(p_match, p_entries, p_aliases)` (solo admin, sin texto libre; no toca `attendance`) |
| 0028 | 19 trofeos nuevos (sort 31-49) y `trophy_status` con penaltis, faltas, chilenas, portero, ausencias y titulares con el mismo DT; puchimbol reutiliza `rt` (k >= umbral) |
| 0038 | `season_wrapped` ampliado (misma firma): `reports`, `coach`, `spectator`, `comments` (número), `trophies` (sin descripción) y racha de asistencia solo si `p_player = me()`; `team_record`, `best_streak.wins`, `toughest_rival`, `season_awards` (GOAT/El elegido desde `stat_rows`); tests en `supabase/tests/tanda6_test.sql` |
| 0040 | Valor de mercado y forma: `match_reports.pen_saved` (solo portero que jugó; `set_match_report(..., p_pen_saved)`, null = conservar); `market_status(numeric)`; internas `market_moves`/`market_ledger`; `market_values(p_year)` (desde 10 €, suelo 0, `prev_value`, `delta_last`, `pct_last`, `trend`, `trend_matches`, `accel`, `status`, `form_avg`) y `market_value_history(p_player)`; tests en `valor_mercado_test.sql`. El valor se DERIVA (no se guarda) solo de datos visibles: `stat_rows()`, partidos publicados/terminados con `results_visible`, marcador y `match_reports` |
| 0041 | Resultados en vivo: tabla `match_live_snapshots` (RLS, sin permisos ni políticas, sin autor); `submit_ballot` bloquea el partido y guarda una instantánea cada 3 recibos; internas `match_results_core(p, p_live)`, `mvp_winners(p, p_live)`, `match_award_winners(p, p_live)` (las de 1 argumento y `match_results` delegan con `p_live = false`, sin cambio); RPC `match_live_results(p_match)` (`needs_vote`/`waiting`/`live`/`final`, solo con recibo propio, nunca el total de recibos); tests en `resultados_vivos_test.sql` |
| 0046 | Cierre de informes: interna `report_edit_closed(p_match)` (`season_closed` del año y 14 días desde su último partido terminado); RPC `report_edit_open(p_match)` (admin o abierta); `set_match_report` (= 0043) rechaza a los jugadores con la temporada cerrada, el admin edita siempre; tests en `tanda9_test.sql` |
| 0045 | `trophy_status` (misma firma, interna): El Sinvergüenza (`sinm`) cuenta todas las faltas del año en partidos terminados, sea cual sea el motivo; lesión/viaje siguen sumando a El pupas/Willy Fog; tests en `sinverguenza_test.sql` |
| 0044 | `apply_whatsapp_roster` acepta `status: 'noreply'` (🤷 Sin respuesta): falta sin motivo solo si no hay fila, está `rejected` o ya `absent` sin motivo (no pisa `pending`/`approved`/`attended` ni faltas con motivo); omite alineación y DT; tests en `tanda8_test.sql` |
| 0049 | RPC `match_wrapped(p_match)` (miembro; null si no publicado/terminado o sin `results_visible`): partido, premios (`match_award_winners`), jugadores que jugaron con media/chapas solo >= k (`match_results_core`), informe y valor de mercado tras el partido (`market_ledger`); tests en `match_wrapped_test.sql` |
| 0050 | Trofeos de goles en propia: `mal_dia` (1) y `enemigo_casa` (3 en un año), revocables, sort 68-69; `trophy_status` (= 0045 + `rep.og`); catálogo de 69 trofeos; tests en `own_goal_trophies_test.sql` |
| 0051 | Motivo de amarilla: match_reports.yellow_talk (0-2, <= yellow_cards; nº de amarillas por hablar); set_match_report(..., p_yellow_talk) de 20 args (null = conservar, recortado a las amarillas); market_moves: amarilla sola por hablar -2, otra -1 (doble -5 y rojas igual); tests en yellow_reason_test.sql |
| 0052 | RPC `matches_with_summary()` (solo miembros; ids de partidos publicados, terminados y con `results_visible`, sin conteos): decide qué tarjetas de `/partidos` muestran "Resumen del partido"; tests en `wrapped_available_test.sql` |
| 0056 | Deadlock: `submit_ballot` bloquea el partido (`for update`) al leerlo, antes de cualquier insert, sin bloqueo tardío. En vivo sin mínimo (excepción del dueño, ver Seguridad): instantánea por recibo, interna `live_snapshot_payload(p_match)`, k = 1 solo con `p_live = true`, `match_live_results` sin estado `waiting` ni `published_ballots` (misma firma); backfill de instantáneas de partidos abiertos; tests en `submit_ballot_lock_test.sql` y `live_no_minimum_test.sql` |
| 0057 | `invites.reusable` (sin `player_id`): `redeem_invite` (misma firma) no la marca como usada ni la bloquea por `used_at`, solo caduca; cada canje crea un jugador nuevo con `is_admin` de la invitación (bloqueo `for share`; las de un solo uso siguen con `for update`). `matches.created_by` opcional y `on delete set null`; tests en `reusable_invites_test.sql` |
| 0058 | Buzón como tickets permanentes: `suggestions.player_id` nullable con `ON DELETE SET NULL` (borrar al jugador conserva la sugerencia), `author_name` (copia del nombre al crear) y `ticket_no` identity (#N); `submit_suggestion` guarda `author_name`; sin DELETE/UPDATE desde la app (solo el dueño, por BD); tests en `suggestions_tickets_test.sql` |
| 0059 | Posiciones de titulares en el campo (fútbol 7): `match_lineup_positions(match_id, player_id, x, y 0-100)` (RLS, solo SELECT con el criterio de `attendance_select`, sin escritura directa, sin relación con votos); RPC `set_match_lineup(p_match, p_slots jsonb)` (solo admin, partido publicado sin terminar, ≤ 7 titulares que estén `played`; bloquea el partido, sustituye posiciones y pone `attendance.starter`; `[]` = todos al banquillo; funciona con recibos porque `attendance_frozen` permite cambiar `starter`); trigger `lineup_positions_clean` (AFTER DELETE/UPDATE OF role en `attendance`) borra posiciones de quien deja de jugar; tests en `lineup_positions_test.sql` |
| 0043 | `set_match_report` (misma firma): un jugador no admin solo da asistencias a goleadores que ya tienen informe y sin que la suma recibida (de todos los asistentes) supere sus goles; el admin sigue como 0040; tests en `tanda7_test.sql` |
| 0054 | Premios únicos: como máximo 1 MVP, 1 Dandy y 1 ÑVP por partido (0 si no hay votos o umbral). `match_award_winners(p, p_live)`: Dandy = votos, mayor media del partido, id (si el más votado no tiene media visible no hay Dandy); ÑVP = votos, MENOR media, id; MVP igual que 0036. `match_award_winners()` delega en la de partido (misma regla para stat_rows, rankings, trofeos, mercado, Wrapped); tests en `awards_unique_test.sql` |
| 0055 | Asistencias pendientes: `set_match_report` (misma firma) acepta asistencias a cualquier compañero que jugó, tenga o no informe/goles. `match_assists.n` = declarado; `match_assists.counted` = lo que cuenta (hasta los goles normales del goleador: goals − pen_scored − fk_goals − bicycle_goals − bicycle_pending; reparto por `assister_id`), derivado por la interna `effective_assists(p_match)` y recalculado en cada `set_match_report`; pendientes = `n - counted`. `match_reports.assists` = suma de `counted`; `trophy_status`/`season_wrapped` usan `counted`; tests en `assists_pending_test.sql` |
| 0053 | Una sola posición favorita: `check_profile` (misma firma) exige exactamente 1 posición ('Elige una sola posición favorita.'), aplica a `complete_profile` y `update_profile`; sin backfill. **Sustituida por 0061** |
| 0060 | Perfiles pendientes: `players.pending` (jugador SIN cuenta, `user_id` null, username `pend_` + 10 hex, display_name = mote; no es miembro ni vota; distinto de los precreados de invitación). `apply_whatsapp_roster` (misma firma) acepta `create_name` en entradas y alias (crea o reutiliza el pendiente por mote normalizado). `pending_players()` (solo perfil sin completar o admin) y `claim_pending_player(p_pending)` (cuenta recién creada sin actividad se convierte en el pendiente: borra su fila y le pasa user_id/username/display_name/is_admin; errores 'Tu perfil ya tiene actividad.' / 'Ese perfil ya no está disponible.'); tests en `pending_players_test.sql` |
| 0061 | `check_profile` (misma firma): entre 1 y 3 posiciones sin repetidas; la primera es la favorita ('Elige entre 1 y 3 posiciones; la primera es tu favorita.'); sin backfill; tests en `positions_test.sql` |
| 0062 | `claim_pending_player` (misma firma): al reclamar un pendiente se conserva su mote (`display_name` de la convocatoria); solo pasan al perfil el usuario de acceso y el rol admin. El alta y el perfil piden "Mote" en vez de nombre real; tests en `pending_players_test.sql` |
| 0063 | El mote visible es el USUARIO (`players.display_name` = usuario con inicial mayúscula; no se edita). `players.full_name` guarda el nombre real del alta (no se muestra ni se cambia). `redeem_invite` (misma firma, `p_display_name` = nombre real), `update_profile` (misma firma, ignora el nombre) y `claim_pending_player` (conserva mote y nombre real); backfill de los jugadores con cuenta; tests en `mote_username_test.sql`. Sustituye a 0062 |
| 0064 | Asistencia autogestionada: `apply_whatsapp_roster` (misma firma) — `approved` de WhatsApp prevalece sobre cualquier estado salvo `attended` (limpia `absence_reason`), `absent` igual, `noreply` no destructivo. RPC `set_my_attendance(p_match, p_going, p_reason default null)` (miembro; partido `played_on >= current_date` y sin terminar; no si ya está en `attendance`; el DT no se auto-aprueba; ausencia con motivo opcional). `set_match_lineup` (misma firma) acepta titulares inscritos `player` `approved`/`attended` sin `attendance` (solo guarda su posición); trigger `lineup_positions_clean_signup` en `match_signups` borra la posición si deja de estar confirmado y no juega en `attendance`; tests en `attendance_self_service_test.sql` |
| 0065 | El mote visible es `@usuario` (`players.display_name = '@' || username` para los jugadores con cuenta; backfill y `redeem_invite`, misma firma). Sustituye la inicial en mayúscula de 0063 |
| 0066 | Endurecimiento: bucket `avatars` solo `image/jpeg`/`png`/`webp` (sin SVG); `players` con `select` por columnas para `authenticated` (sin `full_name`, el nombre real no lo lee ningún miembro: toda columna nueva necesita su grant explícito y no se puede usar `select *`); tests en `hardening_test.sql` |
| 0072 | Cierre automático sin informes: `close_match_if_complete` (misma firma, interna, sin grant) pone `finished` cuando el partido publicado tiene alineación y todos los de `attendance` tienen recibo; los informes pendientes se rellenan después sobre el partido cerrado; la migración cierra una vez los partidos que ya cumplen; tests en `tanda11_test.sql` y `tanda15_test.sql` |
| 0073 | `market_moves` (misma firma, interna): con el partido publicado y terminado se aplican ya los movimientos sin votos (portería/goleada, goles, chilenas, asistencias, penaltis parados, tarjetas, -3 € por no venir); nota media, MVP, Dandy, Vaya día y `avg_score` solo con `results_visible`. Backfill único de `capucha_al_bus` (`seen = false`) para quien ya lo cumple; tests en `tanda16_test.sql` |
| 0074 | `market_moves` (misma firma, interna): el -3 € por no venir también se aplica a los perfiles pendientes (`players.pending`, sin cuenta) activos y creados a fecha del partido (no espectadores ni DT); `market_values`/`market_ledger` sin cambios (solo filtran `active`); tests en `tanda17_test.sql` |
| 0075 | `market_moves` (misma firma, interna, = 0074): el espectador marcado como falta (`match_signups.status = 'absent'`) también recibe el -3 € por no venir; solo queda fuera el espectador que no es falta; tests en `tanda18_test.sql` |
| 0070 | Usuarios con punto: `players_username_check` = 3-20 de `[a-z0-9_.]` sin punto al principio/final ni `..` (también `complete_profile`, misma firma). `set_my_attendance` (misma firma): un espectador que pulsa Voy pasa a `signup_role = 'player'`. Premios en vivo: `mvp_winners`/`match_award_winners` con `p_live = true` eligen solo entre objetivos con >= `anon_threshold()` notas (las medias en vivo siguen con k = 1; el final no cambia). `invites.redeemed_count` (altas de una reutilizable, sin vínculo con jugadores); `redeem_invite` (misma firma) bloquea siempre `for update`. `set_match_report` (misma firma): `p_assists_to` máximo 7 goleadores. Tests en `tanda13_test.sql` (incluye Trozo del mes) |
| 0068 | Informe con la votación abierta: `set_match_report` (misma firma, = 0055) acepta partidos publicados con `now() >= voting_opens_at` o terminados (mensaje claro si el marcador aún es 0-0). Interna `close_match_if_complete(p_match)` (sin grant): `finished = true` si está publicado, tiene alineación, todos los de `attendance` tienen recibo y todos los `played` tienen informe; la llaman `submit_ballot` (= 0067) y `set_match_report`. Cerrar no abre resultados (`results_visible` manda). `match_vote_status` añade `reports_missing` (solo números, admin). La sync con la web no pisa marcador/`finished` si la web no trae resultado; tests en `tanda11_test.sql` |
| 0067 | Comentarios <= 250 (`ratings_comment_check` NOT VALID: los antiguos se conservan); chapa `tortuga` 🐢 (negativa) y `vaya_dia_chapa` = 🗑️; trofeo `capucha_al_bus` (sort 70, revocable: jugó un partido terminado perdido por 6 o más); `team_ratings` (sin autor: score 0-10 opcional, comment <= 250) y `submit_ballot(..., p_rival_score, p_team_score, p_team_comment)`; `match_team(p_match)` (k = 3, votación cerrada, sin vivo); `match_vote_status(p_match)` solo admin (recibos y filas de `attendance`, solo números); mes con `category` `mejor`/`trozo` en `month_ballots` (PK con category) y `month_votes`; `month_candidates`/`submit_month_vote`/`month_results` con `p_category default 'mejor'`; `player_feedback` + `badges` (recuento por chapa); `market_moves`: -3 € a cuentas activas que no vinieron a un partido con alineación real; tests en `tanda10_test.sql` |
| 0069 | Resumen, clasificación y comentarios en vivo (excepción del dueño, ver Seguridad): interna `live_summary_visible(p_match)` (publicado, votación abierta, >= k recibos y recibo propio); `match_wrapped` (misma firma, añade `live`) y `matches_with_summary` incluyen esos partidos (k valoraciones por objetivo, premios provisionales solo de objetivos con >= k); interna `live_stat_rows()` = `stat_rows()` + esos partidos; RPC `season_rankings_live(p_year)` (misma salida que `season_rankings`, que no cambia); interna `live_comments_visible(p_match, p_target, p_kind)` (>= k valoraciones y >= k comentarios); `match_comments` y `player_feedback` (misma firma) los incluyen. `stat_rows`, trofeos, Wrapped de temporada, mercado y jugador del mes sin cambios; tests en `tanda12_test.sql` |
| 0071 | `match_live_results` (misma firma, estados y permisos): el `display_name` de cada objetivo se toma de `players` por `target_id` (nombre actual), no del guardado en la instantánea; `match_live_snapshots` no cambia; tests en `tanda14_test.sql` |

`match_signups` (0011): inscripción del jugador a un partido (`pending` → `approved`/`rejected` por el admin → tras jugarse `attended`/`absent` con `confirm_attendance`, que escribe en `attendance`). Solo lectura directa (propias o admin); escritura solo por RPC. No se relaciona con `ballots` ni votos. Con el primer recibo del partido la alineación (`attendance`) queda congelada.

Posiciones en BD: `POR`, `DFC`, `MC`, `DEL` (las antiguas `LD`, `LI`, `MCD`, `MCO`, `MP`, `ED`, `EI` se muestran agrupadas, ver `lib/positions.ts`).

## Antes de dar algo por hecho

1. `npm run build` sin errores.
2. `npx tsc --noEmit` sin errores.
3. `npm run lint` limpio.
4. Si tocaste SQL: migración nueva (no editar las aplicadas) y `supabase test db` en verde; añadir casos a `supabase/tests/voting_test.sql` si cambia el anonimato o los permisos.
5. Revisar que ningún cambio lee votos directamente ni filtra datos por debajo del umbral.
