// Museo (0100) y Gala del vestuario (0101): claves, nombres y textos. Las claves deben coincidir con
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
  speeches?: { player_id: string; display_name: string; body: string; hidden?: boolean }[];
};
export type GalaStatus = "scheduled" | "voting" | "counting" | "ready" | "live" | "finished";
export type MuseumSeason = { season_id: number; label: string; certified: boolean; published: boolean; gala_status: GalaStatus | null };
export type GalaState = { season_id: number; label: string; status: GalaStatus; closes_at: string; items: AwardItem[]; current: string | null };
export type LegendRow = {
  key: string;
  shame: boolean;
  threshold: number;
  holders: { player_id: string; display_name: string; avatar_path: string | null; value: number; match_id: string; played_on: string }[];
};

type Def = { label: string; emoji: string; unit?: string; question?: string };

// Premios automáticos (25) y votados (8).
export const AWARDS: Record<string, Def> = {
  balon_oro: { label: "Balón de Oro", emoji: "🥇", unit: "pts" },
  balon_plata: { label: "Balón de Plata", emoji: "🥈", unit: "pts" },
  balon_bronce: { label: "Balón de Bronce", emoji: "🥉", unit: "pts" },
  bota_oro: { label: "Bota de Oro", emoji: "👟", unit: "goles" },
  guante_seda: { label: "Guante de Seda", emoji: "🧤", unit: "asist." },
  rey_mvp: { label: "El Elegido", emoji: "👑", unit: "MVP" },
  dandy_oro: { label: "Dandy de Oro", emoji: "🎩", unit: "Dandy" },
  el_diamante: { label: "El Diamante", emoji: "💎", unit: "€" },
  el_regular: { label: "El Regular", emoji: "📏", unit: "%" },
  el_incondicional: { label: "El Incondicional", emoji: "🫡", unit: "%" },
  fair_play: { label: "Fair Play", emoji: "🤝", unit: "pts de tarjeta" },
  pizarra_oro: { label: "Pizarra de Oro", emoji: "📋", unit: "nota" },
  iman_oro: { label: "Imán de Oro", emoji: "🧲", unit: "chapas" },
  revelacion: { label: "Futbolista Revelación", emoji: "🌱", unit: "pts" },
  los_7_magnificos: { label: "Los 7 Magníficos", emoji: "✨" },
  balon_plomo: { label: "Balón de Plomo", emoji: "🪨", unit: "pts" },
  balon_madera: { label: "Balón de Madera", emoji: "🪵", unit: "pts" },
  balon_carton: { label: "Balón de Cartón", emoji: "📦", unit: "pts" },
  cono_oro: { label: "Cono de Oro", emoji: "🚧", unit: "ÑVP" },
  wallapop: { label: "Wallapop", emoji: "🏷️", unit: "€" },
  ruleta_rusa: { label: "Ruleta Rusa", emoji: "🟥", unit: "pts de tarjeta" },
  iman_mierda: { label: "Imán de Mierda", emoji: "💩", unit: "chapas" },
  pizarra_carton: { label: "Pizarra de Cartón", emoji: "🗒️", unit: "nota" },
  fraude_anual: { label: "Fichaje Fraudulento del año", emoji: "🤡", unit: "pts" },
  los_7_jinetes: { label: "Los 7 Jinetes del Apocalipsis", emoji: "🐎" },
  infravalorado: { label: "Infravalorado", emoji: "💡", question: "¿Quién merece mejores notas de las que recibe?" },
  capitan_sin_brazalete: { label: "Capitán sin Brazalete", emoji: "🧭", question: "¿Quién tira del equipo sin ser el capitán?" },
  companero_perfecto: { label: "Compañero Perfecto", emoji: "🫂", question: "¿Con quién da gusto compartir vestuario?" },
  sacrificado: { label: "Sacrificado", emoji: "🛡️", question: "¿Quién se deja todo por el equipo aunque no luzca?" },
  rey_del_humo: { label: "Rey del Humo", emoji: "💨", question: "¿Quién promete mucho y luego se queda en nada?" },
  var_humano: { label: "VAR Humano", emoji: "📺", question: "¿Quién protesta cada jugada como si fuera el árbitro?" },
  balon_es_mio: { label: "El Balón es Mío", emoji: "🙅", question: "¿Quién no la pasa ni a su madre?" },
  excusas: { label: "Premio Excusas", emoji: "🗯️", question: "¿Quién tiene siempre una excusa preparada?" },
};

export const GALA_KEYS = [
  "infravalorado", "capitan_sin_brazalete", "companero_perfecto", "sacrificado",
  "rey_del_humo", "var_humano", "balon_es_mio", "excusas",
] as const;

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
