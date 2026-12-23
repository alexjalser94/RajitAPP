import Link from "next/link";
import type { PlayerCard } from "@/lib/cards";
import { PlayerCardView } from "@/lib/player-card";

// Carta del jugador (0094): media, atributos y evolución; solo agregados de player_card.
export function CartaCard({ c, name, position, self, photo }: { c: PlayerCard | null; name: string; position: string | null; self: boolean; photo?: string | null }) {
  if (!c) return null;
  const h = c.history;
  const last = h.length > 1 ? Math.round(h[h.length - 1].overall) - Math.round(h[h.length - 2].overall) : null;
  return (
    <section className="card space-y-2" data-testid="carta-jugador">
      <h2 className="font-semibold">Carta</h2>
      <PlayerCardView name={name} position={position} card={c} photo={photo} />
      <p className="text-xs text-muted">
        {c.provisional ? `Provisional: se consolida con 5 partidos válidos (${c.n} hasta ahora).` : `${c.n} partidos válidos.`}
        {c.max != null && <> Máx. {c.max} · mín. {c.min}{last != null && <> · última jornada {last > 0 ? "+" : ""}{last}</>}</>}
        {c.estimated.length > 0 && " · * estimado (datos insuficientes)"}
      </p>
      {h.length > 1 && (
        <p className="font-mono text-xs text-muted" aria-label="Evolución de la media">
          {h.map((p) => `${p.jornada ? `J${p.jornada}` : p.played_on.slice(5)} ${Math.round(p.overall)}`).join(" · ")}
        </p>
      )}
      <Link href={self ? "/perfil/cartas" : `/perfil/cartas?vs=${c.player_id}`} className="inline-flex min-h-11 items-center text-sm text-accent underline">
        {self ? "Ver mi álbum de cartas" : "Comparar con mi carta"}
      </Link>
    </section>
  );
}
