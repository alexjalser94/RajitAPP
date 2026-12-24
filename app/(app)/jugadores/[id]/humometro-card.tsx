import { fmt2, label, type PlayerHumometer } from "@/lib/humometro";

const pct = (v: number | null | undefined) => (v == null ? "—" : `${fmt2(v)} %`);
const tot = (s: PlayerHumometer["goals"]) => (s && s.n > 0 ? `${s.pred ?? 0} previstos · ${s.real ?? 0} reales` : "—");

// Humómetro (0111): solo pronósticos ya resueltos (públicos tras el cierre de votación) vía player_humometer. Humor, sin efecto en mercado.
export function HumometroCard({ h, id }: { h: PlayerHumometer | null; id: string }) {
  if (!h || h.n === 0) return null;
  const prize = (["vendedor", "humilde", "realista"] as const).filter((k) => h.awards[k].includes(id));
  const PRIZE = { vendedor: "Vendedor de humo", humilde: "Falso humilde", realista: "Realista" };
  return (
    <section className="card space-y-2 border-brand" data-testid="humometro-jugador">
      <h2 className="font-semibold">Humómetro</h2>
      {!h.consolidated ? <p className="text-sm text-muted">En evaluación ({h.n} {h.n === 1 ? "pronóstico" : "pronósticos"}).</p> : (
        <>
          <p className="text-sm"><span className="text-muted">Índice de humo (+ = se sobrevalora):</span> <strong>{h.bias != null ? fmt2(h.bias, true) : "—"}</strong></p>
          <p className="text-sm"><span className="text-muted">Precisión:</span> <strong>{h.precision != null ? Math.round(h.precision) : "—"}</strong>/100 · dentro de ±0,5: {pct(h.within_pct)}</p>
          <p className="text-sm"><span className="text-muted">Goles:</span> {tot(h.goals)} · <span className="text-muted">Asistencias:</span> {tot(h.assists)}</p>
        </>
      )}
      {prize.length > 0 && <p className="flex flex-wrap gap-1 text-xs">{prize.map((k) => <span key={k} className="chip !min-h-0 !py-0.5">{PRIZE[k]}</span>)}</p>}
      {h.consolidated && (h.best.length > 0 || h.worst.length > 0) && (
        <p className="text-xs text-muted">
          {h.best[0] && <>Mejor pronóstico: {h.best[0].jornada ? `J${h.best[0].jornada}` : "—"} ({fmt2(h.best[0].d_rating, true)}). </>}
          {h.worst[0] && <>Mayor humo: {h.worst[0].jornada ? `J${h.worst[0].jornada}` : "—"} ({fmt2(h.worst[0].d_rating, true)}).</>}
        </p>
      )}
      {h.history.length > 0 && (
        <details className="text-sm">
          <summary className="min-h-11 cursor-pointer py-2">Historial ({h.history.length})</summary>
          <ul className="space-y-1">
            {h.history.map((x) => (
              <li key={x.match_id}>
                <span className="text-xs text-muted">{x.jornada ? `J${x.jornada}` : x.played_on}</span> esperaba {fmt2(x.exp_rating)} · real {fmt2(x.real_rating)} · {fmt2(x.d_rating, true)} · {label(x.label)}
              </li>
            ))}
          </ul>
        </details>
      )}
      <p className="text-xs text-muted">Etiquetas humorísticas, sin valoración personal ni efecto en el mercado.</p>
    </section>
  );
}
