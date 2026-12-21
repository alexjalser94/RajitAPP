# RajitAPP

PWA móvil para valorar a los jugadores de un equipo de liga municipal, al estilo Fichazos. Tras cada partido, los miembros del equipo puntúan a sus compañeros y al DT de forma **anónima**, votan premios y consultan clasificaciones, el jugador del mes y un resumen anual (Wrapped).

## Funcionalidades

- **Notas del 1 al 10 en pasos de 0,5** a cada jugador que ha participado y al DT.
- **Insignias**: una positiva y una negativa por jugador (el DT no lleva insignias). Catálogo (tabla `badges`):
  - Positivas: 🪄 Mago del balón, 🧱 Muro infranqueable, 🫁 Pulmón infinito, 🎯 Killer del área, 🦸 Salvador, 🧠 Masterclass táctica.
  - Negativas: 🔫 Escopeta de feria, 🕳️ Coladero, 👻 Desaparecido, 🪵 Pies de madera, 🥵 Fundido al min 10, 🧈 Manos de mantequilla.
- **Comentario anónimo** opcional (máx. 280 caracteres) por valoración.
- **Premios por partido**: MVP, Dandy y Vaya día.
- **Clasificaciones** de la temporada: MVP, ÑVP (el ranking de "Vaya día") y medias.
- **Jugador del mes**: votación mensual entre los 3 candidatos con mejores partidos del mes.
- **Wrapped**: resumen de la temporada por jugador, en formato stories.
- **Resumen de partido** y resultados (medias, premios, comentarios) cuando la votación se cierra.
- **Perfil** con posiciones (Portero, Defensa, Medio, Delantero) y **foto obligatoria**.
- **Registro por invitación**: nadie entra sin un código.
- **Panel de administración**: crear y editar partidos, asistencia (jugó / lesionado en banquillo), publicar, cerrar o ampliar la votación, generar invitaciones (rol admin o jugador), aprobar inscripciones y confirmar asistencia (jugador, DT o espectador), cambiar su propia contraseña y abrir la votación del mes.
- **PWA instalable** en iOS y Android.

## Capturas

Capturas en móvil (390 px), sin datos reales.

| Login (oscuro) | Login (claro) |
|:---:|:---:|
| <img src="docs/screenshots/login.png" width="220" alt="Login en modo oscuro"> | <img src="docs/screenshots/login-claro.png" width="220" alt="Login en modo claro"> |

El tema se elige entre Sistema, Oscuro y Claro. Las pantallas que requieren sesión (inicio, calendario, clasificación, Wrapped, perfil y admin) aún no tienen captura.

## Stack

