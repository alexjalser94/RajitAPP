// Estado de forma (A4): etiquetas puras sobre lo que devuelve player_form. Umbrales = spec, a calibrar con histórico.
export type Band = { min: number; label: string };

const byMin = <T extends Band>(bands: readonly T[], v: number) => bands.find((b) => v >= b.min);

export const LEVELS: readonly Band[] = [
  { min: 95, label: "Balón de Oro en potencia" },
  { min: 85, label: "Modo Dios 🔥" },
  { min: 75, label: "Enchufado ⚡" },
  { min: 65, label: "En buena forma" },
  { min: 55, label: "Futbolista funcional" },
  { min: 45, label: "Ni fu ni fa" },
  { min: 35, label: "Empieza a preocupar" },
  { min: 25, label: "En crisis" },
  { min: 15, label: "En caída libre" },
  { min: 5, label: "Desahuciado" },
  { min: 0, label: "Retirada inminente" },
];

export const TRENDS: readonly Band[] = [
  { min: 15, label: "Como un cohete" },
  { min: 8, label: "En ascenso" },
  { min: 3, label: "Mejorando" },
  { min: -2, label: "Estable" },
  { min: -7, label: "Empeorando" },
  { min: -14, label: "En descenso" },
  { min: -Infinity, label: "Sin paracaídas" },
];

// Diferencia de notas (reciente - habitual), no puntos de forma.
export const HABITUAL: readonly Band[] = [
  { min: 2, label: "El milagro" },
  { min: 1, label: "Por encima de sus posibilidades" },
  { min: 0.5, label: "Mejor versión" },
  { min: -0.49, label: "Siendo él mismo" },
  { min: -0.99, label: "Algo le pasa" },
  { min: -1.99, label: "No es ni su sombra" },
  { min: -Infinity, label: "Se busca al futbolista original" },
];

// Racha activa: etiqueta y mínimo para mostrarla (3; 2 en MVP/ÑVP consecutivos).
export const STREAKS: Record<string, { label: string; good: boolean; min: number }> = {
  ge8: { label: "En llamas", good: true, min: 3 },
  mvp: { label: "El Rey", good: true, min: 2 },
  dandy: { label: "Elegancia pura", good: true, min: 3 },
  noneg: { label: "Intachable", good: true, min: 3 },
  improving: { label: "Resurrección", good: true, min: 3 },
  pos_gt_neg: { label: "Buena reputación", good: true, min: 3 },
  ge6: { label: "Indiscutible", good: true, min: 3 },
  lt5: { label: "Hundimiento", good: false, min: 3 },
  vaya: { label: "Cono indiscutible", good: false, min: 2 },
  worsening: { label: "Tocando fondo", good: false, min: 3 },
  neg_gt_pos: { label: "Circo ambulante", good: false, min: 3 },
};

/** Etiqueta de nivel; null = «En evaluación» (menos de 3 partidos). */
export function formLevel(form: number | null): string | null {
  return form == null ? null : (byMin(LEVELS, form)?.label ?? null);
}

/** Etiqueta de tendencia; null = «sin datos». */
export function trendLabel(trend: number | null): string | null {
  return trend == null ? null : (byMin(TRENDS, trend)?.label ?? null);
}

/** Diagnóstico frente al nivel habitual; null si no hay habitual (necesita 5 partidos anteriores). */
export function habitualLabel(recent: number | null, habitual: number | null): string | null {
  if (recent == null || habitual == null) return null;
  return byMin(HABITUAL, Math.round((recent - habitual) * 100) / 100)?.label ?? null;
}

/** Rachas activas visibles (>= mínimo) a partir de player_form.streaks. */
export function activeStreaks(streaks: Record<string, number> | null | undefined) {
  return Object.entries(STREAKS)
    .filter(([k, s]) => (streaks?.[k] ?? 0) >= s.min)
    .map(([k, s]) => ({ key: k, label: s.label, good: s.good, length: streaks![k] }));
}
