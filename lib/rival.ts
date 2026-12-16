// Tramos de la valoración del rival (0-10). Deben coincidir con match_rival() (migración 0009).
const TIERS = [
  [2, "Liga Leyends"],
  [4, "Trozos"],
  [6, "Nuestra Liga"],
  [8, "Chavalitos que Corren"],
  [Infinity, "Cantera del Electrocor"],
] as const;

export const rivalTier = (score: number) => TIERS.find(([max]) => score < max)![1];
