import { prestigeLabel, rankLabel } from "@/lib/xp";

export type Level = { player_id: string; prestige: number; level: number; rank: string };

// Emblema de nivel: escudo en SVG con el número; el prestigio añade una estrella.
export function RankBadge({ level, prestige, size = 24 }: { level: number; prestige: number; size?: number }) {
  const text = [`Nivel ${level}`, rankLabel(level), prestigeLabel(prestige)].filter(Boolean).join(", ");
  return (
    <svg role="img" aria-label={text} viewBox="0 0 24 24" width={size} height={size} className="shrink-0 text-accent">
      <title>{text}</title>
      <path d="M12 1.5 21.5 5v7c0 5.5-4 9-9.5 10.5C6.5 21 2.5 17.5 2.5 12V5z" fill="var(--brand-tint)" stroke="currentColor" strokeWidth={1.5} />
      <text x="12" y="15.5" textAnchor="middle" fontSize={level > 99 ? 8 : 10} fontWeight={800} fill="currentColor">{level}</text>
      {prestige > 0 && <path d="m18.5 0 1.6 3.3 3.6.5-2.6 2.5.6 3.6-3.2-1.7-3.2 1.7.6-3.6-2.6-2.5 3.6-.5z" fill="var(--me-warning-source)" />}
    </svg>
  );
}
