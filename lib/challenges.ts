// Retos entre jugadores (0090, v2 en 0122): modalidades (mismas claves que challenge_modalities()), importes y etiquetas de estado. El resultado lo calcula siempre la BD.
export const MODALITIES = {
  paquetes: { name: "Duelo de paquetes", emoji: "📦", desc: "Gana la mayor nota media del partido." },
  killers: { name: "Duelo de killers", emoji: "🎯", desc: "Gana quien marque más goles válidos." },
  camareros: { name: "Duelo de camareros", emoji: "🍽️", desc: "Gana quien dé más asistencias." },
  egos: { name: "Duelo de egos", emoji: "😎", desc: "Gana quien reciba más chapas positivas." },
  conos: { name: "Duelo de conos", emoji: "🔶", desc: "Gana quien reciba menos chapas negativas." },
  millonarios: { name: "Duelo de millonarios", emoji: "💰", desc: "Gana la mayor variación deportiva de valor, sin extras." },
  protagonistas: { name: "Duelo de protagonistas", emoji: "⭐", desc: "Gana quien sume más goles + asistencias." },
  lenadores: { name: "Duelo de leñadores", emoji: "🪓", desc: "Gana quien sume menos puntos de tarjetas: amarilla 1, doble amarilla 3, roja directa 4." },
  popularidad: { name: "Duelo de popularidad", emoji: "👑", desc: "Gana quien consiga el MVP." },
  desgraciados: { name: "Duelo de desgraciados", emoji: "🌧️", desc: "Gana quien evite el ÑVP." },
  callando: { name: "Callando bocas", emoji: "📈", desc: "Gana quien más mejore su nota media de los 5 últimos partidos de la temporada (mínimo 3)." },
  ave_fenix: { name: "Ave Fénix", emoji: "🔥", desc: "Gana quien más mejore la nota de su último partido." },
  mago: { name: "Duelo de magos", emoji: "🎩", desc: "Gana quien reciba más chapas de Mago del balón." },
  pulmon: { name: "Duelo de pulmones", emoji: "🫁", desc: "Gana quien reciba más chapas de Pulmón infinito." },
  desaparecido: { name: "Duelo de fantasmas", emoji: "👻", desc: "Gana quien reciba menos chapas de Desaparecido." },
  mecha_corta: { name: "Duelo de santos", emoji: "🕊️", desc: "Gana quien reciba menos chapas de Mecha corta." },
  dos_zurdos: { name: "Duelo de tuercebotas", emoji: "🦶", desc: "Gana quien reciba menos chapas de Dos pies izquierdos." },
  escopeta: { name: "Escopetas de feria", emoji: "🎪", desc: "Gana quien reciba menos chapas de Escopeta de feria." },
  turra: { name: "Duelo de tertulianos", emoji: "📢", desc: "Gana quien reciba menos chapas de Turra mítica." },
  manos_hierro: { name: "Guantes de acero", emoji: "🧲", desc: "Solo porteros. Gana quien reciba más chapas de Manos de hierro." },
  mantequilla: { name: "Duelo de mantequillas", emoji: "🧈", desc: "Solo porteros. Gana quien reciba menos chapas de Manos de mantequilla." },
  muro: { name: "Duelo de murallas", emoji: "🧱", desc: "Solo defensas. Gana quien reciba más chapas de Muro infranqueable." },
  coladero: { name: "Duelo de quesos suizos", emoji: "🧀", desc: "Solo defensas. Gana quien reciba menos chapas de Coladero." },
  masterclass: { name: "Duelo de estrategas", emoji: "🧠", desc: "Solo medios. Gana quien reciba más chapas de Masterclass táctica." },
  pulpo: { name: "Duelo de pulpos", emoji: "🐙", desc: "Solo medios. Gana quien reciba más chapas de Pulpo." },
  killer: { name: "Duelo de depredadores", emoji: "⚽", desc: "Solo delanteros. Gana quien reciba más chapas de Killer del área." },
} as const;
export type Modality = keyof typeof MODALITIES;
export const modalityLabel = (k: string) => (k in MODALITIES ? `${MODALITIES[k as Modality].emoji} ${MODALITIES[k as Modality].name}` : k);

// Protagonistas solo queda para el histórico (0122).
export const OPEN_MODALITIES: readonly Modality[] = (Object.keys(MODALITIES) as Modality[]).filter((k) => k !== "protagonistas");

