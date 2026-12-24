"use client";

import { useState } from "react";
import { ActionForm, type ActionState } from "../../../ui";

type Saved = { rating: number; goals: number; assists: number; mvp: boolean | null } | null;

// Pronóstico (0111). Sin valor por defecto: hay que tocar la nota, los contadores y el MVP (o partir del pronóstico guardado).
// La validación real (kickoff, elegibilidad, rangos) es de la RPC.
export function HumometroForm({ action, saved }: { action: (s: ActionState, f: FormData) => Promise<ActionState>; saved: Saved }) {
  const [rating, setRating] = useState<number | null>(saved?.rating ?? null);
  const [goals, setGoals] = useState<number | null>(saved?.goals ?? null);
  const [assists, setAssists] = useState<number | null>(saved?.assists ?? null);
  const [mvp, setMvp] = useState<boolean | null>(saved?.mvp ?? null);
  const ready = rating != null && goals != null && assists != null && mvp != null;
  const step = (set: (n: number) => void, v: number | null, d: number) => set(Math.min(20, Math.max(0, (v ?? 0) + d)));
  const counter = (id: string, name: string, text: string, v: number | null, set: (n: number) => void) => (
    <div>
      <label htmlFor={id} className="label">{text}</label>
      <div className="flex items-center gap-2">
        <button type="button" className="btn btn-ghost min-h-11 min-w-11" aria-label={`Menos ${text.toLowerCase()}`} onClick={() => step(set, v, -1)}>−</button>
        <input id={id} name={name} type="number" inputMode="numeric" min={0} max={20} step={1} required value={v ?? ""} placeholder="—"
          onChange={(e) => set(Math.min(20, Math.max(0, Math.trunc(Number(e.target.value)))))} className="input min-h-11 text-center" />
        <button type="button" className="btn btn-ghost min-h-11 min-w-11" aria-label={`Más ${text.toLowerCase()}`} onClick={() => step(set, v, 1)}>+</button>
      </div>
    </div>
  );
  return (
    <ActionForm action={action} className="mt-3 space-y-3">
      <div>
        <label htmlFor="humo-rating" className="label">Nota esperada: <strong>{rating != null ? rating.toLocaleString("es-ES", { minimumFractionDigits: 1 }) : "sin elegir"}</strong></label>
        <input id="humo-rating" name="rating" type="range" min={-2} max={10} step={0.5} value={rating ?? 4} className="min-h-11 w-full"
          onChange={(e) => setRating(Number(e.target.value))} onPointerDown={() => rating == null && setRating(4)} />
      </div>
      <div className="grid grid-cols-2 gap-3">
        {counter("humo-goals", "goals", "Goles", goals, setGoals)}
        {counter("humo-assists", "assists", "Asistencias", assists, setAssists)}
      </div>
      <div role="group" aria-labelledby="humo-mvp">
        <p id="humo-mvp" className="label">¿Seré MVP?</p>
        <input type="hidden" name="mvp" value={mvp == null ? "" : mvp ? "si" : "no"} />
        <div className="flex gap-2">
          <button type="button" className="chip" aria-pressed={mvp === true} onClick={() => setMvp(true)}>Sí</button>
          <button type="button" className="chip" aria-pressed={mvp === false} onClick={() => setMvp(false)}>No</button>
        </div>
      </div>
      <button className="btn min-h-11 w-full" disabled={!ready}>{saved ? "Actualizar pronóstico" : "Confirmar mi pronóstico"}</button>
    </ActionForm>
  );
}
