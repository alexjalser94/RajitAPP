"use client";

import { useState } from "react";
import { ActionForm, type ActionState } from "../../../ui";
import { MODALITIES, STAKES, modalityLabel, type Modality } from "@/lib/challenges";
import { fmtEur } from "@/lib/market";

// Formulario de reto con vista previa. La validación real (valor suficiente, elegibilidad) es de la RPC.
export function RetoForm({ action, rivals }: { action: (s: ActionState, f: FormData) => Promise<ActionState>; rivals: { id: string; display_name: string }[] }) {
  const [modality, setModality] = useState<Modality>("paquetes");
  const [stake, setStake] = useState(1);
  return (
    <ActionForm action={action} className="mt-3 space-y-3">
      <div>
        <label htmlFor="reto-receiver" className="label">Rival</label>
        <select id="reto-receiver" name="receiver" required defaultValue="" className="input">
          <option value="" disabled>Elige rival…</option>
          {rivals.map((r) => <option key={r.id} value={r.id}>{r.display_name}</option>)}
        </select>
      </div>
      <div>
        <label htmlFor="reto-modality" className="label">Modalidad</label>
        <select id="reto-modality" name="modality" value={modality} onChange={(e) => setModality(e.target.value as Modality)} className="input">
          {(Object.keys(MODALITIES) as Modality[]).map((k) => <option key={k} value={k}>{modalityLabel(k)}</option>)}
        </select>
        <p className="mt-1 text-xs text-muted">{MODALITIES[modality].desc}</p>
      </div>
      <div>
        <label htmlFor="reto-stake" className="label">Importe</label>
        <select id="reto-stake" name="stake" value={stake} onChange={(e) => setStake(Number(e.target.value))} className="input">
          {STAKES.map(([v, n]) => <option key={v} value={v}>{fmtEur(v)} · {n}</option>)}
        </select>
      </div>
      <p className="rounded-[var(--me-radius-sm)] bg-raised p-3 text-sm" data-testid="reto-preview">
        Si ganas, +{fmtEur(stake)}; si pierdes, −{fmtEur(stake)}; si empatáis, nada. Valor de mercado ficticio.
      </p>
      <button className="btn min-h-11 w-full">Enviar reto</button>
    </ActionForm>
  );
}
