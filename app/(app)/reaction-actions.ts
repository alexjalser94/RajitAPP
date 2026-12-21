"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";
import { REACTIONS, type ReactionKey } from "@/lib/reactions";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Reacciona (o quita la reacción con null) a un comentario anónimo; el RPC valida que sea visible para quien reacciona.
export async function reactToComment(key: string, emoji: ReactionKey | null): Promise<{ ok: true } | { ok: false; error: string }> {
  if (!UUID.test(key)) return { ok: false, error: "Comentario no disponible." };
  if (emoji !== null && !REACTIONS.some((r) => r.key === emoji)) return { ok: false, error: "Reacción no válida." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("set_comment_reaction", { p_key: key, p_emoji: emoji });
  if (error) return { ok: false, error: rpcErrorMessage(error.message) };
  revalidatePath("/partidos/[id]", "page");
  revalidatePath("/jugadores/[id]", "page");
  revalidatePath("/perfil");
  return { ok: true };
}
