import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { AWARDS, fmtDate } from "@/lib/matches";
import { ShareButton } from "../../../../ui";

type Summary = {
  played_on: string;
  opponent: string;
  goals_for: number;
  goals_against: number;
  mvp: string[];
  dandy: string[];
  vaya_dia: string[];
  best: { name: string; score: number } | null;
  worst: { name: string; score: number } | null;
  top_badge: { emoji: string; label: string; n: number } | null;
};

export default async function ResumenPage({ params }: PageProps<"/partidos/[id]/resumen">) {
  const { id } = await params;
  const { supabase } = await requireMember();
  const { data } = await supabase.rpc("match_summary", { p_match: id });
  const s = data as Summary | null;
  if (!s) notFound();
  const { data: rv } = await supabase.rpc("match_rival", { p_match: id });
  const rival = (rv as { avg_score: number; tier: string }[] | null)?.[0];

  const lines = [
    `RajitAPP · vs ${s.opponent} ${s.goals_for}-${s.goals_against}`,
    ...(["mvp", "dandy", "vaya_dia"] as const).filter((k) => s[k].length).map((k) => `${AWARDS[k]}: ${s[k].join(", ")}`),
    s.best && `⭐ Mejor nota: ${s.best.name} ${Number(s.best.score).toFixed(2)}`,
    s.worst && `📉 Peor nota: ${s.worst.name} ${Number(s.worst.score).toFixed(2)}`,
    rival && `🆚 Rival: ${rival.tier} (${Number(rival.avg_score).toFixed(2)})`,
    s.top_badge && `${s.top_badge.emoji} Chapa del partido: ${s.top_badge.label} ×${s.top_badge.n}`,
  ].filter((l): l is string => !!l);

  return (
    <>
      <Link href={`/partidos/${id}`} className="inline-flex min-h-11 items-center text-sm text-muted">← Partido</Link>
      <article className="card flex flex-col gap-3 text-center">
        <p className="text-sm text-muted">{fmtDate(s.played_on)} · vs {s.opponent}</p>
        <p className="font-mono text-5xl font-bold">{s.goals_for} - {s.goals_against}</p>
        <ul className="flex flex-col gap-2 text-left">
          {lines.slice(1).map((l) => (
            <li key={l} className="rounded-[var(--radius-md)] bg-sunken p-3">{l}</li>
          ))}
        </ul>
        <p className="text-xs text-muted">Rajit<span className="font-light">APP</span></p>
      </article>
      <ShareButton title={`vs ${s.opponent}`} text={lines.join("\n")} />
    </>
  );
}
