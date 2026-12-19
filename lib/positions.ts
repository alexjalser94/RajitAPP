// Códigos de BD (se guardan tal cual): POR, DFC, MC, DEL. Datos antiguos (LD, LI, MCD, MCO, MP, ED, EI) se muestran agrupados.
export const POSITIONS = ["POR", "DFC", "MC", "DEL"] as const;

export const POSITION_LABEL: Record<string, string> = {
  POR: "Portero",
  DFC: "Defensa",
  LD: "Defensa",
  LI: "Defensa",
  MC: "Medio",
  MCD: "Medio",
  MCO: "Medio",
  MP: "Medio",
  ED: "Medio",
  EI: "Medio",
  DEL: "Delantero",
};

export const positionLabel = (p: string) => POSITION_LABEL[p] ?? p;

export const positionsText = (ps: string[] | null | undefined, sep = " · ") => [...new Set((ps ?? []).map(positionLabel))].join(sep);

// Selección del perfil: 1-3 posiciones, la primera es la favorita. Puras (testeadas en positions.test.mjs).
export const MAX_POSITIONS = 3;
const GROUP: Record<string, string> = { LD: "DFC", LI: "DFC", MCD: "MC", MCO: "MC", MP: "MC", ED: "MC", EI: "MC" };
// Códigos antiguos → grupo, sin repetir, máximo 3, orden conservado (favorita primero).
export const normalizePositions = (ps: string[] | null | undefined) => [...new Set((ps ?? []).map((p) => GROUP[p] ?? p))].slice(0, MAX_POSITIONS);

export type PosResult = { positions: string[]; error?: string };
const FULL = `Máximo ${MAX_POSITIONS} posiciones.`;

// Toque corto: añade como secundaria o quita (nunca la última).
export function togglePosition(ps: string[], p: string): PosResult {
  if (ps.includes(p)) return ps.length > 1 ? { positions: ps.filter((x) => x !== p) } : { positions: ps, error: "Elige al menos una posición." };
  return ps.length >= MAX_POSITIONS ? { positions: ps, error: FULL } : { positions: [...ps, p] };
}

// Mantener pulsado / estrella: pasa a ser la primera (la anterior favorita queda como secundaria).
export function setFavorite(ps: string[], p: string): PosResult {
  if (!ps.includes(p) && ps.length >= MAX_POSITIONS) return { positions: ps, error: FULL };
  return { positions: [p, ...ps.filter((x) => x !== p)] };
}
