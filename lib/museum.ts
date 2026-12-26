// Museo (0147) y Gala del vestuario (0101): claves, nombres y textos. Las claves deben coincidir con
// museum_params() (fame/shame/legends) y gala_params() (keys/shame); lo comprueba lib/museum.test.mjs.

export type Person = { player_id: string; display_name: string; avatar_path: string | null };
export type AwardItem = {
  key: string;
  source: "auto" | "vote";
  sort: number;
  shame: boolean;
  revealed: boolean;
  nominees?: Person[];
  winners?: Person[];
  deserted?: boolean;
  metric?: number;
  /** Euros que mueve al terminar la gala (0148); solo revelado y si no es 0. */
  pay?: number;
  speeches?: { player_id: string; display_name: string; body: string; hidden?: boolean }[];
};
export type GalaStatus = "scheduled" | "voting" | "counting" | "ready" | "live" | "finished";
export type MuseumSeason = { season_id: number; label: string; certified: boolean; published: boolean; gala_status: GalaStatus | null };
export type GalaState = { season_id: number; label: string; status: GalaStatus; closes_at: string; items: AwardItem[]; current: string | null };
/** season_balance (0148): before + total + floor = after; null hasta que termina la gala. */
export type SeasonBalance = {
  player_id: string;
  display_name: string;
  before: number;
  awards: { key: string; delta: number }[];
  total: number;
  floor: number;
  after: number;
}[];
export type LegendRow = {
  key: string;
  shame: boolean;
  /** null en las especiales (0152). */
  threshold: number | null;
  special?: boolean;
  holders: { player_id: string; display_name: string; avatar_path: string | null; value: number; match_id: string; played_on: string }[];
};

/** player_showcase (0152): solo premios revelados; positive/negative sin selecciones ni mensuales. */
export type Showcase = {
  positive: number;
  negative: number;
  featured: { season_id: number; label: string; key: string } | null;
  awards: { season_id: number; label: string; key: string; source: "auto" | "vote"; shame: boolean; shared: boolean; metric?: number; pay?: number }[];
  nominations: { season_id: number; label: string; key: string; shame: boolean }[];
  legends: { key: string; shame: boolean; played_on: string | null }[];
  monthly: { month: string; key: string; shame: boolean }[];
  balance: { season_id: number; label: string; total: number }[];
};
export type Ranking = { key: string; monthly: boolean; rows: (Person & { value: number; rank: number })[] };

type Def = { label: string; emoji: string; unit?: string; question?: string };

