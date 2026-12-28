"use client";

import { useState, useTransition } from "react";
import { DIFFICULTY, FAMILY_V2, fmtReward, goalTarget, type GoalChoice } from "@/lib/goals";
import { signGoals } from "./actions";

const CONFIRM =
  "Firmar es irreversible y sustituye tus objetivos actuales, incluido el compromiso que hayas firmado. Tu compromiso público anterior dejará de verse en la ficha. ¿Firmar estos cinco?";

// Sin <form action>: React 19 resetea el formulario y se perdería la selección si la firma falla.
export function Builder({ options, planned, deadline }: { options: GoalChoice[]; planned: number; deadline: string }) {
  const [sel, setSel] = useState<Record<string, string>>({});
  const [error, setError] = useState<string>();
  const [pending, start] = useTransition();
  const chosen = options.filter((o) => sel[o.family] === o.option);
  const families = [...new Set(options.map((o) => o.family))];

  const sign = () => {
    if (!confirm(CONFIRM)) return;
    setError(undefined);
    start(async () => {
      const r = await signGoals(chosen.map((o) => o.option));
      setError(r?.error);
    });
  };

  return (
    <section className="card space-y-3" data-testid="objetivos-constructor">
      <h2 className="font-semibold">Renegocia tus objetivos</h2>
      <p className="text-sm text-muted">
        Elige cinco categorías distintas antes del {deadline}. Quedan unos {planned} partidos y solo cuenta lo que hagas desde la firma.
        Es voluntario: si no firmas, conservas tus objetivos actuales.
      </p>
      {families.length < 5 ? (
        <p className="text-sm">No quedan partidos suficientes para formar cinco categorías.</p>
      ) : (
        <>
          {families.map((f) => (
            <label key={f} className="block text-sm font-semibold">
              {FAMILY_V2[f] ?? f}
              <select
                className="input mt-1 min-h-11 w-full font-normal"
                value={sel[f] ?? ""}
                disabled={pending || (!sel[f] && chosen.length >= 5)}
                onChange={(e) => setSel({ ...sel, [f]: e.target.value })}
              >
                <option value="">No la elijo</option>
                {options.filter((o) => o.family === f).map((o) => (
                  <option key={o.option} value={o.option}>
                    {goalTarget(`v2_${f}`, o.t, o.x)} · {DIFFICULTY[o.difficulty]?.label} · {fmtReward(o.reward)}
                  </option>
                ))}
              </select>
            </label>
          ))}
          <p className="text-sm" role="status">
            {chosen.length} de 5 · Premio potencial: <strong>{fmtReward(chosen.reduce((a, o) => a + o.reward, 0))}</strong>
          </p>
          <p className="text-xs text-muted">
            Firmar no cambia tu valor de mercado. Los recuentos se cobran al cumplirlos; medias, asistencia y límites, al final de la temporada.
          </p>
          <button type="button" className="btn" disabled={pending || chosen.length !== 5} onClick={sign}>
            {pending ? "Firmando…" : "Confirmar mis cinco objetivos"}
          </button>
          {error && <p role="alert" className="text-sm font-semibold text-danger">{error}</p>}
        </>
      )}
    </section>
  );
}
