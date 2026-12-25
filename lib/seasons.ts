// Temporadas (0098): fechas fijadas por el admin; un partido es de la temporada con mayor inicio <= su fecha.
export type Season = { id: number; label: string; starts_on: string; ends_on: string; is_current: boolean; matches: number };

// Ventana [lo, hi) de season_windows(); PostgREST serializa los extremos como "-infinity"/"infinity" (comparables como texto).
export type SeasonWindow = { id: number; label: string; ends_on: string; lo: string; hi: string };
export const seasonAt = (windows: SeasonWindow[], date: string) => windows.find((w) => date >= w.lo && date < w.hi);

export const SEASON_LABEL_RE = /^\d{4}\/\d{2}$/;

// Etiqueta por defecto para una fecha de inicio: julio-diciembre abre "AAAA/AA+1"; enero-junio, la del año anterior.
export function seasonLabelFor(startsOn: string): string {
  const [y, m] = startsOn.split("-").map(Number);
  const start = m < 7 ? y - 1 : y;
  return `${start}/${String((start + 1) % 100).padStart(2, "0")}`;
}
