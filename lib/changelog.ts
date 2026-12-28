// Fuente única del changelog que ve el jugador (perfil > «i»). Al cambiar algo: añade aquí su entrada y sube
// la versión en package.json (el test lib/changelog.test.mjs exige que cada migración esté referenciada).
export const APP_VERSION = "1.1.17";

export type ChangelogItem = {
  /** Título del bloque (hito); solo se muestra cuando cambia respecto al ítem anterior. */
  heading?: string;
  text: string;
  /** Migraciones de Supabase asociadas (NNNN). */
  migrations?: string[];
};
export type ChangelogEntry = { version: string; date: string; title: string; summary: string; items: ChangelogItem[] };

/** m(1, 6) → ["0001"…"0006"]; m(8) → ["0008"]. */
const m = (a: number, b = a) => Array.from({ length: b - a + 1 }, (_, i) => String(a + i).padStart(4, "0"));
const h = (heading: string, items: [string, string[]?][]): ChangelogItem[] =>
  items.map(([text, migrations], i) => ({ ...(i === 0 ? { heading } : {}), text, migrations }));

export const CHANGELOG: readonly ChangelogEntry[] = [
  {
    version: "1.1.17",
    date: "2026-12-28",
    title: "El voto a medias no se bloquea",
    summary: "Puedes terminar tu votación aunque cambie la asistencia.",
    items: [
      ...h("28 dic · Votaciones", [["Si cambia la asistencia o el DT mientras tienes un voto a medias, se conservan tus notas y solo te pide lo que falta."]]),
    ],
  },
  {
    version: "1.1.16",
    date: "2026-12-28",
    title: "Objetivos sin repetidos",
    summary: "El compromiso ya no sale dos veces al cerrar la temporada.",
    items: [
      ...h("28 dic · Arreglos", [["Con las notas de objetivos ya puestas, el compromiso de un jugador sale solo en su boletín, no también como si siguiera en curso.", m(180)]]),
      ...h("28 dic · Cartas y partidos", [
        ["Guardar un partido antiguo ya no borra la asistencia ni el DT de jugadores dados de baja."],
      ]),
    ],
  },
  {
    version: "1.1.15",
    date: "2026-12-28",
    title: "Objetivos a la vista",
    summary: "Puedes ver los objetivos de temporada de tus compañeros.",
    items: [
      ...h("28 dic · Objetivos", [["La ficha de cada jugador enseña sus objetivos y cómo los lleva; los tuyos también los ven los demás.", m(179)]]),
    ],
  },
  {
    version: "1.1.14",
    date: "2026-12-28",
    title: "El periódico no se atasca",
    summary: "Un récord de un partido eliminado ya no impide que salga El Rajitas.",
    items: [
      ...h("28 dic · El Rajitas", [["El número de la semana sale aunque un récord guardado sea de un partido eliminado.", m(178)]]),
    ],
  },
  {
    version: "1.1.13",
    date: "2026-12-28",
    title: "Perfil completo y objetivos de temporada",
    summary: "Tu perfil enseña toda tu ficha, y los objetivos cuentan la temporada entera.",
    items: [
      ...h("28 dic · Objetivos", [["Las metas y los partidos restantes cuentan toda la temporada, no solo los del calendario.", m(177)]]),
      ...h("28 dic · Perfil", [
        ["Tu perfil muestra la ficha completa: récords, carta, forma, contrato y más."],
        ["Los objetivos de temporada se abren desde el perfil."],
        ["Desde la ficha de otro jugador puedes ver su colección de cartas."],
        ["La foto ya no tapa la nota de la carta."],
      ]),
    ],
  },
  {
    version: "1.1.12",
    date: "2026-12-28",
    title: "El Rajitas en papel",
    summary: "El periódico estrena diseño antiguo, y hay mejoras en la trayectoria y el ranking.",
    items: [
      ...h("28 dic · El Rajitas", [
        ["Diseño de periódico antiguo en blanco y negro, con portadas según lo más destacado del partido."],
        ["Las páginas se pasan deslizando a izquierda y derecha."],
      ]),
      ...h("28 dic · Ranking", [
        ["La pestaña Forma muestra la forma del equipo, y la tarjeta de Inicio lleva directa a ella."],
        ["Al cambiar de pestaña o de filtro la pantalla ya no salta arriba."],
      ]),
      ...h("28 dic · Trayectoria", [["Al cambiar marco, fondo o título aparece una vista previa de tu tarjeta."]]),
    ],
  },
  {
    version: "1.1.11",
    date: "2026-12-28",
    title: "Avisos y récords más rápidos",
    summary: "La base de datos trabaja menos al abrir cada pantalla.",
    items: [
      ...h("28 dic · Velocidad", [["Los avisos y los récords en peligro se calculan más rápido.", m(176)]]),
    ],
  },
  {
    version: "1.1.10",
    date: "2026-12-28",
    title: "Clasificación y fichas más ligeras",
    summary: "Cada pantalla pide solo los datos que enseña.",
    items: [
      ...h("28 dic · Velocidad", [
        ["Cada pestaña de la clasificación carga solo lo suyo."],
        ["En la ficha de un jugador, los récords aparecen aparte y no frenan el resto."],
      ]),
    ],
  },
  {
    version: "1.1.9",
    date: "2026-12-28",
    title: "Navegar sin esperas",
    summary: "Los trofeos y los récords se calculan aparte y ya no frenan la app.",
    items: [
      ...h("28 dic · Trofeos y récords", [
        ["Tu perfil, las fichas y el Libro de Récords se abren sin recalcular nada. Los trofeos y récords nuevos llegan solos, normalmente en las horas siguientes a cambiar los datos de un partido o cerrarse su votación.", m(175)],
      ]),
    ],
  },
  {
    version: "1.1.8",
    date: "2026-12-28",
    title: "Tu foto original, solo tuya",
    summary: "La foto que subes con fondo ya solo la puedes ver tú.",
    items: [
      ...h("28 dic · Fotos", [
        ["Los demás ven tu foto de perfil actual; la original con fondo ya no la puede abrir nadie más. Si tu foto no se ha podido recortar, se sigue viendo como hasta ahora.", m(174)],
        ["La foto queda dentro del marco de la carta, con los bordes difuminados."],
      ]),
    ],
  },
  {
    version: "1.1.7",
    date: "2026-12-28",
    title: "Recorte de fotos más fino",
    summary: "El fondo de las fotos de perfil se quita con más precisión.",
    items: [
      ...h("28 dic · Fotos", [
        ["El pelo, las orejas y las manos quedan mejor recortados."],
        ["Las fotos ya recortadas se rehacen solas desde la original al abrir la app."],
      ]),
    ],
  },
  {
    version: "1.1.6",
    date: "2026-12-28",
    title: "La música, solo dentro de la app",
    summary: "La Samba del Rajador ya no sigue sonando con la app en segundo plano.",
    items: [
      ...h("28 dic · Música", [["Al salir de la app la música se pausa y al volver sigue por donde iba."]]),
    ],
  },
  {
    version: "1.1.5",
    date: "2026-12-28",
    title: "Navegación más rápida",
    summary: "Cambiar de pantalla en la app tarda bastante menos.",
    items: [
      ...h("28 dic · Velocidad", [
        ["Los menús responden antes y volver a una pantalla que acabas de ver es inmediato."],
        ["Los trofeos nuevos se comprueban en segundo plano, sin frenar la navegación."],
      ]),
    ],
  },
  {
    version: "1.1.4",
    date: "2026-12-28",
    title: "Fotos de carta sin fondo",
    summary: "Tu foto sale sin fondo y centrada en la cara, como en un cromo.",
    items: [
      ...h("28 dic · Fotos", [
        ["Al elegir una foto se quita el fondo y se recorta a la cabeza y los hombros; todo se hace en tu móvil."],
        ["La foto que ya tenías se recorta sola la primera vez que abres la app. Si no se ve bien una cara, se queda como estaba."],
      ]),
    ],
  },
  {
    version: "1.1.3",
    date: "2026-12-28",
    title: "Las misiones ya miran al rival",
    summary: "La clasificación de la liga no se estaba guardando y las misiones no la tenían en cuenta.",
    items: [
      ...h("28 dic · Arreglos", [
        ["La clasificación completa se guarda al sincronizar, así que las misiones vuelven a tener en cuenta al rival."],
      ]),
    ],
  },
  {
    version: "1.1.2",
    date: "2026-12-28",
    title: "Tareas automáticas más seguras",
    summary: "Ajustes internos en las tareas que corren solas cada día.",
    items: [
      ...h("28 dic · Arreglos", [
        ["Las tareas automáticas comprueban mejor quién las llama y ya no se cortan a medias si van lentas."],
        ["La sincronización del calendario no pisa un cierre de votación que alguien acaba de cambiar."],
        ["La hemeroteca aguanta direcciones mal escritas y la ficha del jugador avisa si no puede cargar la temporada."],
      ]),
    ],
  },
  {
    version: "1.1.1",
    date: "2026-12-27",
    title: "La app va más rápida",
    summary: "Cambiar de menú responde al momento y las pantallas se van rellenando sin esperar a lo más lento.",
    items: [
      ...h("27 dic · Velocidad", [
        ["Al tocar un menú o un partido, la pantalla cambia al instante y los datos van apareciendo."],
        ["Inicio enseña primero lo que tienes pendiente y el próximo partido; la forma y El Rajitas llegan después."],
        ["Si vuelves a una pantalla que acabas de ver, aparece sin volver a cargar."],
        ["Si la web de la liga va lenta o se cae, ves la última clasificación guardada."],
        ["En la clasificación, cambiar de pestaña ya no recarga toda la pantalla."],
      ]),
      ...h("27 dic · Arreglos", [
        ["Si un partido se aplaza, el cierre de su votación se recalcula con la fecha nueva."],
        ["Las estadísticas de la ficha del jugador cuentan solo la temporada actual."],
        ["Si una pantalla no se puede cargar, lo dice y te deja reintentar."],
      ]),
    ],
  },
  {
    version: "1.1.0",
    date: "2026-12-27",
    title: "Repaso en el móvil",
    summary: "Arreglos para que todo se lea y se toque bien desde el teléfono.",
    items: [
      ...h("27 dic · Móvil", [
        ["Las pestañas de la clasificación, el botón «No puedo ir», las posiciones del perfil y la cabecera de El Rajitas ya no se cortan ni se pisan."],
        ["La forma sale una sola vez en Inicio y en la ficha, y en el ranking los nombres tienen más sitio."],
        ["Las notificaciones ya no repiten el icono, y los premios y récords dicen «1 gol» o «1 partido»."],
        ["En los premios del mes, «Anterior» y «Siguiente» se quedan entre el primer mes con partidos y el actual."],
        ["Si los trofeos no se pueden cargar, el perfil lo dice en vez de mostrar la vitrina vacía."],
        ["La pantalla de trofeos tiene más margen para terminar de cargar cuando toca recalcular los récords.", m(172)],
        ["El admin vuelve a poder conceder trofeos honoríficos: la lista de trofeos ya no sale vacía.", m(173)],
      ]),
    ],
  },
  {
    version: "1.0.72",
    date: "2026-12-27",
    title: "39 trofeos secretos",
    summary: "Nuevos trofeos secretos de forma, récords, premios del mes y Museo.",
    items: [
      ...h("27 dic · Trofeos", [
        ["39 trofeos secretos nuevos: 11 de forma, 12 de récords, 5 de premios del mes y 11 de Museo y gala. No dan dinero.", m(171)],
        ["Lo que ya habías conseguido aparece directamente en tu vitrina, sin avisos.", m(171)],
      ]),
    ],
  },
  {
    version: "1.0.71",
    date: "2026-12-27",
    title: "Rachas y rankings de forma",
    summary: "Más rachas en la ficha y diez rankings en la pestaña Forma.",
    items: [
      ...h("27 dic · Forma", [
        ["La ficha muestra hasta 24 rachas según la posición: 3 a la vista y el resto en «Ver todas».", m(170)],
        ["La pestaña Forma de la clasificación estrena 10 rankings, con filtro por posición y opción de ver solo índices sin provisionales.", m(170)],
      ]),
    ],
  },
  {
    version: "1.0.70",
    date: "2026-12-27",
    title: "Más anonimato al votar",
    summary: "Los trofeos privados ya no suman en ningún recuento público y la XP de votar nunca llega suelta.",
    items: [
      ...h("27 dic · Anonimato", [
        ["Los trofeos privados dejan de contar en el récord de trofeos desbloqueados y en los premios Coleccionista del mes y del Año.", m(169)],
        ["La XP de un voto que llega tarde se abona siempre con el lote de la temporada siguiente, también si la suya acabó sin votos.", m(169)],
      ]),
    ],
  },
  {
    version: "1.0.69",
    date: "2026-12-27",
    title: "Ajustes de XP y trofeos",
    summary: "La XP de votar es más discreta y el sobre distingue un trofeo nuevo de uno que evoluciona.",
    items: [
      ...h("27 dic · Ajustes", [
        ["La XP de votar se abona una sola vez por temporada: corregir o reabrir un partido ya no mueve la de nadie, y un partido antiguo sin cerrar no la bloquea.", m(168)],
        ["«El rajador comprometido» pasa a ser un trofeo privado: solo lo ves tú.", m(168)],
        ["Un trofeo que consigues por primera vez ya en Bronce o más sale como nuevo, no como evolucionado.", m(168)],
      ]),
    ],
  },
  {
    version: "1.0.68",
    date: "2026-12-27",
    title: "Tu ADN y la rajada",
    summary: "ADN futbolístico en las fichas y la plantilla, y la rajada de la jornada.",
    items: [
      ...h("27 dic · ADN y rajada", [
        ["Cada ficha enseña su ADN futbolístico: principal, secundario, qué lo define y cómo ha evolucionado."],
        ["Nueva pantalla «ADN de la plantilla», desde Vestuario, con el reparto del equipo y el catálogo de arquetipos."],
        ["El resumen y el Wrapped del partido enseñan la rajada de la jornada, 24 horas después del cierre."],
      ]),
    ],
  },
  {
    version: "1.0.67",
    date: "2026-12-27",
    title: "Tu trayectoria",
    summary: "Nivel, rango, historial de XP, clasificaciones y cosméticos.",
    items: [
      ...h("27 dic · Trayectoria", [
        ["Nueva pantalla «Mi trayectoria»: de dónde sale tu XP, las clasificaciones histórica, de temporada y de prestigio, y los marcos, fondos y títulos que vas desbloqueando."],
        ["Tu nivel y rango salen en Inicio, en el perfil y en la clasificación, y el resumen de cada partido enseña la XP que ganaste."],
        ["Corregido: entre los niveles 90 y 99 el siguiente rango salía como «Becario».", m(167)],
      ]),
    ],
  },
  {
    version: "1.0.66",
    date: "2026-12-27",
    title: "Avisos y noticias de tu progreso",
    summary: "Avisos de rango, trofeos y ADN, y cuatro noticias nuevas en El Rajitas.",
    items: [
      ...h("27 dic · Avisos y El Rajitas", [
        ["Te avisamos cuando subes de rango o prestigio, cuando un trofeo tuyo sube de grado y cuando estrenas o cambias de ADN. En la pantalla bloqueada el aviso es genérico: el detalle solo se ve dentro. Se apagan en «Trofeos y logros».", m(166)],
        ["El Rajitas cuenta las mutaciones de ADN de la semana, los ascensos importantes, los trofeos que llegan a Diamante y la rajada de la jornada. De la rajada solo dice de quién va y cuántas reacciones tuvo: ni el texto ni quién la escribió. Los trofeos privados no salen nunca."],
      ]),
    ],
  },
  {
    version: "1.0.65",
    date: "2026-12-27",
    title: "Trofeos de votación",
    summary: "4 trofeos secretos según las notas que recibes.",
    items: [
      ...h("27 dic · Trofeos", [
        ["4 trofeos secretos nuevos por las notas que recibes en los partidos con votación cerrada. Los gana quien recibe la nota, nunca quien la pone: el voto sigue siendo anónimo. No dan XP ni euros.", m(165)],
      ]),
    ],
  },
  {
    version: "1.0.64",
    date: "2026-12-27",
    title: "La sala de rajadas",
    summary: "17 trofeos secretos por los comentarios que recibes y las reacciones que provocan.",
    items: [
      ...h("27 dic · Trofeos", [
        ["17 trofeos secretos nuevos por los comentarios sobre ti. Los gana quien recibe el comentario: los comentarios siguen siendo anónimos y nadie ve quién reacciona. No dan XP ni euros.", m(164)],
        ["Las reacciones cuentan para los trofeos hasta el recuento que se hace pasadas 24 horas del cierre de la votación. Después puedes seguir reaccionando, pero ya no cambia los premios."],
      ]),
    ],
  },
  {
    version: "1.0.63",
    date: "2026-12-27",
    title: "Trofeos de ADN",
    summary: "14 trofeos secretos según cómo evoluciona tu ADN futbolístico.",
    items: [
      ...h("27 dic · ADN", [
        ["14 trofeos secretos nuevos ligados a tu ADN futbolístico. No dan XP ni euros, y los cortes reconstruidos no premian. El ADN ya se puede consultar por dentro, pero todavía no tiene pantalla.", m(163)],
      ]),
    ],
  },
  {
    version: "1.0.62",
    date: "2026-12-27",
    title: "Trofeos privados, de verdad",
    summary: "Los trofeos que cuentan otros trofeos ya no se enseñan a los demás.",
    items: [
      ...h("27 dic · Privacidad", [
        ["Caza tesoros, Cristóbal Colón y El antihéroe pasan a ser privados: solo los ves tú, porque dejaban adivinar qué trofeos privados tenías.", m(162)],
      ]),
    ],
  },
  {
    version: "1.0.61",
    date: "2026-12-27",
    title: "ADN futbolístico",
    summary: "Queda preparado el motor que descubre qué tipo de futbolista eres.",
    items: [
      ...h("27 dic · ADN", [
        ["Cada tres partidos de liga se calcula tu ADN: 37 identidades, de El asesino del área a El vendedor de humo, según tus notas, chapas, goles, asistencia, retos y misiones de la temporada. Hacen falta cinco partidos con nota y no cambia por un mal día. No mueve ni un euro, no revela votos y todavía no se ve en pantalla.", m(161)],
      ]),
    ],
  },
  {
    version: "1.0.60",
    date: "2026-12-27",
    title: "Trofeos de progreso",
    summary: "19 trofeos secretos nuevos por tu experiencia y tus niveles.",
    items: [
      ...h("27 dic · Experiencia", [
        ["19 trofeos secretos nuevos ligados a tus niveles, prestigios y experiencia; no dan XP. Lo que ya tenías ganado aparece sin avisos. Quedan preparados los marcos, fondos y títulos que se desbloquean por nivel; todavía no se pueden elegir en pantalla.", m(160)],
      ]),
    ],
  },
  {
    version: "1.0.59",
    date: "2026-12-27",
    title: "Lectura de la experiencia",
    summary: "Queda preparada la consulta de tu experiencia, tu nivel y las clasificaciones.",
    items: [
      ...h("27 dic · Experiencia", [
        ["Preparadas las consultas de nivel, rango, historial y clasificaciones de experiencia. Los demás solo ven tus totales: el historial y la XP de votar pendiente son solo tuyos. Todavía no se ve en pantalla.", m(159)],
      ]),
    ],
  },
  {
    version: "1.0.58",
    date: "2026-12-27",
    title: "Experiencia, niveles y prestigio",
    summary: "Queda preparado el motor de experiencia: todo lo que ya has jugado cuenta.",
    items: [
      ...h("27 dic · Experiencia", [
        ["Cada partido, gol, asistencia, reto, misión, objetivo, récord, carta especial y trofeo suma experiencia para subir de nivel, de rango y de prestigio, contando también lo ya jugado. La de votar se abona toda junta al acabar la temporada, para que nadie sepa quién votó. No mueve ni un euro y todavía no se ve en pantalla.", m(158)],
      ]),
    ],
  },
  {
    version: "1.0.57",
    date: "2026-12-26",
    title: "Grados en tus trofeos y vitrina",
    summary: "Tus trofeos repetibles suben de grado y queda preparada la vitrina de cada jugador.",
    items: [
      ...h("26 dic · Trofeos", [
        ["Los trofeos cuentan cuántas veces los has conseguido, también los de retos, misiones, forma, Humómetro, prensa, Museo, objetivos y contrato. Al subir de grado te avisa el sobre. Queda preparada la vitrina de los demás jugadores, sin los trofeos privados.", m(157)],
      ]),
    ],
  },
  {
    version: "1.0.56",
    date: "2026-12-26",
    title: "Moderación de momentos",
    summary: "Al aprobar un momento se aprueba exactamente lo que el admin ha revisado.",
    items: [
      ...h("26 dic · Museo", [
        ["Si el autor cambia el texto, el partido o los protagonistas mientras el admin revisa la propuesta, ya no se aprueba: hay que volver a leerla.", m(156)],
      ]),
    ],
  },
  {
    version: "1.0.55",
    date: "2026-12-26",
    title: "Trofeos que se repiten",
    summary: "Los trofeos que se pueden repetir ya tienen preparado su recuento.",
    items: [
      ...h("26 dic · Trofeos", [
        ["Preparado el recuento de 79 trofeos de goles, asistencias, tarjetas, porterías, votos recibidos, chapas, asistencia y entrenador: cada partido o cada racha completa cuenta una vez. Los grados subirán cuando se active el recuento automático. Nadie pierde trofeos.", m(155)],
      ]),
    ],
  },
  {
    version: "1.0.54",
    date: "2026-12-26",
    title: "Rarezas y grados de trofeos",
    summary: "Cada trofeo tiene ya su rareza y su tipo.",
    items: [
      ...h("26 dic · Trofeos", [
        ["Los 339 trofeos quedan clasificados por rareza (de Común a Legendario) y por tipo: únicos o repetibles. Es la base de los grados; nadie gana ni pierde trofeos con este cambio.", m(154)],
      ]),
    ],
  },
  {
    version: "1.0.53",
    date: "2026-12-26",
    title: "Momentos inolvidables",
    summary: "El Museo guarda los mejores y peores momentos de cada temporada, propuestos y votados por el vestuario.",
    items: [
      ...h("26 dic · Museo", [
        ["Propón momentos en 11 categorías: Gol del Siglo, Cantada del Siglo, Excusa del Año, Momento Rajitas y más. Solo texto, con tu nombre, y el admin los revisa antes de publicarse.", m(153)],
        ["Al acabar la temporada se votan. El voto es anónimo y definitivo; con menos de 5 votos la categoría queda desierta.", m(153)],
        ["Noche Mágica y Tragedia salen solas: la victoria y la derrota con mayor diferencia de goles.", m(153)],
        ["Son honoríficos: no mueven dinero.", m(153)],
      ]),
    ],
  },
  {
    version: "1.0.52",
    date: "2026-12-26",
    title: "La vitrina del Museo",
    summary: "Cada jugador tiene su vitrina de premios, y el Museo estrena buscador, rankings históricos y leyendas especiales.",
    items: [
      ...h("26 dic · Museo", [
        ["Vitrina en el perfil de cada jugador: premios de Fama y de Vergüenza, leyendas, nominaciones y balance de la gala. Los premios del mes van aparte.", m(152)],
        ["Destaca uno de tus premios para que salga arriba en tu perfil.", m(152)],
        ["Buscador del palmarés por temporada, premio o jugador, y rankings históricos: más laureados, Rey del Museo, eterno nominado y más.", m(152)],
        ["Cuatro leyendas especiales: Doble nacionalidad, Ave Fénix de los Balones, Caída del Imperio y Fundador. Son honoríficas: no dan dinero ni contrato.", m(152)],
      ]),
    ],
  },
  {
    version: "1.0.51",
    date: "2026-12-26",
    title: "Récords más rápidos",
    summary: "El libro de récords se recalcula en mucho menos tiempo.",
    items: [
      ...h("26 dic · Récords", [
        ["Los récords se recalculan mucho más rápido: se acabaron las esperas de varios segundos al actualizar el libro.", m(151)],
      ]),
    ],
  },
  {
    version: "1.0.50",
    date: "2026-12-26",
    title: "Arreglos en el dinero de la gala",
    summary: "Los premios de la gala se aplican sobre el valor final real de la temporada.",
    items: [
      ...h("26 dic · Gala", [
        ["El dinero de la gala se aplica después del último partido jugado de la temporada, aunque no haya llegado a tener resultados visibles. Así el suelo de 0 € se calcula sobre el valor final.", m(150)],
      ]),
    ],
  },
  {
    version: "1.0.49",
    date: "2026-12-26",
    title: "21 premios votados en la gala",
    summary: "La gala del vestuario pasa de 8 a 21 premios votados y se vota premio a premio.",
    items: [
      ...h("26 dic · Gala", [
        ["13 premios nuevos: Alma del Vestuario, Fichaje Soñado, Showman, Leyenda de la Temporada, Sobrevalorado, Último Elegido, Guardiola del Bar, Premio Retírate y más.", m(149)],
        ["Votas un premio cada vez, con tu progreso, y puedes saltarte los que quieras. El voto sigue siendo anónimo y definitivo, y no mueve dinero.", m(149)],
        ["La gala en directo va por bloques y cierra con los Balones de Plomo y Oro.", m(149)],
      ]),
    ],
  },
  {
    version: "1.0.48",
    date: "2026-12-26",
    title: "Los euros de la gala",
    summary: "Los premios anuales mueven el valor de mercado al terminar la gala: hasta +25 € el Balón de Oro y −25 € el de Plomo.",
    items: [
      ...h("26 dic · Gala", [
        ["Oro y Plomo ±25 €, Plata y Madera ±15 €, Bronce y Cartón ±10 €. Bota, Guante, Rey del Partido, Dandy y Revelación +10 €; Cono y Fraude −10 €; otros premios ±5 € y los de chapas ±2 €.", m(148)],
        ["Los premios votados y el resto de premios del Museo no mueven dinero. Si se comparte, cada ganador recibe el importe entero.", m(148)],
        ["El dinero llega al terminar la gala, al valor final de la temporada premiada. La siguiente sigue empezando en 100 €. Las temporadas ya certificadas no cambian.", m(148)],
        ["Cada temporada del Museo muestra el balance de la gala: valor previo, premios y valor final.", m(148)],
      ]),
    ],
  },
  {
    version: "1.0.47",
    date: "2026-12-26",
    title: "Premios de retos, misiones, cartas y más",
    summary: "El Museo suma 16 premios honoríficos de temporada de retos, misiones, trofeos, cartas, prensa, Humómetro, objetivos y récords.",
    items: [
      ...h("26 dic · Museo", [
        ["16 premios nuevos, sin dinero: Campeón de Retos, Agente del Año, Carta de Oro, Álbum de Panini, Oráculo, Matrícula de Honor, Rey de los Récords y más.", m(147)],
        ["Coleccionista del mes y del año ya no cuentan los trofeos que dependen de tu propio voto, para no delatar a quién votaste.", m(147)],
      ]),
    ],
  },
  {
    version: "1.0.46",
    date: "2026-12-26",
    title: "Más premios en el Museo",
    summary: "El Museo pasa de 25 a 63 premios automáticos de temporada: chapas, disciplina, mercado y estado de forma.",
    items: [
      ...h("26 dic · Museo", [
        ["38 premios nuevos de temporada: uno por cada una de 20 chapas, nueve de forma, El Pelotazo, Bocazas, Punto de Fuga y más.", m(146)],
        ["Revelación y Fichaje Fraudulento comparan las dos mitades en la primera temporada, con 5 notas en cada una, y después con la anterior.", m(146)],
        ["Las Pizarras miden puntos, goles, victorias y nota del equipo (mínimo 5 partidos de DT), y Fair Play cuenta tarjetas por partido.", m(146)],
        ["Los empates se comparten, y los Balones se revelan al final de la gala. Ningún premio mueve dinero todavía.", m(146)],
      ]),
    ],
  },
  {
    version: "1.0.45",
    date: "2026-12-26",
    title: "Récords en peligro",
    summary: "El Inicio enseña las marcas a punto de caer y recibes un aviso cuando ganas o pierdes un récord.",
    items: [
      ...h("26 dic · Récords en peligro", [
        ["Récords en peligro en el Inicio: rachas a una de igualar y totales a dos como mucho, avisando si la racha está en pausa.", m(145)],
        ["Aviso cuando entras en el Libro de Récords o te quitan una marca, agrupado por partido; en la pantalla bloqueada no dice cuál.", m(145)],
      ]),
    ],
  },
  {
    version: "1.0.44",
    date: "2026-12-26",
    title: "Fichas de récords",
    summary: "Cada récord tiene su ficha, el Libro se puede filtrar y tu perfil enseña tus marcas personales.",
    items: [
      ...h("26 dic · Fichas de récords", [
        ["Ficha de cada récord: marca, dueños, marca anterior, jornadas en propiedad, top 5 e historial, también por temporada.", m(144)],
        ["Filtros del Libro por ámbito, positivos o negativos y sección.", m(144)],
        ["Marcas personales en el perfil: las mejores y las peores, comparadas con el récord del equipo.", m(144)],
      ]),
    ],
  },
  {
    version: "1.0.43",
    date: "2026-12-26",
    title: "Récords de temporada, mercado y chapas",
    summary: "El Libro suma récords de temporada, mercado, retos, misiones, cartas, forma, Humómetro, premios y cada chapa.",
    items: [
      ...h("26 dic · Libro de Récords", [
        ["Récords de temporada (provisionales hasta que acabe), nota media y rachas y balances del mercado.", m(143)],
        ["Récords de retos, misiones, cartas, portadas, trofeos, forma, Humómetro y premios ya revelados.", m(143)],
        ["Un récord por cada chapa: se ve en el Libro, pero no da trofeos ni noticias.", m(143)],
        ["El Rajitas ya no publica noticia cuando alguien mejora su propia marca.", m(143)],
      ]),
    ],
  },
  {
    version: "1.0.42",
    date: "2026-12-26",
    title: "Muchos más récords",
    summary: "El Libro suma récords de asistencia, portería, disciplina, DT y equipo, y vuelve el Récordman del mes.",
    items: [
      ...h("26 dic · Libro de Récords", [
        ["Nuevas rachas y totales: goles + asistencias, sin marcar, derrotas, chapas, propias y penaltis fallados.", m(142)],
        ["Apartados nuevos de asistencia, portería, disciplina y DT, y más récords del equipo. De las ausencias nunca se publica el motivo.", m(142)],
        ["Premio mensual «Récordman»: quien más récords distintos bata en el mes (no cuentan los negativos ni mejorar el propio).", m(142)],
      ]),
    ],
  },
  {
    version: "1.0.41",
    date: "2026-12-26",
    title: "Récords con reglas más justas",
    summary: "Las rachas se cortan al faltar dos partidos seguidos y el Libro de Récords carga mucho antes.",
    items: [
      ...h("26 dic · Libro de Récords", [
        ["Una ausencia pausa tu racha; dos partidos seguidos sin jugar la rompen, y con la temporada nueva se empieza de cero. Jugar sin informe ni suma ni rompe. La mejor racha de siempre se conserva.", m(141)],
        ["La mejor y la peor nota en un partido solo son récord con al menos 5 valoraciones.", m(141)],
        ["El Libro se actualiza como mucho cada 3 minutos y se abre más rápido.", m(141)],
      ]),
    ],
  },
  {
    version: "1.0.40",
    date: "2026-12-25",
    title: "El mes se publica solo",
    summary: "Se acabó votar el Jugador del mes: los premios salen de los datos y El Rajitas les dedica un especial.",
    items: [
      ...h("25 dic · Premios del mes", [
        ["Ya no hay votación mensual. Las votaciones antiguas se pueden consultar en cada mes como «Votación (archivo)».", m(140)],
        ["Al cerrar un mes, El Rajitas publica un especial y recibes un único aviso. Inicio muestra el Jugador y el Paquete del último mes cerrado.", m(140)],
      ]),
    ],
  },
  {
    version: "1.0.39",
    date: "2026-12-25",
    title: "Premios del mes con dinero",
    summary: "Desde enero de 2027, el Jugador del Mes gana 5 € de valor y el Paquete del Mes pierde 5 €.",
    items: [
      ...h("25 dic · Premios del mes", [
        ["Desde enero de 2027: +5 € al Jugador del Mes y −5 € al Paquete del Mes. Si se comparte, cada uno recibe el importe entero. Diciembre de 2026 y anteriores no mueven dinero.", m(139)],
        ["En la gráfica de valor puedes ver de dónde sale cada subida o bajada.", m(139)],
      ]),
    ],
  },
  {
    version: "1.0.38",
    date: "2026-12-25",
    title: "Premios del mes v2",
    summary: "40 categorías mensuales: nuevas para DT, retos, misiones, cartas, prensa y Humómetro.",
    items: [
      ...h("25 dic · Premios del mes", [
        ["40 categorías en tres grupos: positivos, negativos y complementarios. Si no hay ganador, se explica por qué.", m(138)],
        ["Nuevos premios: mejor y peor DT, retos, misiones, trofeos, cartas, portadas y Humómetro. Porra, Fantasy, Turista y Récordman salen como inactivos.", m(138)],
        ["Pelotazo y Crack del mes miran solo el mercado deportivo. Hombre de moda, Congelado, DT y Humómetro necesitan al menos dos candidatos distintos.", m(138)],
        ["Cambian de nombre: Jugador del Mes (antes Mejor puntuación) y Escopeta del Mes (antes Francotirador).", m(138)],
      ]),
    ],
  },
  {
    version: "1.0.37",
    date: "2026-12-25",
    title: "Estado de forma v2",
    summary: "La forma se ve desde el primer partido y baja si dejas de jugar.",
    items: [
      ...h("25 dic · Estado de forma", [
        ["La nota pesa ahora el 80 %, los premios el 15 % y las chapas el 5 %. También en los premios mensuales y el Museo.", m(137)],
        ["Tu forma aparece desde el primer partido con nota; con menos de 5 es provisional.", m(137)],
        ["No jugar resta rodaje, hasta 25 puntos, y cada partido jugado recupera 5. No afecta a tu nota ni a tu valor.", m(137)],
        ["Tu ficha separa el rendimiento reciente de la falta de rodaje, también en la gráfica.", m(137)],
        ["La forma del equipo se calcula desde el primer partido.", m(137)],
      ]),
    ],
  },
  {
    version: "1.0.36",
    date: "2026-12-25",
    title: "Arreglos de objetivos",
    summary: "Los pagos siguen a las actas y las metas no cambian al editar tu posición.",
    items: [
      ...h("25 dic · Objetivos", [
        ["Si se corrige un acta antes del cierre de temporada, el pago del objetivo se ajusta o se retira.", m(136)],
        ["Las metas de tus objetivos ya no cambian si editas tu posición.", m(136)],
      ]),
    ],
  },
  {
    version: "1.0.35",
    date: "2026-12-25",
    title: "Jornadas por temporada",
    summary: "La próxima temporada puede empezar de nuevo en J1.",
    items: [
      ...h("25 dic · Calendario", [
        ["La jornada ahora es única por temporada: la próxima temporada puede empezar de nuevo en J1.", m(135)],
      ]),
    ],
  },
  {
    version: "1.0.34",
    date: "2026-12-25",
    title: "Misiones especiales",
    summary: "Misiones temáticas y trofeos secretos nuevos.",
    items: [
      ...h("25 dic · Misiones", [
        ["Misiones especiales: según el rival, la fecha o tu último partido te puede tocar una misión temática.", m(134)],
        ["4 trofeos secretos nuevos de misiones.", m(134)],
      ]),
    ],
  },
  {
    version: "1.0.33",
    date: "2026-12-25",
    title: "Dos cartas nuevas",
    summary: "Llegan las cartas Headliners y Record Breaker.",
    items: [
      ...h("25 dic · Cartas", [
        ["Dos cartas nuevas: Headliners (3 partidos seguidos tuyos con 7,5 o más y media de 8) y Record Breaker (batir el récord de goles, asistencias, goles más asistencias o nota en un partido). Cuentan a partir de ahora.", m(133)],
      ]),
    ],
  },
  {
    version: "1.0.32",
    date: "2026-12-25",
    title: "Trofeos más rápidos",
    summary: "La pantalla de trofeos carga bastante antes.",
    items: [
      ...h("25 dic · Rendimiento", [
        ["Los trofeos cargan bastante antes. Se conceden igual que antes.", m(132)],
      ]),
    ],
  },
  {
    version: "1.0.31",
    date: "2026-12-25",
    title: "Más trofeos secretos",
    summary: "Hay trofeos secretos nuevos de retos, contrato y objetivos.",
    items: [
      ...h("25 dic · Trofeos", [
        ["Hay 23 trofeos secretos nuevos. Lo que ya habías conseguido aparece desbloqueado.", m(131)],
      ]),
    ],
  },
  {
    version: "1.0.30",
    date: "2026-12-25",
    title: "Arreglos de retos, vestuario y objetivos",
    summary: "Ajustes en la revancha, en la química y en los trofeos de objetivos.",
    items: [
      ...h("25 dic · Arreglos", [
        ["La revancha es solo por tu último reto perdido contra ese rival y solo se puede aceptar una por reto.", m(130)],
        ["El vestuario carga más ligero y avisa si algo falla.", m(130)],
        ["Matrícula de honor y Perfeccionista ya no cuentan temporadas con algún objetivo trivial.", m(130)],
        ["Las ofertas de renovación ya no se quedan sin generar en temporadas sin partidos que cuenten para objetivos, y el plazo se comprueba con la hora real.", m(130)],
      ]),
    ],
  },
  {
    version: "1.0.29",
    date: "2026-12-25",
    title: "Ofertas de renovación",
    summary: "Al certificarse la temporada y revelarse los premios recibirás tu informe anual y una oferta de contrato ficticia.",
    items: [
      ...h("25 dic · Oficina deportiva", [
        ["Informe privado y oferta para la temporada siguiente: acéptala o recházala en 7 días. Es ficticio y rechazar no penaliza nada.", m(129)],
        ["A los demás solo se les muestra el tipo de contrato cuando respondes o caduca.", m(129)],
      ]),
    ],
  },
  {
    version: "1.0.28",
    date: "2026-12-25",
    title: "Objetivos de temporada v2",
    summary: "Puedes renegociar tus objetivos una vez: cinco categorías a tu elección, con premio según la dificultad.",
    items: [
      ...h("25 dic · Operación Rajitas", [
        ["Durante 7 días puedes cambiar tus objetivos por cinco de categorías distintas (0 a 30 € según dificultad). Si no haces nada, conservas los actuales con sus reglas.", m(128)],
        ["Solo cuenta lo que hagas desde la firma. Los recuentos se cobran al cumplirlos; medias, asistencia y límites, al final de la temporada. Sin bonus ni penalización.", m(128)],
      ]),
    ],
  },
  {
    version: "1.0.27",
    date: "2026-12-25",
    title: "Contrato del jugador v2",
    summary: "Nueva fórmula de confianza y más situaciones contractuales. La temporada en curso se recalcula sin noticias ni avisos.",
    items: [
      ...h("25 dic · Oficina deportiva", [
        ["La confianza del club pondera nota, forma, valor deportivo, asistencia y objetivos liquidados. El Humómetro ya no cuenta y retos, porra y misiones tampoco.", m(127)],
        ["Nuevas situaciones: intransferible, plena confianza, última oportunidad y rescisión recomendada (de broma). Faltar a partidos no genera crisis.", m(127)],
        ["Hemos recalculado la temporada en curso con las reglas nuevas: tu rol o situación pueden haber cambiado. No se publican noticias de prensa ni avisos por ello.", m(127)],
      ]),
    ],
  },
  {
    version: "1.0.26",
    date: "2026-12-25",
    title: "Química de vestuario",
    summary: "Comparador con velocímetro, filtro por temporada y nuevas conexiones y rankings.",
    items: [
      ...h("25 dic · Vestuario", [
        ["Elige dos jugadores y verás su Química en un velocímetro de 0 a 100, con siete niveles. Puedes mirar una temporada o el histórico.", m(126)],
        ["El perfil suma Oliver y Benji, archienemigo, tu ruina y tu cajero. Las conexiones por asistencias piden al menos dos y los empates salen todos.", m(126)],
        ["Nuevos rankings: archienemigos y los enchufados. Todo sale de datos públicos, nunca de notas ni votos.", m(126)],
      ]),
    ],
  },
  {
    version: "1.0.25",
    date: "2026-12-25",
    title: "La revancha",
    summary: "Pide la revancha, compara antes de retar y descubre a tu bestia negra.",
    items: [
      ...h("25 dic · Retos", [
        ["Si perdiste un reto, puedes pedirle la revancha a ese rival en el próximo partido, con la misma modalidad e importe o cambiándolos. El rival tiene que aceptarla.", m(125)],
        ["Antes de retar ves tu media y la del rival en los últimos 5 partidos de la temporada. Con menos de 3 no hay comparativa.", m(125)],
        ["Tu perfil suma lo ganado y lo perdido, la peor racha, tu víctima favorita y tu bestia negra.", m(125)],
        ["El ranking de retos se puede ver por beneficio neto o por victorias.", m(125)],
        ["Te avisamos si una solicitud se cancela porque el otro jugador ya ha cerrado otro reto.", m(125)],
      ]),
    ],
  },
  {
    version: "1.0.24",
    date: "2026-12-25",
    title: "Cuentas claras",
    summary: "En los retos nuevos se cobra justo lo que paga el rival, y el Humómetro afina.",
    items: [
      ...h("25 dic · Retos", [
        ["En los retos nuevos, si tras el partido el perdedor no llega al importe, paga solo lo que le quede (nunca baja de 0 €) y el ganador cobra exactamente eso. El importe que ves es el que se movió. Los retos de antes no cambian.", m(124)],
        ["El duelo de millonarios nuevo también necesita 5 valoraciones para cada jugador.", m(124)],
        ["Ya no aparece como rival disponible quien ha recibido tus dos solicitudes en ese partido.", m(124)],
      ]),
      ...h("25 dic · Humómetro", [
        ["Con algún voto ya emitido no se puede pronosticar ni retar, aunque cambie la hora del partido.", m(124)],
        ["Sin ninguna nota real, la precisión y el medidor salen vacíos en vez de a 0, y la nota real se ve con dos decimales.", m(124)],
      ]),
    ],
  },
  {
    version: "1.0.23",
    date: "2026-12-25",
    title: "Humómetro v2",
    summary: "Acertar tu nota ya mueve tu valor de mercado, y eliges qué más pronosticas.",
    items: [
      ...h("25 dic · Humómetro", [
        ["La precisión de tu nota mueve tu valor de mercado ficticio entre −2 € y +2 €: da igual fallar por arriba que por abajo. Tienes la tabla completa en el formulario.", m(123)],
        ["Además de la nota eliges 2 categorías de 14 según tu posición (goles, asistencias, portería a cero, tarjetas, chapas, MVP, ÑVP, Dandy…). No cambian el importe.", m(123)],
        ["Los pronósticos que ya tenías guardados siguen con las reglas de antes y no mueven dinero; si editas uno abierto, pasa a las nuevas.", m(123)],
        ["Tu perfil estrena el medidor de humo de 0 a 100, las categorías acertadas y el balance de la temporada.", m(123)],
      ]),
    ],
  },

  {
    version: "1.0.22",
    date: "2026-12-25",
    title: "Retos v2",
    summary: "16 modalidades nuevas de reto y duelos de 20 €.",
    items: [
      ...h("25 dic · Retos", [
        ["16 modalidades nuevas: Callando bocas y Ave Fénix (gana quien más mejora respecto a sí mismo), duelos de chapas concretas y duelos solo para porteros, defensas, medios o delanteros.", m(122)],
        ["Nuevo importe de 20 €: «Todo o nada».", m(122)],
        ["El duelo de leñadores puntúa las tarjetas: amarilla 1, doble amarilla 3 y roja directa 4. Los retos ya enviados se resuelven con las reglas de antes.", m(122)],
        ["Los retos nuevos que dependen de votos necesitan al menos 5 valoraciones para cada jugador en el partido; si no llegan, se anulan. Los que ya estaban enviados siguen con 3.", m(122)],
        ["El duelo de protagonistas ya no admite retos nuevos; los que había siguen en el historial.", m(122)],
        ["El trofeo Coleccionista de retos pide ganar en 10 modalidades distintas, las que sean.", m(122)],
      ]),
    ],
  },
  {
    version: "1.0.21",
    date: "2026-12-25",
    title: "Misiones con progreso",
    summary: "Ves cuánto te falta para subir de rango y qué cartas te quedan por valorar.",
    items: [
      ...h("25 dic · Misiones", [
        ["La pantalla de inicio te avisa cuando te quedan cartas por valorar.", m(121)],
        ["En Misiones tienes una barra de progreso hacia el siguiente rango y un resumen de las últimas 10.", m(121)],
        ["Hay rankings nuevos por porcentaje de éxito y por misiones legendarias.", m(121)],
        ["Las misiones se asignan también a quien no abre la app, con una pasada diaria antes del partido.", m(121)],
      ]),
    ],
  },
  {
    version: "1.0.20",
    date: "2026-12-25",
    title: "Recordatorios y avisos de El Rajitas",
    summary: "Avisos para que no se te pase el pronóstico, las cartas ni la prensa.",
    items: [
      ...h("25 dic · Avisos", [
        ["Te recordamos el pronóstico del Humómetro antes del partido si aún no lo has hecho.", m(120)],
        ["Aviso al abrirse una campaña de cartas y una última llamada antes de que se cierre. La última llamada le llega a todo el mundo: nadie mira quién ha votado.", m(120)],
        ["Aviso con cada número de El Rajitas y cuando la prensa tiene preguntas para ti. Puedes silenciarlos en los ajustes de notificaciones («El Rajitas»).", m(120)],
      ]),
    ],
  },
  {
    version: "1.0.19",
    date: "2026-12-25",
    title: "Trofeos del Humómetro y de El Rajitas",
    summary: "26 trofeos secretos nuevos.",
    items: [
      ...h("25 dic · Trofeos", [
        ["26 trofeos secretos nuevos del Humómetro y de El Rajitas. Lo que ya habías conseguido aparece directamente en tu vitrina.", m(119)],
        ["Corrige los trofeos que comparan medias de tu carta para que no mezclen la escala antigua con la nueva.", m(119)],
      ]),
    ],
  },
  {
    version: "1.0.18",
    date: "2026-12-25",
    title: "Humómetro: ¿seré MVP?",
    summary: "Tu pronóstico incluye si crees que serás el MVP del partido.",
    items: [
      ...h("25 dic · Humómetro", [
        ["Al hacer tu pronóstico dices también si serás MVP. Se revela, junto a si lo fuiste, tras cerrar la votación. No cambia tu precisión ni tu contrato, y los pronósticos anteriores se quedan sin declarar.", m(118)],
      ]),
    ],
  },

  {
    version: "1.0.17",
    date: "2026-12-24",
    title: "Calendario automático y avisos",
    summary: "Arregla la actualización de partidos desde la web de la liga y la limpieza de dispositivos caducados.",
    items: [
      ...h("24 dic · Calendario", [
        ["Corrige la actualización automática del calendario y los resultados desde la web de la liga.", m(117)],
      ]),
      ...h("24 dic · Avisos", [
        ["Corrige el aviso de prueba: si un dispositivo había caducado, no se borraba de tu lista. Ahora se elimina.", m(117)],
      ]),
    ],
  },
  {
    version: "1.0.16",
    date: "2026-12-24",
    title: "Humómetro: primer pronóstico",
    summary: "Corrige que no apareciera el formulario del primer pronóstico.",
    items: [
      ...h("24 dic · Humómetro", [
        ["Corrige el formulario del Humómetro: quien aún no tenía pronóstico no lo veía y no podía hacer el primero.", []],
      ]),
    ],
  },

  {
    version: "1.0.15",
    date: "2026-12-24",
    title: "Corrección de avisos",
    summary: "Corrige la pausa del push y el barrido de avisos.",
    items: [
      ...h("24 dic · Notificaciones", [
        ["Corrige la pausa del push y el barrido: el panel de admin vuelve a poder pausar los avisos y el envío automático no falla.", m(116)],
      ]),
    ],
  },

  {
    version: "1.0.14",
    date: "2026-12-24",
    title: "Misiones v2",
    summary: "La dificultad de tu misión se adapta a tu historial y al rival.",
    items: [
      ...h("24 dic · Misiones", [
        ["Misiones v2: objetivos calculados con tu historial, la dificultad del rival según la clasificación y tu frecuencia habitual (solo la ves tú).", m(115)],
        ["Las misiones ya asignadas siguen como estaban: la v2 solo se aplica a los partidos nuevos.", m(115)],
      ]),
    ],
  },

  {
    version: "1.0.13",
    date: "2026-12-24",
    title: "El Rajitas semanal",
    summary: "El Rajitas pasa a ser un periódico con un número cada lunes.",
    items: [
      ...h("24 dic · Prensa", [
        ["Un ejemplar semanal con portada y noticias, hemeroteca con los números anteriores y las ediciones antiguas como «Archivo».", m(114)],
        ["Rueda de prensa del DT (El banquillo eléctrico) y respuestas de la zona mixta editables hasta el plazo.", m(114)],
        ["Admin: resolver semanas pendientes, ocultar ejemplares, elegir portada y moderar las respuestas del DT.", m(114)],
      ]),
    ],
  },

  {
    version: "1.0.12",
    date: "2026-12-24",
    title: "Notificaciones",
    summary: "Avisos push opcionales y bandeja interna.",
    items: [
      ...h("24 dic · Notificaciones", [
        ["Notificaciones push opcionales (al principio solo para admins) y bandeja en /notificaciones, con preferencias y gestión de dispositivos.", m(113)],
        ["Comunicados del admin y avisos de partido, votación, resultados, retos, misiones y Humómetro.", m(113)],
      ]),
    ],
  },

  {
    version: "1.0.11",
    date: "2026-12-24",
    title: "Cartas v2",
    summary: "Tu carta nace de la valoración de tus compañeros y evoluciona con tus partidos.",
    items: [
      ...h("24 dic · Cartas", [
        ["Valoración inicial de las cartas: cada jugador puntúa a sus compañeros atributo a atributo (o dice «No tengo criterio»). El envío es definitivo y anónimo; tu borrador se guarda solo en tu dispositivo.", m(112)],
        ["Las cartas evolucionan con tus notas, chapas y estadísticas de cada partido. Sin datos suficientes se muestra «Sin datos» o «provisional», nunca un 60 inventado.", m(112)],
        ["Elige qué carta se ve en tu perfil desde tu álbum, que ahora separa las ediciones FIFA (TOTW, Moments, Winter...) de las Originals.", m(112)],
      ]),
    ],
  },

  {
    version: "1.0.10",
    date: "2026-12-24",
    title: "El Humómetro",
    summary: "Pronostica tu nota, goles y asistencias y compara con la realidad.",
    items: [
      ...h("24 dic · Humómetro", [
        ["El Humómetro: antes de cada partido pronostica tu nota, goles y asistencias; se revela al cerrar la votación con etiquetas de humor, sesgo y precisión en tu perfil. No da ni quita dinero.", m(111)],
      ]),
    ],
  },

  { version: "1.0.9", date: "2026-12-23", title: "Correcciones de seguridad y reglas", summary: "Ajustes de misiones, trofeos y contrato.", items: [ ...h("23 dic · Correcciones", [ ["Correcciones de seguridad y reglas: la misión Aquí no pasa nadie se resuelve con el marcador público, Cristóbal Colón ya no exige Resurrección divina y el contrato no muestra la confianza a terceros.", m(110)], ]), ], },
{ version: "1.0.8", date: "2026-12-23", title: "Cada temporada empieza de cero", summary: "Valor de mercado, clasificación y forma se reinician con cada temporada.", items: [ ...h("23 dic · Temporadas", [ ["Al empezar una temporada nueva, el valor de mercado, la clasificación y la forma arrancan de cero; el histórico se conserva.", m(109)], ]), ], },
{ version: "1.0.7", date: "2026-12-23", title: "Forma del equipo y noticias de récords", summary: "El equipo también tiene termómetro.", items: [
  ...h("23 dic · Forma y prensa", [
    ["En el inicio verás la forma del equipo: últimos resultados (V/E/D), su estado (de «Disolución del club» a «Brasil del 70») y las rachas activas.", m(108)],
    ["El Rajitas publica cuando alguien bate un récord histórico y cuando un jugador entra en Modo Dios (85 de forma) o cae por debajo de 15. Los récords y formas de antes no generan noticias.", m(108)],
  ]),
] },
{ version: "1.0.6", date: "2026-12-23", title: "Trofeos secretos de retos, forma y récords", summary: "37 trofeos secretos nuevos por descubrir.", items: [ ...h("23 dic · Trofeos", [ ["37 trofeos secretos nuevos ligados a los retos entre jugadores, al estado de forma y a los récords históricos. Los de récords se pierden si te quitan el récord. Los que ya tuvieras ganados aparecen sin sobre.", m(107)], ]), ], },
{ version: "1.0.5", date: "2026-12-23", title: "Misiones de portero", summary: "Quien suele ponerse de portero puede recibir misiones pensadas para la portería.", items: [ ...h("23 dic · Misiones", [ ["Misiones de portero: si has jugado de portero en al menos 2 de tus 3 últimos partidos, a veces tu misión secreta será de portería (no encajar, parar un penalti, chapas Pulpo o Salvador...). Si ese día no juegas de portero, la misión se anula. Solo para partidos a partir de ahora.", m(106)], ]), ], },
{ version: "1.0.4", date: "2026-12-23", title: "Contrato del jugador", summary: "Cada jugador tiene un contrato ficticio, sin efectos reales, que se pone al día con sus partidos.", items: [ ...h("23 dic · Contrato", [ ["Contrato del jugador: un contrato ficticio, sin efectos reales, con rol y estado que se ponen al día con tus partidos, cláusula, historial y archivo por temporada. Sale en tu perfil y en el de los demás, y El Rajitas cuenta los cambios importantes.", m(105)], ]), ], },
  {
    version: "1.0.3",
    date: "2026-12-23",
    title: "Avisos de retos y misiones",
    summary: "La app te avisa cuando te retan, cuando responden a tu reto, cuando se resuelve y cuando tienes o terminas una misión secreta.",
    items: [
      ...h("23 dic · Avisos", [
        ["Avisos breves de retos (recibido, aceptado o rechazado, y resultado) y de misiones (tienes una misión, y si la cumpliste al desclasificarse). Nunca revelan cuál es tu misión antes de tiempo.", m(104)],
      ]),
    ],
  },
  {
    version: "1.0.2",
    date: "2026-12-23",
    title: "Fase C: temporadas, museo y objetivos",
    summary: "La temporada tiene fechas propias, premios del mes y de la temporada, una gala del vestuario y objetivos personales.",
    items: [
      ...h("23 dic · Fase C", [
        ["Temporadas con fechas que fija el admin: la app sabe cuál es la temporada actual y cuándo acaba.", m(98)],
        ["Premios del mes automáticos, como Mejor puntuación del mes y Paquete del mes, y muchos más. Los ves en la página de cada mes.", m(99)],
        ["Museo: premios automáticos de cada temporada, dos selecciones (Los 7 Magníficos y Los 7 Jinetes) y una galería de leyendas. El admin certifica la temporada al acabar.", m(100)],
        ["Gala del vestuario: votación anónima de premios. Cada voto es definitivo y los ganadores se revelan en la gala.", m(101)],
        ["Objetivos de temporada: 4 objetivos privados y un compromiso que eliges y firmas. Si lo cumples ganas valor de mercado; si lo fallas, pierdes la mitad. Se cobran al acabar la temporada, tras certificar el museo. Empiezan en 2026/27, sin contar lo anterior.", m(102)],
        ["**Trofeos de la Fase C.** 51 trofeos secretos nuevos: Museo y gala (Triplete, Dinastía, Renacimiento...), objetivos de temporada (Matrícula de honor, Hombre de palabra, Vendedor de humo...) y premios del mes (Trimestre perfecto, El mesías de Navidad, El Grinch...). Nuevas cartas especiales: Jugador y Paquete del mes, TOTS y WOTS, Futuras estrellas, Leyenda, Agente 007 y Balón de Oro (solo para el ganador de la gala). La prensa cubre ahora los premios del mes, la gala, la Galería de leyendas y los objetivos. Los premios de objetivos cuentan para tu valor, pero no para los récords de subida, las noticias de mercado ni los premios de mercado del mes y del Museo.", m(103)],
      ]),
    ],
  },
  {
    version: "1.0.1",
    date: "2026-12-23",
    title: "Fase B: química, cartas, misiones y prensa",
    summary: "Más vida alrededor del partido: quién se lleva bien con quién, tu carta de jugador, misiones secretas y un periódico del equipo.",
    items: [
      ...h("23 dic · Fase B", [
        ["Química y vestuario: ves con quién encajas mejor y cómo se mueve el vestuario.", m(93)],
        ["Cartas de jugador: tu media, tus atributos y una edición distinta según cómo rindes, con álbum para coleccionarlas.", m(94)],
        ["Las cartas ahora usan un diseño propio por rareza y por edición.", []],
        ["Misiones secretas: cada uno recibe retos privados, gana XP y hay un ranking de expedientes.", m(95)],
        ["Sala de prensa El Rajitas: noticias del equipo, reacciones y entrevistas.", m(96)],
        ["42 trofeos nuevos ligados a la química, las cartas, las misiones y la prensa. Los secretos siguen sin contarse.", m(97)],
      ]),
      ...h("22 dic · Revisión de seguridad", [
        ["Revisamos retos, rendimiento, partidos cancelados y récords y corregimos varios fallos. No cambia nada de lo que ves, solo va más fino y seguro.", []],
      ]),
      ...h("22 dic · Forma y récords", [
        ["Estado de forma: una etiqueta y una tendencia que dicen cómo vienes en tus últimos partidos.", m(91)],
        ["Libro de Récords: las mejores marcas del equipo y quién las tiene, con las veces que se han batido.", m(92)],
      ]),
      ...h("22 dic · Retos entre jugadores", [
        ["Puedes retar a otro jugador en un partido apostando euros de tu valor: gana el mejor en lo que elijáis (notas, goles, asistencias…). Hay ranking de retos y aviso cuando te retan.", m(90)],
      ]),
      ...h("22 dic · Partido cancelado", [
        ["Los partidos se pueden marcar como cancelados: no cuentan para nada y nadie puede votar ni apuntarse.", m(88)],
        ["El valor de mercado admite movimientos extra, como los de los retos.", m(89)],
      ]),
      { text: "Este historial se actualiza con cada versión nueva." },
    ],
  },
  {
    version: "1.0.0",
    date: "2026-12-21",
    title: "Primera versión completa",
    summary: "Todo lo construido desde el arranque, agrupado por etapas.",
    items: [
      ...h("21 dic · 86 trofeos nuevos", [
        ["Trofeos secretos y negativos, iconos en 3D y reglas por familias (rendimiento, asistencia, porteros, DT, votaciones, chapas y mercado).", m(86, 87)],
      ]),
      ...h("21 dic · Notas extremas y reacciones", [
        ["Reacciones con emoji a los comentarios anónimos, una por persona.", m(83)],
        ["La media ignora las notas desmedidas: se acotan para que un voto suelto no la hunda ni la dispare.", m(84)],
        ["Con el partido cerrado ves cómo se repartieron las notas de cada uno (sin saber quién las puso).", m(85)],
      ]),
      ...h("21 dic · Mercado base 100 y chapas", [
        ["El valor de mercado parte de 100 € y los estados cambian en consecuencia, hasta 31 niveles.", m(79, 80)],
        ["Puedes ver las notas individuales que recibiste en un partido.", m(81)],
        ["Nueva escala de estados del mercado, con anillo de color tipo carta.", m(82)],
      ]),
      ...h("21 dic · Mercado al día y temporada completa", [
        ["El partido se cierra solo cuando están todos los votos y la temporada dura hasta la última jornada.", m(72, 78)],
      ]),
      ...h("20 dic · Cierre automático y ranking en vivo", [
        ["Con la votación abierta, quien ya votó ve el resumen, la clasificación y los comentarios; también hay usuarios con punto.", m(68, 71)],
      ]),
      ...h("20 dic · Foto de perfil y mes por equipo", [
        ["Foto de perfil desde galería o cámara, Trozo del mes, valorar al equipo, chapa tortuga, «Capucha al bus» y -3 € por no venir.", m(66, 67)],
      ]),
      ...h("19-20 dic · Perfiles pendientes y posiciones", [
        ["Alineación sobre el campo, jugadores todavía sin cuenta, hasta 3 posiciones, mote @usuario y botones «Voy» y «No puedo ir».", m(59, 65)],
      ]),
      ...h("18 dic · Un premio por partido", [
        ["Un solo MVP, Dandy y ÑVP por partido, asistencias pendientes, resultados en vivo sin mínimo, invitaciones reutilizables y buzón con tickets.", m(54, 58)],
      ]),
      ...h("18 dic · Fuego amigo y resumen", [
        ["Chapa Fuego amigo, resumen del partido, trofeo de gol en propia, motivo de amarilla y posición favorita.", m(47, 53)],
      ]),
      ...h("18 dic · Endurecimiento", [
        ["Las asistencias exigen el informe del goleador, «sin respuesta» en la convocatoria, El Sinvergüenza y cierre de informes.", m(42, 46)],
      ]),
      ...h("17-18 dic · Valor de mercado y resultados en vivo", [
        ["Cada jugador tiene un valor en euros que sube y baja con sus partidos, y los resultados en vivo se actualizan cada 3 votos.", m(40, 41)],
      ]),
      ...h("17 dic · Trofeos de fútbol y MVP único", [
        ["Logros, goles por tipo, Rajador y un Wrapped mucho más completo.", m(33, 39)],
      ]),
      ...h("17 dic · Asistencias con destinatario y sobre de trofeo", [
        ["Se guarda quién asiste a quién, los dieces cuentan para trofeos y los trofeos nuevos llegan en un sobre animado.", m(29, 32)],
      ]),
      ...h("17 dic · Convocatoria de WhatsApp y titulares", [
        ["Titulares y portero, penaltis, faltas, chilenas, motivo de ausencia e importación de la convocatoria de WhatsApp (administradores).", m(25, 28)],
      ]),
      ...h("17 dic · Chapas múltiples y primeros trofeos", [
        ["Hasta 3 chapas por valoración, goles en propia, asistencias y 30 trofeos.", m(20, 23)],
      ]),
      ...h("16-17 dic · Informes, chapas y buzón", [
        ["Informe personal tras el partido (goles, tarjetas), catálogo de chapas, buzón de sugerencias y la chapa Vaya día.", [...m(14, 15), ...m(18, 19)]],
      ]),
      ...h("16-17 dic · Liga y comentarios", [
        ["Pestaña Liga y el apartado «Lo que dicen de ti».", m(16)],
      ]),
      ...h("16 dic · Inscripción y roles", [
        ["Te apuntas a los partidos, el administrador aprueba, hay jugadores, DT y espectadores, y la alineación queda fijada al empezar a votar.", m(11, 13)],
      ]),
      ...h("16 dic · Calendario y login", [
        ["Calendario completo de la liga y pantalla de entrada animada.", [...m(7), ...m(10)]],
      ]),
      ...h("16 dic · Arranque", [
        ["Entras con usuario y contraseña, valoras de -2 a 10 de forma anónima, ves notas, trofeos y la nota opcional del rival, y llega la primera «rajada».", [...m(1, 6), ...m(8, 9)]],
      ]),
    ],
  },
];
