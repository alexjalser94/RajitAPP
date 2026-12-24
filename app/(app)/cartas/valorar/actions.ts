"use server";

import { revalidatePath } from "next/cache";
import { requireMember, rpcErrorMessage, safeMessage } from "@/lib/session";
import { voteReady, type VoteDraft } from "@/lib/cards";
import type { ActionState } from "../../../ui";

// Envío DEFINITIVO de la valoración inicial de un compañero (0112): el servidor no guarda borradores ni autor del voto.
export async function submitCardVote(campaign: string, target: string, family: "field" | "gk", attrs: VoteDraft): Promise<ActionState> {
  try {
    if (!voteReady(attrs, family)) throw new Error("Completa los seis atributos.");
    const { supabase } = await requireMember();
    const { error } = await supabase.rpc("card_vote", { p_campaign: campaign, p_target: target, p_attrs: attrs });
    if (error) throw new Error(rpcErrorMessage(error.message));
    revalidatePath("/cartas/valorar");
    return { ok: "Valoración enviada." };
  } catch (e) {
    return { error: safeMessage(e instanceof Error ? e.message : String(e)) };
  }
}
