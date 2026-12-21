"use client";

import { useState } from "react";
import { createPortal } from "react-dom";
import { BigTrophy } from "@/app/(app)/perfil/trophy-card";

// Tarjeta de estatus de mercado (public/market/<key>.webp, 512×768). En pequeño se ve recortada la ilustración;
// al pulsarla se amplía la tarjeta entera con el estatus escrito en su panel inferior, como los trofeos.
// size = alto de la miniatura en px; se ve la tarjeta entera (2:3), el marco ya lleva el color del nivel.
export function StatusCard({ k, status, tier, size }: { k: string; status: string; tier: string; size: number }) {
  const [open, setOpen] = useState(false);
  const stop = (e: React.SyntheticEvent) => e.stopPropagation();
  const src = `/market/${k}.webp`;
  return (
    <>
      <button type="button" aria-label={`Ver la tarjeta ${status}`} className="inline-flex shrink-0" onClick={(e) => { stop(e); setOpen(true); }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={src} alt="" title={tier} className="rounded-[6%] shadow-[0_1px_4px_rgba(0,0,0,.45)]" style={{ width: Math.round(size * 2 / 3), height: size }} />
      </button>
      {open && createPortal(
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4"
          onClick={stop}
          onMouseDown={(e) => { if (e.target === e.currentTarget) setOpen(false); }}
        >
          <div role="dialog" aria-modal="true" aria-label={status} className="flex max-h-[calc(100dvh-2rem)] flex-col items-center gap-4 overflow-y-auto">
            <BigTrophy label={status} anim="boing">
              <span className="relative block w-64 max-w-[70vw]">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={src} alt="" className="block w-full" />
                <span className="absolute inset-x-[10%] top-[69%] flex h-[25%] flex-col items-center justify-center gap-0.5 text-center text-white [text-shadow:0_2px_5px_rgba(0,0,0,.9)]">
                  <span className="text-lg font-extrabold leading-tight">{status}</span>
                  <span className="text-xs font-semibold uppercase tracking-wide opacity-90">{tier}</span>
                </span>
              </span>
            </BigTrophy>
            <button type="button" className="btn min-h-11 w-64 max-w-[70vw]" onClick={() => setOpen(false)}>Cerrar</button>
          </div>
        </div>,
        document.body,
      )}
    </>
  );
}
