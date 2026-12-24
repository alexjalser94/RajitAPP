"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";
import { readReport } from "@/lib/matches";
import { notifyLater } from "@/lib/push";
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

const ABSENCE = ["viaje", "lesion", "familia", "trabajo", "otro"];

// El propio jugador confirma o cancela su asistencia (set_my_attendance, 0064). El motivo solo lo ven él y el admin.
export async function setMyAttendance(id: string, going: boolean, _: ActionState, form: FormData): Promise<ActionState> {
  const raw = form.get("reason");
  const reason = !going && typeof raw === "string" && ABSENCE.includes(raw) ? raw : null;
  const supabase = await createClient();
  const { error } = await supabase.rpc("set_my_attendance", { p_match: id, p_going: going, p_reason: reason });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  revalidatePath("/admin");
  return { ok: going ? "Asistencia confirmada." : "Has indicado que no puedes ir." };
}

export async function saveReport(id: string, _: ActionState, form: FormData): Promise<ActionState> {
  try {
    const data = readReport(form);
    const supabase = await createClient();
    const { error } = await supabase.rpc("set_match_report", { p_match: id, ...data });
    if (error) return { error: rpcErrorMessage(error.message) };
  } catch (error) {
    return { error: error instanceof Error ? error.message : "No se pudo guardar el informe personal." };
  }
  revalidatePath(`/partidos/${id}`);
  revalidatePath("/");
  return { ok: "Informe personal guardado." };
}

// Retos (0090): las tres acciones muestran el error de la RPC tal cual (en español).
export async function challengeSend(id: string, _: ActionState, form: FormData): Promise<ActionState> {
  const receiver = form.get("receiver");
  const modality = form.get("modality");
  const stake = Number(form.get("stake"));
  if (typeof receiver !== "string" || !receiver) return { error: "Elige a quién retar." };
  if (typeof modality !== "string" || !modality) return { error: "Elige una modalidad." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("challenge_send", { p_match: id, p_receiver: receiver, p_modality: modality, p_stake: stake });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  revalidatePath("/");
  notifyLater();
  return { ok: "Reto enviado." };
}

export async function challengeRespond(id: string, challengeId: string, accept: boolean): Promise<ActionState> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("challenge_respond", { p_id: challengeId, p_accept: accept });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  revalidatePath("/");
  notifyLater();
  return { ok: accept ? "Reto aceptado." : "Reto rechazado." };
}

export async function challengeWithdraw(id: string, challengeId: string): Promise<ActionState> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("challenge_withdraw", { p_id: challengeId });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  revalidatePath("/");
  notifyLater();
  return { ok: "Reto retirado." };
}

// Humómetro (0111): el cierre al kickoff y la elegibilidad los decide la RPC (error tal cual, en español).
export async function saveExpectation(id: string, _: ActionState, form: FormData): Promise<ActionState> {
  const [r, g, a] = ["rating", "goals", "assists"].map((k) => form.get(k));
  if ([r, g, a].some((v) => typeof v !== "string" || v.trim() === "")) return { error: "Confirma la nota, los goles y las asistencias." };
  const mvp = form.get("mvp");
  if (mvp !== "si" && mvp !== "no") return { error: "Confirma si serás MVP." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("set_my_expectation", { p_match: id, p_rating: Number(r), p_goals: Number(g), p_assists: Number(a), p_mvp: mvp === "si" });
  if (error) return { error: rpcErrorMessage(error.message) };
  revalidatePath(`/partidos/${id}`);
  return { ok: "Pronóstico guardado." };
}
