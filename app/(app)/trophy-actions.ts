"use server";

import { getSession } from "@/lib/session";

export type NewTrophy = { key: string; label: string; emoji: string };

async function member() {
  const s = await getSession();
  return s.player?.active && s.player.profile_completed ? s.supabase : null;
}

// Recalcula los trofeos (my_trophies) y devuelve los ganados sin ver. El cliente la llama como
// máximo cada 5 min por sesión (sessionStorage), así la home no espera a este cálculo.
export async function checkTrophies(): Promise<NewTrophy[]> {
  const supabase = await member();
  if (!supabase) return [];
  const { error } = await supabase.rpc("my_trophies", { p_year: new Date().getFullYear() });
  if (error) console.error("my_trophies:", error.message);
  const { data, error: e2 } = await supabase.rpc("unseen_trophies");
  if (e2) console.error("unseen_trophies:", e2.message);
  return (data ?? []) as NewTrophy[];
}

export async function markTrophiesSeen(keys: string[]) {
  if (!Array.isArray(keys) || !keys.length || keys.length > 100 || keys.some((k) => typeof k !== "string")) return;
  const supabase = await member();
  if (!supabase) return;
  const { error } = await supabase.rpc("mark_trophies_seen", { p_keys: keys });
  if (error) console.error("mark_trophies_seen:", error.message);
}
