"use server";

import { requireMember, rpcErrorMessage, safeMessage } from "@/lib/session";
import type { ActionState } from "../../ui";

// Solo la propia: cambia la cuenta de la sesión; no se acepta ningún id de jugador del cliente.
export async function changePassword(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await requireMember();
    const password = String(fd.get("password") ?? "");
    if (password.length < 8) throw new Error("Mínimo 8 caracteres.");
    if (password !== String(fd.get("password2") ?? "")) throw new Error("Las contraseñas no coinciden.");
    const { error } = await supabase.auth.updateUser({ password });
    if (error) {
      // GoTrue responde en inglés: se registra y se muestra en español.
      console.error("changePassword:", error.message);
      throw new Error(error.code === "same_password" ? "La nueva contraseña debe ser distinta de la actual." : "No se pudo cambiar la contraseña. Inténtalo de nuevo.");
    }
    return { ok: "Contraseña cambiada." };
  } catch (e) {
    return { error: safeMessage(e instanceof Error ? e.message : String(e)) };
  }
}

export async function sendSuggestion(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await requireMember();
    const { error } = await supabase.rpc("submit_suggestion", { p_body: String(fd.get("body") ?? "") });
    if (error) throw new Error(rpcErrorMessage(error.message));
    return { ok: "Gracias, los administradores la leerán." };
  } catch (e) {
    return { error: safeMessage(e instanceof Error ? e.message : String(e)) };
  }
}
