# Trofeos de RajitAPP (70)

Fuente de las reglas: `trophy_status` en `supabase/migrations/0067_votacion_mes_equipo_capucha.sql`, más `my_trophies` (0031) para los meta y honoríficos. Catálogo en la tabla `trophies` (migraciones 0008, 0023, 0028, 0031, 0033, 0035, 0048, 0050, 0067).

"Año" = solo el año natural. "Histórico" = toda la vida del jugador. Los premios de temporada solo se conceden con la temporada cerrada.

## Brief para Codex: iconos nuevos

**Objetivo:** rehacer los 70 iconos de trofeo con más calidad y personalidad, un icono por trofeo que ilustre su idea (no solo el emoji).

**Formato técnico (mantener):**
- Un SVG por trofeo en `public/trophies/<key>.svg` (la `key` es la primera columna de las tablas).
- `viewBox="0 0 96 96"`, `role="img"`, con `<title>` en español con el nombre del trofeo.
- Estilo actual (ver `public/trophies/goat.svg`): contorno `#1A1A1A`, `stroke-width` 3-4, `stroke-linejoin/linecap="round"`, rellenos planos, círculo de fondo r=44 centrado en 48,48 con un color suave propio de cada trofeo. Se puede subir el nivel (sombras planas, brillos, más detalle) manteniendo esa familia visual y coherencia entre los 70.
- Se muestran a ~36 px (`h-9 w-9`) en listas y más grandes en el sobre de trofeo (`app/(app)/trophy-envelope.tsx`): deben leerse a 36 px; el detalle fino es un extra, no lo esencial.
- Solo SVG a mano (sin imágenes embebidas, sin `<script>`, sin fuentes externas, sin `<foreignObject>`). Pesar poco (idealmente < 4 KB cada uno).
- Se animan con CSS desde fuera (`TROPHY_ANIM` en `lib/trophies.tsx`: boing, spin, kick, fall, fly, shake, sad, wobble, zoom, punch, flip, freeze), así que no meter animaciones propias y mantener el icono centrado en el círculo.
- Los 3 trofeos que hoy solo usan emoji (`mal_dia`, `enemigo_casa`, `capucha_al_bus`) necesitan SVG nuevo **y** añadir su clave al `Set` `TROPHY_SVG` en `lib/trophies.tsx`.
- Tono: humor de vestuario de fútbol 7 amateur, en español. Los trofeos negativos deben ser graciosos, no humillantes ni ofensivos. Sin marcas ni caras de personas reales: las referencias (Pep, Ramos, Puskas, Juninho, Ceni, Sturridge, Dalí, Terminator, Oliver y Benji, Willy Fog, Cristóbal Colón...) se evocan con objetos y símbolos, no con retratos.

**Entrega:** SVGs en `public/trophies/`, cambio mínimo en `lib/trophies.tsx` (solo las 3 claves nuevas), y comprobar `npm run build`, `npx tsc --noEmit` y `npm run lint`. No tocar SQL ni migraciones.

## Participación y asistencia

| key | Nombre (emoji actual) | Cómo se gana |
|---|---|---|
| debutante | Debutante 🐣 | Tener 1 partido valorado en el año. |
| fijo_5 | Fijo x5 🧱 | Jugar 5 partidos en el año. |
| fijo_10 | Fijo x10 🛡️ | Jugar 10 partidos en el año. |
| fijo_20 | Fijo x20 🏛️ | Jugar 20 partidos en el año. |
| constante | Constante ⏱️ | Jugar 5 partidos de liga seguidos (por jornada) en el año. |
| el_pupas | El pupas 🤕 | Faltar 5 veces por lesión en el año. |
| willy_fog | Willy Fog 🎈 | Faltar 5 veces por viaje en el año. |
| sinverguenza | El Sinvergüenza 😏 | Faltar 10 veces en el año, sea cual sea el motivo (partidos terminados). |
| amigos_bronco | Amigos de Bronco 🐴 | Ser titular 2 veces con el mismo DT en el año. |

## Notas y valoraciones

| key | Nombre | Cómo se gana |
|---|---|---|
| notable | Notable 📈 | Media anual de 8 o más. |
| racha_7 | En racha 🔥 | Sacar 7 o más en 3 partidos seguidos. |
| mala_epoca | Mala época 🌧️ | Tener 3 partidos con media inferior a 5 (histórico). |
| rajado | Rajado 🗡️ | Tener algún partido con media por debajo de 0 (histórico; solo mientras ese partido siga visible con media negativa). |
| puchimbol | Puchimbol 🥴 | Recibir 5 notas negativas en el año. |
| saco_boxeo | Rajador experto 🥊 | Dar 10 notas negativas (histórico, tope 10). |
| diana | Rajador novel 🎯 | Dar 10 notas entre 0 y 3, ambas incluidas (histórico). |
| impecable | Impecable 💯 | Recibir al menos un 10 de un compañero en el año. |
| chupapollas | Chupapollas 🍭 | Dar 3 dieces a la misma persona (histórico, tope 3). |

## Premios de partido

| key | Nombre | Cómo se gana |
|---|---|---|
| mvp_1 | Primer MVP 🏆 | Ganar 1 MVP en el año. |
| mvp_3 | Triple MVP 👑 | Ganar 3 MVP en el año. |
| vaya_dia_1 | Primer ÑVP 🤦 | Recibir 1 "Vaya día" (ÑVP, el peor del partido). |
| vaya_dia_3 | Triple ÑVP 🤡 | Recibir 3 "Vaya día" en el año. |

## Premios de temporada (temporada cerrada)

