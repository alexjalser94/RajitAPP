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

// Firma v2 (0128): irreversible y sustituye las v1; la BD valida plazo, doble firma y familias distintas.
export async function signGoals(options: string[]): Promise<ActionState> {
  try {
    if (!Array.isArray(options) || options.length !== 5 || !options.every((o) => typeof o === "string")) throw new Error("Elige cinco objetivos.");
    const { supabase } = await requireMember();
    const { error } = await supabase.rpc("goal_sign", { p_options: options });
    if (error) throw new Error(rpcErrorMessage(error.message));
    revalidatePath("/perfil/objetivos");
    return { ok: "Objetivos firmados." };
  } catch (e) {
    return { error: safeMessage(e instanceof Error ? e.message : String(e)) };
  }
}
