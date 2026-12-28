import { fmtTrend, formLevel, levelTone, rustLabel, trendArrow, type PlayerForm, type TeamForm } from "@/lib/form";

// Últimos resultados del equipo, del más antiguo al más reciente.
export function TeamResults({ last }: { last: TeamForm["last"] }) {
  return (
    <span className="flex gap-1 font-mono text-sm font-bold">
      {[...last].reverse().map((l) => (
        <span key={l.match_id} title={`${l.gf}-${l.ga}`} className={l.res === "V" ? "text-success" : l.res === "D" ? "text-danger" : "text-muted"}>{l.res}</span>
      ))}
    </span>
  );
}

// Índice + nivel + tendencia; «Sin datos» si no hay ningún partido con nota.
// compact: sin nivel ni tendencia, para donde la pantalla ya los escribe al lado.
export function FormBadge({ f, compact = false }: { compact?: boolean; f: Pick<PlayerForm, "form" | "trend" | "rusty" | "provisional" | "misses" | "penalty"> | undefined }) {
  if (!f || f.form == null) return <span className="text-xs text-muted">Sin datos</span>;
  const t = f.trend;
  return (
    <span className="flex shrink-0 flex-col items-end">
      <span className={`font-mono text-lg font-extrabold ${levelTone(f.form)}`}>{f.form}</span>
      {!compact && (
        <span className="text-[11px] text-muted">
          {formLevel(f.form)} · <span className={t == null ? "" : t >= 3 ? "text-success" : t <= -3 ? "text-danger" : ""}>{trendArrow(t)} {fmtTrend(t)}</span>
        </span>
      )}
      {f.provisional && <span className="chip !min-h-0 !py-0 text-[10px]">Provisional</span>}
      {f.rusty && <span className="chip !min-h-0 !py-0 text-[10px]">🥶 {rustLabel(f.misses, f.penalty)}</span>}
    </span>
  );
}
