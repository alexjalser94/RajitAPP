"use server";

import { randomBytes } from "node:crypto";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage, safeMessage } from "@/lib/session";
import { readReport } from "@/lib/matches";
import { notifyLater } from "@/lib/push";
import type { ActionState } from "../../ui";

// RLS ya exige is_admin(); esto da un error claro y protege la parte con service_role.
async function admin() {
  const supabase = await createClient();
  const [{ data: isAdmin }, { data: me }] = await Promise.all([supabase.rpc("is_admin"), supabase.rpc("me")]);
  if (isAdmin !== true || !me) throw new Error("Solo administradores.");
  return { supabase, me: me as string };
}

const fail = (e: unknown): ActionState => ({ error: safeMessage(e instanceof Error ? e.message : String(e)) });
const str = (fd: FormData, k: string) => String(fd.get(k) ?? "").trim();
const kickoffTime = (fd: FormData) => {
  const value = str(fd, "kickoff");
  if (value && !/^(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d)?$/.test(value)) throw new Error("Hora de inicio inválida.");
  return value || null;
};
function manualVotingDeadline(playedOn: string, kickoff: string, hours: number) {
  const time = kickoff.length === 5 ? `${kickoff}:00` : kickoff;
  const wallTime = `${playedOn} ${time}`;
  const localAsUtc = Date.parse(`${playedOn}T${time}Z`);
  const hourMs = 3_600_000;
  // En el cambio de otoño, PostgreSQL usa la segunda aparición de la hora repetida.
  const start = [1, 2]
    .map((offset) => localAsUtc - offset * hourMs)
    .find((candidate) => new Date(candidate).toLocaleString("sv-SE", { timeZone: "Europe/Madrid" }) === wallTime);
  if (start === undefined) throw new Error("Indica una fecha y una hora de inicio válidas en Madrid.");
  return new Date(Math.max(Date.now(), start + hourMs) + hours * hourMs).toISOString();
}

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
    const kickoff = kickoffTime(fd);
    const playedOn = str(fd, "played_on");
    if (!/^\d{4}-\d{2}-\d{2}$/.test(playedOn)) throw new Error("Fecha inválida.");
    if (!str(fd, "opponent")) throw new Error("Indica el rival.");
    if (!kickoff) throw new Error("Indica la hora de inicio.");
    if (!(hours > 0 && hours <= 24 * 30)) throw new Error("Horas de votación: 1-720.");
    const { data, error } = await supabase
      .from("matches")
      .insert({
        played_on: playedOn,
        kickoff,
        opponent: str(fd, "opponent"),
        goals_for: goals(str(fd, "goals_for")),
        goals_against: goals(str(fd, "goals_against")),
        voting_closes_at: manualVotingDeadline(playedOn, kickoff, hours),
        created_by: me,
      })
      .select("id")
      .single();
    if (error) throw new Error(error.message);
    id = data.id;
  } catch (e) {
    return fail(e);
  }
  notifyLater();
  redirect(`/admin/partidos/${id}`);
}

export async function updateMatch(id: string, _: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase
      .from("matches")
      .update({
        opponent: str(fd, "opponent"),
        ...(fd.has("kickoff") ? { kickoff: kickoffTime(fd) } : {}),
        goals_for: goals(str(fd, "goals_for")),
        goals_against: goals(str(fd, "goals_against")),
        coach_player_id: str(fd, "coach") || null,
      })
      .eq("id", id);
    if (error) throw new Error(error.message);
  } catch (e) {
    return fail(e);
  }
  notifyLater();
  revalidatePath(`/admin/partidos/${id}`);
  revalidatePath(`/partidos/${id}`);
  revalidatePath(`/partidos/${id}/votar`);
  return { ok: "Guardado." };
}

