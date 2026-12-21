"use client";

import { useState } from "react";
import { createPortal } from "react-dom";
import { BigTrophy } from "@/app/(app)/perfil/trophy-card";
import { badgeTone } from "@/lib/badges";

// Chapa de botella 3D en /public/badges/<key>.webp; si falta la imagen (chapa nueva sin icono) cae al emoji.
export function BadgeImg({ k, emoji, className = "h-5 w-5" }: { k: string; emoji?: string; className?: string }) {
  const [failed, setFailed] = useState(false);
  // eslint-disable-next-line @next/next/no-img-element
  return failed ? <span aria-hidden>{emoji}</span> : <img src={`/badges/${k}.webp`} alt="" className={`inline-block shrink-0 ${className}`} onError={() => setFailed(true)} />;
}

// Chapa pequeña que, al pulsarla, se amplía como los trofeos. Para sitios donde ya hay un botón (selector de voto) usar BadgeImg.
export function BadgeIcon({ k, emoji, label, className }: { k: string; emoji?: string; label: string; className?: string }) {
  const [open, setOpen] = useState(false);
  const negative = badgeTone(k) === "text-danger";
  const stop = (e: React.SyntheticEvent) => e.stopPropagation();
  return (
    <>
      <button type="button" aria-label={`Ver la chapa ${label}`} className="inline-flex shrink-0 align-middle" onClick={(e) => { stop(e); setOpen(true); }}>
        <BadgeImg k={k} emoji={emoji} className={className} />
      </button>
      {open && createPortal(
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4"
          onClick={stop}
          onMouseDown={(e) => { if (e.target === e.currentTarget) setOpen(false); }}
        >
          <div role="dialog" aria-modal="true" aria-label={label} className="card flex w-full max-w-sm flex-col items-center gap-4 text-center shadow-2xl">
            <BigTrophy label={label} anim="boing">
              <BadgeImg k={k} emoji={emoji} className="h-40 w-40 text-7xl" />
            </BigTrophy>
            <h2 className="max-w-full break-words text-xl font-extrabold">{label}</h2>
            <p className={`text-sm font-semibold ${negative ? "text-danger" : "text-success"}`}>{negative ? "Chapa negativa" : "Chapa positiva"}</p>
            <button type="button" className="btn min-h-11 w-full" onClick={() => setOpen(false)}>Cerrar</button>
          </div>
        </div>,
        document.body,
      )}
    </>
  );
}
