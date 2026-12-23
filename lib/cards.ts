// Cartas de jugador (0094): etiquetas y acabados puros. Los umbrales de rareza son los de card_params() (SQL manda;
// rarityOf solo se usa como respaldo y en tests).
export type Rarity = "carton" | "madera" | "bronce" | "plata" | "oro" | "oro_elite" | "galactico";

export const RARITIES: readonly { key: Rarity; min: number; label: string; finish: string }[] = [
  { key: "galactico", min: 95, label: "Galáctico", finish: "bg-[conic-gradient(from_200deg,#7c3aed,#06b6d4,#f472b6,#facc15,#7c3aed)] text-white" },
  { key: "oro_elite", min: 85, label: "Oro élite", finish: "bg-[linear-gradient(135deg,#3b2a05,#b8860b_45%,#fff3b0_55%,#8a6508)] text-amber-50" },
  { key: "oro", min: 75, label: "Oro", finish: "bg-[linear-gradient(135deg,#f6d365,#d4a017_60%,#b8860b)] text-stone-900" },
  { key: "plata", min: 60, label: "Plata", finish: "bg-[linear-gradient(135deg,#f1f5f9,#94a3b8_60%,#64748b)] text-slate-900" },
  { key: "bronce", min: 50, label: "Bronce", finish: "bg-[linear-gradient(135deg,#f3c49b,#b87333_60%,#7c4a1e)] text-stone-900" },
  { key: "madera", min: 40, label: "Madera", finish: "bg-[repeating-linear-gradient(100deg,#a47148_0_6px,#8b5a2b_6px_10px,#b07d4f_10px_16px)] text-amber-50" },
  { key: "carton", min: 0, label: "Cartón", finish: "bg-[#c8a97e] text-stone-800" },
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
  { key: "potm", label: "POTM / WOTM", emoji: "📅", how: "Jugador o Paquete del Mes", soon: true },
  { key: "tots", label: "TOTS", emoji: "🌟", how: "Los 7 Magníficos", soon: true },
  { key: "leyenda", label: "Leyenda", emoji: "🏛️", how: "Museo del club", soon: true },
  { key: "futuras", label: "Futuras estrellas", emoji: "🌱", how: "Revelación anual", soon: true },
  { key: "balon_oro", label: "Balón de Oro", emoji: "🥇", how: "Gala de temporada", soon: true },
  { key: "agente_007", label: "Agente 007", emoji: "🕵️", how: "7 misiones completadas", soon: true },
  { key: "fantasy", label: "Fantasy del chino", emoji: "🥡", how: "Fantasy", soon: true },
];
export const editionInfo = (k: string) => EDITIONS.find((e) => e.key === k);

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
