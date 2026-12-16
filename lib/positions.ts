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

export const positionsText = (ps: string[], sep = " · ") => [...new Set(ps.map(positionLabel))].join(sep);
