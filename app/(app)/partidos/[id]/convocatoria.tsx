"use client";

import Link from "next/link";
import { useSyncExternalStore, type ReactNode } from "react";
import { assignLineup, type Slot } from "@/lib/lineup";
import { Avatar } from "../../../ui";

export type ConvRow = {
  id: string;
  name: string;
  avatar?: string;
  played: boolean;
  coach: boolean;
  starter: boolean;
  goalkeeper: boolean;
  positions: string[];
  tag: string; // emojis/texto de informe ya compuesto en servidor
  right: string; // etiqueta de la derecha en modo lista
  goals: number;
  assists: number;
};
export type ConvApplicant = { id: string; name: string; avatar?: string; role: string; status: string };

type View = "list" | "field";
const KEY = "rajit-lineup-view";
const EVT = "rajit-lineup-view";

function read(): View {
  try {
    return localStorage.getItem(KEY) === "field" ? "field" : "list";
  } catch {
    return "list";
  }
}
function subscribe(cb: () => void) {
  window.addEventListener(EVT, cb);
  window.addEventListener("storage", cb);
  return () => {
    window.removeEventListener(EVT, cb);
    window.removeEventListener("storage", cb);
  };
}

// Coordenadas (% del campo) de cada puesto.
const POS: Record<Slot, [number, number]> = {
  gk: [50, 88],
  defL: [27, 68],
  defR: [73, 68],
  midL: [16, 44],
  midC: [50, 48],
  midR: [84, 44],
  fwd: [50, 18],
};

function Pitch() {
  return (
    <svg viewBox="0 0 300 400" className="absolute inset-0 size-full" aria-hidden="true">
      {[0, 1, 2, 3, 4, 5, 6, 7].map((i) => <rect key={i} x="0" y={i * 50} width="300" height="50" fill={i % 2 ? "#2f8f4e" : "#37a05a"} />)}
      <g fill="none" stroke="#fff" strokeOpacity=".85" strokeWidth="2">
        <rect x="10" y="10" width="280" height="380" />
        <path d="M10 200H290" />
        <circle cx="150" cy="200" r="32" />
        <rect x="75" y="10" width="150" height="62" />
        <rect x="75" y="328" width="150" height="62" />
        <rect x="115" y="10" width="70" height="26" />
        <rect x="115" y="364" width="70" height="26" />
      </g>
    </svg>
  );
}

const ROW = "flex min-h-11 items-center gap-3 rounded-[var(--me-radius-sm)] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand";
function Chevron() {
  return <span aria-hidden className="shrink-0 text-muted">›</span>;
}

function Spot({ r, slot }: { r: ConvRow | null; slot: Slot }) {
  const [x, y] = POS[slot];
  const style = { left: `${x}%`, top: `${y}%` };
  const base = "absolute flex w-[68px] -translate-x-1/2 -translate-y-1/2 flex-col items-center";
  if (!r) return <span className={base} style={style} aria-hidden><span className="size-11 rounded-full border-2 border-dashed border-white/70" /></span>;
  return (
    <Link href={`/jugadores/${r.id}`} className={base} style={style} aria-label={r.name}>
      <span className="relative rounded-full border-2 border-white shadow">
        <Avatar url={r.avatar} name={r.name} size={44} />
        {(r.goals > 0 || r.assists > 0) && (
          <span className="absolute -right-2 -top-1 rounded-full bg-black/60 px-1 text-[11px] leading-4 text-white">
            {r.goals > 0 && "⚽"}{r.goals > 1 && r.goals}{r.assists > 0 && "🅰️"}
          </span>
        )}
      </span>
      <span className="mt-0.5 w-full truncate rounded bg-black/55 px-1 text-center text-[11px] font-semibold leading-4 text-white">{r.name}</span>
    </Link>
  );
}