- [Next.js](https://nextjs.org) 16 (App Router, Server Components, Server Actions) y React 19
- TypeScript y Tailwind CSS 4
- [Supabase](https://supabase.com): Postgres, Auth, Storage (`@supabase/ssr` y `@supabase/supabase-js`)
- Despliegue en [Vercel](https://vercel.com) (versión 1.0.1; funciones en la región `dub1`, ver `vercel.json`)

## Arquitectura y anonimato

Next.js habla con Supabase con la clave pública (anon) y la sesión del usuario. Toda la lógica sensible vive en Postgres.

- **Login con usuario y contraseña.** Supabase Auth exige email, así que el usuario se convierte en un email interno sintético: `usuario@rajitapp.vercel.app`. Nunca se envía correo. El dominio está en `lib/supabase/client.ts` y en la función SQL `synthetic_domain()`; deben coincidir.
- **Votos sin autor.** `ratings`, `award_votes` y `month_votes` no guardan quién votó ni cuándo. Quién ha votado se registra aparte, en `ballots` y `month_ballots` (el "recibo"), sin ningún vínculo con el voto.
- **Sin acceso directo.** RLS activo en todas las tablas y permisos revocados a `anon` y `authenticated`. Los votos solo se escriben y leen mediante RPCs `security definer` con `search_path = ''`.
- **Umbral de anonimato.** `anon_threshold()` vale 3. Los resultados y comentarios solo se muestran con la votación cerrada, con al menos 3 recibos y, por jugador o DT, al menos 3 valoraciones; si no, esa fila se suprime.
- **Resultados en vivo.** Con la votación abierta, quien ya ha votado ve una instantánea agregada (`match_live_snapshots`) que se guarda cada 3 recibos, con el mismo umbral por objetivo y sin comentarios (`match_live_results`).
- **Estadísticas.** Clasificaciones, candidatos del mes, Wrapped y resumen salen de la función interna `stat_rows()`, que aplica ese mismo umbral. Nunca exponen votos individuales.
- **RPCs principales:** `submit_ballot`, `match_results`, `match_comments`, `match_summary`, `season_rankings`, `season_wrapped`, `open_month_poll`, `month_candidates`, `submit_month_vote`, `month_results`, `redeem_invite`, `complete_profile`, `update_profile`.
- **Avatares** en un bucket privado de Storage: lectura para miembros, escritura solo en la carpeta propia.

**Límite conocido.** El anonimato es de aplicación, no criptográfico. Quien tenga acceso de administrador a la base de datos podría cruzar metadatos internos de Postgres (por ejemplo `xmin` de las filas) o los logs para intentar correlacionar un recibo con un voto. Está pensado para un grupo de amigos, no para un adversario con acceso a la infraestructura.

## Estructura

```
app/
  (app)/            Zona autenticada: inicio, partidos, votar, resumen, clasificación, mes, wrapped, perfil, admin
  invite/[code]/    Alta por invitación
  login/            Inicio de sesión
  perfil/completar/ Perfil obligatorio (posiciones + foto)
  manifest.ts       Manifiesto PWA
lib/
  supabase/         Clientes de navegador y servidor, refresco de sesión
  session.ts        Sesión, jugador actual y URLs firmadas de avatares
  positions.ts      Posiciones y etiquetas
  matches.tsx       Utilidades de partidos
proxy.ts            Refresco de sesión y redirección a /login (Next 16, antes middleware)
public/             Iconos PWA y service worker (sw.js)
supabase/
  migrations/       0001 esquema · 0002 seguridad/RLS · 0003 RPCs · 0004 estadísticas · 0005 candidatos · 0006 dominio de email · 0007 calendario · 0008 notas negativas, notificaciones y trofeos · 0009 nota del rival · 0010 rajada · 0011 inscripciones y roles · 0012 roles de convocatoria · 0013 apertura de votos y espectadores
  tests/            Tests pgTAP (voting_test.sql)
  seed.sql          Datos de desarrollo local
  bootstrap_admin.sql  Alta del primer admin (no es migración)
```

## Puesta en marcha

Requisitos: Node.js, npm y la [CLI de Supabase](https://supabase.com/docs/guides/cli).

1. **Crea un proyecto** en [supabase.com](https://supabase.com).
2. **Desactiva "Confirm email"** en Authentication > Providers > Email. Los emails internos no existen y la confirmación bloquearía el registro.
3. **Vincula y aplica las migraciones:**
   ```bash
   supabase link --project-ref <tu-project-ref>
   supabase db push
   ```
4. **Variables de entorno.** Copia `.env.local.example` a `.env.local` y rellena:
   - `NEXT_PUBLIC_SUPABASE_URL` y `NEXT_PUBLIC_SUPABASE_ANON_KEY` (Project Settings > API).
   - `SUPABASE_SERVICE_ROLE_KEY` (opcional): solo para la sincronización del calendario.
5. **Crea el primer admin.** Abre `supabase/bootstrap_admin.sql` en el SQL Editor de Supabase, cambia `username` y `display_name` y ejecútalo una vez. Devuelve un código de invitación (16 caracteres, 7 días) y la ruta `/invite/<codigo>`.
6. **Arranca la app:**
   ```bash
   npm install
   npm run dev
   ```
   Abre `http://localhost:33033/invite/<codigo>`, regístrate con **el mismo username** del paso 5 y completa el perfil (posiciones + foto). Hasta entonces no se ve nada. Desde el panel Admin se crean el resto de invitaciones.

Para desarrollo local con Docker puedes usar `supabase start` y `supabase db reset`, que aplica `supabase/seed.sql`.

## Despliegue en Vercel

1. Importa el repositorio en Vercel (framework Next.js).
2. Define las variables de entorno:
   - `NEXT_PUBLIC_SUPABASE_URL`
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY`
   - `SUPABASE_SERVICE_ROLE_KEY`: **solo servidor**. Nunca con prefijo `NEXT_PUBLIC_`, porque llegaría al navegador. Sin ella, la sincronización del calendario responde 500.
3. Despliega. Los crons de `vercel.json` (`/api/cron/sync-calendario` y `/api/cron/sync-resultado`) sincronizan el calendario y los resultados leyendo la competición completa (`parseCompetitionCalendar` en `lib/league.ts`). El email interno `usuario@rajitapp.vercel.app` no depende del dominio real de la app.

## Instalar como app

- **iPhone (Safari):** abre la web, pulsa Compartir y elige "Añadir a pantalla de inicio".
- **Android (Chrome):** abre la web, pulsa el menú ⋮ y elige "Instalar aplicación" o "Añadir a pantalla de inicio".

## Comandos

| Comando | Qué hace |
|---|---|
| `npm run dev -- -p 33033` | Servidor de desarrollo en el puerto 33033 |
| `npm run build` | Build de producción |
| `npm run lint` | ESLint |
| `npx tsc --noEmit` | Comprobación de tipos |
| `supabase db push` | Aplica migraciones al proyecto vinculado |
| `supabase test db` | Ejecuta los tests pgTAP |

## Tests y limitaciones

Los tests de base de datos están en `supabase/tests/voting_test.sql` (pgTAP) y cubren votación, anonimato, umbral y permisos. Se ejecutan con `supabase test db`.

Limitaciones actuales:

- Los tests solo se han validado en PGlite; falta ejecutar `supabase test db` contra Supabase real.
- La protección contra path traversal en Storage está revisada en las políticas, pero no probada de forma automatizada.
- No hay tests de interfaz ni end-to-end.
- `stat_rows()` recalcula todos los partidos visibles en cada llamada; si el histórico crece mucho habrá que materializarlo.

## Roadmap

- Ejecutar los tests en Supabase real y añadirlos a CI.
- Probar path traversal de Storage.
- Capturas y documentación visual.
- Notificaciones push al abrirse o cerrarse una votación.

## Notas

No subas `.env.local` ni claves al repositorio. Las migraciones ya aplicadas no se editan: cualquier cambio de BD va en una migración nueva.
