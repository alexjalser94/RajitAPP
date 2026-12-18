"use client";

import { useState, useSyncExternalStore } from "react";

const KEY = "rajit-otro-dia";
const noop = () => () => {};
const seen = () => {
  try {
    return sessionStorage.getItem(KEY) === "1";
  } catch {
    return false;
  }
};

// Aviso con vídeo (5 s en bucle) que sale cada vez que se abre la app; lo cierras con la ×.
export function OtroDiaPopup() {
  const [closed, setClosed] = useState(false);
  const [muted, setMuted] = useState(true);
  const alreadySeen = useSyncExternalStore(noop, seen, () => true); // en servidor, oculto
  if (closed || alreadySeen) return null;

  const close = () => {
    try {
      sessionStorage.setItem(KEY, "1");
    } catch {}
    setClosed(true);
  };

  return (
    <div role="dialog" aria-modal="true" aria-label="¿Otro día por aquí?" className="fixed inset-0 z-[70] flex overflow-y-auto bg-black/70 p-4">
      <div className="card relative m-auto flex w-full max-w-sm flex-col items-center gap-3 !p-4 text-center">
        <button type="button" onClick={close} aria-label="Cerrar" className="absolute right-2 top-2 z-10 flex size-10 items-center justify-center rounded-full bg-black/50 text-lg font-bold text-white">
          ×
        </button>
        <video src="/video/otro-dia-por-aqui.mp4" autoPlay loop muted={muted} playsInline preload="metadata" className="aspect-square max-h-[60dvh] w-full rounded-xl object-cover" />
        <p className="break-words text-xl font-extrabold">¿Otro día por aquí?</p>
        <div className="grid w-full grid-cols-[auto_minmax(0,1fr)] gap-2">
          <button type="button" onClick={() => setMuted((m) => !m)} aria-pressed={!muted} aria-label={muted ? "Activar sonido" : "Silenciar"} className="btn-ghost min-h-11 px-4">
            {muted ? "🔇" : "🔊"}
          </button>
          <button type="button" onClick={close} className="btn">Entrar</button>
        </div>
      </div>
    </div>
  );
}
