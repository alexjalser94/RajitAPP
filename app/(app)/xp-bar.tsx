import Link from "next/link";
import type { requireMember } from "@/lib/session";
import { XpCard, xpFmt } from "./xp-card";

export type XpProfile = {
  total: number; season_xp: number; prestige: number; cycle_xp: number; level: number; level_xp: number;
  next_cost: number | null; maxed: boolean; next_rank_level: number | null;
  // Solo en el perfil propio.
  seen_xp?: number | null;
  summary?: Record<string, number> | null;
  last_match?: { match_id: string; jornada: number | null; opponent: string; xp: number } | null;
  pending_votes?: number | null;
};
type Cosmetic = { player_id: string; frame: string | null; background: string | null; title: string | null };

export { xpFmt };

// Nivel, rango y barra de XP (xp_profile, 0159) con los cosméticos elegidos (0160).
export async function XpBar({ supabase, playerId, link = false }: {
  supabase: Awaited<ReturnType<typeof requireMember>>["supabase"];
  playerId: string;
  link?: boolean;
}) {
  const [{ data, error }, { data: cos, error: cosError }] = await Promise.all([
    supabase.rpc("xp_profile", { p_player: playerId }),
    supabase.rpc("player_cosmetics"),
  ]);
  if (error) console.error("xp_profile:", error.message);
  if (cosError) console.error("player_cosmetics:", cosError.message);
  const x = data as XpProfile | null;
  if (!x) return null;
  const c = ((cos ?? []) as Cosmetic[]).find((r) => r.player_id === playerId);
  return <XpCard x={x} frame={c?.frame} background={c?.background} title={c?.title} testId="xp-bar">
    {link && <Link href="/trayectoria" className="inline-flex min-h-11 items-center text-sm text-accent underline">Ver mi trayectoria</Link>}
  </XpCard>;
}
