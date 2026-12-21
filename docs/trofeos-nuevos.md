# Trofeos nuevos de RajitAPP (89 iconos)

Propuesta de 88 trofeos nuevos más 1 icono rehecho, sobre los 70 que ya existen (ver `docs/trofeos.md`). Este documento sirve para dos cosas: pasárselo a Codex para que genere los iconos (sección "Brief") y que Claude implemente la lógica (sección "Notas de implementación").

Convenciones de las reglas:
- **Temporada** = toda la competición (2026/27), no el año natural (0076/0078). "Histórico" = toda la vida del jugador.
- **Consecutivos** = en partidos que el jugador ha jugado (o asistido, según el caso), en orden de jornada.
- Todas las reglas usan solo datos que la app ya guarda y que son visibles (resultados con votación cerrada y k >= 3, informes, asistencia, convocatoria, valor de mercado). Ninguna liga una nota con quien la puso.

## Brief para Codex: iconos

**Objetivo:** un icono 3D por trofeo, con la misma familia visual que la colección actual (`public/trophies/*.webp`, 70 iconos 3D): objeto tipo trofeo/figura con volumen, brillos suaves, colores vivos y limpios.

**Formato técnico:**
- PNG cuadrado de 1024×1024, fondo transparente, objeto centrado con margen alrededor (no recortar bordes).
- Nombre de archivo `<key>.png`, con la `key` de la primera columna. Entregar todos en un único zip.
- Debe leerse a 36 px: silueta clara y un solo motivo principal; el detalle fino es un extra.
- Sin texto escrito dentro del icono (el nombre lo pone la app), sin marcas comerciales, sin caras de personas reales: las referencias (Cristiano, Özil, Cholo, Ancelotti, Neville, Florentino, Casillas, Neuer, Forrest Gump, Houdini, Pinocho, Jekyll y Hyde, Bond...) se evocan con objetos y símbolos.
- Tono: humor de vestuario de fútbol 7 amateur. Los negativos deben ser graciosos, no humillantes ni ofensivos.
- Coherencia: familias de trofeos relacionados (p. ej. los de 30 chapas, o la escalera de valor de mercado) deben parecer una serie.

## Rendimiento deportivo (12)

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| hat_trick | Hat-trick o trato | Marcar 3 goles en un partido. | Sombrero de copa con tres balones saliendo, un apretón de manos dorado detrás. |
| la_manita | La manita | Marcar 5 goles en un partido. | Una mano abierta de oro con un balón en cada dedo. |
| el_cartero | El cartero | Dar 3 asistencias en un partido. | Bolsa de cartero con tres sobres con forma de balón asomando. |
| cristiano_ronaldo | Cristiano Ronaldo | Marcar en 5 partidos consecutivos. | Bota dorada con alas y cinco muescas en la suela, pose de "siuuu" (puño al aire). |
| mesut_ozil | Mesut Özil | Dar asistencia en 5 partidos consecutivos. | Bota con pase de guante de seda, cinco hilos de seda en curva hacia cinco balones. |
| hombre_orquesta | El hombre orquesta | Marcar y asistir en 3 partidos consecutivos. | Músico de una pieza: bombo con balón, platillos de botas y gaita, todo en un solo trofeo. |
| paquete_con_suerte | Paquete con suerte | Marcar un gol y ser ÑVP en el mismo partido. | Un paquete de regalo con trébol de cuatro hojas que se tropieza con el balón entrando en la red. |
| doble_personalidad | Doble personalidad | Marcar un gol y otro en propia en el mismo partido. | Máscara de teatro con dos caras (sonriente y llorosa), un balón en cada portería. |
| el_mesias | El mesías | Marcar 3 goles y ser MVP en el mismo partido. | Balón con aureola brillante, rayos de luz y una capa de túnica dorada. |
| se_busca_delantero | Se busca delantero | Jugar 10 partidos sin marcar. | Cartel de "se busca" con un par de botas vacías y un balón con lupa. |
| el_balon_es_mio | El balón es mío | Marcar 10 goles sin dar ninguna asistencia en la temporada. | Balón abrazado con un candado y una cadena, nadie más puede tocarlo. |
| ong_futbolistica | ONG futbolística | Dar 10 asistencias sin marcar ningún gol en la temporada. | Caja de donativos con una botas y un lazo solidario, monedas con forma de balón cayendo. |

