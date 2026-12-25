// Humómetro (0111, v2 en 0123): textos y tipos. Sin imports (lo carga node --test).
// La precisión de la nota mueve el valor de mercado ficticio (humo_delta en SQL); las categorías no.
// La clasificación vive en SQL (humo_label, sobre round(d, 2)); aquí solo se pintan las claves.
export type HumoLabel = "falso_humilde" | "por_encima" | "sorpresa" | "realista" | "optimista" | "vendedor" | "charlatan" | "estafador" | "promesas";

export const LABELS: Record<HumoLabel, string> = {
  falso_humilde: "El falso humilde",
  por_encima: "Por encima de sus posibilidades",
  sorpresa: "Sorpresa agradable",
  realista: "Realista",
  optimista: "Demasiado optimista",
  vendedor: "Vendedor de humo",
  charlatan: "Charlatán profesional",
  estafador: "Estafador deportivo",
  promesas: "Promesas electorales",
};
export const label = (k: string | null | undefined) => (k ? LABELS[k as HumoLabel] ?? k : "");

/** 2 decimales en es-ES; con `sign`, + o − explícito. */
export function fmt2(n: number, sign = false) {
  const s = Math.abs(n).toLocaleString("es-ES", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  return n < 0 && Number(s.replace(",", ".")) !== 0 ? `−${s}` : sign && n > 0 ? `+${s}` : s;
}

export type Pos = "POR" | "DEF" | "MED" | "DEL";
export const POS_LABEL: Record<Pos, string> = { POR: "Portero", DEF: "Defensa", MED: "Centrocampista", DEL: "Delantero" };

/** Catálogo de categorías = humo_cats() (0123): cambiarlos a la vez. Sin `max` = Sí/No; sin `pos` = todas. */
export const CATS: Record<string, { label: string; max?: number; pos?: Pos[] }> = {
  goles: { label: "Goles", max: 20, pos: ["DEF", "MED", "DEL"] },
  asistencias: { label: "Asistencias", max: 20 },
  encajados: { label: "Goles encajados", max: 30, pos: ["POR"] },
  porteria_cero: { label: "Portería a cero", pos: ["POR"] },
  pen_parados: { label: "Penaltis parados", max: 10, pos: ["POR"] },
  amarillas: { label: "Amarillas", max: 2 },
  rojas: { label: "Rojas", max: 1 },
  propia: { label: "Goles en propia", max: 10 },
  pen_cometidos: { label: "Penaltis cometidos", max: 10 },
  chapas_pos: { label: "Chapas positivas", max: 99 },
  chapas_neg: { label: "Chapas negativas", max: 99 },
  mvp: { label: "MVP" },
  nvp: { label: "ÑVP" },
  dandy: { label: "Dandy" },
};
export const catLabel = (k: string) => CATS[k]?.label ?? k;
export const catsFor = (pos: Pos) => Object.keys(CATS).filter((k) => CATS[k].pos?.includes(pos) ?? true);

export type Extras = Record<string, number | boolean>;
export const fmtVal = (v: number | boolean | null) => (v == null ? "sin datos" : typeof v === "boolean" ? (v ? "sí" : "no") : String(v));
/** Mismas combinaciones prohibidas que set_my_expectation. */
export const clash = (x: Extras) => ("encajados" in x && "porteria_cero" in x) || (x.nvp === true && (x.mvp === true || x.dandy === true));

/** Tramos de humo_delta (0123), para la tabla del formulario. */
export const BANDS: [string, number][] = [
  ["Hasta 0,25", 2], ["Hasta 0,50", 1], ["Hasta 1,00", 0.5], ["Hasta 2,00", 0], ["Hasta 3,00", -0.5], ["Hasta 4,00", -1], ["Más de 4,00", -2],
];

/** Medidor 0-100: tramos por el entero mostrado (spec v2 §9.2). */
export const HUMO_ZONES = [
  { to: 20, color: "#2563EB", label: "Falso humilde" },
  { to: 40, color: "#60A5FA", label: "Se infravalora" },
  { to: 61, color: "#9CA3AF", label: "Equilibrado" },
  { to: 80, color: "#F97316", label: "Demasiado optimista" },
  { to: 100, color: "#DC2626", label: "Vendedor de humo" },
];
export const zoneOf = (v: number, zones = HUMO_ZONES) => zones.find((z) => v < z.to) ?? zones[zones.length - 1];

/** Observación del contrato (spec §8); bias = pronóstico − real (+ = se sobrevalora). */
export function contractNote(s: { n: number; bias: number | null; mae: number | null } | null): string {
  if (!s || s.n < 5 || s.bias == null || s.mae == null) return "Aún no hay historial de expectativas suficiente";
  const ab = Math.abs(s.bias);
  if (s.mae <= 0.75 && ab <= 0.5) return "Profesional de confianza";
  if (s.bias >= 2) return "Promesas deportivas por encima de resultados";
  if (s.bias <= -2) return "Se infravalora habitualmente";
  if (s.mae >= 2.5 && ab < 0.5) return "Pronósticos imprevisibles";
  return "Expectativas razonables o en revisión";
}

export type Calib = { last_scores: number[]; season_avg: number | null; goals_pm: number | null; assists_pm: number | null };
export type MyExpectation = {
  state: "open" | "locked" | "pending" | "void" | "resolved" | null;
  eligible: boolean; open: boolean;
  positions: Pos[];
  /** rules_version 1 = reglas antiguas (no paga; goals/assists/mvp); 2 = position y extras. */
  mine: { rating: number; goals: number | null; assists: number | null; mvp: boolean | null; rules_version: 1 | 2; position: Pos | null; extras: Extras | null } | null;
  result: { real_rating: number | null; real_goals: number | null; real_assists: number | null; d_rating: number | null; d_goals: number | null; d_assists: number | null; label: HumoLabel | null; real_mvp: boolean; extras: ExtraResult[] | null; delta: number | null } | null;
  calib: Calib;
};
/** real/ok null = no evaluable (sin informe, sin valoraciones suficientes o no fue portero). */
export type ExtraResult = { key: string; exp: number | boolean; real: number | boolean | null; ok: boolean | null };
export type ExpItem = { player_id: string; exp_rating: number; exp_goals: number | null; exp_assists: number | null; real_rating: number | null; real_goals: number | null; real_assists: number | null; d_rating: number | null; d_goals: number | null; d_assists: number | null; label: HumoLabel | null; exp_mvp: boolean | null; real_mvp: boolean; rules_version: 1 | 2; extras: ExtraResult[] | null; delta: number | null };
export type MatchExpectations = { items: ExpItem[]; worst: string[]; best: string[] };
type Stat = { n: number; exact_pct: number | null; mae: number | null; pred: number | null; real: number | null } | null;
type Pick = { match_id: string; jornada: number | null; d_rating: number; label: HumoLabel };
export type PlayerHumometer = {
  season: number; n: number; consolidated: boolean; ranked: boolean;
  bias: number | null; mae: number | null; precision: number | null; within_pct: number | null;
  /** h100: 50 = equilibrado (null sin pronósticos con nota); eur: suma de importes; extras: categorías evaluables y acertadas. */
  h100: number | null; eur: number; extras: { n: number; ok: number } | null;
  goals: Stat; assists: Stat; best: Pick[]; worst: Pick[];
  history: { match_id: string; jornada: number | null; played_on: string; exp_rating: number; real_rating: number; d_rating: number; label: HumoLabel; delta: number | null }[];
  awards: { vendedor: string[]; humilde: string[]; realista: string[] };
};
