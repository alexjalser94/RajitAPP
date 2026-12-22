import type { createClient } from "@/lib/supabase/server";
import { todayMadrid } from "@/lib/matches";

type Db = Awaited<ReturnType<typeof createClient>>;

/**
 * Wrapped del año disponible cuando la temporada está cerrada: season_closed(p_year) (0076) exige
 * partidos ese año y TODA la temporada (cualquier año) terminada, jugada y con la votación cerrada. Si la RPC falla se usa el
 * criterio anterior (todo el calendario cargado terminado y votaciones cerradas).
 */
export async function wrappedAvailable(supabase: Db, year = new Date().getFullYear()): Promise<boolean> {
  const closed = await supabase.rpc("season_closed", { p_year: year });
  if (!closed.error) return closed.data === true;
  const { data, error } = await supabase.from("matches").select("played_on,finished,cancelled,voting_closes_at").order("played_on", { ascending: false });
  if (error || !data?.length) return false;
  const today = todayMadrid();
  // Como season_over: al menos un partido no cancelado.
  return data.some((m) => !m.cancelled) && data.every((m) => m.cancelled || m.finished && m.played_on <= today && new Date(m.voting_closes_at).getTime() <= Date.now());
}
