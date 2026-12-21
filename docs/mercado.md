# Estatus del valor de mercado de RajitAPP (31 estatus, 31 tarjetas)

Cada jugador empieza con 100 € de valor de mercado: es el nivel de un futbolista normal de la liga municipal. El estatus sale del tramo en el que cae el valor (mínimo inclusivo). La escala es la de la migración `0082_market_status_escala.sql` (aplicada en producción) y está duplicada en `lib/market.tsx` (`STATUS`, `TIERS`). Cada estatus tiene su tarjeta en `public/market/<key>.webp`, que se pinta con `StatusCard` (`lib/market-card.tsx`): recortada y pequeña en listas, y entera y ampliada al pulsar, con el nombre del estatus y el nivel escritos por la app en el panel inferior.

Estado de las imágenes: hoy hay **10 tarjetas** (marcadas con ★ abajo) que se comparten entre estatus. Mientras falte la imagen propia de un estatus, `StatusCard` usa la tarjeta antigua de su tramo (columna "Respaldo" de la tabla del final). Cuando existan las 31, el respaldo deja de usarse.

## Brief para Codex: 31 tarjetas

**Objetivo:** una tarjeta 3D por estatus, todas con el mismo sistema de marcos para que se lea la progresión de nivel de un vistazo, y con el humor de vestuario de fútbol 7 amateur.

**Entrega:**
- Un PNG por tarjeta, **512×768**, esquinas exteriores transparentes, nombrado `<key>.png` (la `key` es la primera columna de las tablas).
- Yo los convierto a WebP y los coloco en `public/market/<key>.webp`. Codex no toca código.

**Estructura de cada tarjeta:**
- **Marco metálico** de esquinas biseladas, mismo grosor y relieve en las 31. Solo cambian el material y el color según el nivel (tabla siguiente).
- **Zona de ilustración:** el 68 % superior, con la escena y un fondo de ambiente.
- **Panel inferior:** el 25 % de abajo queda **vacío**: liso, del color del nivel y sin texto ni dibujo. La app escribe ahí el nombre del estatus (hasta dos líneas) y el nombre del nivel.
- Sin texto ni letras en ningún sitio de la tarjeta, salvo números sueltos que formen parte del dibujo (un dorsal). Sin marcas ni retratos de personas reales.

**Estilo:**
- 3D cartoon realista tipo animación de cine, luz cinematográfica, materiales con relieve.
- Mismo plano y tamaño de protagonista en todas. Cuanto más alto el nivel, más luz, más público y materiales más nobles; cuanto más bajo, más desgaste, suciedad y penumbra.
- Los estatus bajos son graciosos, no humillantes ni ofensivos.
- Legible a 24 px recortada (se ve la parte superior de la tarjeta): un sujeto central claro y pocos detalles pequeños en el tercio superior.

## Los 8 niveles y su marco

| Nivel | Rango | Marco y panel | Ambiente |
|---|---|---|---|
| Desastre deportivo | menos de 50 € | rojo sangre con óxido; panel granate | lluvia, niebla, estadio vacío |
| En decadencia | 50–100 € | cobre naranja desgastado; panel ámbar oscuro | tarde gris, banquillo de obra |
| Futbolista consolidado | 100–150 € | plata cepillada; panel gris acero | día normal, campo municipal |
| Jugador destacado | 150–200 € | esmeralda con filete dorado; panel verde | tarde soleada, grada animada |
| Estrella municipal | 200–300 € | oro pulido; panel marrón oro | focos, grada llena |
| Leyenda | 300–500 € | azul real con hielo y plata; panel azul noche | noche de gala, estadio lleno |
| Divinidad futbolística | 500–1000 € | violeta iridiscente con cristales; panel púrpura | cielo místico, rayos de luz |
| Estatus exclusivo | 1000 € o más | holográfico negro y oro con diamantes; panel negro | lujo extremo, destellos |

## Las 31 tarjetas

Las marcadas con ★ ya tienen ilustración en el zip actual (`Tarjetas_Mercado_3D.zip`). Su concepto se conserva, pero el marco hay que regenerarlo si su nivel de color ha cambiado.

### Desastre deportivo (menos de 50 €)

