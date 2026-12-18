"use client";

import { useState } from "react";
import type { MatchReport } from "@/lib/matches";

// Campos extra del informe: [columna, etiqueta corta].
const EXTRA_FIELDS = [
  ["pen_missed", "Pen. fallado"],
  ["pen_won", "Pen. provocado"],
  ["pen_committed", "Pen. cometido"],
] as const;

const REPORT_NUMBER_CLASS =
  "input w-16 [appearance:textfield] px-2 text-center tabular-nums [&::-webkit-inner-spin-button]:appearance-none [&::-webkit-outer-spin-button]:appearance-none";

const GOAL_FIELDS = [
  ["normal_goals", "Gol normal", 30],
  ["pen_scored", "Gol de penalti", 10],
  ["fk_goals", "Gol de falta", 10],
  ["bicycle_goals", "Gol de chilena", 10],
] as const;

function GoalFields({ r, idPrefix }: { r?: MatchReport; idPrefix: string }) {
  const [values, setValues] = useState({
    normal_goals: String(r?.normal_goals ?? 0),
    pen_scored: String(r?.pen_scored ?? 0),
    fk_goals: String(r?.fk_goals ?? 0),
    bicycle_goals: String((r?.bicycle_goals ?? 0) + (r?.bicycle_pending ?? 0)),
  });
  const total = Object.values(values).reduce((sum, value) => sum + (Number(value) || 0), 0);
  const approved = Math.min(r?.bicycle_goals ?? 0, Number(values.bicycle_goals) || 0);
  const pending = (Number(values.bicycle_goals) || 0) - approved;

  return (
    <div className="flex w-full flex-col gap-3">
      <div className="flex items-center gap-2">
        <label htmlFor={`${idPrefix}-goals`} className="text-sm font-semibold">⚽ Goles</label>
        <input id={`${idPrefix}-goals`} type="number" value={total} readOnly aria-readonly="true" className={REPORT_NUMBER_CLASS} />
      </div>
      <div className="flex flex-wrap gap-3">
        {GOAL_FIELDS.map(([key, label, max]) => (
          <label key={key} htmlFor={`${idPrefix}-${key}`} className="flex flex-col items-start gap-1 text-xs">
            {label}
            <input id={`${idPrefix}-${key}`} name={key} type="number" inputMode="numeric" min={0} max={max}
              value={values[key]} onChange={(event) => {
                const value = event.currentTarget.value;
                setValues((current) => ({ ...current, [key]: value }));
              }} className={REPORT_NUMBER_CLASS} />
          </label>
        ))}
      </div>
      {pending > 0 && <p className="text-xs text-muted">Las chilenas pendientes suman al total. El admin debe confirmar su tipo.</p>}
      {approved > 0 && <p className="text-xs text-success">Chilenas aprobadas: {approved}</p>}
    </div>
  );
}

// 2ª amarilla implica la 1ª: marcarla marca la 1ª (bloqueada); desmarcar la 1ª desmarca la 2ª.
// Motivo por amarilla: conmutador Hablar / Patada u otro (talk1, talk2 → yellow_talk al guardar).
function YellowCards({ initial, talk }: { initial: number; talk: number }) {
  const [n, setN] = useState(Math.min(initial, 2));
  const [t, setT] = useState([talk >= 1, talk >= 2]);
  return (
    <>
      <label className="chip min-h-11 min-w-11 justify-center" aria-label="Primera tarjeta amarilla">
        <input name="yellow1" type="checkbox" className="sr-only" checked={n >= 1} onChange={() => n < 2 && setN(n ? 0 : 1)} />🟨
      </label>
      <label className="chip min-h-11 min-w-11 justify-center" aria-label="Segunda tarjeta amarilla (incluye la primera)">
        <input name="yellow2" type="checkbox" className="sr-only" checked={n >= 2} onChange={() => setN(n >= 2 ? 1 : 2)} />🟨🟨
      </label>
      {t.slice(0, n).map((on, i) => (
        <label key={i} className="chip min-h-11 justify-center" aria-label={`Motivo de la amarilla ${i + 1}`}>
          <input name={`talk${i + 1}`} type="checkbox" className="sr-only" checked={on}
            onChange={() => setT(t.map((v, j) => (j === i ? !v : v)))} />
          🟨{i + 1}: {on ? "🗣️ Hablar" : "🦵 Patada u otro"}
        </label>
      ))}
    </>
  );
}

