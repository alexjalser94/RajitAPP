import { STREAKS, activeStreaks, formLevel, habitualLabel, levelTone, trendLabel, type FormPoint, type PlayerForm } from "@/lib/form";
import { FormBadge } from "@/lib/form-ui";

const W = 320, H = 140, PX = 14, PT = 14, PB = 22;

// Gráfica de forma (0-100) por partido; SVG propio, sin estado.
function FormChart({ pts }: { pts: FormPoint[] }) {
  const x = (i: number) => PX + (i * (W - 2 * PX)) / (pts.length - 1);
  const y = (v: number) => PT + (1 - v / 100) * (H - PT - PB);
  const line = pts.map((p, i) => `${i ? "L" : "M"}${x(i).toFixed(1)} ${y(p.f!).toFixed(1)}`).join(" ");
  const fs = pts.map((p) => p.f!);
  return (
    <svg viewBox={`0 0 ${W} ${H}`} role="img" aria-label={`Evolución de la forma: máximo ${Math.round(Math.max(...fs))}, mínimo ${Math.round(Math.min(...fs))}, actual ${Math.round(fs[fs.length - 1])}.`} className="h-auto w-full" data-testid="forma-grafica">
      {[0, 50, 100].map((v) => <line key={v} x1={PX} x2={W - PX} y1={y(v)} y2={y(v)} stroke="var(--me-border)" strokeDasharray={v === 50 ? "3 3" : undefined} />)}
      <path d={line} fill="none" stroke="var(--me-brand)" strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
      {pts.map((p, i) => (
        <g key={p.match_id}>
          <circle cx={x(i)} cy={y(p.f!)} r={i === pts.length - 1 ? 5 : 3} fill="var(--me-brand)" />
          {(i === 0 || i === pts.length - 1 || i % Math.ceil(pts.length / 6) === 0) && (
            <text x={x(i)} y={H - 6} textAnchor={i === 0 ? "start" : i === pts.length - 1 ? "end" : "middle"} fontSize="10" fill="var(--me-text-muted)">{p.jornada ? `J${p.jornada}` : p.played_on.slice(5)}</text>
          )}
        </g>
      ))}
    </svg>
  );
}

// Estado de forma del jugador (0091): solo agregados de player_form / form_history, sin votos individuales.
export function FormCard({ f, hist }: { f: PlayerForm | null; hist: FormPoint[] }) {
  const pts = hist.filter((p) => p.f != null);
  const best = pts.length ? Math.round(Math.max(...pts.map((p) => p.f!))) : null;
  const worst = pts.length ? Math.round(Math.min(...pts.map((p) => p.f!))) : null;
  const last = pts.length > 1 ? Math.round(pts[pts.length - 1].f!) - Math.round(pts[pts.length - 2].f!) : null;
  const diag = habitualLabel(f?.recent ?? null, f?.habitual ?? null);
  const streaks = activeStreaks(f?.streaks);
  return (
    <section className="card space-y-2" data-testid="forma-jugador">
      <h2 className="flex items-center justify-between gap-2 font-semibold">Estado de forma <FormBadge f={f ?? undefined} /></h2>
      {!f || f.form == null ? (
        <p className="text-sm text-muted">En evaluación: hacen falta 3 partidos jugados ({f?.n ?? 0} hasta ahora).</p>
      ) : (
        <>
          <p className={`text-sm ${levelTone(f.form)}`}>{formLevel(f.form)} · tendencia: {trendLabel(f.trend) ?? "sin datos"}{f.rusty && " · 🥶 oxidado (último índice conservado)"}</p>
          {!!f.last_scores?.length && <p className="text-sm">Últimas notas: <span className="font-mono">{f.last_scores.map((s) => Number(s).toLocaleString("es-ES")).join(" · ")}</span></p>}
          <p className="text-xs text-muted">
            {best != null && <>Mejor forma: {best} · Peor: {worst}{last != null && <> · Última jornada: {last > 0 ? "+" : ""}{last}</>}</>}
          </p>
          {diag ? (
            <p className="text-sm">Frente a su nivel habitual: <strong>{diag}</strong> <span className="text-xs text-muted">(habitual {Number(f.habitual).toFixed(2)} · reciente {Number(f.recent).toFixed(2)})</span></p>
          ) : <p className="text-xs text-muted">Nivel habitual: hacen falta 5 partidos anteriores a los últimos 5.</p>}
          {streaks.length > 0 && (
            <p className="flex flex-wrap gap-1 text-xs">
              {streaks.map((s) => <span key={s.key} className={`chip !min-h-0 !py-0.5 ${s.good ? "text-success" : "text-danger"}`}>{STREAKS[s.key].label} · {s.length}</span>)}
            </p>
          )}
          {pts.length > 1 && <FormChart pts={pts} />}
        </>
      )}
    </section>
  );
}
