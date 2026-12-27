import { activeStreaks, formLevel, habitualLabel, levelTone, rustLabel, trendLabel, type FormPoint, type PlayerForm } from "@/lib/form";
import { FormBadge } from "@/lib/form-ui";

const W = 320, H = 140, PX = 14, PT = 14, PB = 22;

// Gráfica de forma (0-100) por partido del equipo: F continua y base B discontinua. SVG propio, sin estado.
function FormChart({ pts }: { pts: FormPoint[] }) {
  const x = (i: number) => PX + (i * (W - 2 * PX)) / (pts.length - 1);
  const y = (v: number) => PT + (1 - v / 100) * (H - PT - PB);
  const line = (v: (p: FormPoint) => number) => pts.map((p, i) => `${i ? "L" : "M"}${x(i).toFixed(1)} ${y(v(p)).toFixed(1)}`).join(" ");
  const fs = pts.map((p) => p.f!);
  return (
    <svg viewBox={`0 0 ${W} ${H}`} role="img" aria-label={`Evolución de la forma: máximo ${Math.max(...fs)}, mínimo ${Math.min(...fs)}, actual ${fs[fs.length - 1]}; rendimiento base actual ${pts[pts.length - 1].b}.`} className="h-auto w-full" data-testid="forma-grafica">
      {[0, 50, 100].map((v) => <line key={v} x1={PX} x2={W - PX} y1={y(v)} y2={y(v)} stroke="var(--me-border)" strokeDasharray={v === 50 ? "3 3" : undefined} />)}
      <path d={line((p) => p.b!)} fill="none" stroke="var(--me-text-muted)" strokeWidth="1.5" strokeDasharray="4 3" strokeLinejoin="round" />
      <path d={line((p) => p.f!)} fill="none" stroke="var(--me-brand)" strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
      {pts.map((p, i) => (
        <g key={p.match_id}>
          <circle cx={x(i)} cy={y(p.f!)} r={i === pts.length - 1 ? 5 : 3} fill={p.played ? "var(--me-brand)" : "var(--me-surface)"} stroke="var(--me-brand)" />
          {(i === 0 || i === pts.length - 1 || i % Math.ceil(pts.length / 6) === 0) && (
            <text x={x(i)} y={H - 6} textAnchor={i === 0 ? "start" : i === pts.length - 1 ? "end" : "middle"} fontSize="10" fill="var(--me-text-muted)">{p.jornada ? `J${p.jornada}` : p.played_on.slice(5)}</text>
          )}
        </g>
      ))}
    </svg>
  );
}

// Estado de forma del jugador (0137): solo agregados de player_form / form_history, sin votos individuales.
export function FormCard({ f, hist }: { f: PlayerForm | null; hist: FormPoint[] }) {
  const pts = hist.filter((p) => p.f != null);
  // Máximo y mínimo solo con índice consolidado y en partidos jugados: una ausencia no es una mala nota.
  const solid = pts.filter((p) => p.played && !p.provisional).map((p) => p.f!);
  const diag = habitualLabel(f?.recent ?? null, f?.habitual ?? null);
  const streaks = activeStreaks(f?.streaks);
  const chips = (list: typeof streaks) => (
    <span className="flex flex-wrap gap-1 text-xs">
      {list.map((s) => <span key={s.key} className={`chip !min-h-0 !py-0.5 ${s.good ? "text-success" : "text-danger"}`}>{s.label} · {s.length}</span>)}
    </span>
  );
  return (
    <section className="card space-y-2" data-testid="forma-jugador">
      <h2 className="flex items-center justify-between gap-2 font-semibold">Estado de forma <FormBadge f={f ?? undefined} compact /></h2>
      {!f || f.form == null ? (
        <p className="text-sm text-muted">Sin datos: hace falta un partido jugado con nota.</p>
      ) : (
        <>
          <p className={`text-sm ${levelTone(f.form)}`}>{formLevel(f.form)} · {trendLabel(f.trend) ? `tendencia: ${trendLabel(f.trend)}` : "sin tendencia"}</p>
          {f.provisional && <p className="text-xs text-muted">Provisional: {f.n} de 5 partidos con nota.</p>}
          <dl className="grid grid-cols-[1fr_auto] gap-x-3 text-sm" data-testid="forma-desglose">
            <dt>Rendimiento reciente</dt><dd className="text-right font-mono">{f.base}</dd>
            <dt>Falta de rodaje</dt><dd className="text-right font-mono">{f.penalty ? `−${f.penalty}` : 0}</dd>
            <dt>Rodaje</dt><dd className="text-right">{rustLabel(f.misses, f.penalty)}{f.misses > 0 && ` · ${f.misses} sin jugar`}</dd>
          </dl>
          {!!f.last_scores?.length && <p className="text-sm">Últimas notas: <span className="font-mono">{f.last_scores.map((s) => Number(s).toLocaleString("es-ES")).join(" · ")}</span></p>}
          <p className="text-xs text-muted">
            {[solid.length > 0 && `Mejor forma: ${Math.max(...solid)} · Peor: ${Math.min(...solid)}`,
              f.delta_last != null && `Última jornada: ${f.delta_last > 0 ? "+" : ""}${f.delta_last}`].filter(Boolean).join(" · ")}
          </p>
          {diag ? (
            <p className="text-sm">Frente a su nivel habitual: <strong>{diag}</strong> <span className="text-xs text-muted">(habitual {Number(f.habitual).toFixed(2).replace(".", ",")} · reciente {Number(f.recent).toFixed(2).replace(".", ",")})</span></p>
          ) : <p className="text-xs text-muted">Nivel habitual: hacen falta 5 partidos anteriores a los últimos 5.</p>}
          {streaks.length > 0 && (
            <div className="space-y-1" data-testid="forma-rachas">
              <p className="text-xs text-muted">Rachas en partidos disputados:</p>
              {chips(streaks.slice(0, 3))}
              {streaks.length > 3 && (
                <details>
                  <summary className="flex min-h-11 cursor-pointer items-center text-xs text-muted">Ver todas ({streaks.length})</summary>
                  {chips(streaks.slice(3))}
                </details>
              )}
            </div>
          )}
          {pts.length > 1 && <><FormChart pts={pts} /><p className="text-xs text-muted">Línea continua: forma. Discontinua: rendimiento sin contar el rodaje. Punto hueco: no jugó.</p></>}
        </>
      )}
    </section>
  );
}