export async function setAttendance(id: string, _: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const rows = [...fd.entries()]
      .filter(([k, v]) => k.startsWith("role:") && (v === "played" || v === "injured_bench"))
      .map(([k, v]) => {
        const player = k.slice(5);
        // Mismas columnas en todas las filas: con votos solo cambia titular/portero y el trigger lo permite.
        const flag = (name: string) => v === "played" && fd.get(`${name}:${player}`) === "on";
        return { match_id: id, player_id: player, role: v as string, starter: flag("starter"), goalkeeper: flag("gk") };
      });
    // Sin portero marcado: si solo un jugador con "Jugó" tiene como favorita POR, es el portero.
    const playedIds = rows.filter((r) => r.role === "played").map((r) => r.player_id);
    if (playedIds.length && !rows.some((r) => r.goalkeeper)) {
      const { data: pl, error: plErr } = await supabase.from("players").select("id,positions").in("id", playedIds);
      if (plErr) throw new Error(plErr.message);
      const gks = (pl ?? []).filter((x) => x.positions?.[0] === "POR");
      if (gks.length === 1) rows.find((r) => r.player_id === gks[0].id)!.goalkeeper = true;
    }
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
  notifyLater();
  revalidatePath(`/admin/partidos/${id}`);
  return { ok: "Hecho." };
}

export async function setCancelled(id: string, cancelled: boolean): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("set_match_cancelled", { p_match: id, p_cancelled: cancelled });
    if (error) throw new Error(error.message);
  } catch (e) {
    return fail(e);
  }
  notifyLater();
  revalidatePath(`/admin/partidos/${id}`);
  revalidatePath("/partidos");
  revalidatePath("/");
  return { ok: cancelled ? "Partido cancelado." : "Partido reactivado." };
}

export async function reviewSignup(match: string, player: string, approve: boolean): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("review_signup", { p_match: match, p_player: player, p_approve: approve });
    if (error?.code === "23505" && error.message.includes("match_signups_one_coach")) {
      return { error: "Ya hay una inscripción como DT aprobada para este partido." };
    }
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin");
  revalidatePath(`/partidos/${match}`);
  revalidatePath("/", "layout");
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
  revalidatePath(`/admin/partidos/${match}`);
  revalidatePath(`/partidos/${match}`);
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

// Cierra un enlace de invitación (caduca ya). RLS invites_admin: solo admin.
export async function closeInvite(code: string): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.from("invites").update({ expires_at: new Date().toISOString() }).eq("code", code);
    if (error) throw new Error(error.message);
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin");
  return { ok: "Enlace cerrado." };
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

export async function saveReportAdmin(match: string, player: string, _: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("set_match_report", {
      p_match: match,
      p_player: player,
      ...readReport(fd),
    });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath(`/admin/partidos/${match}`);
  revalidatePath(`/partidos/${match}`);
  revalidatePath("/");
  return { ok: "Informe personal guardado." };
}

export async function reviewBicycleGoals(match: string, player: string, revision: number, _: ActionState, fd: FormData): Promise<ActionState> {
  const decision = fd.get("decision");
  if (decision !== "approve" && decision !== "reject") return { error: "Indica cómo clasificar el gol." };
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("review_bicycle_goals", {
      p_match: match,
      p_player: player,
      p_revision: revision,
      p_approve: decision === "approve",
    });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (error) {
    return fail(error);
  }
  revalidatePath(`/admin/partidos/${match}`);
  revalidatePath(`/partidos/${match}`);
  revalidatePath("/perfil");
  return { ok: decision === "approve" ? "Chilena aprobada." : "Clasificada como gol normal." };
}

export async function addSignup(match: string, _: ActionState, fd: FormData): Promise<ActionState> {
  const role = str(fd, "signup_role");
  const player = str(fd, "player");
  if (!player) return { error: "Elige un jugador." };
  if (role !== "player" && role !== "coach" && role !== "spectator") return { error: "Elige Jugador, DT o Espectador." };
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("admin_add_signup", { p_match: match, p_player: player, p_role: role });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin");
  revalidatePath(`/admin/partidos/${match}`);
  revalidatePath(`/partidos/${match}`);
  return { ok: "Añadido a la convocatoria." };
}

