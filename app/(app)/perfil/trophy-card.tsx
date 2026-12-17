"use client";

import { useState } from "react";

// Icono del trofeo pulsable: anima el contenedor (un <img> no dispara CSS interno).
export function TrophyCard({ label, anim, onActivate, children }: {
  label: string;
  anim: string;
  onActivate?: (event: React.MouseEvent<HTMLButtonElement>) => void;
  children: React.ReactNode;
}) {
  const [active, setActive] = useState<string | null>(null);
  return (
    <button
      type="button"
      aria-label={onActivate ? `Ver detalles del trofeo ${label}` : `Animar trofeo ${label}`}
      className="trophy-anim self-start text-3xl"
      data-anim={active ?? undefined}
      onClick={(event) => {
        // Reinicio: quitar y volver a poner en el siguiente frame.
        setActive(null);
        requestAnimationFrame(() => setActive(anim));
        onActivate?.(event);
      }}
      onAnimationEnd={() => setActive(null)}
    >
      {children}
    </button>
  );
}
