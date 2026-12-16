"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";
import type { ActionState } from "../../../ui";

export async function signupMatch(id: string): Promise<ActionState> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("signup_match", { p_match: id });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  return { ok: "Solicitud enviada." };
}
