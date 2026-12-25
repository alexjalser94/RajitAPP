// Cartas de jugador (0094): etiquetas y acabados puros. Los umbrales de rareza son los de card_params() (SQL manda;
// rarityOf solo se usa como respaldo y en tests).
export type Rarity = "carton" | "madera" | "bronce" | "plata" | "oro" | "oro_elite" | "galactico";

// dark = fondo claro (plata, oro, cartón): texto oscuro con halo claro; el resto, texto blanco con sombra.
export const RARITIES: readonly { key: Rarity; min: number; label: string; dark?: boolean }[] = [
  { key: "galactico", min: 95, label: "Galáctico" },
  { key: "oro_elite", min: 85, label: "Oro élite" },
  { key: "oro", min: 75, label: "Oro", dark: true },
  { key: "plata", min: 60, label: "Plata", dark: true },
  { key: "bronce", min: 50, label: "Bronce" },
  { key: "madera", min: 40, label: "Madera" },
  { key: "carton", min: 0, label: "Cartón", dark: true },
];

export const rarityOf = (overall: number): Rarity => (RARITIES.find((r) => overall >= r.min) ?? RARITIES[RARITIES.length - 1]).key;
export const rarityInfo = (k: string) => RARITIES.find((r) => r.key === k) ?? RARITIES[3];

export const FIELD_ATTRS = ["RIT", "TIR", "PAS", "REG", "DEF", "FIS"] as const;
export const GK_ATTRS = ["EST", "PAR", "SAQ", "REF", "VEL", "POS"] as const;
export const ATTR_LABELS: Record<string, string> = {
  RIT: "Ritmo", TIR: "Tiro", PAS: "Pase", REG: "Regate", DEF: "Defensa", FIS: "Físico",
  EST: "Estirada", PAR: "Paradas", SAQ: "Saque", REF: "Reflejos", VEL: "Velocidad", POS: "Posición",
};

// Ediciones especiales. soon = depende de Museo/mensuales/leyendas o fases futuras (no se desbloquea aún).
export const EDITIONS: readonly { key: string; label: string; emoji: string; how: string; soon?: boolean }[] = [
  { key: "mvp", label: "TOTW · Equipo de la semana", emoji: "🏆", how: "MVP de un partido" },
  { key: "nvp", label: "ÑVP", emoji: "🗑️", how: "¡Vaya día! de un partido" },
  { key: "dandy", label: "Dandy", emoji: "🎩", how: "Dandy de un partido" },
  { key: "modo_dios", label: "Modo Dios", emoji: "⚡", how: "Nota de 9 o más" },
  { key: "cono_oro", label: "Cono de Oro", emoji: "🔶", how: "5 ÑVP" },
  { key: "on_fire", label: "On Fire", emoji: "🔥", how: "Forma de 90 o más" },
  { key: "frozen", label: "Frozen", emoji: "🧊", how: "Forma por debajo de 15" },
  { key: "sinverguenza", label: "Sinvergüenza Edition", emoji: "🙈", how: "10 ausencias" },
  { key: "wallapop", label: "Road to Wallapop", emoji: "🏷️", how: "Valor por debajo de 25 €" },
  { key: "black_friday", label: "Black Friday", emoji: "📉", how: "Perder 10 € o más en una jornada" },
  { key: "winter", label: "Winter Wildcards", emoji: "❄️", how: "MVP en diciembre o enero" },
  { key: "moments", label: "Moments", emoji: "✨", how: "Nota de 9 o más o chilena" },
  { key: "redencion", label: "Redención", emoji: "🕊️", how: "De ÑVP a MVP en partidos seguidos" },
  { key: "heroe", label: "Héroe inesperado", emoji: "🦸", how: "MVP siendo de las 3 medias más bajas" },
  { key: "potm", label: "POTM", emoji: "📅", how: "Jugador del Mes" },
  { key: "wotm", label: "WOTM", emoji: "🥴", how: "Paquete del Mes" },
  { key: "tots", label: "TOTS", emoji: "🌟", how: "Los 7 Magníficos" },
  { key: "wots", label: "WOTS", emoji: "💩", how: "Los 7 Jinetes" },
  { key: "leyenda", label: "Icons · Leyenda", emoji: "🏛️", how: "Galería de leyendas del Museo" },
  { key: "futuras", label: "Futuras estrellas", emoji: "🌱", how: "Revelación anual" },
  { key: "balon_oro", label: "Balón de Oro", emoji: "🥇", how: "Ganador del Balón de Oro en la gala" },
  { key: "agente_007", label: "Agente 007", emoji: "🕵️", how: "7 misiones completadas" },
  { key: "headliners", label: "Headliners", emoji: "📰", how: "3 partidos seguidos de 7,5 o más con media de 8" },
  { key: "record_breaker", label: "Record Breaker", emoji: "📈", how: "Batir un récord de goles, asistencias o nota en un partido" },
  { key: "fantasy", label: "Fantasy del chino", emoji: "🥡", how: "Fantasy", soon: true },
];
// Ediciones FIFA activas en v2 (= card_params().v2.fifa); el resto son las «RajitAPP Originals».
export const FIFA_EDITIONS = ["mvp", "potm", "tots", "futuras", "winter", "moments", "leyenda", "headliners", "record_breaker"] as const;
export const editionFamily = (k: string): "fifa" | "originals" => ((FIFA_EDITIONS as readonly string[]).includes(k) ? "fifa" : "originals");
// Sin fuente de datos todavía (fases posteriores): solo se listan, sin fondo.
export const SOON_EDITIONS = ["TOTY", "Showdown", "Road to the Final", "Ones to Watch", "Birthday", "Rulebreakers", "Shapeshifters", "Heroes", "Flashback"];
export const editionInfo = (k: string) => EDITIONS.find((e) => e.key === k);

