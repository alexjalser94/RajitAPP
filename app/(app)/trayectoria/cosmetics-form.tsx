"use client";

import { useState } from "react";
import { ActionForm } from "../../ui";
import type { XpProfile } from "../xp-bar";
import { XpCard } from "../xp-card";
import { saveCosmetics } from "./actions";

export type Cosmetic = { id: string; kind: "frame" | "background" | "title"; level: number; name: string; unlocked: boolean; selected: boolean };

// Desplegables con vista previa en vivo; nada se guarda hasta pulsar Guardar.
export function CosmeticsForm({ cos, kinds, x }: { cos: Cosmetic[]; kinds: Record<Cosmetic["kind"], string>; x: XpProfile | null }) {
  const [sel, setSel] = useState<Partial<Record<string, string>>>(() => Object.fromEntries(cos.filter((c) => c.selected).map((c) => [c.kind, c.id])));
  return (
    <ActionForm action={saveCosmetics} className="flex flex-col gap-2">
      {x && (
        <>
          <p className="text-sm text-muted">Vista previa</p>
          <XpCard x={x} frame={sel.frame || undefined} background={sel.background || undefined} title={cos.find((c) => c.id === sel.title)?.name} label="Vista previa" />
        </>
      )}
      {Object.entries(kinds).map(([k, label]) => (
        <label key={k} className="flex flex-col gap-1 text-sm">
          {label}
          <select name={k} className="input" value={sel[k] ?? ""} onChange={(e) => setSel({ ...sel, [k]: e.target.value })}>
            <option value="">Predeterminado</option>
            {cos.filter((c) => c.kind === k && c.unlocked).map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
          </select>
        </label>
      ))}
      <button className="btn-ghost">Guardar</button>
    </ActionForm>
  );
}
