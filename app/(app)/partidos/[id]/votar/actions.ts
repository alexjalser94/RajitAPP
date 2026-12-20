"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { BUSY_MESSAGE, TRANSIENT_CODES, rpcErrorMessage } from "@/lib/session";

export type Rating = {
  target_id: string;
  kind: "player" | "coach";
  score: number;
  comment: string;
  badges: string[];
};
export type Awards = { mvp: string; dandy: string; vaya_dia: string };

// Validación de forma; las reglas (quién, cuántos, rango, insignias) las impone submit_ballot.
export async function submitBallot(matchId: string, ratings: Rating[], awards: Awards, rivalScore: number | null = null, teamScore: number | null = null, teamComment = ""): Promise<{ error: string }> {
  const ok =
    typeof matchId === "string" &&
    Array.isArray(ratings) &&
    ratings.every(
      (r) =>
        typeof r.target_id === "string" &&
        (r.kind === "player" || r.kind === "coach") &&
        typeof r.score === "number" &&
        r.score >= -2 &&
        r.score <= 10 &&
        Number.isInteger(r.score * 2) &&
        typeof r.comment === "string" &&
        r.comment.length <= 250 &&
        Array.isArray(r.badges) &&
        r.badges.length <= 3 &&
        r.badges.every((b) => typeof b === "string") &&
        new Set(r.badges).size === r.badges.length,
    ) &&
    ["mvp", "dandy", "vaya_dia"].every((k) => typeof awards?.[k as keyof Awards] === "string");
  const rivalOk =
    rivalScore === null || (typeof rivalScore === "number" && rivalScore >= 0 && rivalScore <= 10 && Number.isInteger(rivalScore * 2));
  const teamOk =
    (teamScore === null || (typeof teamScore === "number" && teamScore >= 0 && teamScore <= 10 && Number.isInteger(teamScore * 2))) &&
    typeof teamComment === "string" && teamComment.length <= 250;
  if (!ok || !rivalOk || !teamOk) return { error: "Datos del voto inválidos." };

  const supabase = await createClient();
  const args = {
    p_match: matchId,
    p_ratings: ratings.map((r) => ({ ...r, comment: r.comment.trim() || null })),
    p_awards: { mvp: awards.mvp, dandy: awards.dandy, vaya_dia: awards.vaya_dia },
    p_rival_score: rivalScore,
    p_team_score: teamScore,
    p_team_comment: teamComment.trim() || null,
  };
  // Reintento ante deadlock/serialización/timeout; idempotente: el voto doble lo rechaza ballots (23505).
  let error;
  let retried = false;
  for (let attempt = 0; ; attempt++) {
    ({ error } = await supabase.rpc("submit_ballot", args));
    if (!error || attempt >= 2 || !TRANSIENT_CODES.includes(error.code)) break;
    retried = true;
    console.warn("[submit_ballot] reintento", attempt + 1, error.code);
    await new Promise((r) => setTimeout(r, 50 + Math.random() * 200));
  }
  // Tras un reintento, 23505 = el primer intento sí se guardó: es éxito.
  if (error && !(retried && error.code === "23505")) return { error: TRANSIENT_CODES.includes(error.code) ? BUSY_MESSAGE : rpcErrorMessage(error.message) };
  // Tras votar, directo al informe personal: votos + informes cierran el partido.
  redirect(`/partidos/${matchId}#informe`);
}
