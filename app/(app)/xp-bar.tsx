import Link from "next/link";
import type { requireMember } from "@/lib/session";
import { prestigeLabel, rankLabel } from "@/lib/xp";
import { RankBadge } from "./rank-badge";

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

export const xpFmt = (v: number) => Number(v).toLocaleString("es-ES");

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
  return (
    <section className="card xp-card space-y-2" data-testid="xp-bar" data-frame={c?.frame ?? undefined} data-background={c?.background ?? undefined} aria-label="Experiencia">
      <div className="flex items-center gap-3">
        <RankBadge level={x.level} prestige={x.prestige} size={44} />
        <div className="min-w-0 flex-1">
          <p className="font-semibold">{rankLabel(x.level)} · Nivel {x.level}</p>
          <p className="text-xs text-muted">{[prestigeLabel(x.prestige), c?.title, `${xpFmt(x.total)} XP`].filter(Boolean).join(" · ")}</p>
        </div>
      </div>
      <div className="bar" role="progressbar" aria-label="Progreso al siguiente nivel" aria-valuemin={0} aria-valuemax={x.next_cost ?? 1} aria-valuenow={x.next_cost ? x.level_xp : 1}>
        <i style={{ transform: `scaleX(${x.next_cost ? Math.min(1, x.level_xp / x.next_cost) : 1})` }} />
      </div>
      <p className="text-xs text-muted">
        {x.next_cost ? `${xpFmt(x.level_xp)} / ${xpFmt(x.next_cost)} XP para el nivel ${x.level + 1}` : "Nivel máximo"}
        {x.next_rank_level ? ` · próximo rango: ${rankLabel(x.next_rank_level)} (nivel ${x.next_rank_level})` : ""}
      </p>
      {link && <Link href="/trayectoria" className="inline-flex min-h-11 items-center text-sm text-accent underline">Ver mi trayectoria</Link>}
    </section>
  );
}
