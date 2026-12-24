// Humómetro (0111): textos y tipos. Humor sin efecto en dinero ni mercado. Sin imports (lo carga node --test).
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
  /** mvp null = no declarado (pronósticos anteriores a 0118). */
  mine: { rating: number; goals: number; assists: number; mvp: boolean | null } | null;
  result: { real_rating: number | null; real_goals: number | null; real_assists: number | null; d_rating: number | null; d_goals: number | null; d_assists: number | null; label: HumoLabel | null; real_mvp: boolean } | null;
  calib: Calib;
};
export type ExpItem = { player_id: string; exp_rating: number; exp_goals: number; exp_assists: number; real_rating: number | null; real_goals: number | null; real_assists: number | null; d_rating: number | null; d_goals: number | null; d_assists: number | null; label: HumoLabel | null; exp_mvp: boolean | null; real_mvp: boolean };
export type MatchExpectations = { items: ExpItem[]; worst: string[]; best: string[] };
type Stat = { n: number; exact_pct: number | null; mae: number | null; pred: number | null; real: number | null } | null;
type Pick = { match_id: string; jornada: number | null; d_rating: number; label: HumoLabel };
export type PlayerHumometer = {
  season: number; n: number; consolidated: boolean; ranked: boolean;
  bias: number | null; mae: number | null; precision: number | null; within_pct: number | null;
  goals: Stat; assists: Stat; best: Pick[]; worst: Pick[];
  history: { match_id: string; jornada: number | null; played_on: string; exp_rating: number; real_rating: number; d_rating: number; label: HumoLabel }[];
  awards: { vendedor: string[]; humilde: string[]; realista: string[] };
};