// Premios automáticos (79) y votados (21).
export const AWARDS: Record<string, Def> = {
  balon_oro: { label: "Balón de Oro", emoji: "🥇", unit: "pts" },
  balon_plata: { label: "Balón de Plata", emoji: "🥈", unit: "pts" },
  balon_bronce: { label: "Balón de Bronce", emoji: "🥉", unit: "pts" },
  bota_oro: { label: "Bota de Oro", emoji: "👟", unit: "goles" },
  guante_seda: { label: "Guante de Seda", emoji: "🧤", unit: "asist." },
  rey_mvp: { label: "Rey del Partido", emoji: "👑", unit: "MVP" },
  dandy_oro: { label: "Dandy de Oro", emoji: "🎩", unit: "Dandy" },
  el_diamante: { label: "El Diamante", emoji: "💎", unit: "€" },
  el_regular: { label: "Regular de la Temporada", emoji: "📏", unit: "%" },
  el_incondicional: { label: "Incondicional", emoji: "🫡", unit: "%" },
  fair_play: { label: "Fair Play", emoji: "🤝", unit: "pts de tarjeta por partido" },
  pizarra_oro: { label: "Pizarra de Oro", emoji: "📋", unit: "pts" },
  iman_oro: { label: "Imán de Oro", emoji: "🧲", unit: "chapas" },
  revelacion: { label: "Revelación de la Temporada", emoji: "🌱", unit: "de nota media" },
  los_7_magnificos: { label: "Los 7 Magníficos", emoji: "✨" },
  balon_plomo: { label: "Balón de Plomo", emoji: "🪨", unit: "pts" },
  balon_madera: { label: "Balón de Madera", emoji: "🪵", unit: "pts" },
  balon_carton: { label: "Balón de Cartón", emoji: "📦", unit: "pts" },
  cono_oro: { label: "Cono de Oro", emoji: "🚧", unit: "ÑVP" },
  wallapop: { label: "Wallapop", emoji: "🏷️", unit: "€" },
  ruleta_rusa: { label: "Ruleta Rusa", emoji: "🟥", unit: "pts de tarjeta" },
  iman_mierda: { label: "Imán de Mierda", emoji: "💩", unit: "chapas" },
  pizarra_carton: { label: "Pizarra de Cartón", emoji: "🗒️", unit: "pts" },
  fraude_anual: { label: "Fichaje Fraudulento", emoji: "🤡", unit: "de nota media" },
  los_7_jinetes: { label: "Los 7 Jinetes del Apocalipsis", emoji: "🐎" },
  pelotazo_anual: { label: "El Pelotazo", emoji: "📈", unit: "€" },
  crack_temporada: { label: "Crack de la Temporada", emoji: "📉", unit: "€" },
  calientabanquillos: { label: "Calientabanquillos", emoji: "🪑", unit: "suplencias" },
  carnicero_ano: { label: "Carnicero", emoji: "🪓", unit: "rojas por patada" },
  bocazas: { label: "Bocazas", emoji: "🤬", unit: "rojas por hablar" },
  agente_doble_ano: { label: "Agente Doble", emoji: "🕵️", unit: "goles en propia" },
  punto_fuga: { label: "Punto de Fuga", emoji: "🎯", unit: "penaltis fallados" },
  el_generoso: { label: "El Generoso", emoji: "🎁", unit: "penaltis cometidos" },
  intermitente: { label: "Intermitente", emoji: "💡", unit: "de desviación" },
  killer_oro: { label: "Killer de Oro", emoji: "🔪", unit: "chapas" },
  mago_oro: { label: "Mago de Oro", emoji: "🪄", unit: "chapas" },
  muro_oro: { label: "Muro de Oro", emoji: "🧱", unit: "chapas" },
  guardiola_oro: { label: "Guardiola de Oro", emoji: "🧠", unit: "chapas" },
  pulmon_oro: { label: "Pulmón de Oro", emoji: "🫁", unit: "chapas" },
  mesias: { label: "Mesías", emoji: "🛟", unit: "chapas" },
  companero_ideal: { label: "Compañero Ideal", emoji: "🫂", unit: "chapas" },
  pulpo_oro: { label: "Pulpo de Oro", emoji: "🐙", unit: "chapas" },
  manos_oro: { label: "Manos de Oro", emoji: "🧤", unit: "chapas" },
  animador_ano: { label: "Animador del Año", emoji: "📣", unit: "chapas" },
  mediocentro_decorativo: { label: "Mediocentro Decorativo", emoji: "🪴", unit: "chapas" },
  bota_hormigon: { label: "Bota de Hormigón", emoji: "🥾", unit: "chapas" },
  coladero_oro: { label: "Coladero de Oro", emoji: "🕳️", unit: "chapas" },
  fantasma_oro: { label: "Fantasma de Oro", emoji: "👻", unit: "chapas" },
  escopeta_oro: { label: "Escopeta de Oro", emoji: "🎪", unit: "chapas" },
  bateria_chino: { label: "Batería del Chino", emoji: "🪫", unit: "chapas" },
  guante_mantequilla: { label: "Guante de Mantequilla", emoji: "🧈", unit: "chapas" },
  bocachancla_oro: { label: "Bocachancla de Oro", emoji: "🩴", unit: "chapas" },
  mecha_oro: { label: "Mecha de Oro", emoji: "🧨", unit: "chapas" },
  desastre_ano: { label: "Desastre del Año", emoji: "🌋", unit: "chapas" },
  hombre_moda_ano: { label: "Hombre de Moda", emoji: "🕺", unit: "de forma media" },
  congelado_ano: { label: "Congelado", emoji: "🧊", unit: "de forma media" },
  fenix_forma: { label: "Ave Fénix de la Forma", emoji: "🔥", unit: "de forma" },
  titanic_forma: { label: "Titanic de la Forma", emoji: "🚢", unit: "de forma" },
  metronomo: { label: "Metrónomo", emoji: "🎼", unit: "de variación" },
  montana_rusa: { label: "Montaña Rusa", emoji: "🎢", unit: "de variación" },
  milagro_forma: { label: "Milagro de la Forma", emoji: "🙏", unit: "sobre su nivel" },
  enchufado: { label: "Eterno Enchufado", emoji: "🔌", unit: "partidos seguidos" },
  paciente_cronico: { label: "Paciente Crónico", emoji: "🤒", unit: "partidos seguidos" },
  campeon_retos: { label: "Campeón de Retos", emoji: "⚔️", unit: "retos ganados" },
  diana_retos: { label: "Diana de la Temporada", emoji: "🎯", unit: "retos perdidos" },
  cara_a_cara: { label: "Cara a Cara", emoji: "🤺", unit: "%" },
  agente_ano: { label: "Agente del Año", emoji: "🕶️", unit: "XP" },
  agente_practicas: { label: "Agente en Prácticas", emoji: "🔰", unit: "%" },
  maestro_legendarias: { label: "Maestro de las Legendarias", emoji: "🌟", unit: "misiones" },
  coleccionista_ano: { label: "Coleccionista del Año", emoji: "🗄️", unit: "trofeos" },
  carta_oro: { label: "Carta de Oro", emoji: "🃏", unit: "de media" },
  carta_carton: { label: "Carta de Cartón", emoji: "📭", unit: "de media" },
  album_ano: { label: "Álbum de Panini", emoji: "📔", unit: "ediciones" },
  portada_ano: { label: "Rey de la Portada", emoji: "📰", unit: "portadas" },
  oraculo_ano: { label: "Oráculo del Año", emoji: "🔮", unit: "de error medio" },
  humo_ano: { label: "Humo del Año", emoji: "🌫️", unit: "de error medio" },
  matricula_honor: { label: "Matrícula de Honor", emoji: "🎓", unit: "objetivos" },
  repetidor_ano: { label: "Repetidor del Año", emoji: "📕", unit: "objetivos" },
  rey_records: { label: "Rey de los Récords", emoji: "📜", unit: "récords" },
  infravalorado: { label: "Infravalorado", emoji: "💡", question: "¿Quién merece mejores notas de las que recibe?" },
  capitan_sin_brazalete: { label: "Capitán sin Brazalete", emoji: "🧭", question: "¿Quién tira del equipo sin ser el capitán?" },
  companero_perfecto: { label: "Compañero Perfecto", emoji: "🫂", question: "¿Con quién da gusto compartir vestuario?" },
  sacrificado: { label: "Sacrificado", emoji: "🛡️", question: "¿Quién se deja todo por el equipo aunque no luzca?" },
  alma_vestuario: { label: "Alma del Vestuario", emoji: "🔥", question: "¿Quién aporta mejor ambiente?" },
  fichaje_sonado: { label: "Fichaje Soñado", emoji: "🤩", question: "¿A quién elegirías primero?" },
  showman: { label: "Showman", emoji: "🎪", question: "¿Quién protagoniza los mejores momentos?" },
  leyenda_temporada: { label: "Leyenda de la Temporada", emoji: "🗿", question: "¿Quién merece pasar a la historia?" },
  rey_del_humo: { label: "Rey del Humo", emoji: "💨", question: "¿Quién promete mucho y luego se queda en nada?" },
  var_humano: { label: "VAR Humano", emoji: "📺", question: "¿Quién protesta cada jugada como si fuera el árbitro?" },
  balon_es_mio: { label: "El Balón es Mío", emoji: "🙅", question: "¿Quién no la pasa ni a su madre?" },
  excusas: { label: "Premio Excusas", emoji: "🗯️", question: "¿Quién tiene siempre una excusa preparada?" },
  sobrevalorado: { label: "Sobrevalorado", emoji: "🎈", question: "¿Quién recibe más reconocimiento del que merece?" },
  entrenador_sin_licencia: { label: "Entrenador sin Licencia", emoji: "📢", question: "¿Quién da más instrucciones sin ser DT?" },
  ultimo_elegido: { label: "Último Elegido", emoji: "🚶", question: "¿A quién elegirías el último en un equipo?" },
  messi_calentamiento: { label: "Messi del Calentamiento", emoji: "🐐", question: "¿Quién promete mucho y luego desaparece?" },
  guardiola_bar: { label: "Guardiola del Bar", emoji: "🍺", question: "¿Quién analiza más desde fuera?" },
  youtube_fc: { label: "Youtube FC", emoji: "🎥", question: "¿Quién intenta trucos sin éxito?" },
  fichaje_de_su_padre: { label: "Fichaje de su Padre", emoji: "👨‍👦", question: "¿Quién parece jugar por enchufe?" },
  cristiano_mercadillo: { label: "Cristiano del Mercadillo", emoji: "🕶️", question: "¿Quién tiene más confianza que talento?" },
  premio_retirate: { label: "Premio Retírate", emoji: "🏳️", question: "¿Quién ha tenido la temporada más desastrosa?" },
};

