"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useRef, useState, useSyncExternalStore, useTransition, type KeyboardEvent, type PointerEvent, type ReactNode } from "react";
import { placeLineup, type XY } from "@/lib/lineup";
import { Avatar } from "../../../ui";
import { saveLineup } from "../../admin/actions";

export type ConvRow = {
  id: string;
  name: string; // mote (players.display_name), nunca el usuario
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
export type ConvApplicant = { id: string; name: string; avatar?: string; role: string; status: string; positions?: string[]; candidate?: boolean }; // candidate: inscrito confirmado como jugador (va al campo)
export type ConvPerson = { id: string; name: string; avatar?: string };

type View = "list" | "field";
const KEY = "rajit-lineup-view";
const EVT = "rajit-lineup-view";
const MAX = 7;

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

const clamp = (v: number) => Math.min(96, Math.max(4, Math.round(v)));
const inside = (el: HTMLElement | null, cx: number, cy: number) => {
  const r = el?.getBoundingClientRect();
  return !!r && cx >= r.left && cx <= r.right && cy >= r.top && cy <= r.bottom;
};

function Badge({ r }: { r: ConvRow }) {
  return (r.goals > 0 || r.assists > 0) ? (
    <span className="absolute -right-2 -top-1 rounded-full bg-black/60 px-1 text-[11px] leading-4 text-white">
      {r.goals > 0 && "⚽"}{r.goals > 1 && r.goals}{r.assists > 0 && "🅰️"}
    </span>
  ) : null;
}

function Mini({ p, sub }: { p: ConvPerson; sub?: string }) {
  return (
    <>
      <Avatar url={p.avatar} name={p.name} size={36} />
      <span className="w-full break-words text-[11px] leading-tight">{p.name}</span>
      {sub && <span className="text-[10px] text-muted">{sub}</span>}
    </>
  );
}

function People({ title, people, sub }: { title: string; people: ConvPerson[]; sub?: (p: ConvPerson) => string | undefined }) {
  if (!people.length) return null;
  return (
    <div className="mt-3">
      <h3 className="mb-1 text-sm font-semibold">{title}</h3>
      <ul className="flex flex-wrap gap-3">
        {people.map((p) => (
          <li key={p.id} className="w-16 min-w-0">
            <Link href={`/jugadores/${p.id}`} aria-label={`Ver perfil de ${p.name}`} className="flex flex-col items-center text-center"><Mini p={p} sub={sub?.(p)} /></Link>
          </li>
        ))}
      </ul>
    </div>
  );
}

export function Convocatoria({ rows, applicants, empty, error, children, matchId, saved = {}, canEdit = false, out = [], tools }: {
  rows: ConvRow[]; applicants: ConvApplicant[]; empty: boolean; error: boolean; children?: ReactNode;
  matchId: string;
  saved?: Record<string, XY>; // posiciones guardadas (match_lineup_positions)
  canEdit?: boolean; // admin y partido publicado (también terminado, 0085)
  out?: ConvPerson[]; // "No juegan" extra (ausentes confirmados); nunca con motivo
  tools?: ReactNode; // acciones de admin (importar WhatsApp)
}) {
  const view = useSyncExternalStore(subscribe, read, () => "list" as View);
  function choose(v: View) {
    try {
      localStorage.setItem(KEY, v);
    } catch {
      // Sin almacenamiento: la elección vale solo para esta sesión de la página.
    }
    window.dispatchEvent(new Event(EVT));
  }

  const router = useRouter();
  const [edit, setEdit] = useState<Record<string, XY> | null>(null);
  const [selected, setSelected] = useState<string | null>(null);
  const [drag, setDrag] = useState<{ id: string; cx: number; cy: number } | null>(null);
  const [msg, setMsg] = useState<{ ok?: string; error?: string } | null>(null);
  const [pending, start] = useTransition();
  const pitchRef = useRef<HTMLDivElement>(null);
  const benchRef = useRef<HTMLDivElement>(null);
  const press = useRef<{ id: string; x0: number; y0: number; moved: boolean } | null>(null);

  // Inscritos confirmados sin alineación: filas sintéticas para que salgan en el campo (y se puedan colocar).
  const extra: ConvRow[] = applicants.filter((a) => a.candidate).map((a) => ({
    id: a.id, name: a.name, avatar: a.avatar, played: true, coach: false, starter: false, goalkeeper: false,
    positions: a.positions ?? [], tag: "", right: "", goals: 0, assists: 0,
  }));
  const byId = new Map([...rows, ...extra].map((r) => [r.id, r]));
  const players = [...rows.filter((r) => r.played && !r.coach), ...extra];
  const linePlayers = players.map((r) => ({ id: r.id, name: r.name, starter: r.starter, goalkeeper: r.goalkeeper, positions: r.positions }));
  const lineup = placeLineup(linePlayers, saved);
  const fieldApplicants = applicants.filter((a) => !a.candidate);
  const field = edit ? Object.entries(edit).map(([id, p]) => ({ id, ...p })) : lineup.field.map((f) => ({ id: f.player.id, x: f.x, y: f.y }));
  const onField = new Set(field.map((f) => f.id));
  const bench = edit ? players.filter((r) => !onField.has(r.id)) : lineup.bench.map((p) => byId.get(p.id)!);
  const staff = rows.filter((r) => r.coach);
  const notPlaying: ConvPerson[] = [...rows.filter((r) => !r.played && !r.coach), ...out.filter((p) => !byId.has(p.id))];

  const pct = (cx: number, cy: number): XY | null => {
    const r = pitchRef.current?.getBoundingClientRect();
    return r ? { x: clamp(((cx - r.left) / r.width) * 100), y: clamp(((cy - r.top) / r.height) * 100) } : null;
  };
  // Intercambio: `a` ocupa el sitio del titular `b`; si `a` era titular, `b` pasa al suyo, si no, `b` al banquillo.
  function swap(a: string, b: string) {
    if (!edit || !(b in edit)) return;
    const next = { ...edit, [a]: edit[b] };
    if (a in edit) next[b] = edit[a];
    else delete next[b];
    setEdit(next);
    setSelected(null);
    setMsg(null);
  }
  // Toque: con otro seleccionado y uno de los dos en el campo, intercambia; si no, (de)selecciona.
  function tap(id: string) {
    if (edit && selected && selected !== id && (id in edit || selected in edit)) return id in edit ? swap(selected, id) : swap(id, selected);
    setSelected(selected === id ? null : id);
  }
  function place(id: string, xy: XY) {
    if (!edit) return;
    // Soltar encima de otro titular (radio ~8 %) = intercambio.
    const hit = Object.entries(edit).find(([o, p]) => o !== id && Math.hypot(p.x - xy.x, p.y - xy.y) < 8);
    if (hit) return swap(id, hit[0]);
    if (!(id in edit) && Object.keys(edit).length >= MAX) {
      setMsg({ error: `Máximo ${MAX} en el campo: pasa antes a alguien al banquillo.` });
      return;
    }
    setMsg(null);
    setEdit({ ...edit, [id]: xy });
    setSelected(null);
  }
  function toBench(id: string) {
    if (!edit || !(id in edit)) return;
    const next = { ...edit };
    delete next[id];
    setEdit(next);
    setSelected(null);
    setMsg(null);
  }

  // Arrastre con Pointer Events (táctil y ratón). Un toque sin moverse selecciona.
  const handlers = (id: string) => ({
    onPointerDown: (e: PointerEvent<HTMLButtonElement>) => {
      e.currentTarget.setPointerCapture(e.pointerId);
      press.current = { id, x0: e.clientX, y0: e.clientY, moved: false };
    },
    onPointerMove: (e: PointerEvent<HTMLButtonElement>) => {
      const p = press.current;
      if (!p || p.id !== id) return;
      if (!p.moved && Math.hypot(e.clientX - p.x0, e.clientY - p.y0) < 6) return;
      p.moved = true;
      setDrag({ id, cx: e.clientX, cy: e.clientY });
    },
    onPointerUp: (e: PointerEvent<HTMLButtonElement>) => {
      const p = press.current;
      press.current = null;
      setDrag(null);
      if (!p || p.id !== id) return;
      if (!p.moved) return tap(id);
      if (inside(benchRef.current, e.clientX, e.clientY)) toBench(id);
      else if (inside(pitchRef.current, e.clientX, e.clientY)) place(id, pct(e.clientX, e.clientY)!);
    },
    onPointerCancel: () => {
      press.current = null;
      setDrag(null);
    },
    // El toque ya se gestiona en pointerup; aquí solo teclado (detail 0) y evitar que el campo reciba el clic.
    onClick: (e: React.MouseEvent) => {
      e.stopPropagation();
      if (e.detail === 0) tap(id);
    },
    onKeyDown: (e: KeyboardEvent) => {
      const d = { ArrowLeft: [-3, 0], ArrowRight: [3, 0], ArrowUp: [0, -3], ArrowDown: [0, 3] }[e.key];
      if (!d || !edit?.[id]) return;
      e.preventDefault();
      setEdit({ ...edit, [id]: { x: clamp(edit[id].x + d[0]), y: clamp(edit[id].y + d[1]) } });
    },
  });

  function save() {
    if (!edit) return;
    const slots = Object.entries(edit).map(([player_id, p]) => ({ player_id, x: p.x, y: p.y }));
    start(async () => {
      const r = await saveLineup(matchId, slots);
      setMsg(r);
      if (r?.ok) {
        setEdit(null);
        setSelected(null);
        router.refresh();
      }
    });
  }

  const ring = (id: string) => (selected === id ? "border-amber-300 ring-4 ring-amber-300" : "border-white");

  return (
    <section className="card">
      <div className="mb-2 flex flex-wrap items-center justify-between gap-2">
        <h2 className="font-semibold">Convocatoria</h2>
        <div className="flex items-center gap-2">
          {tools}
          <div role="tablist" aria-label="Vista de la convocatoria" className="flex gap-1 rounded-[var(--me-radius)] border border-line p-1">
            {([["list", "Lista"], ["field", "Campo"]] as const).map(([v, label]) => (
              <button key={v} type="button" role="tab" aria-selected={view === v} onClick={() => choose(v)}
                className={`min-h-11 min-w-16 rounded-[var(--me-radius-sm)] px-3 text-sm font-semibold ${view === v ? "bg-brand text-on-brand" : "text-muted"}`}>
                {label}
              </button>
            ))}
          </div>
        </div>
      </div>
      {error && <p className="mb-2 text-sm text-muted">No se han podido cargar las inscripciones.</p>}
      {!error && empty && <p className="text-sm text-muted">Aún no hay nadie en la convocatoria.</p>}

      {view === "field" ? (
        <>
          {canEdit && (edit ? (
            <div className="mb-2 flex flex-col gap-2">
              <p className="text-xs text-muted">Arrastra a los jugadores (encima de un titular para cambiarlos), o toca uno y luego otro, un punto del campo o el banquillo. Con el teclado, las flechas mueven al seleccionado. Máximo {MAX} en el campo.</p>
              <div className="grid grid-cols-2 gap-2">
                <button type="button" className="btn min-h-11" disabled={pending} onClick={save}>{pending ? "Guardando…" : "Guardar"}</button>
                <button type="button" className="btn-ghost min-h-11" disabled={pending} onClick={() => { setEdit(null); setSelected(null); setMsg(null); }}>Cancelar</button>
              </div>
            </div>
          ) : (
            <button type="button" className="btn-ghost mb-2 min-h-11 w-full"
              onClick={() => { setEdit(Object.fromEntries(placeLineup(linePlayers, saved, true).field.map((f) => [f.player.id, { x: f.x, y: f.y }]))); setMsg(null); }}>
              ✏️ Editar alineación
            </button>
          ))}
          {msg && <p role="status" className={`mb-2 text-sm ${msg.error ? "text-danger" : "text-accent"}`}>{msg.error ?? msg.ok}</p>}

          <div ref={pitchRef} className="relative w-full overflow-hidden rounded-[var(--me-radius)]" style={{ aspectRatio: "3 / 4" }}
            onClick={edit && selected ? (e) => { const xy = pct(e.clientX, e.clientY); if (xy) place(selected, xy); } : undefined}>
            <Pitch />
            {field.map((f) => {
              const r = byId.get(f.id);
              if (!r) return null;
              const base = `absolute flex w-[72px] -translate-x-1/2 -translate-y-1/2 flex-col items-center ${drag?.id === f.id ? "opacity-40" : ""}`;
              const style = { left: `${f.x}%`, top: `${f.y}%` };
              const body = (
                <>
                  <span className={`relative rounded-full border-2 shadow ${edit ? ring(f.id) : "border-white"}`}>
                    <Avatar url={r.avatar} name={r.name} size={44} />
                    <Badge r={r} />
                  </span>
                  <span className="mt-0.5 w-full break-words rounded bg-black/55 px-1 text-center text-[11px] font-semibold leading-4 text-white">{r.name}</span>
                </>
              );
              return edit ? (
                <button key={f.id} type="button" className={`${base} cursor-grab select-none`} style={{ ...style, touchAction: "none" }}
                  aria-label={`${r.name}: mover`} aria-pressed={selected === f.id} {...handlers(f.id)}>{body}</button>
              ) : (
                <Link key={f.id} href={`/jugadores/${r.id}`} className={base} style={style} aria-label={r.name}>{body}</Link>
              );
            })}
          </div>

          {edit ? (
            <div ref={benchRef} className={`mt-3 rounded-[var(--me-radius)] border-2 border-dashed p-2 ${selected && edit[selected] ? "border-brand" : "border-line"}`}
              onClick={selected ? () => toBench(selected) : undefined}>
              <h3 className="mb-1 text-sm font-semibold">Banquillo <span className="font-normal text-muted">(arrastra aquí para dejar de titular)</span></h3>
              {!bench.length && <p className="text-xs text-muted">Nadie en el banquillo.</p>}
              <ul className="flex flex-wrap gap-3">
                {bench.map((r) => (
                  <li key={r.id} className="w-16 min-w-0">
                    <button type="button" className={`flex w-full select-none flex-col items-center text-center ${drag?.id === r.id ? "opacity-40" : ""}`}
                      style={{ touchAction: "none" }} aria-label={`${r.name}: sacar al campo`} aria-pressed={selected === r.id} {...handlers(r.id)}>
                      <span className={`rounded-full border-2 ${selected === r.id ? "border-amber-300 ring-4 ring-amber-300" : "border-transparent"}`}>
                        <Avatar url={r.avatar} name={r.name} size={36} />
                      </span>
                      <span className="w-full break-words text-[11px] leading-tight">{r.name}</span>
                    </button>
                  </li>
                ))}
              </ul>
            </div>
          ) : (bench.length > 0 || fieldApplicants.length > 0) && (
            <div className="mt-3">
              <h3 className="mb-1 text-sm font-semibold">Banquillo</h3>
              <ul className="flex flex-wrap gap-3">
                {bench.map((r) => (
                  <li key={r.id} className="w-16 min-w-0">
                    <Link href={`/jugadores/${r.id}`} aria-label={`Ver perfil de ${r.name}`} className="flex flex-col items-center text-center"><Mini p={r} /></Link>
                  </li>
                ))}
                {fieldApplicants.map((a) => (
                  <li key={a.id} className="w-16 min-w-0">
                    <Link href={`/jugadores/${a.id}`} aria-label={`Ver perfil de ${a.name}`} className="flex flex-col items-center text-center">
                      <Mini p={a} sub={a.status === "pending" ? "Pendiente" : "Confirmado"} />
                    </Link>
                  </li>
                ))}
              </ul>
            </div>
          )}
          <People title="Cuerpo técnico" people={staff} sub={() => "DT"} />
          <People title="No juegan" people={notPlaying} />

          {drag && (() => {
            const r = byId.get(drag.id);
            return r && (
              <span aria-hidden className="pointer-events-none fixed z-50 -translate-x-1/2 -translate-y-1/2 rounded-full border-2 border-white shadow-lg" style={{ left: drag.cx, top: drag.cy }}>
                <Avatar url={r.avatar} name={r.name} size={44} />
              </span>
            );
          })()}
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
                <span className="max-w-[40%] shrink-0 break-words text-right text-xs text-muted">{r.right}</span>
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
          {out.filter((p) => !byId.has(p.id)).map((p) => (
            <li key={p.id}>
              <Link href={`/jugadores/${p.id}`} aria-label={`Ver perfil de ${p.name}`} className={ROW}>
                <Avatar url={p.avatar} name={p.name} size={40} />
                <span className="min-w-0 flex-1 break-words">{p.name}</span>
                <span className="shrink-0 text-xs text-muted">No juega</span>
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
