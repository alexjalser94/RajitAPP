import type { createClient } from "@/lib/supabase/server";
import { todayMadrid } from "@/lib/matches";

type Db = Awaited<ReturnType<typeof createClient>>;

/** Wrapped se publica cuando el calendario cargado está completo y todas las votaciones cerraron. */
export async function wrappedAvailable(supabase: Db): Promise<boolean> {
  const { data, error } = await supabase.from("matches").select("played_on,finished,voting_closes_at").order("played_on", { ascending: false });
  if (error || !data?.length) return false;
  const today = todayMadrid();
  return data.every((m) => m.finished && m.played_on <= today && new Date(m.voting_closes_at).getTime() <= Date.now());
}
