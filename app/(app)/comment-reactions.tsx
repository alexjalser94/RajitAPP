"use client";

import { useEffect, useOptimistic, useRef, useState, useTransition } from "react";
import { REACTIONS, type CommentItem, type ReactionKey } from "@/lib/reactions";
import { reactToComment } from "./reaction-actions";

const HOLD_MS = 450;
const MOVE_PX = 8;

// Comentario anónimo con reacciones: mantener pulsado (o botón 😊+) abre la barra de emojis.
export function ReactableComment({ item, className = "", quote = "«»" }: { item: CommentItem; className?: string; quote?: "«»" | "“”" }) {
  const base = item.reactions;
  const [mine, setMine] = useOptimistic<ReactionKey | null, ReactionKey | null>(base?.mine ?? null, (_, next) => next);
  const [pending, start] = useTransition();
  const [open, setOpen] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const ref = useRef<HTMLDivElement>(null);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const origin = useRef<{ x: number; y: number } | null>(null);
  const bubble = useRef<HTMLDivElement>(null);
  const byKey = useRef(false); // la barra se abrió con teclado: el foco entra en ella y vuelve al comentario

  useEffect(() => {
    if (!open) return;
    if (byKey.current) ref.current?.querySelector<HTMLButtonElement>("[role=toolbar] button")?.focus();
    const away = (e: PointerEvent) => {
      if (!ref.current?.contains(e.target as Node)) setOpen(false);
    };
    const esc = (e: KeyboardEvent) => {
      if (e.key !== "Escape") return;
      if (ref.current?.contains(document.activeElement)) bubble.current?.focus();
      setOpen(false);
    };
    document.addEventListener("pointerdown", away);
    document.addEventListener("keydown", esc);
    return () => {
      document.removeEventListener("pointerdown", away);
      document.removeEventListener("keydown", esc);
    };
  }, [open]);

  useEffect(() => () => { if (timer.current) clearTimeout(timer.current); }, []);

  const text = `${quote[0]}${item.text}${quote[1]}`;
  const key = item.key;
  // Sin clave (BD sin 0083 o texto antiguo): comentario normal, no reaccionable.
  if (!key) return <div className={className}>{text}</div>;

  const cancel = () => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
    origin.current = null;
  };
  const begin = (e: React.PointerEvent) => {
    if (e.button !== 0) return; // solo botón principal o toque: el clic derecho no abre la barra
    cancel();
    byKey.current = false;
    origin.current = { x: e.clientX, y: e.clientY };
    timer.current = setTimeout(() => {
      timer.current = null;
      navigator.vibrate?.(20);
      setOpen(true);
    }, HOLD_MS);
  };
  const move = (e: React.PointerEvent) => {
    const o = origin.current;
    if (o && Math.hypot(e.clientX - o.x, e.clientY - o.y) > MOVE_PX) cancel();
  };

  // Pulsar la que ya tengo la quita (null).
  const react = (k: ReactionKey) => {
    const next = mine === k ? null : k;
    if (ref.current?.contains(document.activeElement)) bubble.current?.focus();
    setOpen(false);
    setError(null);
    start(async () => {
      setMine(next);
      const r = await reactToComment(key, next);
      if (!r.ok) setError(r.error);
    });
  };

  // Recuentos con mi reacción ajustada al estado optimista; en vivo (counts null) solo la mía.
  const counts = base?.counts ?? null;
  const shown = REACTIONS.map((r) => {
    const n = counts ? (counts[r.key] ?? 0) - (base?.mine === r.key ? 1 : 0) + (mine === r.key ? 1 : 0) : mine === r.key ? 1 : 0;
    return { ...r, n };
  }).filter((r) => r.n > 0);

  return (
    <div ref={ref} className={`relative ${className}`}>
      <div className="flex items-start gap-1">
        <div
          ref={bubble}
          tabIndex={0}
          onPointerDown={begin}
          onPointerMove={move}
          onPointerUp={cancel}
          onPointerCancel={cancel}
          onPointerLeave={cancel}
          onContextMenu={(e) => e.preventDefault()}
          onKeyDown={(e) => {
            if (e.key === "Enter" || e.key === " " || e.key === "ContextMenu") {
              e.preventDefault();
              byKey.current = true;
              setOpen(true);
            }
          }}
          className="min-w-0 flex-1 select-none [-webkit-touch-callout:none] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]"
          style={{ whiteSpace: "normal", overflowWrap: "anywhere" }}
        >
          {text}
        </div>
        <button
          type="button"
          aria-label="Reaccionar"
          aria-haspopup="true"
          aria-expanded={open}
          onClick={(e) => { byKey.current = e.detail === 0; setOpen((o) => !o); }}
          className="inline-flex min-h-8 min-w-8 shrink-0 items-center justify-center rounded-full text-xs text-muted hover:text-ink"
        >
          😊+
        </button>
      </div>
      {open && (
        <div role="toolbar" aria-label="Reacciones" className="absolute -top-11 left-0 z-10 flex gap-1 rounded-full border border-line bg-[var(--surface,white)] px-2 py-1 shadow-lg">
          {REACTIONS.map((r) => (
            <button
              key={r.key}
              type="button"
              aria-label={r.label}
              aria-pressed={mine === r.key}
              onClick={() => react(r.key)}
              className={`inline-flex min-h-9 min-w-9 items-center justify-center rounded-full text-xl ${mine === r.key ? "bg-sunken ring-1 ring-line" : ""}`}
            >
              {r.emoji}
            </button>
          ))}
        </div>
      )}
      {!!shown.length && (
        <div className="mt-1 flex flex-wrap gap-1">
          {shown.map((r) => (
            <button
              key={r.key}
              type="button"
              aria-label={r.label}
              aria-pressed={mine === r.key}
              disabled={pending}
              onClick={() => react(r.key)}
              className={`chip ${mine === r.key ? "bg-sunken ring-1 ring-line" : ""}`}
            >
              {r.emoji}{counts ? ` ${r.n}` : ""}
            </button>
          ))}
        </div>
      )}
      {error && <p role="status" className="mt-1 text-xs text-danger">{error}</p>}
    </div>
  );
}
