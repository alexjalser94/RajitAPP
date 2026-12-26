import Link from "next/link";
import type { PlayerForm } from "@/lib/form";
import { FormBadge } from "@/lib/form-ui";
import { Avatar } from "../../ui";

type P = { id: string; display_name: string; avatar_path: string | null };

// Termómetro de forma (0137): ranking por índice; inactivos (4 o más ausencias seguidas) y sin datos van aparte.
export function Termometro({ players, forms, urls, meId }: { players: P[]; forms: PlayerForm[]; urls: Record<string, string>; meId: string }) {
  const by = new Map(forms.map((f) => [f.player_id, f]));
  const name = (a: P, b: P) => a.display_name.localeCompare(b.display_name);
  const rank = players.filter((p) => by.get(p.id)?.form != null && !by.get(p.id)!.rusty)
    .sort((a, b) => by.get(b.id)!.form! - by.get(a.id)!.form! || name(a, b));
  const rusty = players.filter((p) => by.get(p.id)?.form != null && by.get(p.id)!.rusty)
    .sort((a, b) => by.get(b.id)!.form! - by.get(a.id)!.form! || name(a, b));
  const evalu = players.filter((p) => by.get(p.id)?.form == null).sort(name);
  const row = (p: P, i: number | null) => (
    <li key={p.id} className={`row flex items-center gap-3 rounded-xl px-2 py-2 ${p.id === meId ? "bg-[var(--brand-tint)] font-semibold text-accent" : ""}`} data-testid="forma-row">
      <span className="min-w-6 shrink-0 text-center font-mono text-muted">{i == null ? "–" : i + 1}</span>
      <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={32} />
      <Link href={`/jugadores/${p.id}`} className="flex min-h-11 min-w-0 flex-1 items-center"><span className="truncate">{p.display_name}{p.id === meId ? " (tú)" : ""}</span></Link>
      <FormBadge f={by.get(p.id)} />
    </li>
  );
  if (!players.length) return <p className="card text-sm text-muted">Aún no hay jugadores.</p>;
  return (
    <>
      <p className="text-xs text-muted">Forma de los últimos 5 partidos jugados (la nota pesa 80 %, premios 15 %, chapas 5 %) menos la falta de rodaje. Con menos de 5 partidos es provisional; tras 4 partidos seguidos sin jugar, inactivo.</p>
      {rank.length > 0 ? <ol className="card flex flex-col gap-1" aria-label="Termómetro de forma">{rank.map((p, i) => row(p, i))}</ol>
        : <p className="card text-sm text-muted">Nadie tiene aún forma: hace falta un partido jugado con nota.</p>}
      {rusty.length > 0 && <section><h2 className="mb-1 text-sm font-semibold">Inactivos</h2><ul className="card flex flex-col gap-1">{rusty.map((p) => row(p, null))}</ul></section>}
      {evalu.length > 0 && <section><h2 className="mb-1 text-sm font-semibold">Sin datos</h2><ul className="card flex flex-col gap-1">{evalu.map((p) => row(p, null))}</ul></section>}
    </>
  );
}
