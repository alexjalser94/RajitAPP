"use server";

import { redirect } from "next/navigation";
import { getSession, safeMessage } from "@/lib/session";
import type { ActionState } from "../../ui";

// El jugador recién dado de alta adopta un perfil pendiente de la convocatoria (0060) y sigue a completar su perfil.
export async function claimPending(_: ActionState, fd: FormData): Promise<ActionState> {
  const id = String(fd.get("pending") ?? "");
  if (!/^[0-9a-f-]{36}$/i.test(id)) return { error: "Perfil inválido." };
  const { supabase, user } = await getSession();
  if (!user) redirect("/login");
  const { error } = await supabase.rpc("claim_pending_player", { p_pending: id });
  if (error) return { error: safeMessage(error.message) };
  redirect("/perfil/completar?nuevo=1");
}
