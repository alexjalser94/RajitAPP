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

// Racha activa: etiqueta y mínimo para mostrarla (3; 2 en MVP/ÑVP consecutivos). Claves = player_form.streaks (0170).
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
  goals: { label: "Killer", good: true, min: 3 },
  assists: { label: "Camarero", good: true, min: 3 },
  green: { label: "Siempre en verde", good: true, min: 3 },
  nocard: { label: "Santo varón", good: true, min: 3 },
  clean: { label: "Muralla", good: true, min: 3 },
  nogoal: { label: "Pólvora mojada", good: false, min: 3 },
  noassist: { label: "Sequía creativa", good: false, min: 3 },
  red: { label: "Siempre en rojo", good: false, min: 3 },
  ghost: { label: "Expediente X", good: false, min: 3 },
  flat: { label: "Sin batería", good: false, min: 3 },
  card: { label: "Bomba de relojería", good: false, min: 3 },
  bench: { label: "Abonado al banquillo", good: false, min: 3 },
  butter: { label: "Manos de mantequilla", good: false, min: 3 },
};

/** Etiqueta de nivel; null = «Sin datos» (ningún partido con nota). */
export function formLevel(form: number | null): string | null {
  return form == null ? null : (byMin(LEVELS, form)?.label ?? null);
}

// Rodaje (0137) por ausencias seguidas. Es independiente del nivel de forma.
const RUST: readonly Band[] = [
  { min: 9, label: "Pieza de museo" },
  { min: 6, label: "Telarañas" },
  { min: 4, label: "Oxidado" },
  { min: 3, label: "Falta de rodaje" },
  { min: 2, label: "Sin ritmo" },
  { min: 0, label: "Activo" },
];

/** Estado de rodaje; «Recuperando rodaje» si arrastra penalización de una racha de ausencias anterior. */
export function rustLabel(misses: number, penalty: number): string {
  return misses < 2 && penalty > misses * 2 ? "Recuperando rodaje" : byMin(RUST, misses)!.label;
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

/** Rachas activas visibles (>= mínimo), de la más larga a la más corta. */
export function activeStreaks(streaks: Record<string, number> | null | undefined) {
  return Object.entries(STREAKS)
    .filter(([k, s]) => (streaks?.[k] ?? 0) >= s.min)
    .map(([k, s]) => ({ key: k, label: s.label, good: s.good, length: streaks![k] }))
    .sort((a, b) => b.length - a.length);
}

const signed = (v: number, d = 0) => `${v > 0 ? "+" : ""}${v.toLocaleString("es-ES", { minimumFractionDigits: d, maximumFractionDigits: d })}`;
const dev = (v: number) => `±${v.toLocaleString("es-ES", { minimumFractionDigits: 2 })}`;
const run = (v: number) => `${v} ${v === 1 ? "partido" : "partidos"}`;
/** Rankings del Termómetro (0170 form_rankings), en el orden en que se muestran. */
export const RANKINGS: Record<string, { label: string; hint: string; fmt: (v: number) => string }> = {
  calientes: { label: "Los más calientes", hint: "Mayor forma actual", fmt: String },
  congelador: { label: "El congelador", hint: "Menor forma actual", fmt: String },
  resucitados: { label: "Resucitados", hint: "Mayor subida en 3 partidos", fmt: (v) => signed(v) },
  titanic: { label: "Titanic", hint: "Mayor caída en 3 partidos", fmt: (v) => signed(v) },
  metronomo: { label: "Metrónomo", hint: "Las 5 últimas notas más parejas", fmt: dev },
  montana: { label: "Montaña rusa", hint: "Las 5 últimas notas más dispares", fmt: dev },
  milagro: { label: "Milagro", hint: "Más por encima de su nota habitual", fmt: (v) => signed(v, 2) },
  impostor: { label: "Impostor", hint: "Más por debajo de su nota habitual", fmt: (v) => signed(v, 2) },
  enchufado: { label: "Eterno enchufado", hint: "Más partidos seguidos con forma de 75 o más", fmt: run },
  crisis: { label: "Crisis eterna", hint: "Más partidos seguidos con forma por debajo de 35", fmt: run },
};
export type FormRank = { key: string; pos: number; player_id: string; value: number; provisional: boolean };

// Forma colectiva (0108 team_form): 10 tramos del doc; band = mínimo del tramo.
export const TEAM_BANDS: readonly Band[] = [
  { min: 90, label: "Brasil del 70" },
  { min: 80, label: "Candidatos a la Champions" },
  { min: 70, label: "Equipo serio" },
  { min: 60, label: "Proyecto ilusionante" },
  { min: 50, label: "Equipo de barrio" },
  { min: 40, label: "En tierra de nadie" },
  { min: 30, label: "Crisis institucional" },
  { min: 20, label: "Al borde del descenso emocional" },
  { min: 10, label: "Vestuario roto" },
  { min: 0, label: "Disolución del club" },
];
export const teamLevel = (form: number | null) => (form == null ? null : (byMin(TEAM_BANDS, form)?.label ?? null));

type TeamStreak = { current: number; best: number };
export type TeamForm = {
  form: number | null; band: number | null; n: number; trend: number | null;
  last: { match_id: string; res: "V" | "E" | "D"; gf: number; ga: number; r: number; incomplete: boolean }[];
  streaks: Record<"win" | "unbeaten" | "loss" | "winless" | "scoring" | "clean", TeamStreak>;
};
export const TEAM_STREAKS = { win: "victorias", unbeaten: "sin perder", loss: "derrotas", winless: "sin ganar", scoring: "marcando", clean: "portería a cero" } as const;

/** Fila de player_form (0137): form = base - penalty; provisional = menos de 5 partidos con nota. */
export type PlayerForm = {
  player_id: string; form: number | null; trend: number | null; n: number; rusty: boolean;
  last_scores: number[] | null; habitual: number | null; recent: number | null; streaks: Record<string, number> | null;
  base: number | null; penalty: number; misses: number; provisional: boolean | null; delta_last: number | null;
};
/** Fila de form_history (0137): una por partido del equipo; r y score son null si no jugó o no tuvo nota. */
export type FormPoint = {
  match_id: string; jornada: number | null; played_on: string; played: boolean; r: number | null; b: number | null;
  penalty: number; f: number | null; score: number | null; provisional: boolean | null;
};

/** Color del nivel y flecha de tendencia para la UI. */
export const levelTone = (f: number) => (f >= 65 ? "text-success" : f >= 45 ? "text-muted" : "text-danger");
export const trendArrow = (t: number | null) => (t == null ? "" : t >= 3 ? "▲" : t <= -3 ? "▼" : "→");
export const fmtTrend = (t: number | null) => (t == null ? "sin tendencia" : `${t > 0 ? "+" : ""}${t}`);
