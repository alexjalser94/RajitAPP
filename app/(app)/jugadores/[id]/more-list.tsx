"use client";

import { useState, type ReactNode } from "react";

// Lista con "Ver más / Ver menos": el botón va SIEMPRE al final de la lista, nunca entre elementos.
export function MoreList({ items, visible }: { items: ReactNode[]; visible: number }) {
  const [open, setOpen] = useState(false);
  const hidden = items.length - visible;
  return (
    <>
      <ul className="flex flex-col gap-2">{open ? items : items.slice(0, visible)}</ul>
      {hidden > 0 && (
        <button
          type="button"
          aria-expanded={open}
          onClick={() => setOpen((o) => !o)}
          className="flex min-h-11 w-full items-center justify-center gap-2 rounded-full border border-dashed border-[var(--me-border)] px-4 text-sm font-semibold text-muted transition-colors hover:text-ink focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]"
        >
          {open ? "Ver menos" : `Ver más (${hidden})`}
          <svg aria-hidden viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" className={`transition-transform ${open ? "rotate-180" : ""}`}><path d="m6 9 6 6 6-6" /></svg>
        </button>
      )}
    </>
  );
}
