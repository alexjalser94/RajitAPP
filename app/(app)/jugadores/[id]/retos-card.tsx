import Link from "next/link";
import { fmtEur } from "@/lib/market";
import { RESULT_LABEL, modalityLabel, type PlayerChallenges, type RivalRecord } from "@/lib/challenges";

// Retos aceptados del jugador (0090): balance, racha, cara a cara e historial.
export function RetosCard({ c }: { c: PlayerChallenges }) {
  if (!c.history.length) return null;
  const sign = (n: number) => `${n > 0 ? "+" : ""}${fmtEur(n)}`;
  const names = (l: RivalRecord[]) => `${l.map((r) => r.rival_name).join(", ")} (${l[0].n})`;
  return (
    <section className="card space-y-2" data-testid="retos-jugador">
      <h2 className="font-semibold">Retos</h2>
      <p className="text-sm">
        {c.played} disputados · {c.wins} victorias · {c.draws} empates · {c.losses} derrotas · balance <strong>{sign(c.net)}</strong>
        {c.played > 0 && <> · {Math.round((c.wins / c.played) * 100)} % de victorias</>}
      </p>
      <p className="text-xs text-muted">
        {c.streak && `Racha actual: ${c.streak.n} ${RESULT_LABEL[c.streak.result === "loss" ? "loss" : c.streak.result].toLowerCase()}${c.streak.n > 1 ? "s" : ""} · `}Mejor racha de victorias: {c.best_win_streak} · Peor racha de derrotas: {c.worst_loss_streak}
      </p>
      <p className="text-xs text-muted">Ganado: {fmtEur(c.gross_win)} · Perdido: {fmtEur(c.gross_loss)}</p>
      {c.victims.length > 0 && <p className="text-sm">{c.victims.length > 1 ? "Víctimas favoritas" : "Víctima favorita"}: <strong>{names(c.victims)}</strong></p>}
      {c.nemeses.length > 0 && <p className="text-sm">{c.nemeses.length > 1 ? "Bestias negras" : "Bestia negra"}: <strong>{names(c.nemeses)}</strong></p>}
      {c.head_to_head.length > 0 && (
        <details>
          <summary className="min-h-11 cursor-pointer py-2 text-sm font-semibold">Cara a cara</summary>
          <ul className="space-y-1 text-sm">
            {c.head_to_head.map((h) => <li key={h.rival_id}>vs {h.rival_name}: {h.wins}V {h.draws}E {h.losses}D · {sign(h.net)}</li>)}
          </ul>
        </details>
      )}
      <ul className="space-y-1 text-sm">
        {c.history.map((h) => (
          <li key={h.id}><Link href={`/partidos/${h.match_id}#retos`} className="flex min-h-11 items-center justify-between gap-2">
            <span className="min-w-0">{h.jornada ? `J${h.jornada} · ` : ""}vs {h.rival_name} · {modalityLabel(h.modality)}{h.rematch && " · revancha"}</span>
            <span className="shrink-0 text-muted">{RESULT_LABEL[h.result] ?? h.result}{h.result === "win" || h.result === "loss" ? ` ${sign(h.delta)}` : ""}</span>
          </Link></li>
        ))}
      </ul>
    </section>
  );
}
