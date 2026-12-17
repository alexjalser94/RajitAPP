"use client";

import { useState } from "react";

// Icono del trofeo pulsable: anima el contenedor (un <img> no dispara CSS interno).
export function TrophyCard({ label, anim, children }: { label: string; anim: string; children: React.ReactNode }) {
  const [active, setActive] = useState<string | null>(null);
  return (
    <button
      type="button"
      aria-label={`Animar trofeo ${label}`}
      className="trophy-anim self-start text-3xl"
      data-anim={active ?? undefined}
      onClick={() => {
        // Reinicio: quitar y volver a poner en el siguiente frame.
        setActive(null);
        requestAnimationFrame(() => setActive(anim));
      }}
      onAnimationEnd={() => setActive(null)}
    >
      {children}
    </button>
  );
}
