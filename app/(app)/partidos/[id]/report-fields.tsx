"use client";

import { useState } from "react";
import type { MatchReport } from "@/lib/matches";

// Campos extra del informe: [columna, etiqueta corta].
const EXTRA_FIELDS = [
  ["pen_missed", "Penalti fallado"],
  ["pen_won", "Penalti provocado"],
  ["pen_committed", "Penalti cometido"],
] as const;

const BTN = "btn-ghost flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border border-line text-lg leading-none font-semibold disabled:opacity-40";

// Contador táctil [−] valor [+]. El <input name> real (sr-only) lleva el valor al FormData.
// Controlado si recibe value/onChange; si no, guarda su propio estado.
function Stepper({ id, name, label, min = 0, max, value, onChange, defaultValue = 0, disabled = false, big = false }: {
  id: string; name?: string; label: string; min?: number; max: number; value?: string;
  onChange?: (v: string) => void; defaultValue?: number; disabled?: boolean; big?: boolean;
}) {
  const [own, setOwn] = useState(String(defaultValue));
  const cur = value ?? own;
  const n = Math.min(max, Math.max(min, Number(cur) || 0));
  const set = (v: number) => { const s = String(Math.min(max, Math.max(min, v))); setOwn(s); onChange?.(s); };
  return (
    <div className="flex shrink-0 items-center gap-0.5" role="group" aria-label={label}>
      <button type="button" className={BTN} disabled={disabled || n <= min} aria-label={`Disminuir ${label.toLowerCase()}`} onClick={() => set(n - 1)}>−</button>
      <input id={id} name={name} type="number" inputMode="numeric" min={min} max={max} value={cur} disabled={disabled}
        onChange={(e) => { setOwn(e.currentTarget.value); onChange?.(e.currentTarget.value); }}
        className="sr-only" tabIndex={-1} aria-hidden />
      <span aria-live="polite" className={`min-w-8 text-center font-semibold tabular-nums ${big ? "text-xl" : "text-base"}`}>{n}</span>
      <button type="button" className={BTN} disabled={disabled || n >= max} aria-label={`Aumentar ${label.toLowerCase()}`} onClick={() => set(n + 1)}>+</button>
    </div>
  );
}

function Section({ icon, title, hint, children }: { icon: string; title: string; hint?: string; children: React.ReactNode }) {
  return (
    <section className="flex w-full flex-col gap-1.5 border-t border-line pt-2 first:border-t-0 first:pt-0">
      <h3 className="text-xs font-semibold uppercase tracking-wide text-muted"><span aria-hidden>{icon}</span> {title}</h3>
      {hint && <p className="text-xs text-muted">{hint}</p>}
      {children}
    </section>
  );
}

