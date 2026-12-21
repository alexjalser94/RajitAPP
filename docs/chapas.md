# Chapas de RajitAPP (36)

Catálogo en la tabla `badges` (`key`, `label`, `emoji`, `kind` positive|negative); migraciones 0001, 0015, 0019, 0047, 0067 y 0080. No hay columna de descripción: los significados de las 22 chapas antiguas están deducidos del nombre; los de las 14 nuevas (0080) vienen del texto del dueño. Cada valoración admite hasta 3 chapas, sin repetir, y el DT no lleva chapas.

## Brief para Codex: iconos de chapas

**Objetivo:** un icono por chapa (36), con la misma calidad y estilo 3D que la colección de trofeos (`public/trophies/*.webp`), pero como **chapa circular tipo medalla/pin** y más simple, porque se ve mucho más pequeña.

**Entrega:**
- Un PNG por chapa, 512×512, fondo transparente, nombrado `<key>.png` (la `key` es la primera columna de las tablas). Se agrupan en dos carpetas: `positivas/` y `negativas/`.
- Yo los convierto a WebP y los coloco en `public/badges/<key>.webp`. No hace falta que Codex toque código.

**Estilo:**
- Medalla circular con borde grueso y relieve. Positivas: borde dorado con detalles verdes. Negativas: borde rojo oscuro/granate con detalles negros y algo de dorado viejo. Misma familia visual que los trofeos.
- Un único objeto o escena central grande, de silueta clara. Pocos detalles: se verá entre 24 y 48 px dentro de un chip junto al nombre y, en la pantalla de votar, algo más grande en un selector.
- Sin texto ni letras dentro del icono. Sin marcas ni caras de personas reales; los personajes (pulpo, tortuga, fantasma...) son ilustración simpática y cartoon.
- Humor de vestuario de fútbol 7 amateur. Las negativas deben ser graciosas, no humillantes ni ofensivas.
- Comprobar que cada icono sigue entendiéndose a 32 px; si no, simplificar.
- Que las 36 se vean como un conjunto: mismo grosor de borde, misma luz, mismo tamaño de objeto.

**Fuera del alcance de Codex:** código, SQL y migraciones. Cuando estén los PNG, el cambio de código lo hago aparte: leer `public/badges/<key>.webp` en lugar del emoji en la votación (`app/(app)/partidos/[id]/votar/vote-flow.tsx`), resultados (`lib/matches.tsx`), perfil (`jugadores/[id]/feedback.tsx`) y wrapped. El emoji de la BD queda como respaldo.

## Positivas (14)

| key | Chapa (emoji actual) | Qué significa | Icono |
|---|---|---|---|
| mago | Mago del balón 🪄 | Hace magia con el balón: regates y jugadas imposibles. | Varita con chispas sobre un balón. |
| muro | Muro infranqueable 🧱 | Nadie pasa por su zona. | Muro de ladrillos con un balón rebotando. |
| pulmon | Pulmón infinito 🫁 | Corre todo el partido sin cansarse. | Pulmones dorados con un rayo de energía. |
| killer | Killer del área 🎯 | Letal de cara a gol. | Diana con un balón clavado en el centro. |
| salvador | Salvador 🦸 | Aparece y salva al equipo en el momento clave. | Capa de superhéroe ondeando sobre un balón. |
| masterclass | Masterclass táctica 🧠 | Lee el partido y ordena al equipo. | Pizarra táctica con flechas y fichas. |
| equipo | Jugador de equipo 🤝 | Piensa en el grupo antes que en lo suyo. | Manos entrelazadas rodeando un balón. |
| pulpo | Pulpo 🐙 | Llega a todos los balones con sus brazos y piernas. | Pulpo simpático sujetando varios balones. |
| manos_hierro | Manos de hierro 🧤 | Portero seguro, no se le escapa nada. | Guantes metálicos agarrando un balón. |
| animador | Animador 📣 | Anima y levanta al grupo. | Megáfono con pompones de animadora. |
| arquitecto | Arquitecto del juego 📐 | Organiza y distribuye el balón con criterio. | Compás y escuadra sobre planos de un campo. |
| guante_pie | Guante en el pie 🥿 | Precisión extraordinaria en los pases. | Bota con un guante de seda, un pase con línea trazada hasta una diana. |
| dueno_banda | Dueño de la banda 🚩 | Domina su carril tanto en ataque como en defensa. | Banderín de córner clavado en una banda, con un carril marcado. |
| bombero | Bombero del equipo 🚒 | Corrige los errores de sus compañeros. | Casco de bombero con una manguera sobre un balón en llamas. |

