"use server";

import { revalidatePath } from "next/cache";
import { requireMember, rpcErrorMessage, safeMessage } from "@/lib/session";
import type { ActionState } from "../../../ui";

// Firma del compromiso (0102): solo el propio, opción 1-3 de la oferta vigente; la BD valida plazo y doble firma.
export async function commitGoal(option: number): Promise<ActionState> {
  try {
    if (!Number.isInteger(option) || option < 1 || option > 3) throw new Error("Opción no válida.");
    const { supabase } = await requireMember();
    const { error } = await supabase.rpc("goal_commit", { p_option: option });
    if (error) throw new Error(rpcErrorMessage(error.message));
    revalidatePath("/perfil/objetivos");
    return { ok: "Compromiso firmado. Ya es público." };
  } catch (e) {
    return { error: safeMessage(e instanceof Error ? e.message : String(e)) };
  }
}
