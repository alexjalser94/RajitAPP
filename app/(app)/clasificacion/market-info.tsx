"use client";

import { useEffect, useId, useRef, useState, type KeyboardEvent } from "react";
import { BANDS } from "@/lib/humometro";

// Criterios del valor de mercado. Refleja market_moves (0040 + 0051) y humo_delta (0123); si cambia el SQL, actualizar aquí.
// [icono, concepto, importe en €]; el signo del importe decide el color.
type Row = [string, string, string];

const TABS: { id: string; label: string; rows: Row[]; note?: string }[] = [
  {
    id: "nota",
    label: "Nota",
    note: "Media del partido. Sin nota visible cuenta 0 €.",
    rows: [
      ["📉", "Menos de 1", "−5"],
      ["📉", "1 a menos de 3", "−3"],
      ["📉", "3 a menos de 5", "−1"],
      ["😐", "5 a 6 (ambos incluidos)", "0"],
      ["📈", "Más de 6 y menos de 7", "+1"],
      ["📈", "7 a menos de 8", "+2"],
      ["📈", "8 a menos de 9", "+3"],
      ["🚀", "9 a menos de 10", "+5"],
      ["🏆", "10 exacto", "+10"],
    ],
  },
  {
    id: "premios",
    label: "Premios",
    rows: [
      ["🏅", "MVP", "+4"],
      ["🗑️", "ÑVP (Vaya día)", "−4"],
      ["🎩", "Dandy", "+2"],
      ["📅", "Jugador del Mes", "+5"],
      ["📅", "Paquete del Mes", "−5"],
    ],
    note: "Los premios del mes mueven el valor desde enero de 2027, al cerrar cada mes. La gala anual mueve entre 2 y 25 € por premio el valor final de la temporada premiada.",
  },
  {
    id: "goles",
    label: "Goles",
    rows: [
      ["⚽", "Gol (de penalti: 1)", "+1,50"],
      ["⚽⚽", "Doblete (total)", "+3,50"],
      ["🎩", "Hat-trick (total)", "+6"],
      ["➕", "Cada gol desde el cuarto", "+1,50"],
      ["🅰️", "Asistencia", "+0,20"],
      ["🚲", "Gol de chilena (aprobada)", "+15"],
      ["🧤", "Portero: cada gol", "+3"],
    ],
  },
  {
    id: "porteria",
    label: "Portería",
    rows: [
      ["🧤", "Portero con portería a cero", "+2"],
      ["🥅", "Más de 3 goles encajados: portero", "−2"],
      ["🥅", "Más de 3 goles encajados: resto", "−1"],
      ["🛑", "Penalti parado", "+5"],
    ],
  },
  {
    id: "tarjetas",
    label: "Tarjetas",
    note: "Solo cuenta la más grave.",
    rows: [
      ["🟨", "Amarilla por hablar", "−2"],
      ["🟨", "Amarilla por patada u otro motivo", "−1"],
      ["🟨🟨", "Doble amarilla (sin roja)", "−5"],
      ["🟥", "Roja por hablar", "−10"],
      ["🟥", "Roja por patada u otro motivo", "−7"],
    ],
  },
  {
    id: "humometro",
    label: "Humómetro",
    note: "Diferencia entre la nota que pronosticaste y la real. Sin pronóstico, 0 €.",
    rows: BANDS.map(([text, eur]) => [eur > 0 ? "🎯" : eur < 0 ? "💨" : "😐", text, `${eur > 0 ? "+" : eur < 0 ? "−" : ""}${Math.abs(eur).toLocaleString("es-ES")}`]),
  },
];

const tone = (v: string) => (v.startsWith("+") ? "text-emerald-600 dark:text-emerald-400" : v.startsWith("−") ? "text-red-600 dark:text-red-400" : "text-muted");

