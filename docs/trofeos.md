# Trofeos de RajitAPP (156)

Fuente de las reglas: `trophy_status` (70 originales, última en `supabase/migrations/0076_*`) y `trophy_status_v2` (86 nuevos; catálogo y stub en 0086, reglas en 0087, ambas internas); `my_trophies` (0086) integra ambas, los meta (`caza_tesoros`, `cristobal_colon`, `el_antiheroe`), los honoríficos y la máscara de secretos. Catálogo en la tabla `trophies` (migraciones 0008, 0023, 0028, 0031, 0033, 0035, 0048, 0050, 0067, 0086).

"Año" = solo el año natural. "Histórico" = toda la vida del jugador. Los premios de temporada solo se conceden con la temporada cerrada.

Los 156 iconos son 3D WebP en `public/trophies/<key>.webp` (animaciones opcionales en `TROPHY_ANIM`, `lib/trophies.tsx`). Los secretos no conseguidos se ven como "Trofeo secreto" ❓ sin regla.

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
| mal_dia | Un mal día lo tiene cualquiera 🤕 | Marcar 1 gol en propia en el año. |
| enemigo_casa | El enemigo en casa 🏚️ | Marcar 3 goles en propia en el año. |
| capucha_al_bus | Capucha y al bus 🧥🚌 | Jugar un partido perdido por 6 o más goles de diferencia, en el año. |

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
| punteria_feria | Stormtrooper 🎪 | Recibir 30 chapas "Escopeta de feria" (histórico). |
| sturridge | Sturridge 👻 | Recibir 30 chapas "Desaparecido" (histórico). |
| dali | Dalí 🎨 | Recibir 30 chapas "Salvador" (histórico). |
| terminator | Terminator 🤖 | Recibir 30 chapas "Manos de hierro" (histórico). |
| oliver_y_benji | Oliver y Benji ✨ | Recibir 30 chapas "Mago del balón" (histórico). |
| tieso | Tieso 🪫 | Recibir 30 chapas "Fundido al min 2" (histórico). |
| cerilla | Cerilla 🔥 | Recibir 30 chapas "Mecha corta" (histórico). |
| flan | Flan 🍮 | Recibir 30 chapas "Manos de mantequilla" (histórico). |

## Rendimiento (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| hat_trick | Hat-trick o trato 🎩 | Marcar 3 goles en un partido. |
| la_manita | La manita 🖐️ | Marcar 5 goles en un partido. |
| el_cartero | El cartero 📮 | Dar 3 asistencias en un partido. |
| cristiano_ronaldo | Cristiano Ronaldo 🥇 | Marcar en 5 partidos consecutivos. |
| mesut_ozil | Mesut Özil 🧵 | Dar asistencia en 5 partidos consecutivos. |
| hombre_orquesta | El hombre orquesta 🥁 | Marcar y asistir en 3 partidos consecutivos. |
| paquete_con_suerte | Paquete con suerte 🍀 | Marcar un gol y ser ÑVP en el mismo partido. |
| doble_personalidad | Doble personalidad 🎭 | Marcar un gol y otro en propia en el mismo partido. |
| el_mesias | El mesías 😇 | Marcar 3 goles y ser MVP en el mismo partido. |
| se_busca_delantero | Se busca delantero 🔎 | Jugar 10 partidos consecutivos sin marcar. |
| el_balon_es_mio | El balón es mío 🔒 | Marcar 10 goles sin dar ninguna asistencia en la temporada. |
| ong_futbolistica | ONG futbolística 🎗️ | Dar 10 asistencias sin marcar ningún gol en la temporada. |

## Votaciones (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| el_pueblo_ha_hablado | El pueblo ha hablado 🗳️ | Recibir un 10 de todos los votantes en un partido. |
| persona_non_grata | Persona non grata 🚫 | Recibir una nota inferior a 5 de todos los votantes en un partido. |
| montana_rusa | La montaña rusa 🎢 | Ser MVP y ÑVP en dos partidos consecutivos, en cualquier orden. |
| flor_de_un_dia | Flor de un día 🌼 | Ser MVP después de 3 partidos consecutivos con media inferior a 5. |
| guatemala_guatepeor | De Guatemala a Guatepeor 📉 | Empeorar la nota media durante 4 partidos consecutivos. |
| el_resucitado | El resucitado ⚰️ | Pasar de una nota media inferior a 3 a una superior a 8 en partidos consecutivos. |
| el_incomprendido | El incomprendido 🎨 | Recibir un 10 y una nota negativa en el mismo partido. |

