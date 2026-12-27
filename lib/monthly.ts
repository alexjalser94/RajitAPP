// RajitAwards del mes (0099, catálogo v2 en 0138): premios automáticos derivados. El voto del mes (0067) se retiró en 0140.
export type MonthHolder = { player_id: string; display_name: string; avatar_path: string | null };
export type MonthAward = { key: string; value: number; holders: MonthHolder[] };
export type MonthBadge = { key: string; label: string; emoji: string; total: number; holders: MonthHolder[] } | null;
export type MonthRace = MonthHolder & { matches: number; s: number; n: number; p: number; c: number; eligible: boolean; can_reach: boolean };
export type MonthAwards = {
  month: string;
  status: "empty" | "provisional" | "final";
  team_matches: number;
  pending: number;
  min_matches: number;
  awards: MonthAward[];
  /** Categorías sin ganador: desierta o inactiva, con motivo. */
  status_by_key: Record<string, { status: "desierto" | "inactivo"; reason: string }>;
  top3: { player_id: string; rank: number }[];
  race: MonthRace[];
  badges: { positive: MonthBadge; negative: MonthBadge };
};

/** month_money (0139): tarifa del mes y, ya congelado, quién cobra o paga. */
export type MonthMoney = { pay: number; frozen: boolean; holders: { player_id: string; display_name: string; delta: number }[] };

export type MonthFamily = "pos" | "neg" | "extra";
type Def = { key: string; label: string; emoji: string; fam: MonthFamily; neg: boolean; unit: string };

