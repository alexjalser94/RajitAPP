// Objetivos de temporada (0102). Nombres por plantilla (= goal_catalog), estados, notas y recompensas
// (= goal_params) para v1 y textos de las familias v2 (0128, claves "v2_<familia>"). Solo presentación: el cálculo vive en la BD.

export type GoalDifficulty = "trivial" | "muy_facil" | "facil" | "media" | "dificil" | "legendaria";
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
  // Solo v2 (0128).
  rules_version?: number;
  x?: number | null;
  potential?: number;
  paid?: number;
};
export type GoalChoice = { option: string; family: string; kind: "count" | "limit" | "avg" | "pct"; t: number; x: number | null; difficulty: GoalDifficulty; reward: number };
export type GoalOptions = { open: boolean; signed: boolean; deadline: string | null; planned: number; options: GoalChoice[] };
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
  goals: GoalSlot[];
  history: { season_id: number; season: string; grade: string | null; total: number; bonus: number; completed: number; valid: number; goals: GoalSlot[] | null }[];
};

// reward = baremo v1; el premio v2 (0/1/3/6/15/30) llega de la BD en reward/potential.
export const DIFFICULTY: Record<GoalDifficulty, { label: string; reward: number }> = {
  trivial: { label: "Trivial", reward: 0 },
  muy_facil: { label: "Muy fácil", reward: 1 },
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

export const FAMILY_V2: Record<string, string> = {
  goles: "Goles", asistencias: "Asistencias", mvp: "MVP", dandy: "Dandy", porterias_cero: "Porterías a cero",
  penaltis_parados: "Penaltis parados", amarillas: "Amarillas", rojas: "Rojas", penaltis_cometidos: "Penaltis cometidos",
  propia: "Goles en propia", nota: "Nota media", asistencia: "Asistencia", regularidad: "Regularidad",
};

function targetV2(family: string, t: number, x?: number | null): string {
  const n = (one: string, many: string) => `${fmt(t)} ${t === 1 ? one : many}`;
  const max = (one: string, many: string) => (t === 0 ? `Ni ${one === "gol en propia" ? "un" : "una"} ${one}` : `Como mucho ${n(one, many)}`);
  switch (family) {
    case "goles": return `Marcar al menos ${n("gol", "goles")}`;
    case "asistencias": return `Dar al menos ${n("asistencia", "asistencias")}`;
    case "mvp": return `Ser MVP ${n("vez", "veces")}`;
    case "dandy": return `Ser Dandy ${n("vez", "veces")}`;
    case "porterias_cero": return `Dejar la portería a cero ${n("vez", "veces")}`;
    case "penaltis_parados": return `Parar al menos ${n("penalti", "penaltis")}`;
    case "amarillas": return max("amarilla", "amarillas");
    case "rojas": return max("roja", "rojas");
    case "penaltis_cometidos": return t === 0 ? "Ni un penalti cometido" : `Como mucho ${n("penalti cometido", "penaltis cometidos")}`;
    case "propia": return max("gol en propia", "goles en propia");
    case "nota": return `Acabar con nota media de ${fmt(t)} o más`;
    case "asistencia": return `Jugar al menos el ${fmt(t)} % de los partidos`;
    case "regularidad": return `Sacar ${fmt(x ?? 0)} o más en el ${fmt(t)} % de los partidos jugados`;
    default: return fmt(t);
  }
}

// Nombre del objetivo (depende del umbral en algunas plantillas).
export function goalName(key: string, t: number): string {
  if (key.startsWith("v2_")) return FAMILY_V2[key.slice(3)] ?? key.slice(3);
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
export function goalTarget(key: string, t: number, x?: number | null): string {
  if (key.startsWith("v2_")) return targetV2(key.slice(3), t, x);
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
  if (g.cmp !== ">=" || g.key === "nota_media" || g.key === "sin_quiebra" || ["v2_nota", "v2_asistencia", "v2_regularidad"].includes(g.key) || g.value == null || g.t <= 0) return null;
  return Math.max(0, Math.min(100, Math.round((g.value / g.t) * 100)));
}

export function fmtReward(n: number): string {
  return `${n > 0 ? "+" : ""}${fmt(n)} €`;
}
