"use server";

import { revalidatePath } from "next/cache";
import { notifyLater } from "@/lib/push";
import { requireMember, rpcErrorMessage, safeMessage } from "@/lib/session";
import type { ActionState } from "../../../ui";

const fail = (e: unknown): ActionState => ({ error: safeMessage(e instanceof Error ? e.message : String(e)) });

// «YYYY-MM-DDTHH:mm» en hora de Madrid -> ISO UTC (en el cambio de otoño PostgreSQL usa la segunda hora repetida).
function madridIso(v: string) {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(v)) throw new Error("Indica una fecha y hora válidas.");
  const local = Date.parse(`${v}:00Z`);
  const t = [1, 2].map((o) => local - o * 3_600_000)
    .find((c) => new Date(c).toLocaleString("sv-SE", { timeZone: "Europe/Madrid" }) === `${v.replace("T", " ")}:00`);
  if (t === undefined) throw new Error("Indica una fecha y hora válidas en Madrid.");
  return new Date(t).toISOString();
}

// Las RPC exigen is_admin(); aquí solo se traducen los errores. Nunca se pide participación ni votos.
export async function createCardCampaign(_: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await requireMember();
    const kind = String(fd.get("kind") ?? "");
    const closes = String(fd.get("closes_at") ?? "");
    const targets = fd.getAll("targets").map(String);
    const { error } = await supabase.rpc("card_campaign_create", {
      p_kind: kind,
      p_targets: kind === "recalibration" ? targets : null,
      p_min_votes: Number(fd.get("min_votes") ?? 5),
      p_closes_at: closes ? madridIso(closes) : null,
    });
    if (error) throw new Error(rpcErrorMessage(error.message));
    revalidatePath("/admin/cartas");
    return { ok: "Campaña creada (borrador)." };
  } catch (e) {
    return fail(e);
  }
}

export async function cardCampaignSession(campaign: string, action: "open" | "close" | "reopen" | "publish" | "cancel", _: ActionState, fd: FormData): Promise<ActionState> {
  try {
    const { supabase } = await requireMember();
    const closes = String(fd.get("closes_at") ?? "");
    const { error } = await supabase.rpc("card_campaign_session", {
      p_campaign: campaign, p_action: action, p_closes_at: closes ? madridIso(closes) : null,
    });
    if (error) throw new Error(rpcErrorMessage(error.message));
    if (action === "open" || action === "reopen") notifyLater();
    revalidatePath("/admin/cartas");
    return { ok: "Hecho." };
  } catch (e) {
    return fail(e);
  }
}
