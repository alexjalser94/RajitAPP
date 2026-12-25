import { HUMO_ZONES, fmt2, label, zoneOf, type PlayerHumometer } from "@/lib/humometro";
import { Gauge } from "../../gauge";

const pct = (v: number | null | undefined) => (v == null ? "—" : `${fmt2(v)} %`);
const tot = (s: PlayerHumometer["goals"]) => (s && s.n > 0 ? `${s.pred ?? 0} previstos · ${s.real ?? 0} reales` : "—");

// Humómetro (0111): solo pronósticos ya resueltos (públicos tras el cierre de votación) vía player_humometer.
// Los de reglas v2 (0123) mueven el valor de mercado; `eur` suma esos importes.
export function HumometroCard({ h, id }: { h: PlayerHumometer | null; id: string }) {
  if (!h || h.n === 0) return null;
  const prize = (["vendedor", "humilde", "realista"] as const).filter((k) => h.awards[k].includes(id));
  const PRIZE = { vendedor: "Vendedor de humo", humilde: "Falso humilde", realista: "Realista" };
  return (
    <section className="card space-y-2 border-brand" data-testid="humometro-jugador">
      <h2 className="font-semibold">Humómetro</h2>
      {!h.consolidated ? <p className="text-sm text-muted">En evaluación ({h.n} {h.n === 1 ? "pronóstico" : "pronósticos"}).</p> : (
        <>
          {h.h100 != null && (
            <>
              <Gauge value={h.h100} text={zoneOf(h.h100).label} zones={HUMO_ZONES} title="Nivel de humo" />
              <p className="text-center text-sm font-semibold">{zoneOf(h.h100).label}</p>
            </>
          )}
          <p className="text-sm"><span className="text-muted">Índice de humo (+ = se sobrevalora):</span> <strong>{h.bias != null ? fmt2(h.bias, true) : "—"}</strong></p>
          <p className="text-sm"><span className="text-muted">Precisión:</span> <strong>{h.precision != null ? Math.round(h.precision) : "—"}</strong>/100 · dentro de ±0,5: {pct(h.within_pct)}</p>
          {h.extras && h.extras.n > 0 && <p className="text-sm"><span className="text-muted">Categorías acertadas:</span> <strong>{h.extras.ok}</strong> de {h.extras.n}</p>}
          <p className="text-sm"><span className="text-muted">Goles:</span> {tot(h.goals)} · <span className="text-muted">Asistencias:</span> {tot(h.assists)}</p>
        </>
      )}
      <p className="text-sm"><span className="text-muted">Balance en valor de mercado esta temporada:</span> <strong className="whitespace-nowrap">{fmt2(h.eur, true)} €</strong></p>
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
                <span className="text-xs text-muted">{x.jornada ? `J${x.jornada}` : x.played_on}</span> esperaba {fmt2(x.exp_rating)} · real {fmt2(x.real_rating)} · {fmt2(x.d_rating, true)} · {label(x.label)}{x.delta != null && ` · ${fmt2(x.delta, true)} €`}
              </li>
            ))}
          </ul>
        </details>
      )}
      <p className="text-xs text-muted">Etiquetas humorísticas, sin valoración personal. Solo la precisión de la nota mueve el valor de mercado ficticio; los pronósticos con las reglas antiguas no.</p>
    </section>
  );
}
