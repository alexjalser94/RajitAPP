"use server";

import { revalidatePath } from "next/cache";
import { requireMember, rpcErrorMessage, safeMessage } from "@/lib/session";
import type { ActionState } from "../../../ui";

// Respuesta simbólica a la oferta (0129): la BD valida dueño, plazo y doble respuesta.
export async function respondOffer(id: string, accept: boolean): Promise<ActionState> {
  try {
    if (typeof id !== "string" || typeof accept !== "boolean") throw new Error("Respuesta no válida.");
    const { supabase } = await requireMember();
    const { error } = await supabase.rpc("contract_offer_respond", { p_offer: id, p_accept: accept });
    if (error) throw new Error(rpcErrorMessage(error.message));
    revalidatePath("/jugadores/[id]", "page");
    revalidatePath("/perfil");
    return { ok: accept ? "Oferta aceptada." : "Oferta rechazada. No pasa nada." };
  } catch (e) {
    return { error: safeMessage(e instanceof Error ? e.message : String(e)) };
  }
}
