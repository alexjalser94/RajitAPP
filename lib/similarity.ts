// Parecido entre motes (alta de un jugador frente a perfiles pendientes de la convocatoria). Puro, testeado con node --test.

export const SUGGEST_MIN = 0.6;

// Minúsculas, sin acentos, sin emojis/símbolos/espacios: solo letras y dígitos.
export const normalizeMote = (s: string) => s.normalize("NFKD").replace(/\p{M}/gu, "").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");

function levenshtein(a: string, b: string) {
  let prev = Array.from({ length: b.length + 1 }, (_, j) => j);
  for (let i = 1; i <= a.length; i++) {
    const cur = [i];
    for (let j = 1; j <= b.length; j++) cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    prev = cur;
  }
  return prev[b.length];
}

// 1 = exacto; 0.8-0.95 = uno contiene al otro (más cuanto más cubre); si no, 1 - Levenshtein/longitud mayor (máx. 0.79).
export function moteScore(a: string, b: string): number {
  const x = normalizeMote(a), y = normalizeMote(b);
  if (!x || !y) return 0;
  if (x === y) return 1;
  const [s, l] = x.length <= y.length ? [x, y] : [y, x];
  if (l.includes(s)) return 0.8 + 0.15 * (s.length / l.length);
  return Math.min(0.79, 1 - levenshtein(x, y) / l.length);
}

// Ordena por parecido (desc., luego alfabético) y marca como sugerido solo el primero si llega al umbral.
export function rankByMote<T extends { display_name: string }>(names: string[], items: T[]): { items: (T & { score: number })[]; suggested: T | null } {
  const scored = items
    .map((it) => ({ ...it, score: Math.max(0, ...names.map((n) => moteScore(n, it.display_name))) }))
    .sort((a, b) => b.score - a.score || a.display_name.localeCompare(b.display_name, "es"));
  return { items: scored, suggested: scored[0] && scored[0].score >= SUGGEST_MIN ? scored[0] : null };
}