## Valor de mercado (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| nuevo_messi | El nuevo Messi 🐐 | Alcanzar un valor de mercado de 150 €. |
| clausula_antijeques | Cláusula antijeques 🏦 | Alcanzar un valor de mercado de 200 €. |
| fichaje_del_siglo | El fichaje del siglo 💸 | Alcanzar un valor de mercado de 250 €. |
| black_friday | Black Friday 🏷️ | Bajar de los 50 € de valor de mercado. |
| todo_a_cien | Todo a cien 🪙 | Volver a los 100 € después de haber bajado de 50 €. |
| producto_descatalogado | Producto descatalogado 📦 | Bajar de los 25 € de valor de mercado. |
| wallapop | Wallapop 🛍️ | Bajar de los 10 € de valor de mercado. |
| activo_toxico | Activo tóxico ☢️ | Llegar a un valor de mercado de 0 €. |
| el_bitcoin | El Bitcoin 🚀 | Subir 25 € de valor en 5 partidos consecutivos. |
| lehman_brothers | Lehman Brothers 📦 | Perder 25 € de valor en 5 partidos consecutivos. |
| florentino_perez | Florentino Pérez 👑 | Acaba la temporada siendo el jugador más valioso. |
| la_gran_estafa | La gran estafa 🎩 | Acaba la temporada siendo el jugador menos valioso. |

## Chapas (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| arbol_de_navidad | Árbol de Navidad 🎄 | Recibir 5 chapas diferentes en un partido. |
| album_panini | El álbum de Panini 📒 | Recibir todas las chapas disponibles a lo largo de la temporada. |
| jekyll_hyde | Doctor Jekyll y Mr. Hyde 🧪 | Recibir 3 chapas positivas y 3 negativas en un mismo partido. |
| expediente_x | Expediente X 👽 | Recibir 5 chapas de Desaparecido en un partido. |
| forrest_gump | Forrest Gump 🏃 | Acumular 30 chapas de Pulmón infinito. |
| el_encantador_de_serpientes | El encantador de serpientes 🐍 | Acumular 30 chapas de Turra mítica. |
| el_espantapajaros | El espantapájaros 🌾 | Acumular 30 chapas de Mediocentro inofensivo. |
| pinocho | Pinocho 🤥 | Acumular 30 chapas de Dos pies izquierdos. |
| muralla_china | La muralla china 🧱 | Acumular 30 chapas de Muro infranqueable. |
| payaso_de_la_clase | El payaso de la clase 🤡 | Acumular 30 chapas de Animador. |
| el_calvario | El calvario ✝️ | Recibir todas las chapas negativas diferentes durante la temporada. |
| el_nino_perfecto | El niño perfecto 📗 | Recibir todas las chapas positivas diferentes durante la temporada. |
| sospechoso_habitual | El sospechoso habitual 🚨 | Recibir la misma chapa negativa en 5 partidos consecutivos. |
| coleccionista_desgracias | Coleccionista de desgracias 🗄️ | Acumular 100 chapas negativas. |
| nino_mimado | El niño mimado 🍼 | Acumular 100 chapas positivas. |

## Entrenador DT (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| el_cholo | El Cholo ✊ | Ganar 3 partidos como DT por un solo gol de diferencia. |
| ancelotti | Ancelotti 🤨 | Ganar 5 partidos como DT sin perder ninguno. |
| gary_neville | Gary Neville 🌧️ | Perder 5 partidos consecutivos como DT. |
| el_enchufado | El enchufado 🔌 | Ser titular en 5 partidos con el mismo DT. |
| veto_presidencial | Veto presidencial ⛔ | Ser suplente en 3 partidos con el mismo DT. |
| amiguismo_institucional | Amiguismo institucional 🤝 | Repetir exactamente el mismo siete titular en 3 partidos como DT. |
| el_experimento | El experimento ⚗️ | Perder por 5 goles o más siendo DT. |
| mano_de_dios | La mano de Dios 🙌 | Ganar por 5 goles o más siendo DT. |
| vestuario_contigo | El vestuario está contigo 👕 | Ganar un partido como DT y que todos los jugadores tengan una media superior a 7. |
| haz_las_maletas | Haz las maletas 🧳 | Perder un partido como DT y que todos los jugadores tengan una media inferior a 5. |

