"use client";

import Link from "next/link";
import { rankByMote } from "@/lib/similarity";
import { ActionForm, Avatar } from "../../ui";
import { claimPending } from "./actions";

// "¿Eres alguno de estos?": perfiles creados desde la convocatoria, el más parecido a tu mote primero.
export function ClaimStep({ motes, pending }: { motes: string[]; pending: { id: string; display_name: string }[] }) {
  const { items, suggested } = rankByMote(motes, pending);
  const option = (p: { id: string; display_name: string }, hint?: string) => (
    <ActionForm key={p.id} action={claimPending}>
      <input type="hidden" name="pending" value={p.id} />
      <button className={`flex min-h-14 w-full items-center gap-3 rounded-xl border p-3 text-left ${hint ? "border-brand bg-raised" : "border-line bg-sunken"}`}>
        <Avatar name={p.display_name} size={40} />
        <span className="min-w-0 flex-1">
          {hint && <span className="block text-xs font-semibold text-accent">{hint}</span>}
          <span className="block break-words font-medium">{p.display_name}</span>
        </span>
      </button>
    </ActionForm>
  );
  return (
    <section className="flex flex-col gap-3">
      <h2 className="break-words">¿Eres alguno de estos?</h2>
      <p className="text-sm text-muted">Elige tu perfil de la convocatoria: te quedarás con sus partidos y su historial.</p>
      {suggested && option(suggested, "Creemos que eres este")}
      <div className="flex flex-col gap-2">{items.filter((p) => p.id !== suggested?.id).map((p) => option(p))}</div>
      <Link href="/perfil/completar?nuevo=1" className="btn-ghost flex min-h-11 w-full items-center justify-center text-center">No soy ninguno, crear perfil nuevo</Link>
    </section>
  );
}
