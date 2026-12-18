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

// Trofeo grande de la ventana de detalle: se anima al abrir y se repite al pulsarlo; flota suavemente en reposo.
export function BigTrophy({ label, anim, children }: { label: string; anim: string; children: React.ReactNode }) {
  const [active, setActive] = useState<string | null>(anim);
  return (
    <span className="trophy-idle inline-block">
      <button
        type="button"
        aria-label={`Animar trofeo ${label}`}
        className="trophy-anim text-7xl"
        data-anim={active ?? undefined}
        onClick={() => {
          setActive(null);
          requestAnimationFrame(() => setActive(anim));
        }}
        onAnimationEnd={() => setActive(null)}
      >
        {children}
      </button>
    </span>
  );
}