function Row({ id, label, children }: { id: string; label: string; children: React.ReactNode }) {
  return (
    <div className="flex items-center justify-between gap-2">
      <label htmlFor={id} className="min-w-0 flex-1 break-words text-sm leading-tight">{label}</label>
      {children}
    </div>
  );
}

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
  const sum = (v: typeof values) => Object.values(v).reduce((a, value) => a + (Number(value) || 0), 0);
  const total = sum(values);
  const approved = Math.min(r?.bicycle_goals ?? 0, Number(values.bicycle_goals) || 0);
  const pending = (Number(values.bicycle_goals) || 0) - approved;

  return (
    <div className="flex w-full flex-col gap-1.5">
      <div className="flex flex-col gap-1">
        {GOAL_FIELDS.map(([key, label, max]) => (
          <div key={key} className="flex items-center justify-between gap-2">
            <label htmlFor={`${idPrefix}-${key}`} className="min-w-0 flex-1 break-words text-sm leading-tight">{label.replace("Gol de ", "").replace("Gol ", "")}</label>
            <Stepper id={`${idPrefix}-${key}`} name={key} label={label} max={max} value={values[key]}
              onChange={(v) => { const next = { ...values, [key]: v }; setValues(next); }} />
          </div>
        ))}
      </div>
      <p className="text-xs text-muted">Total de goles: <output id={`${idPrefix}-goals`} className="font-bold tabular-nums text-ink">{total}</output></p>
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
      <label className="chip min-h-9 min-w-9 justify-center" aria-label="Primera tarjeta amarilla">
        <input name="yellow1" type="checkbox" className="sr-only" checked={n >= 1} onChange={() => n < 2 && setN(n ? 0 : 1)} />🟨
      </label>
      <label className="chip min-h-9 min-w-9 justify-center" aria-label="Segunda tarjeta amarilla (incluye la primera)">
        <input name="yellow2" type="checkbox" className="sr-only" checked={n >= 2} onChange={() => setN(n >= 2 ? 1 : 2)} />🟨🟨
      </label>
      {t.slice(0, n).map((on, i) => (
        <div key={i} className="w-full">
          {/* El select es visual; el checkbox oculto lleva talkN al FormData. */}
          <input name={`talk${i + 1}`} type="checkbox" className="sr-only" tabIndex={-1} aria-hidden checked={on} readOnly />
          <select aria-label={n === 1 ? "Motivo de la amarilla" : `Motivo de la ${i + 1}ª amarilla`} value={on ? "hablar" : "otro"}
            onChange={(e) => setT(t.map((v, j) => (j === i ? e.currentTarget.value === "hablar" : v)))} className="input min-h-11 w-full max-w-full">
            <option value="hablar">{n === 1 ? "Motivo de la amarilla: " : `Motivo de la ${i + 1}ª amarilla: `}🗣️ Hablar</option>
            <option value="otro">{n === 1 ? "Motivo de la amarilla: " : `Motivo de la ${i + 1}ª amarilla: `}🦵 Patada u otro</option>
          </select>
        </div>
      ))}
    </>
  );
}

