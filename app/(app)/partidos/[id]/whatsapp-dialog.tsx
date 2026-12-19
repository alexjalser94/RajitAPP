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
      <button type="button" onClick={() => ref.current?.showModal()} className="btn-ghost mb-3 min-h-11 w-full">
        📋 Importar convocatoria de WhatsApp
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
