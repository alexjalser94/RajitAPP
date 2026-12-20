"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";
import type { ActionState } from "../../../ui";

const YM = /^\d{4}-(0[1-9]|1[0-2])$/;

export async function submitMonthVote(ym: string, category: "mejor" | "trozo", _: ActionState, fd: FormData): Promise<ActionState> {
  const target = String(fd.get("target") ?? "");
  if (!YM.test(ym) || !target || !["mejor", "trozo"].includes(category)) return { error: "Elige un candidato." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("submit_month_vote", { p_month: `${ym}-01`, p_target: target, p_category: category });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/mes/${ym}`);
  return { ok: "Voto registrado ✓" };
}
