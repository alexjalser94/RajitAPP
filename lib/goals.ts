// Objetivos de temporada (0102). Nombres por plantilla (= goal_catalog), estados, notas y recompensas
// (= goal_params). Solo presentación: el cálculo vive en la BD.

export type GoalDifficulty = "facil" | "media" | "dificil" | "legendaria";
export type GoalSlot = {
  slot: number;
  key: string;
  difficulty: GoalDifficulty;
  t: number;
  cmp: ">=" | "<=";
  value: number | null;
  projection: number | null;
  state: string | null;
  result: "completed" | "failed" | "void" | null;
  reward: number | null;
  void_reason?: string | null;
};
export type GoalOption = { key: string; difficulty: GoalDifficulty; params: { t: number; cmp: ">=" | "<="; planned: number } };
export type MyGoals = {
  season_id: number;
  season: string;
  planned: number | null;
  played: number;
  slots: GoalSlot[];
  expired: boolean;
  offer: { options: GoalOption[]; deadline: string } | null;
  settlement: { total: number; bonus: number; grade: string | null; completed: number; valid: number } | null;
};
export type GoalCommitment = {
  current: (GoalSlot & { committed_at: string }) | null;
  history: { season_id: number; season: string; grade: string | null; total: number; bonus: number; completed: number; valid: number; goals: GoalSlot[] | null }[];
};

export const DIFFICULTY: Record<GoalDifficulty, { label: string; reward: number }> = {
  facil: { label: "Fácil", reward: 3 },
  media: { label: "Media", reward: 5 },
  dificil: { label: "Difícil", reward: 10 },
  legendaria: { label: "Legendaria", reward: 15 },
};
export const ALL_FIVE_BONUS = 10;
export const COMMIT_PENALTY = 0.5;

// Penalización del compromiso fallido: -50 % redondeado hacia arriba (F -2, M -3, D -5, L -8).
export const commitPenalty = (d: GoalDifficulty) => -Math.ceil(DIFFICULTY[d].reward * COMMIT_PENALTY);

const CHAPAS: Record<string, string> = {
  dos_zurdos: "Aprender a caminar", escopeta: "Calibrar la mirilla", desaparecido: "Activar el GPS",
  coladero: "Cerrar la puerta", fundido: "Comprar pilas nuevas", turra: "Descubrir el silencio",
  mecha_corta: "Control de impulsos", mantequilla: "Comprar guantes", inofensivo: "Hacer algo útil",
  vaya_dia_chapa: "Dignidad recuperada",
};

// Nombre del objetivo (depende del umbral en algunas plantillas).
export function goalName(key: string, t: number): string {
  if (key.startsWith("chapa_")) return CHAPAS[key.slice(6)] ?? "Mejorar la imagen";
  switch (key) {
    case "goles": return t <= 5 ? "Descubrir la portería" : t <= 10 ? "Pichichi en prácticas" : "Nuevo Ronaldo";
    case "asistencias": return t <= 10 ? "Camarero profesional" : "Servicio a domicilio";
    case "ga": return "Futbolista completo";
    case "mvp": return "El elegido";
    case "dandy": return "Elegancia";
    case "nota_media": return "Nota final";
    case "partidos": return "Futbolista localizado";
    case "titular": return "Titular habitual";
    case "sin_roja": return "Santo varón";
    case "sin_propia": return "Agente rehabilitado";
    case "delta_sport": return t <= 25 ? "Producto rentable" : t <= 50 ? "Amortizado" : "Pelotazo";
    case "sin_quiebra": return "Evitar la quiebra";
    case "valor": return t <= 100 ? "Fuera de Wallapop" : t <= 150 ? "Premium" : "Galáctico municipal";
    case "retos": return "Gladiador";
    case "misiones": return "Agente secreto";
    case "misiones_leg": return "Misión imposible";
    default: return key;
  }
}

const fmt = (n: number) => n.toLocaleString("es-ES", { maximumFractionDigits: 2 });

// Descripción de la meta (sin %: las frecuencias de chapa se muestran como "1 de cada N").
export function goalTarget(key: string, t: number): string {
  if (key.startsWith("chapa_")) return t > 0 ? `Que te pongan esa chapa como mucho 1 de cada ${Math.max(1, Math.round(1 / t))} notas` : "Que no te pongan esa chapa";
  switch (key) {
    case "goles": return `Marcar ${fmt(t)} goles`;
    case "asistencias": return `Dar ${fmt(t)} asistencias`;
    case "ga": return `Sumar ${fmt(t)} goles + asistencias`;
    case "mvp": return `Ser MVP ${fmt(t)} veces`;
    case "dandy": return `Ser Dandy ${fmt(t)} veces`;
    case "nota_media": return `Acabar con media de ${fmt(t)} o más`;
    case "partidos": return `Jugar ${fmt(t)} partidos`;
    case "titular": return `Ser titular ${fmt(t)} veces`;
    case "sin_roja": return "Ninguna roja en toda la temporada";
    case "sin_propia": return "Ningún gol en propia en toda la temporada";
    case "delta_sport": return `Ganar ${fmt(t)} € de valor jugando`;
    case "sin_quiebra": return "No perder valor jugando en la temporada";
    case "valor": return `Llegar a ${fmt(t)} € de valor`;
    case "retos": return `Ganar ${fmt(t)} retos`;
    case "misiones": return `Cumplir ${fmt(t)} misiones`;
    case "misiones_leg": return `Cumplir ${fmt(t)} misiones legendarias`;
    default: return `${fmt(t)}`;
  }
}

export const STATE_LABEL: Record<string, string> = {
  sin_empezar: "Sin empezar",
  en_progreso: "En progreso",
  buen_camino: "Por buen camino",
  en_peligro: "En peligro",
  completado: "Conseguido",
  completado_prov: "Lo cumples (provisional)",
  fallido: "Imposible ya",
  completed: "Cumplido",
  failed: "Fallado",
  void: "Anulado",
};

export const GRADE_LABEL: Record<string, string> = {
  matricula: "Matrícula de honor",
  sobresaliente: "Sobresaliente",
  progresa: "Progresa adecuadamente",
  necesita: "Necesita mejorar",
  repite: "Repite curso",
  expulsado: "Expulsado",
};

// Barra de progreso (0-100) solo para metas acumulativas (>=); null en medias, frecuencias y "ninguna".
export function goalPct(g: Pick<GoalSlot, "key" | "t" | "cmp" | "value">): number | null {
  if (g.cmp !== ">=" || g.key === "nota_media" || g.key === "sin_quiebra" || g.value == null || g.t <= 0) return null;
  return Math.max(0, Math.min(100, Math.round((g.value / g.t) * 100)));
}

export function fmtReward(n: number): string {
  return `${n > 0 ? "+" : ""}${fmt(n)} €`;
}
