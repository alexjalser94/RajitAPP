"use server";

import { randomBytes } from "node:crypto";
import { createClient as createAdminClient } from "@supabase/supabase-js";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";
import type { ActionState } from "../../ui";

// RLS ya exige is_admin(); esto da un error claro y protege la parte con service_role.
async function admin() {
  const supabase = await createClient();
  const [{ data: isAdmin }, { data: me }] = await Promise.all([supabase.rpc("is_admin"), supabase.rpc("me")]);
  if (isAdmin !== true || !me) throw new Error("Solo administradores.");
  return { supabase, me: me as string };
}

const fail = (e: unknown): ActionState => ({ error: e instanceof Error ? e.message : String(e) });
const str = (fd: FormData, k: string) => String(fd.get(k) ?? "").trim();
const goals = (v: string) => {
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0 || n > 99) throw new Error("Goles inválidos.");
  return n;
};

export async function createMatch(_: ActionState, fd: FormData): Promise<ActionState> {
  let id: string;
  try {
    const { supabase, me } = await admin();
    const hours = Number(str(fd, "hours"));
    if (!/^\d{4}-\d{2}-\d{2}$/.test(str(fd, "played_on"))) throw new Error("Fecha inválida.");
    if (!str(fd, "opponent")) throw new Error("Indica el rival.");
    if (!(hours > 0 && hours <= 24 * 30)) throw new Error("Horas de votación: 1-720.");
    const { data, error } = await supabase
      .from("matches")
      .insert({
        played_on: str(fd, "played_on"),
        opponent: str(fd, "opponent"),
        goals_for: goals(str(fd, "goals_for")),
        goals_against: goals(str(fd, "goals_against")),
        voting_closes_at: new Date(Date.now() + hours * 3600_000).toISOString(),
        created_by: me,
      })
      .select("id")
      .single();
    if (error) throw new Error(error.message);
    id = data.id;
  } catch (e) {
    return fail(e);
  }
  redirect(`/admin/partidos/${id}`);
}

export async function updateMatch(id: string, _: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase
      .from("matches")
      .update({
        opponent: str(fd, "opponent"),
        goals_for: goals(str(fd, "goals_for")),
        goals_against: goals(str(fd, "goals_against")),
        coach_player_id: str(fd, "coach") || null,
      })
      .eq("id", id);
    if (error) throw new Error(error.message);
  } catch (e) {
    return fail(e);
  }
  revalidatePath(`/admin/partidos/${id}`);
  return { ok: "Guardado." };
}

export async function setAttendance(id: string, _: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const rows = [...fd.entries()]
      .filter(([k, v]) => k.startsWith("role:") && (v === "played" || v === "injured_bench"))
      .map(([k, v]) => ({ match_id: id, player_id: k.slice(5), role: v as string }));
    // ponytail: upsert + borrado no atómicos; mover a RPC si se edita con votos en curso.
    if (rows.length) {
      const { error } = await supabase.from("attendance").upsert(rows);
      if (error) throw new Error(error.message);
    }
    let del = supabase.from("attendance").delete().eq("match_id", id);
    if (rows.length) del = del.not("player_id", "in", `(${rows.map((r) => r.player_id).join(",")})`);
    const { error } = await del;
    if (error) throw new Error(error.message);
  } catch (e) {
    return fail(e);
  }
  revalidatePath(`/admin/partidos/${id}`);
  return { ok: "Asistencia guardada." };
}

export async function setVoting(id: string, op: "publish" | "unpublish" | "close" | "extend"): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const patch =
      op === "publish"
        ? { published: true }
        : op === "unpublish"
          ? { published: false }
          : { voting_closes_at: new Date(Date.now() + (op === "extend" ? 24 * 3600_000 : 0)).toISOString() };
    const { error } = await supabase.from("matches").update(patch).eq("id", id);
    if (error) throw new Error(error.message);
  } catch (e) {
    return fail(e);
  }
  revalidatePath(`/admin/partidos/${id}`);
  return { ok: "Hecho." };
}

export async function reviewSignup(match: string, player: string, approve: boolean): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("review_signup", { p_match: match, p_player: player, p_approve: approve });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin");
  return { ok: approve ? "Inscripción aprobada." : "Inscripción rechazada." };
}

export async function confirmAttendance(
  match: string,
  player: string,
  role: "played" | "injured_bench" | "absent",
): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("confirm_attendance", {
      p_match: match,
      p_player: player,
      p_role: role === "absent" ? null : role,
    });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin");
  return { ok: "Asistencia confirmada." };
}

export async function createInvite(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const code = randomBytes(12).toString("base64url"); // 16 caracteres
    const { error } = await supabase.from("invites").insert({
      code,
      player_id: str(fd, "player") || null,
      is_admin: str(fd, "role") === "admin",
      expires_at: new Date(Date.now() + 7 * 24 * 3600_000).toISOString(),
    });
    if (error) throw new Error(error.message);
    revalidatePath("/admin");
    return { ok: `Enlace (7 días): /invite/${code}` };
  } catch (e) {
    return fail(e);
  }
}

export async function resetPassword(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const password = String(fd.get("password") ?? "");
    if (password.length < 8) throw new Error("Mínimo 8 caracteres.");
    const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
    if (!key) throw new Error("Falta SUPABASE_SERVICE_ROLE_KEY en el servidor.");
    const { data: p } = await supabase.from("players").select("user_id").eq("id", str(fd, "player")).maybeSingle();
    if (!p?.user_id) throw new Error("Jugador sin cuenta vinculada.");
    const service = createAdminClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, key, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { error } = await service.auth.admin.updateUserById(p.user_id, { password });
    if (error) throw new Error(error.message);
    return { ok: "Contraseña cambiada." };
  } catch (e) {
    return fail(e);
  }
}

export async function openMonthPoll(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const month = str(fd, "month");
    const hours = Number(str(fd, "hours"));
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)) throw new Error("Mes inválido.");
    if (!(hours > 0 && hours <= 24 * 30)) throw new Error("Horas de votación: 1-720.");
    const { error } = await supabase.rpc("open_month_poll", {
      p_month: `${month}-01`,
      p_closes_at: new Date(Date.now() + hours * 3600_000).toISOString(),
    });
    if (error) throw new Error(error.message);
    revalidatePath(`/mes/${month}`);
    return { ok: `Votación de ${month} abierta.` };
  } catch (e) {
    return fail(e);
  }
}
