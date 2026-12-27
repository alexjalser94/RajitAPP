// La rajada de la jornada (0164): texto, protagonista y recuentos congelados. Nunca autor ni quién reacciona.
import type { requireMember } from "@/lib/session";
import { REACTIONS, type ReactionKey } from "@/lib/reactions";

type Supabase = Awaited<ReturnType<typeof requireMember>>["supabase"];
type TopComment = { target_id: string; name: string; text: string; key: string; reactions: Partial<Record<ReactionKey, number>>; n: number };
export type Rajada = { items: TopComment[]; pending: boolean };

/** null = no hay nada que enseñar. pending = aún no han pasado 24 h desde el cierre. */
export async function getRajada(supabase: Supabase, matchId: string): Promise<Rajada | null> {
  const [top, m] = await Promise.all([
    supabase.rpc("match_top_comment", { p_match: matchId }),
    supabase.from("matches").select("voting_closes_at").eq("id", matchId).maybeSingle<{ voting_closes_at: string | null }>(),
  ]);
  if (top.error) console.error("match_top_comment", top.error.message);
  if (m.error) console.error("rajada matches", m.error.message);
  const items = (top.data ?? []) as TopComment[];
  const closes = m.data?.voting_closes_at;
  const pending = !items.length && !!closes && new Date().getTime() < Date.parse(closes) + 24 * 3600_000;
  return items.length || pending ? { items, pending } : null;
}

export function RajadaBody({ r }: { r: Rajada }) {
  if (r.pending) return <p className="text-sm text-muted">Se decide 24 h después del cierre de la votación.</p>;
  return (
    <ul className="w-full space-y-3">
      {r.items.map((c) => (
        <li key={c.key} className="space-y-1">
          <blockquote className="break-words">«{c.text}»</blockquote>
          <p className="text-sm text-muted">Sobre {c.name}</p>
          <p className="text-sm">
            {REACTIONS.filter((x) => c.reactions[x.key]).map((x) => (
              <span key={x.key} className="mr-2" role="img" aria-label={`${x.label}: ${c.reactions[x.key]}`}>{x.emoji} {c.reactions[x.key]}</span>
            ))}
          </p>
        </li>
      ))}
    </ul>
  );
}
