"use client";

import { useState } from "react";
import { BANDS, CATS, POS_LABEL, catLabel, catsFor, clash, fmt2, type MyExpectation, type Pos } from "@/lib/humometro";
import { ActionForm, type ActionState } from "../../../ui";

type Pick = { key: string; val: number | boolean | null };
const EMPTY: Pick = { key: "", val: null };

// Pronóstico (0111, v2 en 0123): nota + dos categorías según la posición. Sin valores por defecto: hay que tocar la nota y
// los dos valores (o partir de un pronóstico v2 guardado). La validación real (kickoff, elegibilidad, catálogo) es de la RPC.
export function HumometroForm({ action, saved, positions }: { action: (s: ActionState, f: FormData) => Promise<ActionState>; saved: MyExpectation["mine"]; positions: Pos[] }) {
  const [rating, setRating] = useState<number | null>(saved?.rating ?? null);
  // La guardada puede no estar ya en la ficha: entonces se parte de la favorita y sin categorías.
  const keep = saved?.position != null && positions.includes(saved.position);
  const [pos, setPos] = useState<Pos | null>(keep ? saved!.position : positions[0] ?? null);
  const [picks, setPicks] = useState<Pick[]>(() => {
    const s = keep ? Object.entries(saved!.extras ?? {}).map(([key, val]) => ({ key, val })) : [];
    return [s[0] ?? EMPTY, s[1] ?? EMPTY];
  });
  const set = (i: number, p: Pick) => setPicks((ps) => ps.map((x, j) => (j === i ? p : x)));
  const changePos = (p: Pos) => {
    setPos(p);
    setPicks((ps) => ps.map((x) => (catsFor(p).includes(x.key) ? x : EMPTY)));
  };
  const bad = clash(Object.fromEntries(picks.filter((p) => p.val != null).map((p) => [p.key, p.val!])));
  const ready = rating != null && pos != null && picks.every((p) => p.key && p.val != null) && !bad;

  const value = (p: Pick, i: number) => {
    const text = catLabel(p.key), max = CATS[p.key].max;
    if (max == null) return (
      <div role="group" aria-label={text} className="flex gap-2">
        <input type="hidden" name={`val${i + 1}`} value={p.val == null ? "" : p.val ? "si" : "no"} />
        <button type="button" className="chip" aria-pressed={p.val === true} onClick={() => set(i, { ...p, val: true })}>Sí</button>
        <button type="button" className="chip" aria-pressed={p.val === false} onClick={() => set(i, { ...p, val: false })}>No</button>
      </div>
    );
    const put = (n: number) => set(i, { ...p, val: Math.min(max, Math.max(0, Math.trunc(n))) });
    const v = typeof p.val === "number" ? p.val : null;
    return (
      <div className="flex items-center gap-2">
        <button type="button" className="btn btn-ghost min-h-11 min-w-11" aria-label={`Menos ${text.toLowerCase()}`} onClick={() => put((v ?? 0) - 1)}>−</button>
        <input name={`val${i + 1}`} aria-label={text} type="number" inputMode="numeric" min={0} max={max} step={1} required value={v ?? ""} placeholder="—"
          onChange={(e) => (e.target.value === "" ? set(i, { ...p, val: null }) : put(Number(e.target.value)))} className="input min-h-11 text-center" />
        <button type="button" className="btn btn-ghost min-h-11 min-w-11" aria-label={`Más ${text.toLowerCase()}`} onClick={() => put((v ?? 0) + 1)}>+</button>
      </div>
    );
  };

  return (
    <ActionForm action={action} className="mt-3 space-y-3">
      <div>
        <label htmlFor="humo-rating" className="label">Nota esperada: <strong>{rating != null ? rating.toLocaleString("es-ES", { minimumFractionDigits: 1 }) : "sin elegir"}</strong></label>
        <input id="humo-rating" name="rating" type="range" min={-2} max={10} step={0.5} value={rating ?? 4} className="min-h-11 w-full"
          onChange={(e) => setRating(Number(e.target.value))} onPointerDown={() => rating == null && setRating(4)} />
      </div>
      <input type="hidden" name="position" value={pos ?? ""} />
      {positions.length > 1 && (
        <div role="group" aria-labelledby="humo-pos">
          <p id="humo-pos" className="label">Posición</p>
          <div className="flex flex-wrap gap-2">
            {positions.map((p) => <button key={p} type="button" className="chip" aria-pressed={pos === p} onClick={() => changePos(p)}>{POS_LABEL[p]}</button>)}
          </div>
        </div>
      )}
      <div className="grid gap-3 sm:grid-cols-2">
        {picks.map((p, i) => (
          <div key={i} className="space-y-2">
            <label htmlFor={`humo-cat${i + 1}`} className="label">Categoría {i + 1}</label>
            <select id={`humo-cat${i + 1}`} name={`cat${i + 1}`} required value={p.key} className="input min-h-11"
              onChange={(e) => set(i, { key: e.target.value, val: null })}>
              <option value="" disabled>Elige una</option>
              {pos && catsFor(pos).filter((k) => k !== picks[1 - i].key).map((k) => <option key={k} value={k}>{catLabel(k)}</option>)}
            </select>
            {p.key && value(p, i)}
          </div>
        ))}
      </div>
      {bad && <p role="alert" className="text-sm">Esas dos categorías no se pueden combinar.</p>}
      <details className="text-sm">
        <summary className="min-h-11 cursor-pointer py-2">Cuánto se gana o se pierde</summary>
        <table className="w-full">
          <caption className="pb-1 text-left text-xs text-muted">Diferencia entre tu nota esperada y la real, por arriba o por abajo. Las categorías no cambian el importe.</caption>
          <tbody>
            {BANDS.map(([text, eur]) => <tr key={text}><th scope="row" className="text-left font-normal">{text}</th><td className="text-right">{fmt2(eur, true)} €</td></tr>)}
          </tbody>
        </table>
      </details>
      <button className="btn min-h-11 w-full" disabled={!ready}>{saved ? "Actualizar pronóstico" : "Confirmar mi pronóstico"}</button>
    </ActionForm>
  );
}