## Votaciones (7 + 2 pendientes de decisión)

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| el_pueblo_ha_hablado | El pueblo ha hablado | Recibir un 10 de todos los votantes en un partido. | Urna de votación dorada con un gran 10 en la papeleta y confeti. |
| persona_non_grata | Persona non grata | Recibir una nota inferior a 5 de todos los votantes en un partido. | Sello de "no deseado" (círculo cruzado) sobre una maleta junto a una puerta de salida. |
| montana_rusa | La montaña rusa | Ser MVP y ÑVP en dos partidos consecutivos, en cualquier orden. | Vagoneta de montaña rusa con un balón, un tramo sube con corona y otro baja con cono. |
| flor_de_un_dia | Flor de un día | Ser MVP después de 3 partidos consecutivos con media inferior a 5. | Una flor que brota brillante entre tres flores marchitas, con un reloj de arena. |
| guatemala_guatepeor | De Guatemala a Guatepeor | Empeorar la nota media durante 4 partidos consecutivos. | Escalera de cuatro peldaños que baja, cada uno con una nota más pequeña, y un cartel de "Guatemala". |
| el_resucitado | El resucitado | Pasar de una nota media inferior a 3 a una superior a 8 en partidos consecutivos. | Una lápida abierta de la que sale un balón brillante con una cruz de luz. |
| el_incomprendido | El incomprendido | Recibir un 10 y una nota negativa en el mismo partido. | Una máscara de artista con un 10 de un lado y un número negativo del otro, mirándose sin entenderse. |
| madre_teresa | Madre Teresa de Calcuta | Poner 20 notas de 9 o 10. | Un corazón dorado con un velo azul y blanco, cubierto de pequeñas estrellas de 10. (**Pendiente de decisión**, ver notas.) |
| hacienda | Hacienda | Votar a todos los jugadores en 10 jornadas. | Lupa gigante sobre una hoja de cálculo con una lista completa de nombres tachados. (**Pendiente de decisión**, ver notas.) |

## Valor de mercado (12)

La escala de los trofeos viene del valor base de 100 €. Los umbrales son orientativos, hay que ajustarlos a cuánto sube/baja el valor por jornada.

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| nuevo_messi | El nuevo Messi | Alcanzar un valor de mercado de 150 €. | Cabra dorada (GOAT) con balón en la pezuña y una cinta de campeón. |
| clausula_antijeques | Cláusula antijeques | Alcanzar los 200 €. | Cámara acorazada con un candado enorme y lingotes de 200 € asomando. |
| fichaje_del_siglo | El fichaje del siglo | Alcanzar los 250 €. | Cheque gigante con ceros dorados y una bola de cristal con un balón dentro. |
| black_friday | Black Friday | Bajar de los 50 €. | Etiqueta de precio negra con el 50% tachado y un carro de la compra con el jugador dentro. |
| todo_a_cien | Todo a cien | Volver a los 100 € después de haber bajado de 50 €. | Moneda de 100 con una venda y una escalera que sube desde un pozo. |
| producto_descatalogado | Producto descatalogado | Bajar de los 25 €. | Caja de producto polvorienta con una etiqueta de "agotado" y telarañas. |
| wallapop | Wallapop | Bajar de los 10 €. | Bolsa de plástico con un balón gastado y una etiqueta "se vende, 10 € negociable". |
| activo_toxico | Activo tóxico | Alcanzar un valor de mercado de 0 € o inferior. | Barril radiactivo verde con el símbolo de balón tachado y una calavera discreta. |
| el_bitcoin | El Bitcoin | Subir 25 € de valor en 5 partidos consecutivos. | Moneda de oro con símbolo de balón en vez de B, saliendo disparada como un cohete con gráfica verde. |
| lehman_brothers | Lehman Brothers | Perder 25 € de valor en 5 partidos consecutivos. | Caja de cartón con cosas del escritorio (planta, taza) y una gráfica roja en picado. |
| florentino_perez | Florentino Pérez | Terminar la temporada siendo el jugador más valioso. | Un palco de honor con una corona, un cheque en blanco y una fila de camisetas colgadas. |
| la_gran_estafa | La gran estafa | Terminar la temporada siendo el jugador menos valioso. | Un cartel de "ofertón" con un tarro de monedas vacío y una mano mágica que desaparece el dinero. |