export const GALA_KEYS = [
  "infravalorado", "capitan_sin_brazalete", "companero_perfecto", "sacrificado", "alma_vestuario", "fichaje_sonado",
  "showman", "leyenda_temporada",
  "rey_del_humo", "var_humano", "balon_es_mio", "excusas", "sobrevalorado", "entrenador_sin_licencia", "ultimo_elegido",
  "messi_calentamiento", "guardiola_bar", "youtube_fc", "fichaje_de_su_padre", "cristiano_mercadillo", "premio_retirate",
] as const;

// Bloques del presentador, en el orden en que los deja `sort`: el final cierra con Plomo y Oro (museum_params().finale).
export const GALA_FINALE = [
  "los_7_magnificos", "los_7_jinetes", "balon_carton", "balon_madera", "balon_bronce", "balon_plata", "balon_plomo", "balon_oro",
];
export const galaBlock = (i: Pick<AwardItem, "key" | "source">) =>
  i.source === "vote" ? "Premios del vestuario" : GALA_FINALE.includes(i.key) ? "Gran final" : "Premios de la temporada";

export const LEGENDS: Record<string, Def> = {
  leyenda_club: { label: "Leyenda del club", emoji: "🏛️", unit: "partidos" },
  bicentenario: { label: "Bicentenario", emoji: "🎖️", unit: "partidos" },
  centenario_gol: { label: "Centenario de goles", emoji: "⚽", unit: "goles" },
  maestro_pase: { label: "Maestro del pase", emoji: "🅰️", unit: "asist." },
  elegido_eterno: { label: "Elegido eterno", emoji: "👑", unit: "MVP" },
  dandy_legendario: { label: "Dandy legendario", emoji: "🎩", unit: "Dandy" },
  leyenda_banquillo: { label: "Leyenda del banquillo", emoji: "📋", unit: "victorias de DT" },
  dinastia_oro: { label: "Dinastía de oro", emoji: "🥇", unit: "Balones de Oro" },
  patrimonio_club: { label: "Patrimonio del club", emoji: "🏠", unit: "temporadas" },
  inmortal: { label: "Inmortal", emoji: "♾️", unit: "premios distintos" },
  cono_honorifico: { label: "Cono honorífico", emoji: "🚧", unit: "ÑVP" },
  patrimonio_fracaso: { label: "Patrimonio del fracaso", emoji: "🪨", unit: "Balones de Plomo" },
  antifutbolista: { label: "Antifutbolista", emoji: "💩", unit: "chapas negativas" },
  agente_doble: { label: "Agente doble", emoji: "🕵️", unit: "goles en propia" },
  enemigo_penalti: { label: "Enemigo del penalti", emoji: "🎯", unit: "penaltis fallados" },
  carnicero: { label: "Carnicero", emoji: "🪓", unit: "rojas por patada" },
  maldicion_eterna: { label: "Maldición eterna", emoji: "🧿", unit: "premios distintos" },
  // Especiales (legend_special_rows, 0152): sin umbral.
  doble_nacionalidad: { label: "Doble nacionalidad", emoji: "🛂", unit: "Balón de Oro y de Plomo en temporadas distintas" },
  ave_fenix_balones: { label: "Ave Fénix de los Balones", emoji: "🐦‍🔥", unit: "del Plomo al Oro en temporadas seguidas" },
  caida_imperio: { label: "Caída del Imperio", emoji: "🏚️", unit: "del Oro al Plomo en temporadas seguidas" },
  fundador: { label: "Fundador", emoji: "📜", unit: "participó en la primera temporada" },
};