// Las que no dependen de votos (kind 'informe' en challenge_modalities(), menos millonarios: 0124).
export const REPORT_MODALITIES: readonly Modality[] = ["killers", "camareros", "protagonistas", "lenadores"];
export const MIN_RATINGS_TEXT = "Cada uno necesita al menos 5 valoraciones en el partido; si no, el reto se anula.";
// Importe efectivo de los retos v2 (0124).
export const FLOOR_TEXT = "Si tras el partido el perdedor no llega al importe, paga solo lo que le quede y el ganador cobra eso.";

export const STAKES = [
  [1, "Amistoso"],
  [3, "Aquí hay pique"],
  [5, "Orgullo"],
  [10, "A muerte"],
  [20, "Todo o nada"],
] as const;

export type ChallengeState = "win" | "draw" | "void" | "pending_result";
export type AcceptedChallenge = {
  id: string; sender_id: string; sender_name: string; receiver_id: string; receiver_name: string;
  modality: string; stake: number; state: ChallengeState; winner_id: string | null; metric_a: number | null; metric_b: number | null;
  rematch: boolean;
};
export type PendingChallenge = {
  id: string; sender_id: string; sender_name: string; receiver_id: string; receiver_name: string;
  modality: string; stake: number; incoming: boolean; rules_version: number; rematch: boolean; status: "pending" | "expired" | "cancelled";
};
/** modalities: las posibles con ese rival (posición e histórico de ambos). */
export type ChallengeRival = { id: string; display_name: string; modalities: string[] };
/** Reto perdido contra ese rival que aún se puede vengar (0125). */
export type Rematch = { id: string; rival_id: string; modality: string; stake: number; jornada: number | null };
export type MatchChallenges = {
  open: boolean; can_challenge: boolean; accepted: AcceptedChallenge[]; pending: PendingChallenge[];
  rivals: ChallengeRival[]; rematches: Rematch[];
};

/** Fila de challenge_compare (0125): solo llega con 3 partidos o más. low_wins null = no indica ventaja. */
export type CompareRow = { modality: string; mine: boolean; n: number; media: number; trend: number; low_wins: boolean | null };
const COMPARE_LABEL: Partial<Record<Modality, string>> = {
  paquetes: "Nota media", callando: "Nota media", ave_fenix: "Nota media", killers: "Goles por partido", camareros: "Asistencias por partido",
  egos: "Chapas positivas por partido", conos: "Chapas negativas por partido", millonarios: "Variación deportiva media (€)",
  lenadores: "Puntos de tarjetas por partido", popularidad: "MVP por partido", desgraciados: "ÑVP por partido",
};
export const compareLabel = (k: Modality) => COMPARE_LABEL[k] ?? "Chapas de este tipo por partido";
/** Las chapas dependen de cuánta gente vota cada partido. */
export const countsBadges = (k: Modality) => k === "egos" || k === "conos" || !(k in COMPARE_LABEL);
/** Quién parte con ventaja, o null si empatan o la media no lo indica. */
export function compareEdge(me: CompareRow, rival: CompareRow): "me" | "rival" | null {
  if (me.low_wins === null || Number(me.media) === Number(rival.media)) return null;
  return Number(me.media) > Number(rival.media) !== me.low_wins ? "me" : "rival";
}

export const STATE_LABEL: Record<ChallengeState, string> = {
  win: "Resuelto", draw: "Empate", void: "Anulado", pending_result: "Pendiente de resultado",
};
export const PENDING_LABEL = { pending: "Pendiente", expired: "Caducado", cancelled: "Cancelado" } as const;

export type RivalRecord = { rival_id: string; rival_name: string; n: number };
export type PlayerChallenges = {
  played: number; wins: number; draws: number; losses: number; net: number;
  streak: { result: string; n: number } | null; best_win_streak: number; worst_loss_streak: number;
  gross_win: number; gross_loss: number; victims: RivalRecord[]; nemeses: RivalRecord[];
  history: { id: string; match_id: string; jornada: number | null; played_on: string; opponent: string; rival_id: string; rival_name: string;
    modality: string; stake: number; state: string; result: string; delta: number; rematch: boolean }[];
  head_to_head: { rival_id: string; rival_name: string; played: number; wins: number; draws: number; losses: number; net: number }[];
};
export const RESULT_LABEL: Record<string, string> = { win: "Victoria", loss: "Derrota", draw: "Empate", void: "Anulado", pending_result: "Pendiente" };
