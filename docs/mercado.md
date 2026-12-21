# Estados del valor de mercado de RajitAPP (31 estados, 10 iconos)

Cada jugador tiene un valor de mercado en euros y su estado (etiqueta) sale del tramo en el que cae el valor. Los 31 estados comparten **10 iconos** en `public/market/<key>.svg` (96×96, trazo `#1A1A1A`), que se pintan a 36 px en círculo (`StatusIcon` en `lib/market.tsx`) con un anillo de color según el nivel. La escala de este documento es la de la migración `0082_market_status_escala.sql` (a fecha de este documento, sin aplicar ni commitear); `lib/market.tsx` (`STATUS`, `TIERS`, `EQUIV`) tiene la misma escala. Producción puede seguir con la escala antigua (0040/0079).

## Brief para Codex: iconos nuevos del mercado

**Objetivo:** rehacer los 10 iconos del mercado con la misma calidad 3D que los trofeos (`public/trophies/*.webp`), **manteniendo el concepto y el humor de cada icono actual** (ver columna "Icono actual"). Los actuales son personajes cartoon planos; los nuevos deben ser personajes/escenas 3D más trabajados y expresivos, con la identidad de cada tramo reconocible de un vistazo.

**Entrega:**
- Un PNG por icono, 512×512, fondo transparente, nombrado `<key>.png` (la `key` es la primera columna de la tabla).
- Yo los convierto a WebP y los coloco en `public/market/<key>.webp`, y adapto `StatusIcon` en `lib/market.tsx`. Codex no toca código.

**Estilo:**
- Mismo acabado 3D que la colección de trofeos (relieve, luz suave, materiales), pero **sin peana ni laurel**: aquí manda el personaje o el objeto.
- El anillo de color del nivel lo pone la app por CSS; el icono no debe llevar aro de color propio. Fondo transparente, sin círculo de fondo.
- Legible a 36 px (se ven muy pequeños en la tarjeta de valor de mercado y en la clasificación). Un sujeto central claro, pocos detalles.
- Sin texto ni letras, salvo números sueltos si son parte del dibujo (el 1 del dorsal). Sin marcas ni retratos de personas reales.
- Humor de vestuario de fútbol 7 amateur: los de la parte baja de la escala son graciosos, no humillantes ni ofensivos.
- Conjunto coherente: la progresión de arriba (divino) a abajo (desastre) debe sentirse como una escalera, mismos tamaños de personaje y misma luz.

## Los 10 iconos (de mayor a menor valor)

| key | Icono actual | Descripción para el icono nuevo | Estados que lo usan (valor mínimo en €) | Anillo |
|---|---|---|---|---|
| patrimonio_humanidad | Estatua gris de jugador con halo dorado, laurel verde y una cámara de turista | Estatua de mármol de un futbolista con halo, laurel verde y un turista fotografiándola: monumento sagrado de "patrimonio de la humanidad". Es el icono más grandioso. | Jeque de los Zarrapas (1000), El fútbol le debe una Champions (750), El elegido (600), Dios del fútbol municipal (500), Patrimonio de la humanidad (450), Patrimonio de Las Rozas (400) | fucsia / violeta / celeste |
| candidato_balon_oro | Balón de oro sonriente con gafas sobre una peana con pajarita, con destellos | Balón de oro con cara simpática y gafas de listo, sobre un pedestal con pajarita de gala y destellos: el candidato al Balón de Oro. | Leyenda de los Zarrapas (350), Balón de Oro municipal (300), Candidato al Balón de Oro (275) | celeste / ámbar |
| galactico_municipal | Astronauta con casco, capa y planeta con anillo, con la camiseta puesta | Astronauta futbolista "galáctico": casco con la cara visible, capa, camiseta con escudo y un planeta con anillo a su lado. | Ídolo de masas (250), Galáctico de Las Rozas (225) | ámbar |
| jugador_franquicia | Hombre con corona, barba, medalla al cuello y destellos | El rey del equipo: jugador con corona, barba, medalla dorada y destellos alrededor, cara de saberse el jefe. | Estrella municipal (200), Jugador franquicia (180), Jugón de barrio (165) | ámbar / esmeralda |
| titular_indiscutible | Jugador con dorsal 1 y, al lado, un suplente llorando en el banquillo | Jugador seguro de sí con camiseta con el dorsal 1 y, detrás, un suplente llorando en el banquillo. | Revelación de la temporada (150), Titular indiscutible (140), Titular por méritos propios (130) | esmeralda / gris |
| futbolista_barrio | Chaval con gorra roja y camiseta amarilla junto a un balón y una portería | Chaval de barrio con gorra, camiseta amarilla, un balón y una portería de patio: el futbolista normal, sin pretensiones. | Jugador aprovechable (120), Cumplidor municipal (110), Futbolista de barrio (100) | gris |
| transferible | Jugador con etiqueta de "se vende", flecha roja de salida y maleta | Jugador resignado con una etiqueta de "se vende" colgada, una flecha roja hacia la salida y una maleta en el suelo. | Futbolista de dudosa calidad (90), Promesa estrellada (80), Calientabanquillos (70), Amigo del entrenador (60), Transferible (50) | naranja oscuro |
| paquete_certificado | Paquete de cartón con cinta amarilla y cara de enfadado, con una estrella pegada | Paquete de cartón sellado con cinta y cara de mala leche, con una pegatina de estrella de "certificado": el que nadie quiere recibir. | Fichaje de Temu (40), Paquete certificado (30) | rojo |
| cono_federativo | Cono de tráfico con ojos y una ficha federativa | Cono naranja de obra con ojos y una ficha federativa en la mano: el jugador que hace de cono. | Cono con ficha federativa (20) | rojo |
| exfutbolista | Hombre triste con bufanda sentado sobre un balón amarillo deshinchado, con una bota roja caída | Exfutbolista abatido con bufanda, sentado sobre un balón desinflado y con una bota caída: el final de la carrera. | Estorbo municipal (10), Exfutbolista (0), Deuda para el club (menos de 0) | rojo |

