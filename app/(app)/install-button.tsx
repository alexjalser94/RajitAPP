"use client";

import { useEffect, useRef, useState, useSyncExternalStore } from "react";
import { detectInstallEnv, installSteps, type InstallGuide } from "@/lib/browser";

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

type Mode = "none" | "show";

function getSnapshot(): Mode {
  let standalone = false;
  try {
    standalone =
      window.matchMedia("(display-mode: standalone)").matches ||
      (navigator as Navigator & { standalone?: boolean }).standalone === true;
  } catch {
    // sin matchMedia: se asume navegador normal
  }
  return standalone || installed ? "none" : "show";
}

function getGuide(): InstallGuide | null {
  const env = detectInstallEnv(navigator.userAgent, { maxTouchPoints: navigator.maxTouchPoints });
  return installSteps(env, deferred !== null);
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

function recentlyDismissed() {
  try {
    const t = Number(localStorage.getItem(DISMISS_KEY));
    return !!t && Date.now() - t < DISMISS_DAYS * 864e5;
  } catch {
    return false; // sin almacenamiento: se muestra igualmente
  }
}

function rememberDismiss() {
  try {
    localStorage.setItem(DISMISS_KEY, String(Date.now()));
  } catch {
    // sin almacenamiento: volverá a salir
  }
}

async function copyLink() {
  try {
    await navigator.clipboard.writeText(location.origin);
    return true;
  } catch {
    return false; // sin permiso o sin HTTPS: el usuario copia a mano desde la barra
  }
}

/** Diálogo con los pasos; si el navegador no soporta <dialog>.showModal, panel fijo equivalente. */
function GuideDialog({ guide, open, intro, onClose, onInstall }: {
  guide: InstallGuide;
  open: boolean;
  intro?: boolean;
  onClose: () => void;
  onInstall: () => void;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const [copied, setCopied] = useState<boolean | null>(null);
  const supported = typeof HTMLDialogElement !== "undefined" && typeof HTMLDialogElement.prototype.showModal === "function";

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    if (!open && d.open) d.close();
  }, [open]);

  const content = (
    <>
      <p className="text-lg font-semibold break-words">{guide.title}</p>
      {intro && <p className="mt-1 text-sm text-muted">Se ve mejor, a pantalla completa y como una app nativa.</p>}
      {guide.steps.length > 0 && (
        <ol className="mt-3 list-decimal space-y-1 pl-5 text-sm">
          {guide.steps.map((t) => (
            <li key={t} className="break-words">{t}</li>
          ))}
        </ol>
      )}
      {guide.native && (
        <button type="button" onClick={onInstall} className="btn mt-4 min-h-11 w-full">
          Instalar app
        </button>
      )}
      {guide.copyLink && (
        <button type="button" onClick={async () => setCopied(await copyLink())} className="btn mt-4 min-h-11 w-full">
          {copied === null ? "Copiar enlace" : copied ? "Enlace copiado" : "No se pudo copiar: cópialo de la barra"}
        </button>
      )}
      <button type="button" onClick={onClose} className="btn-ghost mt-2 min-h-11 w-full">
        {guide.native ? "Ahora no" : "Entendido"}
      </button>
    </>
  );

  if (!supported)
    return open ? (
      <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4">
        <div role="dialog" aria-modal="true" className="card max-h-[calc(100dvh-2rem)] w-[min(92vw,22rem)] overflow-y-auto break-words text-ink">
          {content}
        </div>
      </div>
    ) : null;

  return (
    <dialog ref={ref} onClose={onClose} className="card m-auto max-h-[calc(100dvh-2rem)] w-[min(92vw,22rem)] overflow-y-auto break-words text-ink backdrop:bg-black/60">
      {content}
    </dialog>
  );
}

/** Ventana emergente que sugiere instalar la app si se abre desde el navegador (no instalada). */
export function InstallPrompt() {
  const mode = useSyncExternalStore(subscribe, getSnapshot, () => "none" as Mode);
  const [closed, setClosed] = useState(false);
  // Pide almacenamiento persistente: evita que el navegador borre los datos de la app (sesión, caché) por falta de espacio.
  useEffect(() => {
    void navigator.storage?.persist?.().catch(() => {});
  }, []);
  const guide = mode === "none" ? null : getGuide();
  if (!guide) return null;

  function dismiss() {
    rememberDismiss();
    setClosed(true);
  }

  return (
    <GuideDialog
      guide={guide}
      intro
      open={!closed && !recentlyDismissed()}
      onClose={dismiss}
      onInstall={() => {
        dismiss();
        void promptInstall();
      }}
    />
  );
}

export function InstallButton() {
  // El servidor renderiza null; el cliente decide tras hidratar.
  const mode = useSyncExternalStore(subscribe, getSnapshot, () => "none" as Mode);
  const [open, setOpen] = useState(false);
  const guide = mode === "none" ? null : getGuide();
  if (!guide) return null;

  return (
    <>
      <button type="button" onClick={() => (guide.native ? void promptInstall() : setOpen(true))} className="btn min-h-11 w-full">
        Instalar app / Añadir a pantalla de inicio
      </button>
      {!guide.native && <GuideDialog guide={guide} open={open} onClose={() => setOpen(false)} onInstall={() => {}} />}
    </>
  );
}
