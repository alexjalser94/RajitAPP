"use server";

import { revalidatePath } from "next/cache";
import { requireMember, rpcErrorMessage, safeMessage } from "@/lib/session";
import type { ActionState } from "../../../ui";

// Carta visible en el perfil (0112): null = carta base. La RPC solo admite ediciones de la propia colección.
// eslint-disable-next-line @typescript-eslint/no-unused-vars -- firma de ActionForm
export async function setCardDisplay(edition: string | null, match: string | null, _: ActionState): Promise<ActionState> {
  try {
    const { supabase } = await requireMember();
    const { error } = await supabase.rpc("set_card_display", { p_edition: edition, p_match: match });
    if (error) throw new Error(rpcErrorMessage(error.message));
    revalidatePath("/perfil/cartas");
    revalidatePath("/jugadores/[id]", "page");
    return { ok: edition ? "Carta visible actualizada." : "Se muestra tu carta base." };
  } catch (e) {
    return { error: safeMessage(e instanceof Error ? e.message : String(e)) };
  }
}
