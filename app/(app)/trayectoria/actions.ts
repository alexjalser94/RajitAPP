"use server";

import { revalidatePath } from "next/cache";
import { getSession } from "@/lib/session";
import type { ActionState } from "../../ui";

async function member() {
  const s = await getSession();
  return s?.player?.active ? s.supabase : null;
}

export async function markXpSeen(): Promise<ActionState> {
  const supabase = await member();
  if (!supabase) return { error: "Sesión no válida." };
  const { error } = await supabase.rpc("mark_xp_seen");
  if (error) {
    console.error("mark_xp_seen:", error.message);
    return { error: "No se pudo guardar." };
  }
  revalidatePath("/trayectoria");
  return null;
}

export async function saveCosmetics(_: ActionState, f: FormData): Promise<ActionState> {
  const supabase = await member();
  if (!supabase) return { error: "Sesión no válida." };
  const pick = (k: string) => String(f.get(k) ?? "") || null;
  // set_cosmetics valida que estén desbloqueados.
  const { error } = await supabase.rpc("set_cosmetics", { p_frame: pick("frame"), p_background: pick("background"), p_title: pick("title") });
  if (error) {
    console.error("set_cosmetics:", error.message);
    return { error: "No se pudo guardar." };
  }
  revalidatePath("/", "layout");
  return { ok: "Guardado." };
}
