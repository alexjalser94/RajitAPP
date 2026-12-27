// Rarezas y grados de trofeos. Umbrales repetidos en `trophy_thresholds` (0154): cambiarlos a la vez.
export type Rarity = "common" | "uncommon" | "rare" | "epic" | "legendary";
export type TrophyScale = "mf" | "f" | "i" | "x" | "t" | "c";

export const RARITIES: Record<Rarity, { label: string; color: string }> = {
  common: { label: "Común", color: "#9CA3AF" },
  uncommon: { label: "Poco común", color: "#22C55E" },
  rare: { label: "Raro", color: "#3B82F6" },
  epic: { label: "Épico", color: "#A855F7" },
  legendary: { label: "Legendario", color: "#D4AF37" },
};

/** Índice = grado (0 = bloqueado o único). */
export const GRADES = [
  { id: "none", label: "Bloqueado" },
  { id: "wood", label: "Madera" },
  { id: "bronze", label: "Bronce" },
  { id: "silver", label: "Plata" },
  { id: "gold", label: "Oro" },
  { id: "platinum", label: "Platino" },
  { id: "diamond", label: "Diamante" },
] as const;

/** Obtenciones necesarias para cada grado, de Madera a Diamante. */
export const THRESHOLDS: Record<TrophyScale, readonly number[]> = {
  mf: [1, 5, 10, 25, 50, 100],
  f: [1, 3, 5, 10, 20, 40],
  i: [1, 2, 4, 7, 12, 20],
  x: [1, 2, 3, 5, 7, 10],
  t: [1, 2, 3, 5, 7, 10],
  c: [1, 2, 4, 10, 20, 40],
};

export const trophyGrade = (n: number, scale: TrophyScale) => THRESHOLDS[scale].filter((t) => n >= t).length;

/** Umbral del grado actual, deducido del siguiente y de `n` (`my_trophies` no devuelve la escala). */
// shortcut: Oro con siguiente 10 es f (5) o c (4) y con n >= 5 se toma 5; devolver `scale` en la RPC si `c` se usa.
export const prevThreshold = (grade: number, nextAt: number, n: number) =>
  Math.max(0, ...Object.values(THRESHOLDS).filter((s) => s[grade] === nextAt && s[grade - 1] <= n).map((s) => s[grade - 1]));