## Chapas (15 + 1 icono rehecho)

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| arbol_de_navidad | Árbol de Navidad | Recibir 5 chapas diferentes en un partido. | Abeto navideño decorado con cinco chapas de colores distintos como adornos. |
| album_panini | El álbum de Panini | Recibir todas las chapas disponibles a lo largo de la temporada. | Álbum de cromos abierto, todos los huecos llenos de chapas brillantes, y un cromo dorado en la tapa. |
| jekyll_hyde | Doctor Jekyll y Mr. Hyde | Recibir 3 chapas positivas y 3 negativas en un mismo partido. | Probeta partida en dos: lado azul tranquilo, lado rojo furioso, cada uno con tres chapas. |
| expediente_x | Expediente X | Recibir 5 chapas de Desaparecido en un partido. | Carpeta de archivo con sello "CONFIDENCIAL", un platillo volante y una silueta que se desvanece. |
| forrest_gump | Forrest Gump | Acumular 30 chapas de Pulmón infinito. | Banco de parque con una caja de bombones, unas zapatillas gastadas y una barba sin fin. |
| el_encantador_de_serpientes | El encantador de serpientes | Acumular 30 chapas de Turra mítica. | Cesto con una cobra que sale al son de una flauta que es un megáfono. |
| el_espantapajaros | El espantapájaros | Acumular 30 chapas de Mediocentro inofensivo. | Espantapájaros con un balón, pajarillos posados sin miedo en su sombrero. |
| pinocho | Pinocho | Acumular 30 chapas de Dos pies izquierdos. | Dos botas izquierdas de madera con la nariz larga de Pinocho entre ellas. |
| muralla_china | La muralla china | Acumular 30 chapas de Muro infranqueable. | Tramo de la muralla con torre almenada y un balón rebotando contra ella. |
| payaso_de_la_clase | El payaso de la clase | Acumular 30 chapas de Animador. | Nariz roja de payaso con un megáfono, confeti y una bandera de peña. |
| el_calvario | El calvario | Recibir todas las chapas negativas diferentes durante la temporada. | Cruz con corona de espinas hecha de chapas rojas, camino empinado. |
| el_nino_perfecto | El niño perfecto | Recibir todas las chapas positivas diferentes durante la temporada. | Un nimbo de santo con chapas doradas flotando alrededor y un cuaderno impecable con sobresaliente. |
| sospechoso_habitual | El sospechoso habitual | Recibir la misma chapa negativa en 5 partidos consecutivos. | Fila de reconocimiento policial de cinco siluetas, la misma chapa en todas, y un foco. |
| coleccionista_desgracias | Coleccionista de desgracias | Acumular 100 chapas negativas. | Vitrina museística con un montón de chapas rojas y un cartel "colección desgraciada". |
| nino_mimado | El niño mimado | Acumular 100 chapas positivas. | Cuna dorada con un chupete de oro y una lluvia de chapas azules. |
| punteria_feria | Stormtrooper (rehecho, antes "Puntería de feria") | Recibir 30 chapas "Escopeta de feria" (histórico). | Casco blanco de soldado imperial con un disparo láser que falla un balón, sin referencias exactas a marca. Mantiene la key actual. |

