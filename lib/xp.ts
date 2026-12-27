import { recordLabel } from "./records.ts";
import { GRADES } from "./trophy-grades.ts";

// Nombres de rango y prestigio (spec 18 §8 y §9). Los niveles de corte se repiten en SQL (xp_level 0158 y xp_rank_no 0166).
export const RANKS: readonly (readonly [level: number, label: string])[] = [
  [1, "Becario"], [5, "Recogepelotas"], [10, "Canterano"], [15, "Futbolista municipal"], [20, "Veterano del barro"],
  [25, "Cacique del vestuario"], [30, "General del vestuario"], [40, "Mariscal del municipal"], [50, "Leyenda de barrio"],
  [60, "Patrimonio municipal"], [70, "Rajador supremo"], [80, "Inmortal"], [90, "Semidiós de las rajadas"], [100, "Dios de RajitAPP"],
];
/** Índice = prestigio (0 = sin prestigio). */
export const PRESTIGES = ["", "Bronce", "Plata", "Oro", "Platino", "Diamante", "Élite", "Legendario", "Inmortal", "Divino", "Maestro Rajitas"] as const;

export const rankLabel = (level: number) => RANKS.findLast(([n]) => level >= n)?.[1] ?? RANKS[0][1];
export const prestigeLabel = (n: number) => (PRESTIGES[n] ? `Prestigio ${PRESTIGES[n]}` : "");

/** Familias activas de xp_rules (0158); porra y Fantasy no dan XP. */
export const XP_FAMILIES: Record<string, string> = {
  participacion: "Participación", votacion: "Votaciones", humometro: "Humómetro", goles: "Goles", asistencias: "Asistencias",
  reconocimientos: "Premios", porteria: "Portería", retos: "Retos", misiones: "Misiones", records: "Récords",
  cartas: "Cartas", objetivos: "Objetivos", trofeos: "Trofeos",
};

const RULES: Record<string, string> = {
  xp_play: "Partido jugado", xp_dt: "Partido como DT", xp_spectator: "Fuiste a verlo", xp_vote: "Votaste",
  xp_humometer_entry: "Humómetro rellenado", xp_goal: "Goles", xp_assist: "Asistencias", xp_mvp: "MVP", xp_dandy: "Dandy",
  xp_clean_sheet: "Portería a cero", xp_duel_complete: "Reto completado", xp_duel_win: "Reto ganado",
  xp_mission_easy: "Misión fácil", xp_mission_medium: "Misión media", xp_mission_hard: "Misión difícil",
  xp_mission_legend: "Misión legendaria", xp_record: "Récord", xp_card_special: "Carta especial",
  xp_obj_trivial: "Objetivo trivial", xp_obj_very_easy: "Objetivo muy fácil", xp_obj_easy: "Objetivo fácil",
  xp_obj_medium: "Objetivo medio", xp_obj_hard: "Objetivo difícil", xp_obj_legend: "Objetivo legendario", xp_trophy: "Trofeo",
};

/** Concepto de un movimiento de xp_history / xp_match. */
export function xpConcept(r: { rule: string; ref?: string | null; label?: string | null; emoji?: string | null; grade?: number | null }) {
  if (r.rule === "xp_trophy") {
    const grade = r.grade ? ` ${GRADES[r.grade]?.label ?? ""}` : "";
    return `Trofeo${grade}: ${r.emoji ?? ""} ${r.label ?? ""}`.trim();
  }
  const base = RULES[r.rule] ?? "Experiencia";
  if (!r.ref) return base;
  return `${base}: ${r.rule === "xp_record" ? recordLabel(r.ref) : r.ref.replaceAll("_", " ")}`;
}