Niveles (anillos), de arriba abajo: Estatus exclusivo (fucsia), Divinidad futbolística (violeta), Leyenda (celeste), Estrella municipal (ámbar), Jugador destacado (esmeralda), Futbolista consolidado (gris), En decadencia (naranja oscuro) y Desastre deportivo (rojo).

## Escala completa (31 estados)

| Mínimo (€) | Estado | Icono |
|---|---|---|
| 1000 | Jeque de los Zarrapas | patrimonio_humanidad |
| 750 | El fútbol le debe una Champions | patrimonio_humanidad |
| 600 | El elegido | patrimonio_humanidad |
| 500 | Dios del fútbol municipal | patrimonio_humanidad |
| 450 | Patrimonio de la humanidad | patrimonio_humanidad |
| 400 | Patrimonio de Las Rozas | patrimonio_humanidad |
| 350 | Leyenda de los Zarrapas | candidato_balon_oro |
| 300 | Balón de Oro municipal | candidato_balon_oro |
| 275 | Candidato al Balón de Oro | candidato_balon_oro |
| 250 | Ídolo de masas | galactico_municipal |
| 225 | Galáctico de Las Rozas | galactico_municipal |
| 200 | Estrella municipal | jugador_franquicia |
| 180 | Jugador franquicia | jugador_franquicia |
| 165 | Jugón de barrio | jugador_franquicia |
| 150 | Revelación de la temporada | titular_indiscutible |
| 140 | Titular indiscutible | titular_indiscutible |
| 130 | Titular por méritos propios | titular_indiscutible |
| 120 | Jugador aprovechable | futbolista_barrio |
| 110 | Cumplidor municipal | futbolista_barrio |
| 100 | Futbolista de barrio | futbolista_barrio |
| 90 | Futbolista de dudosa calidad | transferible |
| 80 | Promesa estrellada | transferible |
| 70 | Calientabanquillos | transferible |
| 60 | Amigo del entrenador | transferible |
| 50 | Transferible | transferible |
| 40 | Fichaje de Temu | paquete_certificado |
| 30 | Paquete certificado | paquete_certificado |
| 20 | Cono con ficha federativa | cono_federativo |
| 10 | Estorbo municipal | exfutbolista |
| 0 | Exfutbolista | exfutbolista |
| menos de 0 | Deuda para el club | exfutbolista |

## Decisión pendiente

Con 10 iconos, estados con nombres muy distintos se ven igual (por ejemplo "Dios del fútbol municipal" y "Patrimonio de Las Rozas"). Si se quisiera un icono por estado serían 31 PNG, y habría que cambiar `StatusIcon` para elegir por estado en vez de por tramo. De momento este brief es para los 10.
