import Link from "next/link";
import type { PlayerForm } from "@/lib/form";
import { FormBadge } from "@/lib/form-ui";
import { Avatar } from "../../ui";

type P = { id: string; display_name: string; avatar_path: string | null };

// Termómetro de forma (0091): ranking por índice; en evaluación y oxidados van aparte (el oxidado conserva su último índice).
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
      <p className="text-xs text-muted">Forma de los últimos 5 partidos jugados (la nota pesa 70 %, premios 20 %, chapas 10 %). Con menos de 3 partidos, en evaluación; tras 4 jornadas sin jugar, oxidado.</p>
      {rank.length > 0 ? <ol className="card flex flex-col gap-1" aria-label="Termómetro de forma">{rank.map((p, i) => row(p, i))}</ol>
        : <p className="card text-sm text-muted">Nadie tiene aún forma: hacen falta 3 partidos jugados.</p>}
      {rusty.length > 0 && <section><h2 className="mb-1 text-sm font-semibold">Oxidados</h2><ul className="card flex flex-col gap-1">{rusty.map((p) => row(p, null))}</ul></section>}
      {evalu.length > 0 && <section><h2 className="mb-1 text-sm font-semibold">En evaluación</h2><ul className="card flex flex-col gap-1">{evalu.map((p) => row(p, null))}</ul></section>}
    </>
  );
}
