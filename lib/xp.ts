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
