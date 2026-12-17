"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";
import type { ActionState } from "../../../ui";

export async function signupMatch(id: string, _: ActionState, form: FormData): Promise<ActionState> {
  const role = form.get("signup_role");
  if (role !== "player" && role !== "coach" && role !== "spectator") return { error: "Elige Jugador, DT o Espectador." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("signup_match", { p_match: id, p_signup_role: role });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  revalidatePath("/admin");
  return { ok: "Solicitud enviada." };
}

export async function saveReport(id: string, _: ActionState, form: FormData): Promise<ActionState> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("set_match_report", {
    p_match: id,
    p_goals: Number.parseInt(String(form.get("goals") ?? "0"), 10) || 0,
    p_yellow: Number.parseInt(String(form.get("yellow") ?? "0"), 10) || 0,
    p_red: form.get("red") === "on",
  });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  revalidatePath("/");
  return { ok: "Informe guardado." };
}