export async function setSuggestionDone(id: string, done: boolean): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("set_suggestion_done", { p_id: id, p_done: done });
    if (error) throw new Error(error.message);
    revalidatePath("/admin");
    return null;
  } catch (e) {
    return fail(e);
  }
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Trofeos honoríficos (p. ej. Francesco): el motivo solo lo ve el admin.
export async function grantHonorary(_: ActionState, fd: FormData): Promise<ActionState> {
  const player = str(fd, "player");
  const key = str(fd, "trophy");
  const season = Number(str(fd, "season"));
  const reason = str(fd, "reason");
  if (!UUID.test(player)) return { error: "Elige un jugador." };
  if (!/^[a-z0-9_]{1,40}$/.test(key)) return { error: "Elige un trofeo." };
  if (!Number.isInteger(season) || season < 2000 || season > 2100) return { error: "Temporada no válida." };
  if (reason.length < 1 || reason.length > 200) return { error: "El motivo debe tener entre 1 y 200 caracteres." };
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("grant_honorary", { p_player: player, p_key: key, p_season: season, p_reason: reason });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin");
  return { ok: "Trofeo concedido." };
}

export async function revokeHonorary(player: string, key: string, season: number): Promise<ActionState> {
  if (!UUID.test(player) || !/^[a-z0-9_]{1,40}$/.test(key) || !Number.isInteger(season)) return { error: "Datos no válidos." };
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("revoke_honorary", { p_player: player, p_key: key, p_season: season });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin");
  return { ok: "Trofeo retirado." };
}

const ABSENCE = ["viaje", "lesion", "familia", "trabajo", "otro"];

// Importa la convocatoria de WhatsApp ya resuelta en el cliente. Solo viajan uuid y valores cerrados.
export async function applyWhatsapp(match: string, _: ActionState, fd: FormData): Promise<ActionState> {
  try {
    if (!UUID.test(match)) throw new Error("Partido inválido.");
    const raw: unknown = JSON.parse(str(fd, "payload") || "{}");
    const { entries, aliases } = (raw ?? {}) as { entries?: unknown; aliases?: unknown };
    if (!Array.isArray(entries) || !Array.isArray(aliases) || entries.length > 60 || aliases.length > 60) {
      throw new Error("Datos de convocatoria inválidos.");
    }
    const e = entries.map((x) => {
      const { player_id, create_name, status, reason } = (x ?? {}) as Record<string, unknown>;
      // Jugador existente o perfil pendiente nuevo con el mote (create_name, 0060), nunca ambos.
      const name = typeof create_name === "string" ? create_name.replace(/\s+/g, " ").trim() : null;
      if (create_name != null && (!name || [...name].length > 40)) throw new Error("Mote inválido (1-40 caracteres).");
      if (!name && (typeof player_id !== "string" || !UUID.test(player_id))) throw new Error("Jugador inválido.");
      if (name && player_id != null) throw new Error("Jugador inválido.");
      if (status !== "approved" && status !== "absent" && status !== "noreply") throw new Error("Estado inválido.");
      if (reason != null && (typeof reason !== "string" || !ABSENCE.includes(reason))) throw new Error("Motivo inválido.");
      return { ...(name ? { create_name: name } : { player_id }), status, reason: status === "absent" ? (reason ?? null) : null };
    });
    const a = aliases.map((x) => {
      const { alias, player } = (x ?? {}) as Record<string, unknown>;
      if (typeof alias !== "string" || !alias || alias.length > 40 || alias !== alias.toLowerCase()) throw new Error("Alias inválido.");
      if (typeof player !== "string" || !UUID.test(player)) throw new Error("Jugador inválido.");
      return { alias, player };
    });
    const { supabase } = await admin();
    const { data, error } = await supabase.rpc("apply_whatsapp_roster", { p_match: match, p_entries: e, p_aliases: a });
    if (error) throw new Error(rpcErrorMessage(error.message));
    notifyLater();
    revalidatePath("/admin");
    revalidatePath(`/admin/partidos/${match}`);
    revalidatePath(`/partidos/${match}`);
    return { ok: `Convocatoria aplicada (${data ?? 0} filas actualizadas).` };
  } catch (e) {
    return fail(e);
  }
}

