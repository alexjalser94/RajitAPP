"use client";

import { useEffect, useRef, useState, type ReactNode } from "react";

export type InfoChip = { key: string; label: string; text: string; tone?: string };

// Enlace (children) + iconos pulsables en la misma línea; el significado del icono elegido sale debajo.
export function PlayerBadges({ chips, children }: { chips: InfoChip[]; children: ReactNode }) {
  const [open, setOpen] = useState<string | null>(null);
  const ref = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const away = (e: PointerEvent) => {
      if (!ref.current?.contains(e.target as Node)) setOpen(null);
    };
    const esc = (e: KeyboardEvent) => e.key === "Escape" && setOpen(null);
    document.addEventListener("pointerdown", away);
    document.addEventListener("keydown", esc);
    return () => {
      document.removeEventListener("pointerdown", away);
      document.removeEventListener("keydown", esc);
    };
  }, [open]);

  const sel = chips.find((c) => c.key === open);

  return (
    <div ref={ref} className="min-w-0">
      <div className="flex flex-wrap items-center gap-x-1 gap-y-0.5">
        {children}
        {chips.map((c) => (
          <button
            key={c.key}
            type="button"
            aria-label={c.text}
            aria-expanded={open === c.key}
            onClick={() => setOpen(open === c.key ? null : c.key)}
            className={`inline-flex min-h-8 min-w-8 items-center justify-center rounded-full px-1.5 text-sm ${c.tone ?? ""} ${open === c.key ? "bg-sunken ring-1 ring-line" : ""}`}
          >
            {c.label}
          </button>
        ))}
      </div>
      {sel && (
        <p role="status" className="mt-1 rounded-lg border border-line px-2 py-1 text-sm">{sel.text}</p>
      )}
    </div>
  );
}