## Entrenador (DT) (10)

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| el_cholo | El Cholo | Ganar 3 partidos como DT por un solo gol de diferencia. | Un gran puño cerrado con un guante negro, tres balones y una pizarra con "1-0". |
| ancelotti | Ancelotti | Ganar 5 partidos como DT sin perder ninguno. | Una ceja levantada de bronce con un cuaderno táctico y un sello de "invicto". |
| gary_neville | Gary Neville | Perder 5 partidos consecutivos como DT. | Silla de banquillo con una nube de lluvia encima y un maletín vacío. |
| el_enchufado | El enchufado | Ser titular en 5 partidos con el mismo DT. | Cable de enchufe conectado a una camiseta con el número 1 en el pecho. |
| veto_presidencial | Veto presidencial | Ser suplente en 3 partidos con el mismo DT. | Sello presidencial de "vetado" estampado en un banquillo, con una banda de suplente. |
| amiguismo_institucional | Amiguismo institucional | Repetir exactamente el mismo siete titular en 3 partidos como DT. | Siete fichas de damas dispuestas en forma de campo con un pegamento y el mismo apretón de manos. |
| el_experimento | El experimento | Perder por 5 goles o más siendo DT. | Matraz de laboratorio con humo negro y una pizarra táctica rota. |
| mano_de_dios | La mano de Dios | Ganar por 5 goles o más siendo DT. | Mano gigante bajando de una nube con un balón, rayos de luz celestial. |
| vestuario_contigo | El vestuario está contigo | Ganar un partido como DT y que todos los jugadores tengan una media superior a 7. | Vestuario con perchas y camisetas colgadas, todas con corazones, y un cartel "gracias, míster". |
| haz_las_maletas | Haz las maletas | Perder un partido como DT y que todos los jugadores tengan una media inferior a 5. | Una maleta con una pizarra táctica rota dentro y una puerta de salida con flecha. |

## Asistencia y compromiso (8)

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| funcionario_futbol | Funcionario del fútbol | Asistir a 10 partidos consecutivos. | Escritorio con sello oficial, un reloj de fichar y un balón en la bandeja de entrada. |
| socio_fundador | Socio fundador | Asistir a 20 partidos consecutivos. | Carné de socio de oro con número 001, una placa en la pared y una banda de honor. |
| matrimonio_perfecto | El matrimonio perfecto | Asistir a todos los partidos de la temporada. | Dos alianzas de oro entrelazadas con un balón en medio, y un lazo. |
| jugador_de_temporada | Jugador de temporada | Faltar a 3 partidos consecutivos. | Un calendario con tres tachones y una maleta de playa con chancletas. |
| hijo_prodigo | El hijo pródigo | Volver a jugar después de faltar a 5 partidos consecutivos. | Un hijo con la mochila vuelve a casa con los brazos abiertos y un ternero con balón. |
| turista_deportivo | Turista deportivo | Asistir a más partidos como espectador que como jugador, con un mínimo de 5 como espectador. | Cámara de fotos, gorra de guiri, mapa y una entrada de grada. |
| mejor_desde_grada | Mejor desde la grada | Ser ÑVP en el primer partido después de haber asistido como espectador a 3 jornadas consecutivas. | Tribuna con una banqueta, binoculares y un cono que cae en el campo. |
| eterno_suplente | El eterno suplente | Empezar 5 partidos consecutivos en el banquillo. | Banco de madera con una manta, un termo de café y una camiseta de calentamiento con su silueta. |

