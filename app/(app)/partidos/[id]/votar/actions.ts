"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage } from "@/lib/session";

export type Rating = {
  target_id: string;
  kind: "player" | "coach";
  score: number;
  comment: string;
  badges: string[];
};
export type Awards = { mvp: string; dandy: string; vaya_dia: string };

// Validación de forma; las reglas (quién, cuántos, rango, insignias) las impone submit_ballot.
export async function submitBallot(matchId: string, ratings: Rating[], awards: Awards, rivalScore: number | null = null): Promise<{ error: string }> {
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
        r.comment.length <= 280 &&
        Array.isArray(r.badges) &&
        r.badges.length <= 3 &&
        r.badges.every((b) => typeof b === "string") &&
        new Set(r.badges).size === r.badges.length,
    ) &&
    ["mvp", "dandy", "vaya_dia"].every((k) => typeof awards?.[k as keyof Awards] === "string");
  const rivalOk =
    rivalScore === null || (typeof rivalScore === "number" && rivalScore >= 0 && rivalScore <= 10 && Number.isInteger(rivalScore * 2));
  if (!ok || !rivalOk) return { error: "Datos del voto inválidos." };

  const supabase = await createClient();
  const { error } = await supabase.rpc("submit_ballot", {
    p_match: matchId,
    p_ratings: ratings.map((r) => ({ ...r, comment: r.comment.trim() || null })),
    p_awards: { mvp: awards.mvp, dandy: awards.dandy, vaya_dia: awards.vaya_dia },
    p_rival_score: rivalScore,
  });
  if (error) return { error: rpcErrorMessage(error.message) };
  redirect(`/partidos/${matchId}`);
}
