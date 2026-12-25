// Misiones secretas (0095): etiquetas, rangos de XP y tipos. Sorteo, cumplimiento y recompensas los decide la BD.
export type Difficulty = "facil" | "media" | "dificil" | "legendaria";
export type MissionState = "pending" | "completed" | "failed" | "void";

export const DIFFICULTY: Record<Difficulty, { label: string; emoji: string }> = {
  facil: { label: "Fácil", emoji: "🟢" },
  media: { label: "Media", emoji: "🟡" },
  dificil: { label: "Difícil", emoji: "🟠" },
  legendaria: { label: "Legendaria", emoji: "🔴" },
};
export type RivalLevel = "muy_dificil" | "dificil" | "igualado" | "asequible" | "muy_asequible";
export const RIVAL_LABEL: Record<RivalLevel, string> = {
  muy_dificil: "Muy difícil", dificil: "Difícil", igualado: "Igualado", asequible: "Asequible", muy_asequible: "Muy asequible",
};

export const DIFFICULTIES = Object.keys(DIFFICULTY) as Difficulty[];

export const STATE_LABEL: Record<MissionState, string> = {
  pending: "Pendiente", completed: "Cumplida", failed: "Fallida", void: "Anulada",
};

// Rangos de la spec §8 (límite inferior inclusivo).
export const XP_RANKS = [
  { min: 1500, label: "Leyenda del espionaje" },
  { min: 1000, label: "James Bond municipal" },
  { min: 750, label: "Misión imposible" },
  { min: 500, label: "Servicio de inteligencia" },
  { min: 350, label: "Agente especial" },
  { min: 200, label: "Agente de campo" },
  { min: 100, label: "Espía de mercadillo" },
  { min: 50, label: "Agente en prácticas" },
  { min: 0, label: "Becario CIA" },
] as const;

export function xpRank(xp: number) {
  const i = XP_RANKS.findIndex((r) => xp >= r.min);
  const cur = XP_RANKS[i < 0 ? XP_RANKS.length - 1 : i];
  const next = i > 0 ? XP_RANKS[i - 1] : null;
  // progress: % del tramo entre el rango actual y el siguiente.
  return {
    label: cur.label,
    next: next ? { label: next.label, missing: next.min - xp, progress: Math.floor((100 * (xp - cur.min)) / (next.min - cur.min)) } : null,
  };
}

/** Las 10 últimas misiones válidas; `history` llega de la más reciente a la más antigua (mission_profile). */
export function lastTen(history: { state: MissionState }[]) {
  const last = history.filter((h) => h.state === "completed" || h.state === "failed").slice(0, 10);
  const completed = last.filter((h) => h.state === "completed").length;
  return { completed, valid: last.length, pct: last.length ? Math.round((100 * completed) / last.length) : 0 };
}

/** Ordena de mayor a menor; los empates comparten puesto (1, 1, 3). */
export function rankBy<T>(rows: T[], value: (r: T) => number) {
  const sorted = [...rows].sort((a, b) => value(b) - value(a));
  return sorted.map((row) => ({ row, value: value(row), pos: sorted.findIndex((x) => value(x) === value(row)) + 1 }));
}

export const rewardText = (reward: number, xp: number) => `+${Number(reward).toLocaleString("es-ES")} € · ${xp} XP`;

export type Mission = {
  key: string; name: string; goal: string; difficulty: Difficulty; reward: number; xp: number;
  role: "player" | "coach"; state: MissionState;
  /** Solo v2 y solo para el dueño (my_mission). habitual = % redondeado a 5 o null. */
  rival?: { pos: number | null; reliable: boolean; level: RivalLevel | null } | null;
  habitual?: number | null;
};
export type MissionFile = Mission & { player_id: string; display_name: string };
export type MissionProfile = {
  valid: number; completed: number; xp: number; value: number; streak: number; best_streak: number;
  by_difficulty: Record<Difficulty, { completed: number; valid: number }>;
  history: (Mission & { match_id: string; jornada: number | null; played_on: string; opponent: string })[];
};
export type MissionRankRow = { pos: number; player_id: string; xp: number; completed: number; valid: number; legendary: number; success: number };
