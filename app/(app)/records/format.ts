import { fmtEur } from "@/lib/market";
import { unitFor } from "@/lib/monthly";

const NOTES = new Set(["nota_max", "nota_min", "forma_max", "media_max", "media_min", "nota_media_temporada_max",
  "nota_media_temporada_min", "nota_media_historica_max", "nota_media_historica_min", "humo_error_min", "humo_error_max",
  "humo_mae_min", "humo_mae_max"]);
const num = (v: number, d = 0) => Number(v).toLocaleString("es-ES", { maximumFractionDigits: d });

// Valor con su unidad: euros, notas (2 decimales), rachas en partidos, diferencias de goles.
export function fmtValue(key: string, unit: string | undefined, v: number, section: string) {
  if (unit === "€") return `${key.includes("subida") || key === "retos_balance" ? (v > 0 ? "+" : "") : ""}${fmtEur(v)}`;
  if (NOTES.has(key)) return num(v, 2);
  if (unit === "%") return `${num(v, 1)} %`;
  if (unit === "partidos") return `${num(v)} partido${v === 1 ? "" : "s"}`;
  if (section === "racha" || key === "partidos_total") return `${num(v)} partido${v === 1 ? "" : "s"}`;
  if (key === "victoria_max" || key === "derrota_max") return `${num(v)} ${unitFor(v, "goles de diferencia")}`;
  if (section === "equipo" && !unit) return `${num(v)} ${unitFor(v, "goles")}`;
  const u = unit ?? (key.startsWith("goles") ? "goles" : key.startsWith("asistencias") ? "asist." : undefined);
  return u ? `${num(v)} ${unitFor(v, u)}` : num(v);
}

export const fmtDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" });
export const when = (m: { jornada?: number | null; played_on?: string }) =>
  `${m.jornada ? `J${m.jornada} · ` : ""}${m.played_on ? fmtDate(m.played_on) : "?"}`;