// Rankings históricos (palmares_rankings, 0152), en el orden de la función.
export const RANKINGS: Record<string, { label: string; unit: string }> = {
  laureados: { label: "Más laureados", unit: "premios positivos" },
  condenados: { label: "Más condenados", unit: "premios negativos" },
  rey_museo: { label: "Rey del Museo", unit: "Balones de Oro" },
  emperador_cono: { label: "Emperador del Cono", unit: "Balones de Plomo" },
  coleccionista: { label: "Coleccionista", unit: "premios distintos" },
  inmortal: { label: "Camino a Inmortal", unit: "premios positivos distintos" },
  acaparador: { label: "Acaparador", unit: "premios en una gala" },
  dinastia: { label: "Dinastía", unit: "temporadas con el mismo premio" },
  eterno_nominado: { label: "Eterno nominado", unit: "nominaciones sin ganar" },
  gloria_miseria: { label: "Gloria y miseria", unit: "premios de cada signo, como mínimo" },
  mes_laureados: { label: "Más laureados del mes", unit: "premios mensuales positivos" },
  mes_condenados: { label: "Más condenados del mes", unit: "premios mensuales negativos" },
};

const norm = (s: string) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
/** Buscador del Museo: cada palabra debe estar en la temporada, el premio o sus ganadores. Solo premios revelados. */
export function matchesAward(i: AwardItem, season: string, q: string) {
  if (!i.revealed) return false;
  const hay = norm([season, awardDef(i.key).label, ...(i.winners ?? []).map((w) => w.display_name)].join(" "));
  return norm(q).split(/\s+/).filter(Boolean).every((w) => hay.includes(w));
}