// Campos del informe (goles, en propia, tarjetas como casillas). La 2ª amarilla implica la 1ª (se resuelve al guardar).
// goalkeeper: muestra "Encajados"; concededDefault: propuesta (goles en contra) si es el único portero.
// mates: compañeros que jugaron (sin el del informe); given: asistencias ya guardadas por goleador.
// max de cada compañero: goles normales suyos (sin penalti/falta/chilena) menos asistencias ya recibidas de otros.
export function ReportFields({ r, played, idPrefix, goalkeeper = false, concededDefault = 0, mates = [], given = {}, counted = {} }: {
  r?: MatchReport; played: boolean; idPrefix: string; goalkeeper?: boolean; concededDefault?: number;
  mates?: { id: string; name: string; free: number | null }[]; given?: Record<string, number>; counted?: Record<string, number>;
}) {
  const y = r?.yellow_cards ?? 0;
  // Informes antiguos (0022) con asistencias sin destinatario.
  const pending = (r?.assists ?? 0) - Object.values(counted).reduce((a, n) => a + n, 0);
  // Asistencias en edición por compañero (para el aviso "pendiente").
  const [as, setAs] = useState<Record<string, string>>({});
  // Datos ya guardados: el desplegable arranca abierto.
  const hasGiven = Object.values(given).some((n) => n > 0) || pending > 0;
  const saved = EXTRA_FIELDS.some(([k]) => (r?.[k] ?? 0) > 0) || hasGiven;
  return (
    <div className="flex flex-col gap-2">
      <input type="hidden" name="bicycle_revision" value={r?.bicycle_revision ?? 0} />
      {played && (
        <>
          <Section icon="⚽" title="Goles">
            <GoalFields
              key={`${r?.bicycle_revision ?? 0}:${r?.normal_goals ?? 0}:${r?.pen_scored ?? 0}:${r?.fk_goals ?? 0}`}
              r={r}
              idPrefix={idPrefix}
            />
            <Row id={`${idPrefix}-own`} label="🥅 En propia">
              <Stepper id={`${idPrefix}-own`} name="own_goals" label="Goles en propia" max={10} defaultValue={r?.own_goals ?? 0} />
            </Row>
          </Section>
          {goalkeeper && (
            <Section icon="🧤" title="Portería">
              <Row id={`${idPrefix}-conceded`} label="Encajados">
                <Stepper id={`${idPrefix}-conceded`} name="conceded" label="Goles encajados" max={30} defaultValue={r?.goals_conceded ?? concededDefault} />
              </Row>
              <Row id={`${idPrefix}-pen-saved`} label="Penaltis parados">
                <Stepper id={`${idPrefix}-pen-saved`} name="pen_saved" label="Penaltis parados" max={10} defaultValue={r?.pen_saved ?? 0} />
              </Row>
            </Section>
          )}
          <div>
            <details open={saved || undefined} className="group rounded-lg border border-line">
              <summary className="flex min-h-10 cursor-pointer list-none items-center justify-between gap-2 px-3 text-sm font-semibold">
                <span className="min-w-0 break-words"><span aria-hidden>🎯</span> Penaltis y asistencias</span>
                <span aria-hidden className="transition-transform group-open:rotate-180">⌄</span>
              </summary>
              <div className="flex flex-col gap-2 px-3 pb-2">
          <Section icon="🎯" title="Penaltis">
            {EXTRA_FIELDS.map(([k, label]) => (
              <Row key={k} id={`${idPrefix}-${k}`} label={label}>
                <Stepper id={`${idPrefix}-${k}`} name={k} label={label} max={10} defaultValue={r?.[k] ?? 0} />
              </Row>
            ))}
          </Section>
          <Section icon="👟" title="Asistencias: ¿a quién?" hint="Puedes asignar asistencias aunque aún no hayan declarado sus goles: solo cuentan cuando los declaren.">
            {pending > 0 && <p className="text-xs text-danger">Indica a quién diste tus {r?.assists} asistencias.</p>}
            {mates.map((p) => {
              const cur = Number(as[p.id] ?? given[p.id] ?? 0) || 0;
              // Lo guardado manda (counted del servidor); si se edita, estimación con los goles libres.
              const done = cur === (given[p.id] ?? 0) ? (counted[p.id] ?? 0) : Math.min(cur, Math.max(p.free ?? 0, 0));
              return (
                <div key={p.id}>
                  <Row id={`${idPrefix}-as-${p.id}`} label={p.name}>
                    <Stepper id={`${idPrefix}-as-${p.id}`} name={`assist:${p.id}`} label={`Asistencias a ${p.name}`} max={30}
                      value={String(cur)} onChange={(v) => setAs({ ...as, [p.id]: v })} />
                  </Row>
                  {done < cur && <span className="text-xs text-muted">{done === 0 ? "pendiente: solo cuenta cuando declare goles" : `pendiente: solo cuentan ${done}`}</span>}
                </div>
              );
            })}
            {!mates.length && <p className="text-xs text-muted">No hay compañeros que jugaran.</p>}
          </Section>
              </div>
            </details>
          </div>
        </>
      )}
      <Section icon="🟨" title="Tarjetas">
        <div className="flex flex-wrap items-center gap-2">
          <YellowCards initial={y} talk={r?.yellow_talk ?? 0} />
          <label className="chip min-h-9 min-w-9 justify-center" aria-label="Tarjeta roja">
            <input name="red" type="checkbox" className="sr-only" defaultChecked={r?.red_card ?? false} />🟥
          </label>
          {/* Solo cuenta con la roja marcada: sin roja el servidor guarda null. */}
          <select name="red_reason" aria-label="Motivo de la roja" defaultValue={r?.red_reason ?? ""} className="input min-h-9 w-auto max-w-full">
            <option value="">Motivo de la roja</option>
            <option value="hablar">Hablar</option>
            <option value="patada">Patada</option>
            <option value="otra">Otra</option>
          </select>
        </div>
      </Section>
    </div>
  );
}
