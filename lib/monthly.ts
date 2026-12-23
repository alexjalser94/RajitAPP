// RajitAwards del mes (0099): premios automáticos derivados. No sustituyen al Jugador/Trozo del mes votados (0067).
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
  race: MonthRace[];
  badges: { positive: MonthBadge; negative: MonthBadge };
};

type Def = { key: string; label: string; emoji: string; neg: boolean; unit: string };

// Orden de presentación. `unit`: sufijo del valor ("" = número entero, "%" = tasa, "€" = mercado, "pts" = puntuación).
export const MONTH_AWARDS: Def[] = [
  { key: "mejor_puntuacion", label: "Mejor puntuación del mes", emoji: "📈", neg: false, unit: "pts" },
  { key: "paquete", label: "Paquete del mes", emoji: "🗑️", neg: true, unit: "pts" },
  { key: "bota", label: "Bota del mes", emoji: "👟", neg: false, unit: "goles" },
  { key: "camarero", label: "Camarero del mes", emoji: "🍽️", neg: false, unit: "asist." },
  { key: "rey", label: "Rey del mes", emoji: "👑", neg: false, unit: "MVP" },
  { key: "dandy", label: "Dandy del mes", emoji: "🎩", neg: false, unit: "Dandy" },
  { key: "pelotazo", label: "Pelotazo", emoji: "💰", neg: false, unit: "€" },
  { key: "revelacion", label: "Revelación", emoji: "🌟", neg: false, unit: "nota" },
  { key: "hombre_moda", label: "Hombre de moda", emoji: "🔥", neg: false, unit: "forma" },
  { key: "querido", label: "Querido del mes", emoji: "🥰", neg: false, unit: "chapas" },
  { key: "regular", label: "Regular", emoji: "📏", neg: false, unit: "%" },
  { key: "incondicional", label: "Incondicional", emoji: "🫡", neg: false, unit: "%" },
  { key: "banquillo", label: "Abonado al banquillo", emoji: "🪑", neg: false, unit: "partidos" },
  { key: "cono", label: "Cono del mes", emoji: "🚧", neg: true, unit: "Vaya día" },
  { key: "crack", label: "Crack del mes", emoji: "📉", neg: true, unit: "€" },
  { key: "decepcion", label: "Decepción", emoji: "😞", neg: true, unit: "nota" },
  { key: "congelado", label: "Congelado", emoji: "🧊", neg: true, unit: "forma" },
  { key: "iman", label: "Imán de mierda", emoji: "🧲", neg: true, unit: "chapas" },
  { key: "fantasma", label: "Fantasma del mes", emoji: "👻", neg: true, unit: "chapas" },
  { key: "francotirador", label: "Francotirador", emoji: "🎯", neg: true, unit: "chapas" },
  { key: "bocachancla", label: "Bocachancla", emoji: "🗣️", neg: true, unit: "chapas" },
  { key: "mecha", label: "Mecha del mes", emoji: "🧨", neg: true, unit: "chapas" },
  { key: "carnicero", label: "Carnicero", emoji: "🔪", neg: true, unit: "rojas" },
];

export function fmtAwardValue(v: number, unit: string): string {
  const n = Number(v);
  if (unit === "pts" || unit === "forma") return n.toFixed(1).replace(".", ",");
  if (unit === "%") return `${Math.round(n)} %`;
  if (unit === "€") return `${n > 0 ? "+" : ""}${n.toFixed(1).replace(".", ",")} €`;
  if (unit === "nota") return `${n > 0 ? "+" : ""}${n.toFixed(2).replace(".", ",")}`;
  return `${n} ${unit}`;
}
