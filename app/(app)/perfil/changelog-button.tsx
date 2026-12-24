"use client";

import { useEffect, useRef, useState, useSyncExternalStore } from "react";
import { APP_VERSION, CHANGELOG, type ChangelogEntry } from "@/lib/changelog";

function Entry({ e }: { e: ChangelogEntry }) {
  return (
    <>
      <p className="text-xs text-muted">{e.date}</p>
      <p className="font-semibold break-words">{e.title}</p>
      <p className="mt-1 text-sm text-muted">{e.summary}</p>
      <ul className="mt-2 space-y-2 text-sm">
        {e.items.map((it, i) => (
          <li key={i}>
            {it.heading && <p className="mt-2 font-semibold">{it.heading}</p>}
            <p className="break-words">{it.text}</p>
            {it.migrations && it.migrations.length > 0 && (
              <p className="text-xs text-muted">Base de datos: {it.migrations.join(", ")}</p>
            )}
          </li>
        ))}
      </ul>
    </>
  );
}

/** Botón «i» con el historial de versiones; <dialog> modal (Escape cierra) y panel fijo si el navegador no lo soporta. */
export function ChangelogButton() {
  const ref = useRef<HTMLDialogElement>(null);
  const [open, setOpen] = useState(false);
  // Servidor y primera hidratación = false (sin desajuste); luego el cliente lee la capacidad real del navegador.
  const supported = useSyncExternalStore(
    () => () => {},
    () => typeof HTMLDialogElement !== "undefined" && typeof HTMLDialogElement.prototype.showModal === "function",
    () => false,
  );

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    if (!open && d.open) d.close();
  }, [open]);

  useEffect(() => {
    if (supported || !open) return;
    const onKey = (ev: KeyboardEvent) => ev.key === "Escape" && setOpen(false);
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [supported, open]);

  const [current, ...older] = CHANGELOG;
  const content = (
    <>
      <p className="text-lg font-semibold">Novedades · v{APP_VERSION}</p>
      <div className="mt-3"><Entry e={current} /></div>
      {older.map((e) => (
        <details key={e.version} className="mt-3 border-t border-line pt-2">
          <summary className="cursor-pointer font-semibold">Versión {e.version}</summary>
          <div className="mt-2"><Entry e={e} /></div>
        </details>
      ))}
      <button type="button" onClick={() => setOpen(false)} className="btn-ghost mt-4 min-h-11 w-full">Cerrar</button>
    </>
  );

  return (
    <>
      <button
        type="button"
        onClick={() => setOpen(true)}
        aria-label="Novedades de la versión"
        className="inline-flex size-6 items-center justify-center rounded-full border border-line text-xs font-bold text-muted focus-visible:outline-2"
      >
        i
      </button>
      {supported ? (
        <dialog
          ref={ref}
          onClose={() => setOpen(false)}
          onClick={(ev) => ev.target === ev.currentTarget && setOpen(false)}
          className="card m-auto max-h-[calc(100dvh-2rem)] w-[min(92vw,26rem)] overflow-y-auto break-words text-ink backdrop:bg-black/60"
        >
          {content}
        </dialog>
      ) : (
        open && (
          <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4" onClick={() => setOpen(false)}>
            <div role="dialog" aria-modal="true" onClick={(ev) => ev.stopPropagation()} className="card max-h-[calc(100dvh-2rem)] w-[min(92vw,26rem)] overflow-y-auto break-words text-ink">
              {content}
            </div>
          </div>
        )
      )}
    </>
  );
}
