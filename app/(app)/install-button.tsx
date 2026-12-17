"use client";

import { useRef, useSyncExternalStore } from "react";

// Evento de instalación de Chrome/Edge/Android; se captura a nivel de módulo
// para no perderlo si salta antes de montar el componente.
type InstallEvent = Event & { prompt: () => Promise<void>; userChoice: Promise<{ outcome: string }> };
let deferred: InstallEvent | null = null;
let installed = false;
const listeners = new Set<() => void>();
const notify = () => listeners.forEach((l) => l());

if (typeof window !== "undefined") {
  window.addEventListener("beforeinstallprompt", (e) => {
    e.preventDefault();
    deferred = e as InstallEvent;
    notify();
  });
  window.addEventListener("appinstalled", () => {
    deferred = null;
    installed = true;
    notify();
  });
}

function subscribe(cb: () => void) {
  listeners.add(cb);
  return () => void listeners.delete(cb);
}

type Mode = "none" | "android" | "ios";

function getSnapshot(): Mode {
  const standalone =
    window.matchMedia("(display-mode: standalone)").matches ||
    (navigator as Navigator & { standalone?: boolean }).standalone === true;
  if (standalone || installed) return "none";
  if (deferred) return "android";
  const ua = navigator.userAgent;
  const ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  return ios ? "ios" : "none"; // otros navegadores sin soporte: no se muestra nada
}

export function InstallButton() {
  // El servidor renderiza null; el cliente decide tras hidratar.
  const mode = useSyncExternalStore(subscribe, getSnapshot, () => "none" as Mode);
  const dialog = useRef<HTMLDialogElement>(null);
  if (mode === "none") return null;

  async function install() {
    if (mode === "ios") return dialog.current?.showModal();
    const ev = deferred;
    if (!ev) return;
    try {
      await ev.prompt();
      await ev.userChoice;
    } catch {
      // el usuario cerró el aviso o el navegador lo rechazó: no hay nada que hacer
    }
    deferred = null; // el evento solo sirve una vez
    notify();
  }

  return (
    <>
      <button type="button" onClick={install} className="btn min-h-11 w-full">
        Instalar app / Añadir a pantalla de inicio
      </button>
      <dialog ref={dialog} className="card m-auto w-[min(92vw,22rem)] text-ink backdrop:bg-black/60">
        <p className="text-lg font-semibold">Añadir a pantalla de inicio</p>
        <ol className="mt-2 list-decimal space-y-1 pl-5 text-sm">
          <li>Ábrela en Safari (no funciona desde otros navegadores ni desde apps).</li>
          <li>Toca Compartir (el icono cuadrado con una flecha).</li>
          <li>Elige «Añadir a pantalla de inicio».</li>
          <li>Toca Añadir.</li>
        </ol>
        <button type="button" onClick={() => dialog.current?.close()} className="btn mt-4 min-h-11 w-full">
          Entendido
        </button>
      </dialog>
    </>
  );
}
