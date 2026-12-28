"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { TROPHY_ANIM, TrophyIcon } from "@/lib/trophies";
import { GRADES, RARITIES } from "@/lib/trophy-grades";
import { markTrophiesSeen, type NewTrophy } from "./trophy-actions";

const CHECK_EVERY = 5 * 60 * 1000;
const STORAGE_KEY = "trophies-checked-at";
const CHECK_DELAY = 3000;

// Recalcula los trofeos (my_trophies, lenta) y devuelve los ganados sin ver. Se llama desde el navegador
// para no retener la navegación como hacía un Server Action.
async function checkTrophies(): Promise<NewTrophy[]> {
  const supabase = createClient();
  const { error } = await supabase.rpc("my_trophies", { p_year: new Date().getFullYear() });
  if (error) console.error("my_trophies:", error.message);
  const { data, error: e2 } = await supabase.rpc("unseen_trophies");
  if (e2) console.error("unseen_trophies:", e2.message);
  return (data ?? []) as NewTrophy[];
}

// Sobre de trofeo nuevo: un sobre por trofeo; se marca como visto al abrirlo (o todos al saltar/cerrar).
export function TrophyEnvelope() {
  const [queue, setQueue] = useState<NewTrophy[]>([]);
  const [idx, setIdx] = useState(0);
  const [opened, setOpened] = useState(false);
  const pathname = usePathname();
  const busy = useRef(false); // sobre en pantalla o consulta en curso
  const dialog = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (busy.current) return;
    const last = Number(sessionStorage.getItem(STORAGE_KEY) ?? 0);
    if (Date.now() - last < CHECK_EVERY) return;
    busy.current = true;
    // Sin limpieza: cambiar de pantalla no cancela la comprobación ya programada.
    setTimeout(() => {
      sessionStorage.setItem(STORAGE_KEY, String(Date.now()));
      checkTrophies()
        .then((list) => {
          busy.current = list.length > 0;
          if (list.length) {
            setIdx(0);
            setOpened(false);
            setQueue(list);
          }
        })
        .catch((e) => {
          console.error("checkTrophies:", e);
          busy.current = false;
        });
    }, CHECK_DELAY);
  }, [pathname]);

  if (!queue.length) return null;
  const done = idx >= queue.length;
  const t = queue[Math.min(idx, queue.length - 1)];
  const evolved = t.evolved; // un primer desbloqueo puede nacer ya en Bronce o más
  const anyEvolved = queue.some((x) => x.evolved);

  function finish() {
    const pending = queue.slice(opened ? idx + 1 : idx).map((x) => x.key);
    if (pending.length) markTrophiesSeen(pending).catch(() => {});
    setQueue([]);
    busy.current = false;
  }

  function open() {
    if (opened) return;
    setOpened(true);
    markTrophiesSeen([t.key]).catch(() => {});
  }

  function next() {
    setOpened(false);
    setIdx((i) => i + 1);
  }

  // Foco atrapado; Escape no cierra (el sobre se cierra con sus botones y queda marcado).
  function onKeyDown(e: React.KeyboardEvent) {
    if (e.key === "Escape") e.preventDefault();
    if (e.key !== "Tab") return;
    const f = dialog.current?.querySelectorAll<HTMLElement>("button, a[href]");
    if (!f?.length) return;
    const first = f[0];
    const last = f[f.length - 1];
    if (e.shiftKey && document.activeElement === first) {
      e.preventDefault();
      last.focus();
    } else if (!e.shiftKey && document.activeElement === last) {
      e.preventDefault();
      first.focus();
    }
  }

  return (
    <div
      ref={dialog}
      role="dialog"
      aria-modal="true"
      aria-labelledby="envelope-t"
      onKeyDown={onKeyDown}
      className="envelope-backdrop fixed inset-0 z-50 overflow-y-auto bg-black/85 text-center text-white"
    >
      <div className="flex min-h-full flex-col items-center justify-center gap-6 p-6 pb-[max(1.5rem,env(safe-area-inset-bottom))]">
      {done ? (
        <div key="done" className="flex w-full max-w-xs flex-col gap-3">
          <h2 id="envelope-t" className="break-words text-2xl font-extrabold">
            {anyEvolved
              ? queue.length > 1 ? `¡${queue.length} novedades en tus trofeos!` : "¡Trofeo evolucionado!"
              : queue.length > 1 ? `¡${queue.length} trofeos nuevos!` : "¡Trofeo nuevo!"}
          </h2>
          <Link href="/perfil" className="btn min-h-11 w-full" onClick={finish} autoFocus>
            Ver mis trofeos
          </Link>
          <button type="button" className="btn-ghost min-h-11 w-full" onClick={finish}>
            Cerrar
          </button>
        </div>
      ) : (
        <>
          <h2 id="envelope-t" className="break-words text-2xl font-extrabold">
            {opened ? t.label : evolved ? "¡Un trofeo ha evolucionado!" : "¡Has ganado un trofeo!"}
          </h2>
          {opened && (
            <p role="status">
              {t.grade >= 2 && <strong>{evolved ? "ha evolucionado a " : ""}{GRADES[t.grade].label} · </strong>}
              {RARITIES[t.rarity]?.label}
            </p>
          )}
          {queue.length > 1 && <p className="text-sm opacity-80">{idx + 1} de {queue.length}</p>}
          <button
            key={t.key}
            type="button"
            className="envelope"
            data-open={opened || undefined}
            onClick={open}
            aria-label={opened ? `Trofeo ${t.label}` : "Abrir el sobre"}
            autoFocus
          >
            <span className="envelope-back" />
            <span className="envelope-card">
              {opened && (
                <span className="envelope-pop">
                  <span className="trophy-anim envelope-trophy" data-anim={TROPHY_ANIM[t.key] ?? "boing"}>
                    <TrophyIcon k={t.key} emoji={t.emoji} />
                  </span>
                </span>
              )}
            </span>
            <span className="envelope-front" />
            <span className="envelope-flap" />
            {opened && (
              <span className="envelope-sparks" aria-hidden="true">
                {Array.from({ length: 12 }, (_, i) => (
                  <i key={i} style={{ "--a": `${i * 30}deg` } as React.CSSProperties} />
                ))}
              </span>
            )}
          </button>
          <div className="flex w-full max-w-xs flex-col gap-3">
            {opened ? (
              <button type="button" className="btn min-h-11 w-full" onClick={next}>
                {idx + 1 < queue.length ? "Siguiente" : "Continuar"}
              </button>
            ) : (
              <p className="text-sm opacity-80">Toca el sobre para abrirlo</p>
            )}
            {queue.length > 1 && idx + 1 < queue.length && (
              <button type="button" className="btn-ghost min-h-11 w-full" onClick={finish}>
                Saltar todos
              </button>
            )}
            {queue.length === 1 && !opened && (
              <button type="button" className="btn-ghost min-h-11 w-full" onClick={finish}>
                Cerrar
              </button>
            )}
          </div>
        </>
      )}
      </div>
    </div>
  );
}
