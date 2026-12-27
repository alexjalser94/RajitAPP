"use server";

import { getSession } from "@/lib/session";

import type { Rarity } from "@/lib/trophy-grades";

export type NewTrophy = { key: string; label: string; emoji: string; grade: number; rarity: Rarity; evolved: boolean };
export type TrophyDetail = {
  history: { grade: number; n: number; effective_on: string | null }[];
  /** % de cuentas activas en `grade` o más; null = privado o menos de 5 elegibles. */
  pct: number | null;
};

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

// Ficha de un trofeo propio: historial de grados y exclusividad (grado 0 en los únicos, Bronce en el resto).
export async function trophyDetail(key: string, unique: boolean): Promise<TrophyDetail | null> {
  if (typeof key !== "string" || !key || key.length > 100) return null;
  const supabase = await member();
  if (!supabase) return null;
  const [h, e] = await Promise.all([
    supabase.rpc("trophy_history", { p_key: key }),
    supabase.rpc("trophy_exclusivity").eq("key", key),
  ]);
  if (h.error) console.error("trophy_history:", h.error.message);
  if (e.error) console.error("trophy_exclusivity:", e.error.message);
  if (h.error || e.error) return null;
  const rows = (e.data ?? []) as { grade: number | null; pct: number | null }[];
  // Sin fila para el grado = nadie lo tiene; fila sin grado = no se publica.
  const pct = rows.some((r) => r.grade === null) ? null : Number(rows.find((r) => r.grade === (unique ? 0 : 2))?.pct ?? 0);
  return { history: (h.data ?? []) as TrophyDetail["history"], pct };
}