// Campos del informe (goles, en propia, tarjetas como casillas). La 2ª amarilla implica la 1ª (se resuelve al guardar).
// goalkeeper: muestra "Encajados"; concededDefault: propuesta (goles en contra) si es el único portero.
// mates: compañeros que jugaron (sin el del informe); given: asistencias ya guardadas por goleador.
export function ReportFields({ r, played, idPrefix, goalkeeper = false, concededDefault = 0, mates = [], given = {} }: {
  r?: MatchReport; played: boolean; idPrefix: string; goalkeeper?: boolean; concededDefault?: number;
  mates?: { id: string; name: string; noReport?: boolean }[]; given?: Record<string, number>;
}) {
  const y = r?.yellow_cards ?? 0;
  // Informes antiguos (0022) con asistencias sin destinatario.
  const pending = (r?.assists ?? 0) - Object.values(given).reduce((a, n) => a + n, 0);
  return (
    <div className="flex flex-wrap items-center gap-3">
      <input type="hidden" name="bicycle_revision" value={r?.bicycle_revision ?? 0} />
      {played && (
        <>
          <GoalFields
            key={`${r?.bicycle_revision ?? 0}:${r?.normal_goals ?? 0}:${r?.pen_scored ?? 0}:${r?.fk_goals ?? 0}`}
            r={r}
            idPrefix={idPrefix}
          />
          <div className="flex items-center gap-2">
            <label htmlFor={`${idPrefix}-own`} className="text-sm">🥅 En propia</label>
            <input id={`${idPrefix}-own`} name="own_goals" type="number" inputMode="numeric" min={0} max={10} defaultValue={r?.own_goals ?? 0} className={REPORT_NUMBER_CLASS} />
          </div>
          {goalkeeper && (
            <div className="flex items-center gap-2">
              <label htmlFor={`${idPrefix}-conceded`} className="text-sm">🧤 Encajados</label>
              <input id={`${idPrefix}-conceded`} name="conceded" type="number" inputMode="numeric" min={0} max={30} defaultValue={r?.goals_conceded ?? concededDefault} className={REPORT_NUMBER_CLASS} />
            </div>
          )}
          {goalkeeper && (
            <div className="flex items-center gap-2">
              <label htmlFor={`${idPrefix}-pen-saved`} className="text-sm">🧤 Penaltis parados</label>
              <input id={`${idPrefix}-pen-saved`} name="pen_saved" type="number" inputMode="numeric" min={0} max={10} defaultValue={r?.pen_saved ?? 0} className={REPORT_NUMBER_CLASS} />
            </div>
          )}
          <details className="w-full">
            <summary className="cursor-pointer text-sm text-muted">Otros penaltis</summary>
            <div className="mt-2 flex flex-wrap gap-2">
              {EXTRA_FIELDS.map(([k, label]) => (
                <label key={k} htmlFor={`${idPrefix}-${k}`} className="flex flex-col text-xs">
                  {label}
                  <input id={`${idPrefix}-${k}`} name={k} type="number" inputMode="numeric" min={0} max={10} defaultValue={r?.[k] ?? 0} className={REPORT_NUMBER_CLASS} />
                </label>
              ))}
            </div>
          </details>
          <details className="w-full" open={pending > 0}>
            <summary className="cursor-pointer text-sm text-muted">👟 Asistencias: ¿a quién?</summary>
            {pending > 0 && <p className="mt-1 text-xs text-danger">Indica a quién diste tus {r?.assists} asistencias.</p>}
            <div className="mt-2 flex flex-wrap gap-2">
              {mates.map((p) => (
                <label key={p.id} htmlFor={`${idPrefix}-as-${p.id}`} className="flex flex-col text-xs">
                  {p.name}
                  <input id={`${idPrefix}-as-${p.id}`} name={`assist:${p.id}`} type="number" inputMode="numeric" min={0} max={30} defaultValue={given[p.id] ?? 0} disabled={p.noReport && !given[p.id]} className={REPORT_NUMBER_CLASS} />
                  {p.noReport && !given[p.id] && <span className="text-muted">Aún no ha declarado goles</span>}
                </label>
              ))}
              {!mates.length && <p className="text-xs text-muted">No hay compañeros que jugaran.</p>}
            </div>
          </details>
        </>
      )}
      <div className="flex flex-wrap gap-2">
        <YellowCards initial={y} talk={r?.yellow_talk ?? 0} />
        <label className="chip min-h-11 min-w-11 justify-center" aria-label="Tarjeta roja">
          <input name="red" type="checkbox" className="sr-only" defaultChecked={r?.red_card ?? false} />🟥
        </label>
        {/* Solo cuenta con la roja marcada: sin roja el servidor guarda null. */}
        <select name="red_reason" aria-label="Motivo de la roja" defaultValue={r?.red_reason ?? ""} className="input w-auto">
          <option value="">Motivo</option>
          <option value="hablar">Hablar</option>
          <option value="patada">Patada</option>
          <option value="otra">Otra</option>
        </select>
      </div>
    </div>
  );
}

