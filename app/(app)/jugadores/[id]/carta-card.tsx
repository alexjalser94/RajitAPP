import Link from "next/link";
import { editionInfo, type PlayerCard } from "@/lib/cards";
import { PlayerCardView } from "@/lib/player-card";

// Carta del jugador (0094/0112): media, atributos y evolución; solo agregados de player_card. Nunca nº de votos.
export function CartaCard({ c, name, position, self, photo }: { c: PlayerCard | null; name: string; position: string | null; self: boolean; photo?: string | null }) {
  if (!c) return null;
  const v2 = c.version === 2;
  const h = c.history;
  const last = v2 ? (c.delta_last ?? null) : h.length > 1 ? Math.round(h[h.length - 1].overall) - Math.round(h[h.length - 2].overall) : null;
  const d = c.display;
  const dEd = d ? editionInfo(d.edition) : undefined;
  // Atributos con valor provisional (aún sin el mínimo de valoraciones) llevan asterisco.
  const base = v2 ? { ...c, estimated: Object.entries(c.attr_status ?? {}).filter(([, s]) => s !== "ok").map(([k]) => k) } : c;
  const baseCard = <PlayerCardView name={name} position={c.position ?? position} card={base} photo={photo} />;
  return (
    <section className="card space-y-2" data-testid="carta-jugador">
      <h2 className="font-semibold">Carta</h2>
      {self && c.display_invalid && (
        <p role="status" className="rounded-xl border border-brand p-2 text-sm">
          Tu carta visible ya no está en tu colección: se muestra la carta base. Elige otra en tu álbum.
        </p>
      )}
      {d ? (
        <>
          <PlayerCardView name={name} position={d.gk ? "POR" : position} card={{ ...d, version: 2 }} edition={d.edition} photo={photo}
            note={`Edición histórica${d.jornada ? ` · J${d.jornada}` : ""}`} />
          <p className="text-xs text-muted">
            {dEd?.label}. Media actual: {c.overall ?? "—"}{last != null && last !== 0 && <> {last > 0 ? "↑" : "↓"}{Math.abs(last)}</>} · Media en aquella jornada: {d.overall ?? "—"}.
          </p>
          <details>
            <summary className="inline-flex min-h-11 cursor-pointer items-center text-sm text-accent underline">Ver carta base actual</summary>
            {baseCard}
          </details>
        </>
      ) : baseCard}
      {v2 && c.status === "sin_datos" && (
        <p className="text-sm text-muted">Sin datos: aún no hay valoraciones suficientes de los compañeros.</p>
      )}
      {v2 && c.status === "provisional" && (
        <p className="text-sm text-muted">Valoración provisional: se consolida al llegar al mínimo de valoraciones y al jugar partidos.</p>
      )}
      {v2 && c.campaign_pending && <p className="text-sm text-muted">Hay una valoración de cartas en curso.</p>}
      {v2 && c.recalibration_needed && <p className="text-sm text-muted">Cambió la posición (campo/portería): pendiente de recalibración.</p>}
      <p className="text-xs text-muted">
        {c.provisional ? (v2 ? "" : `Provisional: se consolida con 5 partidos válidos (${c.n} hasta ahora).`) : `${c.n} partidos válidos.`}
        {c.max != null && <> Máx. {c.max} · mín. {c.min}{last != null && <> · última jornada {last > 0 ? "+" : ""}{last}</>}</>}
        {c.estimated.length > 0 && " · * estimado (datos insuficientes)"}
        {v2 && Object.values(c.attr_status ?? {}).some((s) => s === "provisional") && " · * provisional (pocas valoraciones)"}
      </p>
      {h.length > 1 && (
        <p className="font-mono text-xs text-muted" aria-label="Evolución de la media">
          {h.map((p) => `${p.jornada ? `J${p.jornada}` : p.played_on.slice(5)} ${Math.round(p.overall)}`).join(" · ")}
        </p>
      )}
      {!self && <Link href={`/perfil/cartas?de=${c.player_id}`} className="mr-4 inline-flex min-h-11 items-center text-sm text-accent underline">Ver su colección de cartas</Link>}
      <Link href={self ? "/perfil/cartas" : `/perfil/cartas?vs=${c.player_id}`} className="inline-flex min-h-11 items-center text-sm text-accent underline">
        {self ? "Ver mi álbum de cartas" : "Comparar con mi carta"}
      </Link>
    </section>
  );
}