## Negativas (22)

| key | Chapa (emoji actual) | Qué significa | Icono |
|---|---|---|---|
| escopeta | Escopeta de feria 🔫 | Dispara a lo loco y no acierta ni una. | Escopeta de feria con dianas falladas y un peluche. |
| coladero | Coladero 🕳️ | Todo se cuela por su zona. | Colador de cocina con balones cayendo. |
| desaparecido | Desaparecido 👻 | No se le ve en todo el partido. | Fantasma transparente con la camiseta puesta. |
| fundido | Fundido al minuto 2 🥵 | Se queda sin gasolina enseguida. | Batería vacía con cara de agotado. |
| mantequilla | Manos de mantequilla 🧈 | Se le escapa todo de las manos. | Guantes goteando mantequilla con un balón resbalando. |
| inofensivo | Mediocentro inofensivo 🥱 | Está en el centro y no hace nada. | Balón con bostezo y un osito sentado. |
| dos_zurdos | Dos pies izquierdos 🦶 | No controla con ninguna pierna. | Dos botas izquierdas atadas entre sí. |
| turra | Turra mítica 🗣️ | No para de protestar y dar la lata. | Altavoz con ondas de queja. |
| mecha_corta | Mecha corta 🧨 | Se enfada a la mínima. | Bomba con mecha casi consumida. |
| vaya_dia_chapa | ¡VAYA DÍA! 🗑️ | Todo le sale mal en un mismo partido. | Papelera llena de basura con un balón pinchado. |
| fuego_amigo | Fuego amigo 🔥 | Hace daño a su propio equipo, por ejemplo con un gol en propia. | Balón con una flecha que vuelve hacia su propia portería. |
| tortuga | Tortuga 🐢 | Lento, parece que corre con el freno puesto. | Tortuga con zapatillas deportivas. |
| cono_botas | Cono con botas 🚧 | Le regatea hasta el árbitro. | Cono de tráfico con botas de fútbol. |
| asistencia_rival | Asistencia al rival 🎁 | Sus pérdidas generan ocasiones para el contrario. | Balón envuelto en regalo con un lazo, entregado a un rival. |
| gps_averiado | GPS averiado 📡 | No sabe dónde colocarse en el campo. | Mapa del campo con una aguja de GPS dando vueltas y una señal rota. |
| chupon | Chupón profesional 🧲 | No suelta el balón ni por accidente. | Balón pegado a una bota con un imán. |
| alergico_defender | Alérgico a defender 🤧 | Ataca, pero nunca baja a defender. | Escudo con un estornudo y pañuelo. |
| control_hormigon | Control de hormigón 🪨 | Cada control se convierte en un pase al rival. | Bola de hormigón con un balón rebotando enorme. |
| francotirador_palomas | Francotirador de palomas 🕊️ | Todos sus disparos acaban fuera del campo. | Mira telescópica con una paloma volando y un balón fuera del estadio. |
| fichaje_fraudulento | Fichaje fraudulento 💸 | Mucha expectativa y poco rendimiento. | Billetes volando con una camiseta vacía y un sello de fraude. |
| modo_espectador | En modo espectador 🍿 | Se queda mirando mientras los demás juegan. | Silla de campo con palomitas y un balón al lado. |
| enemigo_contragolpe | Enemigo del contragolpe 🛑 | Ralentiza todas las jugadas de ataque. | Señal de stop frente a un balón detenido. |
