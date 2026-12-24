"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";
import { REACTIONS, type ReactionKey } from "@/lib/reactions";

type Res = { ok: true } | { ok: false; error: string };
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function call(fn: string, args: Record<string, unknown>, revalidate = true): Promise<Res> {
  const supabase = await createClient();
  const { error } = await supabase.rpc(fn, args);
  if (error) return { ok: false, error: rpcErrorMessage(error.message) };
  if (!revalidate) return { ok: true };
  revalidatePath("/prensa", "layout");
  revalidatePath("/");
  return { ok: true };
}

// Reacción a una noticia (null = quitar). El RPC valida que esté publicada.
export async function reactToNews(id: string, emoji: ReactionKey | null): Promise<Res> {
  if (!UUID.test(id)) return { ok: false, error: "Noticia no disponible." };
  if (emoji !== null && !REACTIONS.some((r) => r.key === emoji)) return { ok: false, error: "Reacción no válida." };
  return call("set_news_reaction", { p_news: id, p_emoji: emoji });
}

// Zona mixta: publicar declaración (<= 300) o «Sin comentarios»; editable hasta el plazo.
// Sin revalidar: si no, el formulario se desmonta antes de mostrar la confirmación.
export async function answerInterview(id: string, answer: string | null): Promise<Res> {
  if (!UUID.test(id)) return { ok: false, error: "Entrevista no disponible." };
  if (answer === null) return call("decline_interview", { p_id: id }, false);
  const a = answer.trim();
  if (!a || a.length > 300) return { ok: false, error: "La respuesta debe tener entre 1 y 300 caracteres." };
  return call("answer_interview", { p_id: id, p_answer: a }, false);
}

// Rueda de prensa del DT: misma mecánica que la zona mixta.
export async function answerCoachQuestion(id: string, answer: string | null): Promise<Res> {
  if (!UUID.test(id)) return { ok: false, error: "Pregunta no disponible." };
  if (answer === null) return call("decline_coach_question", { p_id: id }, false);
  const a = answer.trim();
  if (!a || a.length > 300) return { ok: false, error: "La respuesta debe tener entre 1 y 300 caracteres." };
  return call("answer_coach_question", { p_id: id, p_answer: a }, false);
}

// Moderación (los RPC exigen admin).
async function admin(fn: string, args: Record<string, unknown>) {
  await call(fn, args);
  revalidatePath("/admin/prensa");
}
export const moderateNews = async (fd: FormData) => admin("set_news_status", { p_id: String(fd.get("id")), p_status: String(fd.get("status")) });
export const moderateAnswer = async (fd: FormData) => admin("set_interview_hidden", { p_id: String(fd.get("id")), p_hidden: fd.get("hidden") === "true" });
export const moderateCoach = async (fd: FormData) => admin("set_coach_question_hidden", { p_id: String(fd.get("id")), p_hidden: fd.get("hidden") === "true" });
export const resolveWeek = async (fd: FormData) => admin("press_week_resolve", { p_ws: String(fd.get("ws")), p_action: String(fd.get("action")) });
export const setIssueState = async (fd: FormData) => admin("set_press_issue_state", { p_id: String(fd.get("id")), p_state: String(fd.get("state")) });
export const setIssueCover = async (fd: FormData) => admin("set_press_issue_cover", { p_issue: String(fd.get("issue")), p_news: String(fd.get("news")) });