| key | Estatus (rango) | Escena |
|---|---|---|
| deuda_club | Deuda para el club (menos de 0 €) | Una factura enorme desenrollada por el suelo del vestuario, con un jugador pequeño de camiseta rota sentado encima. Cubo de balones pinchados y una bombilla fundida; luz rojiza desde el techo. |
| exfutbolista ★ | Exfutbolista (0–10 €) | Vestuario vacío y abandonado con telarañas: botas colgadas de un clavo y un balón pinchado. Polvo en el rayo de luz de la ventana. |
| estorbo_municipal | Estorbo municipal (10–20 €) | Un jugador plantado en medio del campo con los brazos caídos mientras compañeros y rivales lo esquivan como a un obstáculo. Señal amarilla de "obras" a sus pies. |
| cono_federativo ★ | Cono con ficha federativa (20–30 €) | Un cono naranja de obra con ojos, brazos y botas que sostiene su ficha federativa con orgullo y pisa un balón. Sonrisa torcida. |
| paquete_certificado ★ | Paquete certificado (30–40 €) | Un paquete de cartón sellado con lazo rojo, lacre y balón dibujado, con cara triste y botas, sentado en el césped. |
| fichaje_temu | Fichaje de Temu (40–50 €) | Una caja de envío barata abierta con una camiseta de imitación mal cosida y un escudo torcido. El jugador sale de la caja con cara de "no era lo que pedí", con unas botas que no son pareja. |

### En decadencia (50–100 €)

| key | Estatus (rango) | Escena |
|---|---|---|
| transferible ★ | Transferible (50–60 €) | Un jugador sentado en un banco con una maleta y una etiqueta de "se vende" colgada del cuello, con cara resignada. |
| amigo_entrenador | Amigo del entrenador (60–70 €) | El jugador y un entrenador de chándal, con el brazo por encima del hombro, en la banda. El jugador lleva el dorsal puesto y cara de pillo mientras el resto del banquillo mira. |
| calientabanquillos | Calientabanquillos (70–80 €) | Un jugador sentado en el banquillo con una manta y una taza de café humeante, con el peto sin estrenar y la huella de su trasero en el asiento. |
| promesa_estrellada | Promesa estrellada (80–90 €) | Una estrella de cartón con la cara de un chaval, estampada contra el suelo con grietas; camiseta de cantera, un balón rodando y un cartel viejo de "futuro crack". |
| dudosa_calidad | Futbolista de dudosa calidad (90–100 €) | Un jugador mirando su propia bota con desconfianza, con una lupa y un "?" flotando, mientras el balón se le escapa hacia un lado. |

### Futbolista consolidado (100–150 €)

| key | Estatus (rango) | Escena |
|---|---|---|
| futbolista_barrio ★ | Futbolista de barrio (100–110 €) | Un chaval de gorra y camiseta amarilla con un balón gastado, junto a una portería de patio en un campo de tierra. |
| cumplidor_municipal | Cumplidor municipal (110–120 €) | Un jugador discreto, de pie y erguido con la mano en el pecho, con una libreta de "asistencia perfecta". Campo cuidado y una grada pequeña de padres. |
| jugador_aprovechable | Jugador aprovechable (120–130 €) | Un jugador sonriente con una etiqueta de "aprovechable" colgada, de las de reciclaje, y una bolsa con el escudo del club. Pulgar hacia arriba. |
| titular_meritos | Titular por méritos propios (130–140 €) | Un jugador entrando al campo con el peto de titular mientras la grada aplaude y un compañero le entrega el brazalete en broma. Cara de orgullo ganado a pulso. |
| titular_indiscutible ★ | Titular indiscutible (140–150 €) | Un campo visto desde arriba con la alineación: su camiseta con el dorsal 1 brilla en el centro, con el banquillo vacío detrás. |

### Jugador destacado (150–200 €)

| key | Estatus (rango) | Escena |
|---|---|---|
| revelacion_temporada | Revelación de la temporada (150–165 €) | Un jugador joven saliendo de entre las cortinas de un escenario con un foco sobre él, sorprendido, bajo una pancarta de "descubrimiento del año". |
| jugon_barrio | Jugón de barrio (165–180 €) | Un jugador con el balón controlado en la suela, rodeado de vecinos que le aplauden desde los balcones, con ropa tendida y un grafiti del escudo del equipo en la pared. |
| jugador_franquicia ★ | Jugador franquicia (180–200 €) | Un jugador con corona, barba y medalla, con los brazos cruzados y expresión de seguridad. Destellos dorados. |

### Estrella municipal (200–300 €)

