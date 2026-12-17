"use client";

import { useMemo, useRef, useState } from "react";
import { TROPHY_ANIM, TrophyIcon } from "@/lib/trophies";
import { TrophyCard } from "./trophy-card";

export type ProfileTrophy = { key: string; label: string; emoji: string; unlocked_at: string | null };

type Filter = "all" | "earned" | "locked";

const FILTERS: { key: Filter; label: string }[] = [
  { key: "all", label: "Todos" },
  { key: "earned", label: "Conseguidos" },
  { key: "locked", label: "No conseguidos" },
];

const PAGE_SIZE = 8;

export function TrophyPages({ trophies }: { trophies: ProfileTrophy[] }) {
  const [filter, setFilter] = useState<Filter>("all");
  const [page, setPage] = useState(0);
  const scroller = useRef<HTMLDivElement>(null);

  const counts = useMemo(() => ({
    all: trophies.length,
    earned: trophies.filter((t) => Boolean(t.unlocked_at)).length,
    locked: trophies.filter((t) => !t.unlocked_at).length,
  }), [trophies]);

  const filtered = useMemo(() => trophies.filter((t) =>
    filter === "all" || (filter === "earned" ? Boolean(t.unlocked_at) : !t.unlocked_at),
  ), [filter, trophies]);
  const pages = Array.from({ length: Math.ceil(filtered.length / PAGE_SIZE) }, (_, index) =>
    filtered.slice(index * PAGE_SIZE, (index + 1) * PAGE_SIZE),
  );

  function chooseFilter(next: Filter) {
    setFilter(next);
    setPage(0);
    scroller.current?.scrollTo({ left: 0, behavior: "smooth" });
  }

  function moveTo(nextPage: number) {
    const target = Math.max(0, Math.min(nextPage, pages.length - 1));
    scroller.current?.children[target]?.scrollIntoView({ behavior: "smooth", block: "nearest", inline: "start" });
    setPage(target);
  }

  function syncPage() {
    const element = scroller.current;
    if (!element || !element.children.length) return;
    const width = element.clientWidth;
    if (width > 0) setPage(Math.min(pages.length - 1, Math.round(element.scrollLeft / width)));
  }

  return (
    <section aria-labelledby="trofeos-t" className="flex flex-col gap-2">
      <h2 id="trofeos-t">Trofeos</h2>
      <div className="flex flex-wrap gap-2" role="group" aria-label="Filtrar trofeos">
        {FILTERS.map(({ key, label }) => (
          <button
            key={key}
            type="button"
            aria-pressed={filter === key}
            onClick={() => chooseFilter(key)}
            className={`rounded-full border px-3 py-1 text-sm ${filter === key ? "border-accent text-accent" : "border-line text-muted"}`}
          >
            {label} <span className="tabular-nums">{counts[key]}</span>
          </button>
        ))}
      </div>

      {filtered.length ? (
        <>
          <div
            ref={scroller}
            onScroll={syncPage}
            className="flex snap-x snap-mandatory overflow-x-auto overscroll-x-contain [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
            aria-label="Páginas de trofeos"
          >
            {pages.map((items, pageIndex) => (
              <ul key={`${filter}-${pageIndex}`} className="grid w-full shrink-0 snap-start grid-cols-2 gap-2 pr-1">
                {items.map((t) => (
                  <li key={t.key} className={`card flex min-w-0 flex-col gap-1 ${t.unlocked_at ? "" : "opacity-50 grayscale"}`}>
                    <TrophyCard label={t.label} anim={t.unlocked_at ? TROPHY_ANIM[t.key] ?? "boing" : "shake"}>
                      {t.unlocked_at ? <TrophyIcon k={t.key} emoji={t.emoji} /> : "🔒"}
                    </TrophyCard>
                    <span className="break-words font-bold">{t.label}</span>
                    {t.unlocked_at && (
                      <span className="text-xs text-accent">
                        {new Date(t.unlocked_at).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" })}
                      </span>
                    )}
                  </li>
                ))}
              </ul>
            ))}
          </div>
          {pages.length > 1 && (
            <nav aria-label="Navegación de trofeos" className="flex items-center justify-between gap-2">
              <button type="button" className="btn-ghost px-3" onClick={() => moveTo(page - 1)} disabled={page === 0} aria-label="Página anterior de trofeos">‹</button>
              <span aria-live="polite" className="text-sm text-muted">Página {page + 1} de {pages.length}</span>
              <button type="button" className="btn-ghost px-3" onClick={() => moveTo(page + 1)} disabled={page === pages.length - 1} aria-label="Página siguiente de trofeos">›</button>
            </nav>
          )}
        </>
      ) : (
        <p className="card text-sm text-muted">
          {filter === "all" ? "No hay trofeos disponibles." : filter === "earned" ? "Aún no has conseguido trofeos." : "Ya has conseguido todos los trofeos."}
        </p>
      )}
    </section>
  );
}
