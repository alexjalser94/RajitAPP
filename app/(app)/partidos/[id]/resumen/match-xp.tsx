import Link from "next/link";
import type { requireMember } from "@/lib/session";
import { xpConcept } from "@/lib/xp";
import { xpFmt } from "../../../xp-bar";

type Row = { rule: string; amount: number; ref: string | null; label: string | null; emoji: string | null; grade: number | null };

// XP propia del partido (xp_match, 0159): nadie ve la de otro.
export async function MatchXp({ supabase, matchId }: { supabase: Awaited<ReturnType<typeof requireMember>>["supabase"]; matchId: string }) {
  const { data, error } = await supabase.rpc("xp_match", { p_match: matchId });
  if (error) console.error("xp_match:", error.message);
  const rows = (data ?? []) as Row[];
  if (!rows.length) return null;
  return (
    <section className="card space-y-2" aria-label="Tu experiencia en el partido">
      <h2 className="font-semibold">Tu XP: +{xpFmt(rows.reduce((a, r) => a + r.amount, 0))}</h2>
      <ul className="space-y-1 text-sm">
        {rows.map((r, i) => (
          <li key={i} className="flex gap-3">
            <span className="min-w-0 flex-1">{xpConcept(r)}</span>
            <span className="shrink-0 font-mono">+{xpFmt(r.amount)}</span>
          </li>
        ))}
      </ul>
      <Link href="/trayectoria" className="inline-flex min-h-11 items-center text-sm text-accent underline">Ver mi trayectoria</Link>
    </section>
  );
}