| key | Estatus (rango) | Escena |
|---|---|---|
| estrella_municipal | Estrella municipal (200–225 €) | Una estrella dorada gigante en lo alto de un escenario, con un jugador debajo señalándola mientras la grada ondea bufandas. Confeti. |
| galactico_municipal ★ | Galáctico de Las Rozas (225–250 €) | Un jugador visto de espaldas con el 10 y una bufanda verde y blanca ante un estadio lleno con banderas. |
| idolo_masas | Ídolo de masas (250–275 €) | Un jugador en el túnel de vestuarios rodeado de fans que le piden autógrafos y camisetas, con una pancarta gigante con su cara colgando de la grada. |
| candidato_balon_oro ★ | Candidato al Balón de Oro (275–300 €) | Un balón de oro enorme sobre una escalinata con alfombra roja, con focos y estrellas. |

### Leyenda (300–500 €)

| key | Estatus (rango) | Escena |
|---|---|---|
| balon_oro_municipal | Balón de Oro municipal (300–350 €) | El jugador levantando un balón de oro en una gala, con esmoquin sobre la camiseta y flashes de cámaras. Un cartel de "Las Rozas". |
| leyenda_zarrapas | Leyenda de los Zarrapas (350–400 €) | Una estatua de bronce del jugador en la plaza del pueblo, con vecinos haciéndose fotos y una bufanda del equipo al cuello de la estatua. Atardecer dorado. |
| patrimonio_rozas | Patrimonio de Las Rozas (400–450 €) | Una placa de bronce de monumento histórico junto a las botas del jugador expuestas en una vitrina bajo un arco de piedra. Un guía turístico señala. |
| patrimonio_humanidad ★ | Patrimonio de la humanidad (450–500 €) | Un templo clásico con un balón dorado en un pedestal, rodeado de estatuas con trompetas, con alfombra roja y laurel. |

### Divinidad futbolística (500–1000 €)

| key | Estatus (rango) | Escena |
|---|---|---|
| dios_futbol_municipal | Dios del fútbol municipal (500–600 €) | El jugador flotando sobre las nubes con halo y camiseta de luz, con un balón girando entre las manos y fieles del barrio arrodillados abajo. |
| el_elegido | El elegido (600–750 €) | Un rayo de luz que baja del cielo sobre una bota clavada en el césped como la espada en la piedra, con la mano del jugador a punto de cogerla. Nubes violetas. |
| debe_champions | El fútbol le debe una Champions (750–1000 €) | Una copa de grandes orejas, genérica y sin escudos, tapada con una sábana rota, con una placa dorada vacía y el jugador mirándola con la mano en el pecho. Cielo de tormenta violeta. |

### Estatus exclusivo (1000 € o más)

| key | Estatus (rango) | Escena |
|---|---|---|
| jeque_zarrapas | Jeque de los Zarrapas (1000 € o más) | El jugador con túnica y turbante dorados, sentado en un trono de oro y diamantes en la proa de un yate de lujo. Detrás, un estadio privado con su nombre en luces. Montañas de monedas. |

## Correspondencia con las tarjetas actuales (respaldo)

Mientras falte la tarjeta propia de un estatus, el código usa la de las 10 antiguas de su tramo (`lib/market.tsx`, cuarta columna de `STATUS`):

| Tarjeta antigua | La usan como respaldo |
|---|---|
| patrimonio_humanidad | Jeque de los Zarrapas, El fútbol le debe una Champions, El elegido, Dios del fútbol municipal, Patrimonio de la humanidad, Patrimonio de Las Rozas |
| candidato_balon_oro | Leyenda de los Zarrapas, Balón de Oro municipal, Candidato al Balón de Oro |
| galactico_municipal | Ídolo de masas, Galáctico de Las Rozas |
| jugador_franquicia | Estrella municipal, Jugador franquicia, Jugón de barrio |
| titular_indiscutible | Revelación de la temporada, Titular indiscutible, Titular por méritos propios |
| futbolista_barrio | Jugador aprovechable, Cumplidor municipal, Futbolista de barrio |
| transferible | Futbolista de dudosa calidad, Promesa estrellada, Calientabanquillos, Amigo del entrenador, Transferible |
| paquete_certificado | Fichaje de Temu, Paquete certificado |
| cono_federativo | Cono con ficha federativa |
| exfutbolista | Estorbo municipal, Exfutbolista, Deuda para el club |

## Cuando lleguen las imágenes

Basta con copiar los WebP a `public/market/<key>.webp`: `StatusCard` los usa solos, sin tocar código, y deja de usar el respaldo para ese estatus. La frase "Vales lo mismo que…" y las demás partes de la pantalla no cambian.
