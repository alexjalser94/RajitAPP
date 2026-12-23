"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage, safeMessage } from "@/lib/session";
import type { ActionState } from "../../ui";

async function call(fn: string, args: Record<string, unknown>, ok: string): Promise<ActionState> {
  const supabase = await createClient();
  const { error } = await supabase.rpc(fn, args);
  revalidatePath("/museo", "layout");
  return error ? { error: safeMessage(rpcErrorMessage(error.message)) } : { ok };
}

export async function certifySeason(season: number): Promise<ActionState> {
  const res = await call("certify_season", { p_season: season }, "Temporada certificada.");
  if (res?.ok) {
    // La liquidación de objetivos (0102) es perezosa desde my_goals(p_season): si ya hay otra temporada vigente,
    // nadie volvería a pedir esta y quedaría sin liquidar. Idempotente; un fallo aquí no deshace la certificación.
    const supabase = await createClient();
    const { error } = await supabase.rpc("my_goals", { p_season: season });
    if (error) console.error("certifySeason: liquidación de objetivos", error.message);
    revalidatePath("/jugadores", "layout");
  }
  return res;
}

export async function scheduleGala(season: number, _: ActionState, fd: FormData): Promise<ActionState> {
  const days = Math.min(30, Math.max(1, Number(fd.get("days")) || 7));
  const open = new Date();
  const close = new Date(open.getTime() + days * 86_400_000);
  return call("gala_session", { p_season: season, p_action: "schedule", p_votes_open_at: open.toISOString(), p_votes_close_at: close.toISOString() },
    `Votación abierta ${days} días.`);
}

// Sin gala: abre y cierra la votación al momento y revela todo.
export async function publishWithoutGala(season: number): Promise<ActionState> {
  const supabase = await createClient();
  const now = Date.now();
  for (const args of [
    { p_action: "schedule", p_votes_open_at: new Date(now - 60_000).toISOString(), p_votes_close_at: new Date(now).toISOString() },
    { p_action: "close_votes" },
    { p_action: "finish" },
  ]) {
    const { error } = await supabase.rpc("gala_session", { p_season: season, ...args });
    if (error) {
      revalidatePath("/museo", "layout");
      return { error: safeMessage(rpcErrorMessage(error.message)) };
    }
  }
  revalidatePath("/museo", "layout");
  return { ok: "Museo publicado." };
}

export async function galaAction(season: number, action: "close_votes" | "start" | "finish"): Promise<ActionState> {
  return call("gala_session", { p_season: season, p_action: action }, "Hecho.");
}

export async function revealAward(key: string): Promise<ActionState> {
  return call("gala_reveal", { p_key: key }, "Revelado.");
}

export async function voteGala(key: string, _: ActionState, fd: FormData): Promise<ActionState> {
  const target = String(fd.get("target") ?? "");
  if (!target) return { error: "Elige a un compañero." };
  return call("gala_vote", { p_key: key, p_target: target }, "Voto registrado.");
}

export async function saveSpeech(season: number, key: string, _: ActionState, fd: FormData): Promise<ActionState> {
  return call("gala_speech", { p_season: season, p_key: key, p_text: String(fd.get("body") ?? "") }, "Discurso guardado.");
}

export async function hideSpeech(season: number, key: string, player: string, hidden: boolean): Promise<ActionState> {
  return call("gala_hide_speech", { p_season: season, p_key: key, p_player: player, p_hidden: hidden }, hidden ? "Discurso oculto." : "Discurso visible.");
}