## Asistencia y compromiso (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| funcionario_futbol | Funcionario del fútbol 🗂️ | Jugar 10 partidos consecutivos. |
| socio_fundador | Socio fundador 🎫 | Jugar 20 partidos consecutivos. |
| matrimonio_perfecto | El matrimonio perfecto 💍 | Acaba la temporada habiendo jugado todos los partidos. |
| jugador_de_temporada | Jugador de temporada 🏖️ | Faltar a 3 partidos consecutivos. |
| hijo_prodigo | El hijo pródigo 🎒 | Volver a jugar después de faltar a 5 partidos consecutivos. |
| turista_deportivo | Turista deportivo 📸 | Ir a más partidos como espectador que como jugador, con un mínimo de 5 como espectador. |
| mejor_desde_grada | Mejor desde la grada 🔭 | Ser ÑVP en el primer partido después de ir como espectador a 3 jornadas consecutivas. |
| eterno_suplente | El eterno suplente 🪑 | Empezar 5 partidos consecutivos en el banquillo. |

## Porteros y disciplina (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| casillas | Casillas 🧤 | Dejar la portería a cero en 3 partidos consecutivos. |
| cajero_automatico | El cajero automático 🏧 | Encajar 10 goles en un partido. |
| el_7_1 | El 7-1 😵 | Encajar 7 goles en un partido. |
| neuer_mercadillo | Neuer de mercadillo 🛒 | Marcar un gol y encajar 5 o más en el mismo partido como portero. |
| san_iker | San Iker 🕯️ | Ser MVP dejando la portería a cero como portero. |
| pepe | Pepe 🟨 | Recibir 5 tarjetas amarillas en la temporada. |
| coleccionista_cromos | Coleccionista de cromos 📔 | Recibir 10 tarjetas amarillas en la temporada. |
| el_abogado | El abogado ⚖️ | Recibir 3 amarillas por protestar. |
| ciudadano_ejemplar | Ciudadano ejemplar 🕊️ | Jugar 15 partidos consecutivos sin recibir ninguna tarjeta. |
| servicio_comunitario | Servicio comunitario 🦺 | Recibir una roja y ser ÑVP en el mismo partido. |

## Secretos y especiales (v1.0.1)

| key | Nombre | Cómo se gana |
|---|---|---|
| club_27 | El club de los 27 🎸 (secreto) | Tener exactamente 27 € de valor de mercado. |
| seis_seis_seis | 666 😈 (secreto) | Obtener una nota media de 6,66 en un partido. |
| numero_bestia | El número de la bestia 🐐 (secreto) | Recibir tres notas de −2 en el mismo partido. |
| james_bond | James Bond 🕶️ (secreto) | Empezar la temporada con 7 partidos jugados sin goles ni asistencias. |
| neo | Neo 💊 (secreto) | Ser MVP con exactamente un 10 de media. |
| el_innombrable | El innombrable ⚡ (secreto) | Ser ÑVP con una media inferior a 0. |
| el_multiverso | El multiverso 🌀 (secreto) | Ser MVP, ÑVP y Dandy en distintos partidos de la temporada. |
| santisima_trinidad | La Santísima Trinidad 🔺 (secreto) | Marcar, asistir y ver una tarjeta roja en el mismo partido. |
| circulo_de_la_vida | El círculo de la vida ♻️ (secreto) | Dar una asistencia a un compañero que también te asiste en ese mismo partido. |
| amor_no_correspondido | Amor no correspondido 💔 (secreto) | Dar tres asistencias al mismo compañero sin recibir ninguna suya en la temporada. |
| encefalograma_plano | Encefalograma plano 📈 (secreto) | Obtener exactamente la misma nota media en 3 partidos consecutivos. |

Incompatibilidades de `cristobal_colon` (requiere TODOS los no honoríficos): `omnipresente`/`tu_quien_eres` (más y menos partidos jugados), `florentino_perez`/`la_gran_estafa` (más y menos valioso) y `el_balon_es_mio`/`ong_futbolistica` (goles sin asistir frente a asistir sin goles) no pueden darse a la vez. Ya era muy difícil; el dueño decidió no añadir Platino.

## Meta y honorífico

| key | Nombre | Cómo se gana |
|---|---|---|
| caza_tesoros | Caza tesoros 🗝️ | Conseguir 25 trofeos. |
| cristobal_colon | Cristóbal Colón 🧭 | Conseguir todos los demás trofeos no honoríficos (no cuenta a sí mismo ni a los honoríficos; incluye `caza_tesoros` y `el_antiheroe`). |
| el_antiheroe | El antihéroe 🦹 (secreto) | Conseguir 10 trofeos negativos diferentes (columna `negative`). |
| francesco | Francesco 😤 | Honorífico: lo concede el admin a mano, sin regla automática. |