// Momentos inolvidables (0153): las claves votadas deben coincidir con museum_moment_params() y el CHECK de museum_moments.
export type MomentStatus = "proposals" | "voting" | "counting" | "closed";
export type Moment = {
  id: string;
  body: string;
  mine: boolean;
  author: string;
  match_id: string | null;
  match: string | null;
  played_on: string | null;
  players: Person[];
  /** Revisión de la propuesta (0156): solo la recibe el admin, y aprobar la exige. */
  rev?: string;
  /** Solo para su autor y el admin. */
  status?: "pending" | "approved" | "rejected";
  winner?: boolean;
};
export type SeasonMoments = {
  season_id: number;
  label: string;
  status: MomentStatus;
  certified: boolean;
  closes_at: string | null;
  can_vote: boolean;
  auto: { key: "noche_magica" | "tragedia"; match_id: string; opponent: string; played_on: string; goals_for: number; goals_against: number }[];
  categories: { key: string; voted?: boolean; deserted?: boolean; moments: Moment[] }[];
  matches: { id: string; opponent: string; played_on: string }[];
  people: Person[];
};
export const MOMENT_MAX = 300;
export const MOMENTS: Record<string, { label: string; emoji: string; hint: string }> = {
  gol_siglo: { label: "Gol del Siglo", emoji: "🚀", hint: "El gol que contaremos a los nietos" },
  cantada_siglo: { label: "Cantada del Siglo", emoji: "🧤", hint: "El error que nadie olvida" },
  remontada: { label: "Remontada", emoji: "🔄", hint: "Cuando todo estaba perdido" },
  atraco: { label: "Atraco", emoji: "🥷", hint: "En clave de humor, sin acusar a nadie" },
  milagro: { label: "Milagro", emoji: "🙏", hint: "Lo que no tenía explicación" },
  desastre_tactico: { label: "Desastre Táctico", emoji: "🧩", hint: "El plan que salió al revés" },
  frase_ano: { label: "Frase del Año", emoji: "💬", hint: "Una frase real, tal como se dijo" },
  rajada_ano: { label: "Rajada del Año", emoji: "🎙️", hint: "Con permiso de quien la soltó" },
  excusa_ano: { label: "Excusa del Año", emoji: "🗯️", hint: "La mejor para no venir o para fallar" },
  fallo_ano: { label: "Fallo del Año", emoji: "🤦", hint: "A puerta vacía, por ejemplo" },
  momento_rajitas: { label: "Momento Rajitas", emoji: "❤️", hint: "El que resume la temporada" },
};

export const SPEECH_MAX = 500;

export const GALA_STATUS: Record<GalaStatus, string> = {
  scheduled: "Votación programada",
  voting: "Votación abierta",
  counting: "Recuento pendiente",
  ready: "Lista para la gala",
  live: "Gala en directo",
  finished: "Gala terminada",
};

export const awardDef = (key: string): Def => AWARDS[key] ?? { label: key, emoji: "🏆" };

// Valor público del ganador (solo premios automáticos revelados).
export function fmtMetric(key: string, v: number | undefined) {
  if (v === undefined || v === null) return "";
  const unit = awardDef(key).unit;
  const n = Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 });
  return unit === "€" ? `${n} €` : unit === "%" ? `${n} %` : unit ? `${n} ${unit}` : n;
}
