"use client";

import { useEffect, useRef, useSyncExternalStore } from "react";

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

async function promptInstall() {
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

const DISMISS_KEY = "rajit-install-dismissed";
const DISMISS_DAYS = 7;

/** Ventana emergente que sugiere instalar la app si se abre desde el navegador (no instalada). */
export function InstallPrompt() {
  const mode = useSyncExternalStore(subscribe, getSnapshot, () => "none" as Mode);
  const dialog = useRef<HTMLDialogElement>(null);

  useEffect(() => {
    if (mode === "none") return;
    try {
      const t = Number(localStorage.getItem(DISMISS_KEY));
      if (t && Date.now() - t < DISMISS_DAYS * 864e5) return;
    } catch {
      // sin almacenamiento: se muestra igualmente
    }
    if (!dialog.current?.open) dialog.current?.showModal();
  }, [mode]);

  if (mode === "none") return null;

  function dismiss() {
    try {
      localStorage.setItem(DISMISS_KEY, String(Date.now()));
    } catch {
      // sin almacenamiento: volverá a salir
    }
    dialog.current?.close();
  }

  return (
    <dialog ref={dialog} onCancel={dismiss} className="card m-auto w-[min(92vw,22rem)] text-ink backdrop:bg-black/60">
      <p className="text-lg font-semibold">Instala RajitAPP</p>
      <p className="mt-1 text-sm text-muted">Se ve mejor, a pantalla completa y como una app nativa.</p>
      {mode === "ios" && (
        <ol className="mt-3 list-decimal space-y-1 pl-5 text-sm">
          <li>Ábrela en Safari.</li>
          <li>Toca Compartir (el icono cuadrado con una flecha).</li>
          <li>Elige «Añadir a pantalla de inicio».</li>
        </ol>
      )}
      {mode === "android" && (
        <button
          type="button"
          onClick={async () => {
            dismiss();
            await promptInstall();
          }}
          className="btn mt-4 min-h-11 w-full"
        >
          Instalar app
        </button>
      )}
      <button type="button" onClick={dismiss} className="btn-ghost mt-2 min-h-11 w-full">
        {mode === "ios" ? "Entendido" : "Ahora no"}
      </button>
    </dialog>
  );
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
