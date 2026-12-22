// Retos entre jugadores (0090): modalidades, importes y etiquetas de estado. El resultado lo calcula siempre la BD.
export const MODALITIES = {
  paquetes: { name: "Duelo de paquetes", emoji: "📦", desc: "Gana la mayor nota media del partido." },
  killers: { name: "Duelo de killers", emoji: "🎯", desc: "Gana quien marque más goles válidos." },
  camareros: { name: "Duelo de camareros", emoji: "🍽️", desc: "Gana quien dé más asistencias." },
  egos: { name: "Duelo de egos", emoji: "😎", desc: "Gana quien reciba más chapas positivas." },
  conos: { name: "Duelo de conos", emoji: "🔶", desc: "Gana quien reciba menos chapas negativas." },
  millonarios: { name: "Duelo de millonarios", emoji: "💰", desc: "Gana la mayor variación deportiva de valor, sin extras." },
  protagonistas: { name: "Duelo de protagonistas", emoji: "⭐", desc: "Gana quien sume más goles + asistencias." },
  lenadores: { name: "Duelo de leñadores", emoji: "🪓", desc: "Gana quien reciba menos tarjetas." },
  popularidad: { name: "Duelo de popularidad", emoji: "👑", desc: "Gana quien consiga el MVP." },
  desgraciados: { name: "Duelo de desgraciados", emoji: "🌧️", desc: "Gana quien evite el ÑVP." },
} as const;
export type Modality = keyof typeof MODALITIES;
export const modalityLabel = (k: string) => (k in MODALITIES ? `${MODALITIES[k as Modality].emoji} ${MODALITIES[k as Modality].name}` : k);

export const STAKES = [
  [1, "Amistoso"],
  [3, "Aquí hay pique"],
  [5, "Orgullo"],
  [10, "A muerte"],
] as const;

export type ChallengeState = "win" | "draw" | "void" | "pending_result";
export type AcceptedChallenge = {
  id: string; sender_id: string; sender_name: string; receiver_id: string; receiver_name: string;
  modality: string; stake: number; state: ChallengeState; winner_id: string | null; metric_a: number | null; metric_b: number | null;
};
export type PendingChallenge = {
  id: string; sender_id: string; sender_name: string; receiver_id: string; receiver_name: string;
  modality: string; stake: number; incoming: boolean; status: "pending" | "expired" | "cancelled";
};
export type MatchChallenges = {
  open: boolean; can_challenge: boolean; accepted: AcceptedChallenge[]; pending: PendingChallenge[];
  rivals: { id: string; display_name: string }[];
};

export const STATE_LABEL: Record<ChallengeState, string> = {
  win: "Resuelto", draw: "Empate", void: "Anulado", pending_result: "Pendiente de resultado",
};
export const PENDING_LABEL = { pending: "Pendiente", expired: "Caducado", cancelled: "Cancelado" } as const;

export type PlayerChallenges = {
  played: number; wins: number; draws: number; losses: number; net: number;
  streak: { result: string; n: number } | null; best_win_streak: number;
  history: { id: string; match_id: string; jornada: number | null; played_on: string; opponent: string; rival_id: string; rival_name: string;
    modality: string; stake: number; state: string; result: string; delta: number }[];
  head_to_head: { rival_id: string; rival_name: string; played: number; wins: number; draws: number; losses: number; net: number }[];
};
export const RESULT_LABEL: Record<string, string> = { win: "Victoria", loss: "Derrota", draw: "Empate", void: "Anulado", pending_result: "Pendiente" };
