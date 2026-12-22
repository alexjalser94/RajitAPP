import { fmtTrend, formLevel, levelTone, trendArrow, type PlayerForm } from "@/lib/form";

// Índice + nivel + tendencia; «En evaluación» si no hay índice (menos de 3 partidos).
export function FormBadge({ f }: { f: Pick<PlayerForm, "form" | "trend" | "rusty"> | undefined }) {
  if (!f || f.form == null) return <span className="text-xs text-muted">En evaluación</span>;
  const t = f.trend;
  return (
    <span className="flex shrink-0 flex-col items-end">
      <span className={`font-mono text-lg font-extrabold ${levelTone(f.form)}`}>{f.form}</span>
      <span className="text-[11px] text-muted">
        {formLevel(f.form)} · <span className={t == null ? "" : t >= 3 ? "text-success" : t <= -3 ? "text-danger" : ""}>{trendArrow(t)} {fmtTrend(t)}</span>
      </span>
      {f.rusty && <span className="chip !min-h-0 !py-0 text-[10px]">🥶 oxidado</span>}
    </span>
  );
}
