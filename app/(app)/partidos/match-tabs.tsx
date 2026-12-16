"use client";

import { useState, type ReactNode } from "react";

export function MatchTabs({ matches, standings }: { matches: ReactNode; standings: ReactNode }) {
  const [tab, setTab] = useState<"matches" | "standings">("matches");
  return (
    <>
      <div role="tablist" aria-label="Partidos y clasificación" className="mb-3 flex gap-2">
        {([["matches", "Partidos"], ["standings", "Clasificación"]] as const).map(([id, label]) => (
          <button key={id} id={`tab-${id}`} type="button" role="tab" aria-controls={`panel-${id}`} aria-selected={tab === id} onClick={() => setTab(id)}
            className={`rounded-full border px-4 py-2 text-sm ${tab === id ? "border-accent text-accent" : "border-line text-muted"}`}>
            {label}
          </button>
        ))}
      </div>
      <div id={`panel-${tab}`} role="tabpanel" aria-labelledby={`tab-${tab}`}>{tab === "matches" ? matches : standings}</div>
    </>
  );
}
