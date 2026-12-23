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
  { key: "mvp", label: "MVP", emoji: "🏆", how: "MVP de un partido" },
  { key: "nvp", label: "ÑVP", emoji: "🗑️", how: "¡Vaya día! de un partido" },
  { key: "dandy", label: "Dandy", emoji: "🎩", how: "Dandy de un partido" },
  { key: "modo_dios", label: "Modo Dios", emoji: "⚡", how: "Nota de 9 o más" },
  { key: "cono_oro", label: "Cono de Oro", emoji: "🔶", how: "5 ÑVP" },
  { key: "on_fire", label: "On Fire", emoji: "🔥", how: "Forma de 90 o más" },
  { key: "frozen", label: "Frozen", emoji: "🧊", how: "Forma por debajo de 15" },
  { key: "sinverguenza", label: "Sinvergüenza Edition", emoji: "🙈", how: "10 ausencias" },
  { key: "wallapop", label: "Road to Wallapop", emoji: "🏷️", how: "Valor por debajo de 25 €" },
  { key: "black_friday", label: "Black Friday", emoji: "📉", how: "Perder 10 € o más en una jornada" },
  { key: "winter", label: "Winter Wildcards", emoji: "❄️", how: "MVP en diciembre" },
  { key: "redencion", label: "Redención", emoji: "🕊️", how: "De ÑVP a MVP en partidos seguidos" },
  { key: "heroe", label: "Héroe inesperado", emoji: "🦸", how: "MVP siendo de las 3 medias más bajas" },
  { key: "potm", label: "POTM", emoji: "📅", how: "Jugador del Mes" },
  { key: "wotm", label: "WOTM", emoji: "🥴", how: "Paquete del Mes" },
  { key: "tots", label: "TOTS", emoji: "🌟", how: "Los 7 Magníficos" },
  { key: "wots", label: "WOTS", emoji: "💩", how: "Los 7 Jinetes" },
  { key: "leyenda", label: "Leyenda", emoji: "🏛️", how: "Galería de leyendas del Museo" },
  { key: "futuras", label: "Futuras estrellas", emoji: "🌱", how: "Revelación anual" },
  { key: "balon_oro", label: "Balón de Oro", emoji: "🥇", how: "Ganador del Balón de Oro en la gala" },
  { key: "agente_007", label: "Agente 007", emoji: "🕵️", how: "7 misiones completadas" },
  { key: "fantasy", label: "Fantasy del chino", emoji: "🥡", how: "Fantasy", soon: true },
];
export const editionInfo = (k: string) => EDITIONS.find((e) => e.key === k);

// Fondos WebP 512x768 en public/cartas. Clave de edición -> fichero cuando no coinciden.
const EDITION_FILES: Record<string, string> = {
  cono_oro: "cono_de_oro", sinverguenza: "sinverguenza_edition", wallapop: "road_to_wallapop", winter: "winter_wildcards",
  heroe: "heroe_inesperado", futuras: "futuras_estrellas", balon_oro: "balon_de_oro", fantasy: "fantasy_del_chino",
};
// Fondos sin edición todavía (fases futuras). No se usan aún.
export const SPARE_BACKGROUNDS = [
  "flashback", "record_historico", "fin_de_una_era", "resurreccion", "caida_del_imperio", "invencible",
  "crisis_infinita", "montana_rusa", "futbolista_de_cristal", "se_busca", "ultimate_paquete",
].map((f) => `/cartas/especial/${f}.webp`);
export const rarityBackground = (k: string) => `/cartas/base/${rarityInfo(k).key}.webp`;
export const editionBackground = (k: string) => `/cartas/especial/${EDITION_FILES[k] ?? k}.webp`;

export type CardPoint = { match_id: string; jornada: number | null; played_on: string; overall: number };
export type PlayerCard = {
  player_id: string; overall: number; rarity: Rarity; gk: boolean; attrs: Record<string, number> | null;
  estimated: string[]; n: number; provisional: boolean; form: number | null; max: number | null; min: number | null;
  history: CardPoint[];
};
export type CardEdition = {
  edition: string; match_id: string; jornada: number | null; played_on: string; season: string;
  overall: number; rarity: Rarity; gk: boolean; attrs: Record<string, number> | null;
};
export type CardAlbum = { editions: CardEdition[]; pending: string[] };

/** Atributos de una carta en orden fijo; sin datos = 60. */
export function cardAttrs(c: Pick<PlayerCard, "gk" | "attrs">) {
  return (c.gk ? GK_ATTRS : FIELD_ATTRS).map((k) => ({ key: k, value: Math.round(Number(c.attrs?.[k] ?? 60)) }));
}

/** Comparación por atributo; null si una es de portero y la otra de campo (no se mezclan). */
export function compareCards(a: Pick<PlayerCard, "gk" | "attrs">, b: Pick<PlayerCard, "gk" | "attrs">) {
  if (a.gk !== b.gk) return null;
  const bv = cardAttrs(b);
  return cardAttrs(a).map((x, i) => ({ key: x.key, a: x.value, b: bv[i].value, diff: x.value - bv[i].value }));
}
