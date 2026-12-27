import { TrophyIcon } from "@/lib/trophies";
import { GRADES, RARITIES, type Rarity } from "@/lib/trophy-grades";

export type ShowcaseTrophy = {
  key: string;
  label: string;
  emoji: string;
  descripcion: string;
  rarity: Rarity;
  mode: string;
  grade: number;
  n: number;
};

// Vitrina de trofeos (trophy_showcase, 0157): la RPC ya quita los privados ajenos y la descripción de los secretos.
export function TrofeosCard({ trophies }: { trophies: ShowcaseTrophy[] }) {
  if (!trophies.length) return null;
  return (
    <section className="card space-y-2" data-testid="vitrina-trofeos">
      <h2 className="font-semibold">Vitrina de trofeos</h2>
      <p className="text-sm text-muted">
        {Object.entries(RARITIES).map(([k, r]) => `${r.label}: ${trophies.filter((t) => t.rarity === k).length}`).join(" · ")}
      </p>
      <details>
        <summary className="min-h-11 content-center font-semibold">Ver los trofeos ({trophies.length})</summary>
        <ul className="grid grid-cols-[repeat(2,minmax(0,1fr))] gap-2">
          {trophies.map((t) => (
            <li key={t.key} data-grade={t.grade || undefined} className="trophy-grade flex min-w-0 flex-col gap-1 rounded-lg border border-line p-2">
              <TrophyIcon k={t.key} emoji={t.emoji} />
              <span className="break-words font-bold">{t.label}</span>
              <span className="text-xs text-muted">{RARITIES[t.rarity]?.label}</span>
              {t.mode !== "unique" && !!t.grade && <span className="text-xs">{GRADES[t.grade].label} · {t.n} {t.n === 1 ? "vez" : "veces"}</span>}
              {t.descripcion && <span className="break-words text-xs text-muted">{t.descripcion}</span>}
            </li>
          ))}
        </ul>
      </details>
    </section>
  );
}
