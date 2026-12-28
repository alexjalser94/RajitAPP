import { prestigeLabel, rankLabel } from "@/lib/xp";
import { RankBadge } from "./rank-badge";
import type { XpProfile } from "./xp-bar";

export const xpFmt = (v: number) => Number(v).toLocaleString("es-ES");

// Tarjeta de XP sin datos propios: la usan XpBar y la vista previa de cosméticos.
export function XpCard({ x, frame, background, title, testId, label = "Experiencia", children }: {
  x: XpProfile;
  frame?: string | null;
  background?: string | null;
  title?: string | null;
  testId?: string;
  label?: string;
  children?: React.ReactNode;
}) {
  return (
    <section className="card xp-card space-y-2" data-testid={testId} data-frame={frame ?? undefined} data-background={background ?? undefined} aria-label={label}>
      <div className="flex items-center gap-3">
        <RankBadge level={x.level} prestige={x.prestige} size={44} />
        <div className="min-w-0 flex-1">
          <p className="font-semibold">{rankLabel(x.level)} · Nivel {x.level}</p>
          <p className="text-xs text-muted">{[prestigeLabel(x.prestige), title, `${xpFmt(x.total)} XP`].filter(Boolean).join(" · ")}</p>
        </div>
      </div>
      <div className="bar" role="progressbar" aria-label="Progreso al siguiente nivel" aria-valuemin={0} aria-valuemax={x.next_cost ?? 1} aria-valuenow={x.next_cost ? x.level_xp : 1}>
        <i style={{ transform: `scaleX(${x.next_cost ? Math.min(1, x.level_xp / x.next_cost) : 1})` }} />
      </div>
      <p className="text-xs text-muted">
        {x.next_cost ? `${xpFmt(x.level_xp)} / ${xpFmt(x.next_cost)} XP para el nivel ${x.level + 1}` : "Nivel máximo"}
        {x.next_rank_level ? ` · próximo rango: ${rankLabel(x.next_rank_level)} (nivel ${x.next_rank_level})` : ""}
      </p>
      {children}
    </section>
  );
}