// Alineación del partido: titulares (máx. 7) con su posición en % del campo. El resto de los que juegan queda en el banquillo.
export async function saveLineup(match: string, slots: { player_id: string; x: number; y: number }[]): Promise<ActionState> {
  try {
    if (!UUID.test(match)) throw new Error("Partido inválido.");
    if (!Array.isArray(slots) || slots.length > 7) throw new Error("La alineación admite como máximo 7 titulares.");
    const s = slots.map(({ player_id, x, y }) => {
      if (typeof player_id !== "string" || !UUID.test(player_id)) throw new Error("Jugador inválido.");
      const c = (v: unknown) => {
        if (typeof v !== "number" || !Number.isFinite(v)) throw new Error("Posición inválida.");
        return Math.min(100, Math.max(0, Math.round(v)));
      };
      return { player_id, x: c(x), y: c(y) };
    });
    if (new Set(s.map((x) => x.player_id)).size !== s.length) throw new Error("Jugador repetido.");
    const { supabase } = await admin();
    const { error } = await supabase.rpc("set_match_lineup", { p_match: match, p_slots: s });
    if (error) throw new Error(rpcErrorMessage(error.message));
    notifyLater();
    revalidatePath(`/partidos/${match}`);
    revalidatePath(`/admin/partidos/${match}`);
    return { ok: "Alineación guardada." };
  } catch (e) {
    return fail(e);
  }
}

export async function saveSeason(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const id = str(fd, "id");
    const label = str(fd, "label");
    const starts = str(fd, "starts_on");
    const ends = str(fd, "ends_on");
    if (!/^\d{4}\/\d{2}$/.test(label)) throw new Error("La etiqueta debe tener el formato 2026/27.");
    if (!/^\d{4}-\d{2}-\d{2}$/.test(starts) || !/^\d{4}-\d{2}-\d{2}$/.test(ends)) throw new Error("Fechas inválidas.");
    const { error } = await supabase.rpc("admin_upsert_season", {
      p_id: id ? Number(id) : null,
      p_label: label,
      p_starts: starts,
      p_ends: ends,
    });
    if (error) throw new Error(error.message);
    revalidatePath("/admin/temporadas");
    return { ok: `Temporada ${label} guardada.` };
  } catch (e) {
    return fail(e);
  }
}

// Comunicado a los jugadores (0113): vista previa con p_dry; el envio push lo hace notifyLater.
export async function announce(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const dry = str(fd, "dry") === "1";
    const players = fd.getAll("players").map(String).filter((x) => UUID.test(x));
    const { data, error } = await supabase.rpc("admin_announce", {
      p_title: str(fd, "title"),
      p_body: str(fd, "body"),
      p_players: str(fd, "target") === "selection" ? players : null,
      p_dry: dry,
    });
    if (error) throw new Error(rpcErrorMessage(error.message));
    if (dry) return { ok: `Se enviará a ${data ?? 0} jugadores.` };
    notifyLater();
    revalidatePath("/admin/notificaciones");
    return { ok: `Comunicado enviado a ${data ?? 0} jugadores.` };
  } catch (e) {
    return fail(e);
  }
}

// Pausa global de push y modo "solo admins"; null = sin cambio.
export async function pushControl(paused: boolean | null, adminOnly: boolean | null): Promise<ActionState> {
  try {
    const { supabase } = await admin();
    const { error } = await supabase.rpc("admin_push_control", { p_paused: paused, p_admin_only: adminOnly });
    if (error) throw new Error(rpcErrorMessage(error.message));
  } catch (e) {
    return fail(e);
  }
  revalidatePath("/admin/notificaciones");
  return { ok: "Hecho." };
}
