"use client";

import { useRef } from "react";
import { useRouter } from "next/navigation";
import type { ActionState } from "../../../ui";
import { WhatsappImport } from "../../admin/partidos/[id]/whatsapp-import";

type Props = Omit<Parameters<typeof WhatsappImport>[0], "action"> & { action: (s: ActionState, f: FormData) => Promise<ActionState> };

// Solo admin: el importador de WhatsApp en un diálogo nativo (Esc y foco atrapado gratis), a pantalla completa en móvil.
export function WhatsappDialog({ action, ...rest }: Props) {
  const ref = useRef<HTMLDialogElement>(null);
  const router = useRouter();
  const run = async (s: ActionState, f: FormData) => {
    const r = await action(s, f);
    if (r?.ok) {
      ref.current?.close();
      router.refresh();
    }
    return r;
  };
  return (
    <>
      <button type="button" onClick={() => ref.current?.showModal()} aria-label="Importar convocatoria de WhatsApp" title="Importar convocatoria de WhatsApp"
        className="btn-ghost flex min-h-11 min-w-11 shrink-0 items-center justify-center gap-0.5 px-2 text-lg">
        <svg viewBox="0 0 24 24" width="22" height="22" fill="#25D366" aria-hidden="true">
          <path d="M12 2a10 10 0 0 0-8.6 15.1L2 22l5-1.3A10 10 0 1 0 12 2Zm5.2 14.1c-.2.6-1.3 1.2-1.8 1.2-.5.1-1 .2-3.3-.7-2.8-1.1-4.5-4-4.7-4.2-.1-.2-1.1-1.5-1.1-2.8s.7-2 1-2.3c.2-.3.5-.3.7-.3h.5c.2 0 .4 0 .6.5l.8 1.9c.1.2.1.4 0 .5l-.4.6c-.1.2-.3.3-.1.6.2.3.8 1.3 1.7 2.1 1.2 1 2.1 1.3 2.4 1.5.3.1.5.1.6-.1l.9-1.1c.2-.3.4-.2.6-.1l1.8.9c.3.1.5.2.5.3.1.2.1.8-.1 1.4Z" />
        </svg>
        <span aria-hidden="true" className="text-base font-bold">↑</span>
      </button>
      <dialog ref={ref} aria-labelledby="wa-title"
        className="m-0 h-[100dvh] max-h-[100dvh] w-full max-w-full overflow-y-auto bg-surface p-0 text-ink backdrop:bg-black/60 sm:m-auto sm:h-auto sm:max-w-lg sm:rounded-[var(--me-radius)]">
        <div className="flex flex-col gap-3 px-4 pt-[max(1rem,env(safe-area-inset-top))] pb-[max(1rem,env(safe-area-inset-bottom))]">
          <div className="flex items-center justify-between gap-2">
            <h2 id="wa-title" className="min-w-0 break-words font-semibold">Importar convocatoria de WhatsApp</h2>
            <button type="button" onClick={() => ref.current?.close()} aria-label="Cerrar" className="min-h-11 min-w-11 shrink-0 text-xl">✕</button>
          </div>
          <WhatsappImport action={run} {...rest} />
        </div>
      </dialog>
    </>
  );
}