// Orden de presentación. `unit`: sufijo del valor ("" = número entero, "%" = tasa, "€" = mercado, "pts" = puntuación).
export const MONTH_AWARDS: Def[] = [
  { key: "mejor_puntuacion", label: "Jugador del Mes", emoji: "📈", fam: "pos", neg: false, unit: "pts" },
  { key: "paquete", label: "Paquete del Mes", emoji: "🗑️", fam: "neg", neg: true, unit: "pts" },
  { key: "bota", label: "Bota del mes", emoji: "👟", fam: "pos", neg: false, unit: "goles" },
  { key: "camarero", label: "Camarero del mes", emoji: "🍽️", fam: "pos", neg: false, unit: "asist." },
  { key: "rey", label: "Rey del mes", emoji: "👑", fam: "pos", neg: false, unit: "MVP" },
  { key: "dandy", label: "Dandy del mes", emoji: "🎩", fam: "pos", neg: false, unit: "Dandy" },
  { key: "pelotazo", label: "Pelotazo", emoji: "💰", fam: "pos", neg: false, unit: "€" },
  { key: "revelacion", label: "Revelación", emoji: "🌟", fam: "pos", neg: false, unit: "nota" },
  { key: "hombre_moda", label: "Hombre de moda", emoji: "🔥", fam: "pos", neg: false, unit: "forma" },
  { key: "querido", label: "Querido del mes", emoji: "🥰", fam: "pos", neg: false, unit: "chapas" },
  { key: "regular", label: "Regular", emoji: "📏", fam: "pos", neg: false, unit: "%" },
  { key: "incondicional", label: "Incondicional", emoji: "🫡", fam: "pos", neg: false, unit: "%" },
  { key: "guardiola", label: "Guardiola del mes", emoji: "🧠", fam: "pos", neg: false, unit: "pts" },
  { key: "cono", label: "Cono del mes", emoji: "🚧", fam: "neg", neg: true, unit: "ÑVP" },
  { key: "crack", label: "Crack del mes", emoji: "📉", fam: "neg", neg: true, unit: "€" },
  { key: "decepcion", label: "Decepción", emoji: "😞", fam: "neg", neg: true, unit: "nota" },
  { key: "congelado", label: "Congelado", emoji: "🧊", fam: "neg", neg: true, unit: "forma" },
  { key: "iman", label: "Imán de mierda", emoji: "🧲", fam: "neg", neg: true, unit: "chapas" },
  { key: "fantasma", label: "Fantasma del mes", emoji: "👻", fam: "neg", neg: true, unit: "chapas" },
  { key: "francotirador", label: "Escopeta del Mes", emoji: "🎯", fam: "neg", neg: true, unit: "chapas" },
  { key: "bocachancla", label: "Bocachancla", emoji: "🗣️", fam: "neg", neg: true, unit: "chapas" },
  { key: "mecha", label: "Mecha del mes", emoji: "🧨", fam: "neg", neg: true, unit: "chapas" },
  { key: "turista", label: "Turista del mes", emoji: "🧳", fam: "neg", neg: true, unit: "viajes" },
  { key: "banquillo", label: "Abonado al banquillo", emoji: "🪑", fam: "neg", neg: true, unit: "partidos" },
  { key: "carnicero", label: "Carnicero", emoji: "🔪", fam: "neg", neg: true, unit: "rojas" },
  { key: "pizarra_carton_mes", label: "Pizarra de cartón", emoji: "📋", fam: "neg", neg: true, unit: "pts" },
  { key: "nostradamus", label: "Nostradamus del mes", emoji: "🔮", fam: "extra", neg: false, unit: "pts" },
  { key: "pitonisa", label: "Pitonisa del mercadillo", emoji: "🎱", fam: "extra", neg: true, unit: "%" },
  { key: "gladiador", label: "Gladiador del mes", emoji: "⚔️", fam: "extra", neg: false, unit: "retos" },
  { key: "saco", label: "Saco de boxeo del mes", emoji: "🥊", fam: "extra", neg: true, unit: "retos" },
  { key: "agente", label: "Agente del mes", emoji: "🕵️", fam: "extra", neg: false, unit: "XP" },
  { key: "mortadelo", label: "Mortadelo del mes", emoji: "🥸", fam: "extra", neg: true, unit: "fallos" },
  { key: "coleccionista", label: "Coleccionista del mes", emoji: "🏺", fam: "extra", neg: false, unit: "trofeos" },
  { key: "galactico", label: "Galáctico del mes", emoji: "🚀", fam: "extra", neg: false, unit: "OVR" },
  { key: "portadista", label: "Portadista del mes", emoji: "📰", fam: "extra", neg: false, unit: "portadas" },
  { key: "recordman", label: "Récordman del mes", emoji: "📚", fam: "extra", neg: false, unit: "récords" },
  { key: "oraculo", label: "Oráculo del mes", emoji: "🧿", fam: "extra", neg: false, unit: "error" },
  { key: "humo_mes", label: "Humo del mes", emoji: "💨", fam: "extra", neg: true, unit: "error" },
  { key: "fantasy_alto", label: "Campeón Fantasy", emoji: "🏆", fam: "extra", neg: false, unit: "pts" },
  { key: "fantasy_bajo", label: "Farolillo Fantasy", emoji: "🏮", fam: "extra", neg: true, unit: "pts" },
];

const SINGULAR: Record<string, string> = {
  goles: "gol", partidos: "partido", chapas: "chapa", rojas: "roja", retos: "reto", premios: "premio", trofeos: "trofeo",
  jornadas: "jornada", jugadores: "jugador", misiones: "misión", tipos: "tipo", veces: "vez", viajes: "viaje",
  fallos: "fallo", portadas: "portada", récords: "récord",
};
/** Unidad concordada con la cantidad: solo cambia la primera palabra («1 gol en contra»). */
export const unitFor = (n: number, unit: string) => (n === 1 ? unit.replace(/^\S+/, (w) => SINGULAR[w] ?? w) : unit);

export function fmtAwardValue(v: number, unit: string): string {
  const n = Number(v);
  if (unit === "pts" || unit === "forma") return n.toFixed(1).replace(".", ",");
  if (unit === "%") return `${Math.round(n)} %`;
  if (unit === "€") return `${n > 0 ? "+" : ""}${n.toFixed(1).replace(".", ",")} €`;
  if (unit === "error") return `±${n.toFixed(2).replace(".", ",")}`;
  if (unit === "OVR") return `+${n} OVR`;
  if (unit === "nota") return `${n > 0 ? "+" : ""}${n.toFixed(2).replace(".", ",")}`;
  return `${n} ${unitFor(n, unit)}`;
}