// Icono ⓘ con popover (hover en ratón, toque/foco en móvil). `label`: texto opcional a la izquierda.
export default function MarketInfo({ label }: { label?: string }) {
  const [open, setOpen] = useState(false);
  const [tab, setTab] = useState(0);
  const root = useRef<HTMLDivElement>(null);
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const id = useId();
  const tabRefs = useRef<(HTMLButtonElement | null)[]>([]);

  useEffect(() => {
    if (!open) return;
    const away = (e: PointerEvent) => {
      if (!root.current?.contains(e.target as Node)) setOpen(false);
    };
    const esc = (e: globalThis.KeyboardEvent) => e.key === "Escape" && setOpen(false);
    document.addEventListener("pointerdown", away);
    document.addEventListener("keydown", esc);
    return () => {
      document.removeEventListener("pointerdown", away);
      document.removeEventListener("keydown", esc);
    };
  }, [open]);

  useEffect(() => () => clearTimeout(timer.current), []);

  const enter = (e: React.PointerEvent) => {
    if (e.pointerType !== "mouse") return;
    clearTimeout(timer.current);
    setOpen(true);
  };
  const leave = (e: React.PointerEvent) => {
    if (e.pointerType !== "mouse") return;
    timer.current = setTimeout(() => setOpen(false), 150);
  };
  const arrows = (e: KeyboardEvent) => {
    const d = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
    if (!d) return;
    e.preventDefault();
    const n = (tab + d + TABS.length) % TABS.length;
    setTab(n);
    tabRefs.current[n]?.focus();
  };

  const cur = TABS[tab];
  return (
    <div className={label ? "flex items-center justify-between gap-2" : "contents"}>
      {label && <span className="text-sm text-muted">{label}</span>}
      <div ref={root} className="relative" onPointerEnter={enter} onPointerLeave={leave}>
        <button
          type="button"
          aria-label="Cómo se calcula el valor de mercado"
          aria-expanded={open}
          aria-controls={id}
          onClick={() => setOpen((o) => !o)}
          className="-m-3 flex size-11 items-center justify-center text-muted hover:text-accent"
        >
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden>
            <circle cx="12" cy="12" r="10" />
            <path d="M12 11v6" />
            <circle cx="12" cy="7.5" r="0.6" fill="currentColor" />
          </svg>
        </button>
        {open && (
          <div
            id={id}
            role="dialog"
            aria-modal="false"
            aria-label="Cómo se calcula el valor de mercado"
            className="card absolute right-0 top-full z-50 mt-2 flex max-h-[70dvh] w-[min(calc(100vw-2.5rem),22rem)] flex-col gap-2 overflow-y-auto text-sm shadow-lg"
          >
            <p className="text-xs text-muted">Empiezas en 100 € · nunca baja de 0 € · solo cambia a quien juega el partido.</p>
            <div role="tablist" aria-label="Criterios" className="flex gap-1 overflow-x-auto pb-1" onKeyDown={arrows}>
              {TABS.map((t, i) => (
                <button
                  key={t.id}
                  ref={(el) => {
                    tabRefs.current[i] = el;
                  }}
                  type="button"
                  role="tab"
                  id={`${id}-t-${t.id}`}
                  aria-selected={i === tab}
                  aria-controls={`${id}-p`}
                  tabIndex={i === tab ? 0 : -1}
                  onClick={() => setTab(i)}
                  className="chip min-h-10 shrink-0 flex-1 justify-center whitespace-nowrap px-2 text-xs"
                >
                  {t.label}
                </button>
              ))}
            </div>
            <div role="tabpanel" id={`${id}-p`} aria-labelledby={`${id}-t-${cur.id}`} className="flex flex-col">
              <ul className="flex flex-col">
                {cur.rows.map(([ico, k, v]) => (
                  <li key={k} className="flex items-center gap-2 border-b border-line py-1 last:border-0">
                    <span aria-hidden className="w-7 shrink-0 text-center text-xs">{ico}</span>
                    <span className="min-w-0 flex-1 break-words">{k}</span>
                    <span className={`shrink-0 font-mono font-semibold ${tone(v)}`}>{v} €</span>
                  </li>
                ))}
              </ul>
              {cur.note && <p className="pt-1 text-xs text-muted">{cur.note}</p>}
            </div>
            <p className="text-xs text-muted">Solo cuentan partidos terminados y votaciones cerradas.</p>
          </div>
        )}
      </div>
    </div>
  );
}
