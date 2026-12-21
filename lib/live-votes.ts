import type { createClient } from "@/lib/supabase/server";

type Db = Awaited<ReturnType<typeof createClient>>;

// Partidos con la votación abierta en los que juego/estoy convocado: los que ya voté y los que me faltan.
// Solo recibos propios (RLS ballots_own); nunca cuenta recibos ajenos.
export async function myOpenVotes(supabase: Db, playerId: string, matchId?: string) {
  const now = new Date().toISOString();
  let q = supabase.from("matches").select("id").eq("published", true).eq("cancelled", false).lte("voting_opens_at", now).gt("voting_closes_at", now);
  if (matchId) q = q.eq("id", matchId);
  const { data: open } = await q;
  const ids = (open ?? []).map((m) => m.id as string);
  if (!ids.length) return { voted: [] as string[], pending: [] as string[] };
  const [{ data: att }, { data: bal }] = await Promise.all([
    supabase.from("attendance").select("match_id").eq("player_id", playerId).in("match_id", ids),
    supabase.from("ballots").select("match_id").eq("voter_id", playerId).in("match_id", ids),
  ]);
  const voted = new Set((bal ?? []).map((b) => b.match_id as string));
  const mine = (att ?? []).map((a) => a.match_id as string);
  return { voted: [...voted], pending: mine.filter((id) => !voted.has(id)) };
}