export function Convocatoria({ rows, applicants, empty, error, children }: { rows: ConvRow[]; applicants: ConvApplicant[]; empty: boolean; error: boolean; children?: ReactNode }) {
  const view = useSyncExternalStore(subscribe, read, () => "list" as View);
  function choose(v: View) {
    try {
      localStorage.setItem(KEY, v);
    } catch {
      // Sin almacenamiento: la elección vale solo para esta sesión de la página.
    }
    window.dispatchEvent(new Event(EVT));
  }

  const field = rows.filter((r) => r.played && !r.coach);
  const lineup = assignLineup(field.map((r) => ({ id: r.id, name: r.name, starter: r.starter, goalkeeper: r.goalkeeper, positions: r.positions })));
  const byId = new Map(rows.map((r) => [r.id, r]));
  const bench = [...lineup.bench.map((p) => byId.get(p.id)!), ...rows.filter((r) => !r.played || r.coach)];

  return (
    <section className="card">
      <div className="mb-2 flex items-center justify-between gap-2">
        <h2 className="font-semibold">Convocatoria</h2>
        <div role="tablist" aria-label="Vista de la convocatoria" className="flex gap-1 rounded-[var(--me-radius)] border border-line p-1">
          {([["list", "Lista"], ["field", "Campo"]] as const).map(([v, label]) => (
            <button key={v} type="button" role="tab" aria-selected={view === v} onClick={() => choose(v)}
              className={`min-h-11 min-w-16 rounded-[var(--me-radius-sm)] px-3 text-sm font-semibold ${view === v ? "bg-brand text-on-brand" : "text-muted"}`}>
              {label}
            </button>
          ))}
        </div>
      </div>
      {error && <p className="mb-2 text-sm text-muted">No se han podido cargar las inscripciones.</p>}
      {!error && empty && <p className="text-sm text-muted">Aún no hay nadie en la convocatoria.</p>}

      {view === "field" ? (
        <>
          <div className="relative w-full overflow-hidden rounded-[var(--me-radius)]" style={{ aspectRatio: "3 / 4" }}>
            <Pitch />
            {(Object.keys(POS) as Slot[]).map((s) => (
              <Spot key={s} slot={s} r={lineup.slots[s] ? byId.get(lineup.slots[s]!.id)! : null} />
            ))}
          </div>
          {(bench.length > 0 || applicants.length > 0) && (
            <div className="mt-3">
              <h3 className="mb-1 text-sm font-semibold">Banquillo</h3>
              <ul className="flex flex-wrap gap-3">
                {bench.map((r) => (
                  <li key={r.id} className="w-16">
                    <Link href={`/jugadores/${r.id}`} className="flex flex-col items-center text-center">
                      <Avatar url={r.avatar} name={r.name} size={36} />
                      <span className="w-full truncate text-[11px]">{r.name}</span>
                      <span className="text-[10px] text-muted">{r.coach ? "DT" : r.played ? "" : "Banquillo"}</span>
                    </Link>
                  </li>
                ))}
                {applicants.map((a) => (
                  <li key={a.id} className="w-16">
                    <Link href={`/jugadores/${a.id}`} aria-label={`Ver perfil de ${a.name}`} className="flex flex-col items-center text-center">
                      <Avatar url={a.avatar} name={a.name} size={36} />
                      <span className="w-full truncate text-[11px]">{a.name}</span>
                      <span className="text-[10px] text-muted">{a.status === "pending" ? "Pendiente" : "Confirmado"}</span>
                    </Link>
                  </li>
                ))}
              </ul>
            </div>
          )}
        </>
      ) : (
        <ul className="flex flex-col gap-2">
          {rows.map((r) => (
            <li key={r.id}>
              <Link href={`/jugadores/${r.id}`} aria-label={`Ver perfil de ${r.name}`} className={ROW}>
                <Avatar url={r.avatar} name={r.name} size={40} />
                <span className="min-w-0 flex-1 break-words">
                  {r.name}
                  {r.starter && <span className="ml-1" title="Titular">⭐</span>}
                  {r.goalkeeper && <span className="ml-1" title="Portero">🧤</span>}
                  {r.tag && <span className="ml-2 text-sm">{r.tag}</span>}
                </span>
                <span className="max-w-[40%] shrink-0 text-right text-xs text-muted">{r.right}</span>
                <Chevron />
              </Link>
            </li>
          ))}
          {applicants.map((a) => (
            <li key={a.id}>
              <Link href={`/jugadores/${a.id}`} aria-label={`Ver perfil de ${a.name}`} className={ROW}>
                <Avatar url={a.avatar} name={a.name} size={40} />
                <span className="min-w-0 flex-1">
                  <span className="block break-words">{a.name}</span>
                  <span className="text-xs text-muted">{a.role}</span>
                </span>
                <span className={`shrink-0 text-xs ${a.status === "pending" ? "text-muted" : "text-accent"}`}>
                  {a.status === "pending" ? "Pendiente" : a.status === "approved" ? "Confirmado" : "Asistió"}
                </span>
                <Chevron />
              </Link>
            </li>
          ))}
        </ul>
      )}
      {children}
    </section>
  );
}