| key | Nombre | Cómo se gana |
|---|---|---|
| goat | GOAT 🐐 | Mejor media anual, con mínimo de 5 partidos valorados. |
| el_elegido | El elegido 🏆 | Más MVP del año (desempata la mejor media). |
| omnipresente | Omnipresente 👁️ | Acabar la temporada (la competición entera, no el año natural) como quien más partidos ha jugado sobre todos los partidos publicados; solo se concede cuando ya no queda ningún partido sin terminar ni con votación abierta (0076). |
| tu_quien_eres | ¿Tú quién eres? 🤷 | Menos partidos jugados del año, si hay diferencia. |
| la_12 | La 12 📣 | Más partidos asistidos como espectador. |

## Goles y asistencias

| key | Nombre | Cómo se gana |
|---|---|---|
| pitichi | Pitichi ⚽ | Marcar 15 goles en el año. |
| metela_tu | Métela tú que a mí me da la risa 👟 | Dar 10 asistencias en el año. |
| mejor_amigo | Mejor amigo 🫂 | Dar 5 asistencias al mismo compañero en el año. |
| hermanos_otra_madre | Hermanos de otra madre 👬 | Dar 10 asistencias al mismo compañero (histórico). |
| juan_palomo | Juan Palomo 🍳 | Marcar 5 goles sin asistencia recibida en el año (cuentan los penaltis, no los goles en propia). |
| francotirador | Francotirador 🔭 | Marcar 1 gol de falta directa. |
| juninho | Juninho Pernambucano 🌀 | Marcar 3 goles de falta directa. |
| puskas | Puskas 🤸 | Marcar 1 gol de chilena. |
| rogerio_ceni | Rogério Ceni 🧤 | Marcar 1 gol jugando de portero. |

## Penaltis

| key | Nombre | Cómo se gana |
|---|---|---|
| torpe | Torpe 🤦 | Cometer 1 penalti. |
| metepatas | Metepatas 🦶 | Cometer 3 penaltis. |
| sergio_ramos | Sergio Ramos 🚀 | Fallar 1 penalti. |
| deja_intentarlo | Deja de intentarlo 😩 | Fallar 3 penaltis. |
| nueve_mm | 9mm 🔫 | Marcar 1 penalti. |
| triple_20 | Triple 20 🎯 | Marcar 3 penaltis. |
| pillo | Pillo 🦊 | Provocar 1 penalti. |
| salmonete | Salmonete 🐟 | Provocar 3 penaltis. |

## Portería

| key | Nombre | Cómo se gana |
|---|---|---|
| jirafa | Jirafa 🦒 | Dejar la portería a cero 3 veces jugando de portero en el año. |
| nirafa | Ñirafa 🥅 | Encajar 6 o más goles en un partido de portero. |
| t_rex | T-Rex 🦖 | Encajar 15 goles de portero en el año. |
| estatua | Estatua 🗿 | Encajar 30 goles de portero en el año. |

## Tarjetas

| key | Nombre | Cómo se gana |
|---|---|---|
| bocas | Bocas 🗣️ | Ver 1 roja por hablar. |
| rompepiernas | Rompepiernas 🦵 | Ver 1 roja por patada. |
| pablo_alfaro | Pablo Alfaro 🟥 | Ver 2 rojas en el año. |

## Goles en propia y goleadas

| key | Nombre | Cómo se gana |
|---|---|---|
| mal_dia | Un mal día lo tiene cualquiera 🤕 | Marcar 1 gol en propia en el año. **Sin SVG.** |
| enemigo_casa | El enemigo en casa 🏚️ | Marcar 3 goles en propia en el año. **Sin SVG.** |
| capucha_al_bus | Capucha y al bus 🧥🚌 | Jugar un partido perdido por 6 o más goles de diferencia, en el año. **Sin SVG.** |

## Entrenador (DT)

| key | Nombre | Cómo se gana |
|---|---|---|
| mis_amigos | Mis amigos siempre juegan 🤝 | Ser DT 5 veces en el año. |
| pep_guardiola | Pep Guardiola 🧠 | Ganar 3 partidos como DT en el año. |
| juanma_miranda | Juanma Miranda 📉 | Perder 3 partidos como DT en el año. |

## Chapas recibidas

| key | Nombre | Cómo se gana |
|---|---|---|
| rey_tangana | Rey de la tangana 🧨 | Recibir 10 chapas "Mecha corta" en el año. |
| queso_suizo | Queso suizo 🧀 | Recibir 30 chapas "Coladero" (histórico). |
| punteria_feria | Puntería de feria 🎪 | Recibir 30 chapas "Escopeta de feria" (histórico). |
| sturridge | Sturridge 👻 | Recibir 30 chapas "Desaparecido" (histórico). |
| dali | Dalí 🎨 | Recibir 30 chapas "Salvador" (histórico). |
| terminator | Terminator 🤖 | Recibir 30 chapas "Manos de hierro" (histórico). |
| oliver_y_benji | Oliver y Benji ✨ | Recibir 30 chapas "Mago del balón" (histórico). |
| tieso | Tieso 🪫 | Recibir 30 chapas "Fundido al min 2" (histórico). |
| cerilla | Cerilla 🔥 | Recibir 30 chapas "Mecha corta" (histórico). |
| flan | Flan 🍮 | Recibir 30 chapas "Manos de mantequilla" (histórico). |

## Meta y honorífico

| key | Nombre | Cómo se gana |
|---|---|---|
| caza_tesoros | Caza tesoros 🗝️ | Conseguir 25 trofeos. |
| cristobal_colon | Cristóbal Colón 🧭 | Conseguir todos los demás trofeos. |
| francesco | Francesco 😤 | Honorífico: lo concede el admin a mano, sin regla automática. |