## Porteros y disciplina (10)

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| casillas | Casillas | Dejar la portería a cero en 3 partidos consecutivos. | Guantes de portero dorados con un candado y tres balones atrapados. |
| cajero_automatico | El cajero automático | Encajar 10 goles en un partido. | Un cajero automático cuya pantalla muestra una red de portería, escupiendo balones en vez de billetes. |
| el_7_1 | El 7-1 | Encajar 7 goles en un partido. | Un marcador clásico con 7-1 y una bandera medio izada, un portero abatido. |
| neuer_mercadillo | Neuer de mercadillo | Marcar un gol y encajar 5 o más en el mismo partido como portero. | Portero con guantes de saldo en una manta de mercadillo, balón en la red por los dos lados. |
| san_iker | San Iker | Ser MVP dejando la portería a cero. | Portero con aureola de santo, guantes dorados y una vela votiva. |
| pepe | Pepe | Recibir 5 tarjetas amarillas en una temporada. | Cinco cartulinas amarillas abiertas en abanico y una ceja fruncida. |
| coleccionista_cromos | Coleccionista de cromos | Recibir 10 tarjetas amarillas en una temporada. | Álbum de cromos con diez cartulinas amarillas pegadas, ninguna repetida. |
| el_abogado | El abogado | Recibir 3 amarillas por protestar. | Maletín de abogado con un mazo de juez, tres cartulinas amarillas y una boca parlante. |
| ciudadano_ejemplar | Ciudadano ejemplar | Jugar 15 partidos sin recibir ninguna tarjeta. | Medalla de bronce con una paloma de la paz y un silbato mudo. |
| servicio_comunitario | Servicio comunitario | Recibir una roja y ser ÑVP en el mismo partido. | Chaleco naranja de trabajos comunitarios con una tarjeta roja y una escoba. |

## Secretos y especiales (12)

Estos no deben tener pista en la app: conviene ocultarlos en la lista hasta conseguirlos (ver notas).

| key | Nombre | Cómo se gana | Icono |
|---|---|---|---|
| club_27 | El club de los 27 | Tener exactamente 27 € de valor de mercado. | Guitarra eléctrica con una pegatina del 27 y unas alas de ángel pequeñas. |
| seis_seis_seis | 666 | Obtener una nota media de 6,66. | Un tridente de diablillo con los números 666 en llama y un balón con cuernos. |
| numero_bestia | El número de la bestia | Recibir tres notas de −2 en el mismo partido. | Tres sellos de −2 en rojo oscuro sobre una cabeza de cabra. |
| james_bond | James Bond | Acumular 0 goles, 0 asistencias y 7 partidos jugados al inicio de temporada. | Pistola con silenciador y un balón agente 007 con esmoquin, en ceros. |
| neo | Neo (antes "El elegido") | Ser MVP con exactamente un 10 de media. | Gafas de sol, píldora roja y verde, una lluvia de números 10. (Renombrado para no chocar con el trofeo `el_elegido` existente.) |
| el_innombrable | El innombrable | Ser ÑVP con una media inferior a 0. | Libro cerrado con candado, rayo cicatriz y una niebla oscura. |
| el_multiverso | El multiverso | Ser MVP, ÑVP y Dandy en distintos partidos de una misma temporada. | Tres burbujas o portales con una corona, un cono y un sombrero, unidas por una espiral. |
| santisima_trinidad | La Santísima Trinidad | Marcar, asistir y recibir una tarjeta roja en el mismo partido. | Triángulo de luz con un balón, una bota y una roja en cada vértice. |
| circulo_de_la_vida | El círculo de la vida | Dar una asistencia a un jugador que también te asiste en ese mismo partido. | Dos flechas curvas en círculo con un balón en cada una, estilo símbolo de reciclaje. |
| amor_no_correspondido | Amor no correspondido | Dar tres asistencias al mismo jugador sin recibir ninguna suya durante la temporada. | Corazón con una flecha rota y una carta sin abrir en un buzón vacío. |
| encefalograma_plano | Encefalograma plano (antes "El funcionario") | Obtener exactamente la misma nota media en 3 partidos consecutivos. | Monitor de hospital con una línea completamente recta. (Renombrado para no confundirse con `funcionario_futbol`.) |
| el_antiheroe | El antihéroe | Conseguir 10 trofeos negativos diferentes. | Capa rasgada y un antifaz torcido con un trofeo oxidado y una pequeña calavera. |

## Descartados

Estos trofeos no se pueden hacer sin vincular a un votante con a quién votó, y AGENTS.md lo prohíbe expresamente ("está prohibido ampliar estas excepciones o añadir otras tablas con autor de voto"):