// Fondos WebP 512x768 en public/cartas. Clave de edición -> fichero cuando no coinciden.
const EDITION_FILES: Record<string, string> = {
  cono_oro: "cono_de_oro", sinverguenza: "sinverguenza_edition", wallapop: "road_to_wallapop", winter: "winter_wildcards",
  moments: "invencible", heroe: "heroe_inesperado", futuras: "futuras_estrellas", balon_oro: "balon_de_oro", fantasy: "fantasy_del_chino",
  headliners: "ultimate_paquete", record_breaker: "record_historico",
};
// Fondos sin edición todavía (fases futuras). No se usan aún.
export const SPARE_BACKGROUNDS = [
  "flashback", "fin_de_una_era", "resurreccion", "caida_del_imperio",
  "crisis_infinita", "montana_rusa", "futbolista_de_cristal", "se_busca",
].map((f) => `/cartas/especial/${f}.webp`);
export const rarityBackground = (k: string) => `/cartas/base/${rarityInfo(k).key}.webp`;
export const editionBackground = (k: string) => `/cartas/especial/${EDITION_FILES[k] ?? k}.webp`;

export type CardPoint = { match_id: string | null; jornada: number | null; played_on: string; overall: number };
export type CardStatus = "sin_datos" | "provisional" | "consolidada";
export type AttrStatus = "ok" | "provisional" | "none";
type Attrs = Record<string, number | null>;
export type CardDisplay = {
  edition: string; match_id: string; jornada: number | null; played_on: string; season: string;
  overall: number | null; rarity: Rarity | null; attrs: Attrs | null; gk: boolean; family: "fifa" | "originals"; legacy: boolean;
};
export type PlayerCard = {
  player_id: string; overall: number | null; rarity: Rarity | null; gk: boolean; attrs: Attrs | null;
  estimated: string[]; n: number; provisional: boolean; form?: number | null; max: number | null; min: number | null;
  history: CardPoint[];
  // v2 (0112); en v1 no vienen
  version?: 1 | 2; status?: CardStatus; attr_status?: Record<string, AttrStatus> | null; position?: string | null;
  initial?: number | null; delta_last?: number | null; recalibration_needed?: boolean; campaign_pending?: boolean;
  display?: CardDisplay | null; display_invalid?: boolean;
};
export type CardEdition = {
  edition: string; match_id: string; jornada: number | null; played_on: string; season: string;
  overall: number | null; rarity: Rarity | null; gk: boolean; attrs: Attrs | null;
  family?: "fifa" | "originals"; legacy?: boolean; visible?: boolean;
};
export type CardAlbum = { editions: CardEdition[]; pending: string[] };

/** Pesos por posición (% de la media A), solo para mostrar; el cálculo vive en card_params().v2. */
export const CARD_WEIGHTS: Record<"DEF" | "MED" | "DEL" | "POR", Record<string, number>> = {
  DEF: { RIT: 15, TIR: 5, PAS: 15, REG: 5, DEF: 40, FIS: 20 },
  MED: { RIT: 15, TIR: 10, PAS: 30, REG: 25, DEF: 10, FIS: 10 },
  DEL: { RIT: 20, TIR: 35, PAS: 10, REG: 20, DEF: 5, FIS: 10 },
  POR: { EST: 25, PAR: 30, SAQ: 10, REF: 20, VEL: 5, POS: 10 },
};

/** Atributos en orden fijo. v1 sin datos = 60; v2 (version 2) sin datos = null («—»), nunca inventa 60. */
export function cardAttrs(c: Pick<PlayerCard, "gk" | "attrs" | "version">) {
  return (c.gk ? GK_ATTRS : FIELD_ATTRS).map((k) => {
    const v = c.attrs?.[k];
    return { key: k, value: v == null ? (c.version === 2 ? null : 60) : Math.round(Number(v)) };
  });
}

/** Comparación por atributo; null si una es de portero y la otra de campo; diff null si falta algún dato. */
export function compareCards(a: Pick<PlayerCard, "gk" | "attrs" | "version">, b: Pick<PlayerCard, "gk" | "attrs" | "version">) {
  if (a.gk !== b.gk) return null;
  const bv = cardAttrs(b);
  return cardAttrs(a).map((x, i) => ({ key: x.key, a: x.value, b: bv[i].value, diff: x.value == null || bv[i].value == null ? null : x.value - bv[i].value }));
}

/** Borrador de valoración: clave ausente = sin elegir; null = «No tengo criterio» explícito; número = puntuación. */
export type VoteDraft = Record<string, number | null>;
/** Lista para enviar: las 6 claves de la familia elegidas, enteros 0-99 o «no sé» (= card_vote). */
export function voteReady(draft: VoteDraft, family: "field" | "gk") {
  return (family === "gk" ? GK_ATTRS : FIELD_ATTRS).every((k) => {
    if (!Object.hasOwn(draft, k)) return false;
    const v = draft[k];
    return v === null || (Number.isInteger(v) && v >= 0 && v <= 99);
  });
}