- **El justiciero** (nota más baja al que acaba siendo ÑVP): une votante, objetivo y resultado.
- **Enemigo público** (nota negativa al mismo jugador en 3 partidos): une votante y objetivo en varios partidos.
- **La prensa de Madrid** (10 al MVP y negativa al ÑVP en 3 jornadas): une votante con objetivos y resultado.
- **Síndrome de Estocolmo**, **La guerra fría** y **Pacto de no agresión**: dependen de quién puso qué nota a quién.

También se eliminan:
- **Houdini** (30 chapas de Mago del balón): ya existe como `oliver_y_benji`.
- **Platino Zarrapas**: lo cubre `cristobal_colon`.
- **Gitano**: no existe en el catálogo actual; el equivalente es `punteria_feria` (chapa Escopeta de feria), que se renombra Stormtrooper.

## Notas de implementación (para Claude)

**Decisiones del dueño antes de empezar**
1. **Madre Teresa y Hacienda** necesitan un contador por votante (cuántas notas de 9-10 dio / en cuántas jornadas votó a todos), como `private.rajador_counts` (0035). Es una excepción nueva a AGENTS.md: si no se aprueba, se quitan y quedan 86 trofeos nuevos.
2. **Visibilidad de los secretos:** hoy `my_trophies` muestra la regla de todos los trofeos. Para los 12 secretos hace falta ocultar nombre/descripción hasta que se consigan (columna `secret` en `trophies` y la UI de `perfil`).
3. **Cristóbal Colón** debe excluirse a sí mismo y a los honoríficos del requisito (comprobar `my_trophies` y `trophy_status`). Con 88 trofeos nuevos, `caza_tesoros` (25) sigue igual.
4. **Umbrales del mercado:** orientativos, a ajustar con datos reales. Con la nueva escala de estados (0082) puede alinearse con los tramos de `market_status`.
5. **El antihéroe** necesita una lista cerrada de "trofeos negativos" (columna `negative` en `trophies`).
6. **Neo** y **Encefalograma plano** son renombrados respecto a la lista original para evitar choques de nombre; confirmar.

**Datos y cálculo**
- Todas las reglas salen de `trophy_status` (interna) y se evalúan con las mismas fuentes que las existentes: `stat_rows()`, `match_reports`, `match_assists`, `attendance`, `match_signups`, `market_ledger`/`market_moves`, resultados con `results_visible` y k >= 3. Ninguna lee `ratings` directamente.
- "Recibir X de todos los votantes en un partido" y similares se calculan sobre las notas recibidas del partido (nunca sobre quién las puso), con `results_visible` y k >= 3, igual que la media.
- Las medias usan `target_scores` (filtro de notas extremas, 0084), salvo donde la regla habla de notas individuales recibidas (10, negativas, -2), que usan las notas crudas como `my_match_ratings`.
- Chapas: "5 chapas diferentes en un partido" y "5 de Desaparecido en un partido" se cuentan dentro de `trophy_status` agregando `ratings.badges` por objetivo y partido (como ya hacen las chapas acumuladas), sin autor; `player_feedback` solo da el total, no por partido.
- DT: ganar/perder, por un gol, por 5 o más, sin perder: salen de `matches` (marcador) y de qué jugador fue DT aprobado en `match_signups`. El "siete titular" sale de `attendance.starter`.
- Casos ambiguos que conviene fijar: "James Bond" (tras sus primeros 7 partidos de la temporada), "San Iker" (portero con `goals_conceded = 0` del partido), "El multiverso" (los tres premios pueden ser en cualquier partido).
- Trofeos de racha ("consecutivos") deben ser permanentes una vez ganados, salvo los que el catálogo marque como revocables.
- Cada trofeo nuevo: fila en `trophies` (key, nombre, descripción, sort), caso en `trophy_status`, icono en `public/trophies/<key>.webp` (256 px, `sharp`), animación opcional en `TROPHY_ANIM`, test pgTAP en `supabase/tests/`, y fila nueva en AGENTS.md. Migración nueva (la siguiente libre, hoy 0086).
