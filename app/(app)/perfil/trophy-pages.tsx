"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { TROPHY_ANIM, TrophyIcon } from "@/lib/trophies";
import { BigTrophy, TrophyCard } from "./trophy-card";
import { GRADES, RARITIES, prevThreshold, type Rarity } from "@/lib/trophy-grades";
import { trophyDetail, type TrophyDetail } from "../trophy-actions";

export type ProfileTrophy = {
  key: string;
  label: string;
  emoji: string;
  descripcion: string;
  unlocked_at: string | null;
  rarity: Rarity;
  mode: "unique" | "event" | "period" | "accum" | null; // null: secreto bloqueado
  grade: number;
  n: number;
  next_at: number | null;
};

const day = (d: string, month: "short" | "long" = "short") =>
  new Date(d).toLocaleDateString("es-ES", { day: "numeric", month, year: "numeric", timeZone: "UTC" });

function RarityTag({ rarity }: { rarity: Rarity }) {
  return (
    <span className="inline-flex items-center gap-1 text-xs text-muted">
      <span aria-hidden className="size-2 shrink-0 rounded-full" style={{ background: RARITIES[rarity]?.color }} />
      {RARITIES[rarity]?.label}
    </span>
  );
}

// Grado, contador y barra: solo de lo conseguido (bloqueados y secretos no dejan deducir la condición).
function Progress({ t }: { t: ProfileTrophy }) {
  if (!t.unlocked_at || t.mode === "unique" || !t.grade) return null;
  const next = t.next_at;
  const prev = next ? prevThreshold(t.grade, next, t.n) : 0;
  return (
    <span className="flex w-full flex-col gap-1 text-xs">
      <span><strong>{GRADES[t.grade].label}</strong> · {t.n} {t.n === 1 ? "vez" : "veces"}</span>
      {next ? (
        <>
          <span className="text-muted">faltan {next - t.n} para {GRADES[t.grade + 1].label}</span>
          <span className="bar block" role="progressbar" aria-label={`Progreso hacia ${GRADES[t.grade + 1].label}`} aria-valuemin={prev} aria-valuemax={next} aria-valuenow={t.n}>
            <i style={{ transform: `scaleX(${(t.n - prev) / (next - prev)})` }} />
          </span>
        </>
      ) : (
        <span className="text-muted">Grado máximo</span>
      )}
    </span>
  );
}

type Filter = "all" | "earned" | "locked";

const FILTERS: { key: Filter; label: string }[] = [
  { key: "all", label: "Todos" },
  { key: "earned", label: "Conseguidos" },
  { key: "locked", label: "No conseguidos" },
];

const PAGE_SIZE = 8;

export function TrophyPages({ trophies }: { trophies: ProfileTrophy[] }) {
  const [filter, setFilter] = useState<Filter>("all");
  const [page, setPage] = useState(0);
  const [selected, setSelected] = useState<ProfileTrophy | null>(null);
  const [rarity, setRarity] = useState("");
  const [grade, setGrade] = useState("");
  const [repeatable, setRepeatable] = useState(false);
  const [detail, setDetail] = useState<{ key: string; data: TrophyDetail | null } | null>(null);
  const scroller = useRef<HTMLDivElement>(null);
  const dialog = useRef<HTMLDivElement>(null);
  const restoreFocus = useRef<HTMLButtonElement | null>(null);

  useEffect(() => {
    if (!selected) return;
    const closeButton = dialog.current?.querySelector<HTMLButtonElement>("button");
    closeButton?.focus();
    function onKeyDown(event: KeyboardEvent) {
      if (event.key === "Escape") {
        event.preventDefault();
        setSelected(null);
        requestAnimationFrame(() => restoreFocus.current?.focus());
        return;
      }
      if (event.key !== "Tab") return;
      const buttons = dialog.current?.querySelectorAll<HTMLButtonElement>("button");
      if (!buttons?.length) return;
      const first = buttons[0];
      const last = buttons[buttons.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    }
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, [selected]);

  function closeDetails() {
    setSelected(null);
    requestAnimationFrame(() => restoreFocus.current?.focus());
  }

  const counts = useMemo(() => ({
    all: trophies.length,
    earned: trophies.filter((t) => Boolean(t.unlocked_at)).length,
    locked: trophies.filter((t) => !t.unlocked_at).length,
  }), [trophies]);

  const filtered = useMemo(() => trophies.filter((t) =>
    (filter === "all" || (filter === "earned" ? Boolean(t.unlocked_at) : !t.unlocked_at)) &&
    (!rarity || t.rarity === rarity) &&
    (!grade || t.grade === Number(grade)) &&
    (!repeatable || (t.mode !== null && t.mode !== "unique")),
  ), [filter, rarity, grade, repeatable, trophies]);
  const extra = Boolean(rarity || grade || repeatable);
  const pages = Array.from({ length: Math.ceil(filtered.length / PAGE_SIZE) }, (_, index) =>
    filtered.slice(index * PAGE_SIZE, (index + 1) * PAGE_SIZE),
  );

  function resetPage() {
    setPage(0);
    scroller.current?.scrollTo({ left: 0, behavior: "smooth" });
  }

  function chooseFilter(next: Filter) {
    setFilter(next);
    resetPage();
  }

  function loadDetail(t: ProfileTrophy) {
    setDetail(null);
    trophyDetail(t.key, t.mode === "unique")
      .catch(() => null)
      .then((data) => setDetail({ key: t.key, data }));
  }

  function moveTo(nextPage: number) {
    const target = Math.max(0, Math.min(nextPage, pages.length - 1));
    scroller.current?.children[target]?.scrollIntoView({ behavior: "smooth", block: "nearest", inline: "start" });
    setPage(target);
  }

  function syncPage() {
    const element = scroller.current;
    if (!element || !element.children.length) return;
    const width = element.clientWidth;
    if (width > 0) setPage(Math.min(pages.length - 1, Math.round(element.scrollLeft / width)));
  }

  return (
    <section aria-labelledby="trofeos-t" className="flex flex-col gap-2">
      <h2 id="trofeos-t">Trofeos</h2>
      <div className="flex flex-wrap gap-2" role="group" aria-label="Filtrar trofeos">
        {FILTERS.map(({ key, label }) => (
          <button
            key={key}
            type="button"
            aria-pressed={filter === key}
            onClick={() => chooseFilter(key)}
            className={`rounded-full border px-3 py-1 text-sm ${filter === key ? "border-accent text-accent" : "border-line text-muted"}`}
          >
            {label} <span className="tabular-nums">{counts[key]}</span>
          </button>
        ))}
      </div>
      <div className="grid grid-cols-2 gap-2">
        <select className="input" aria-label="Filtrar por rareza" value={rarity} onChange={(e) => { setRarity(e.target.value); resetPage(); }}>
          <option value="">Toda rareza</option>
          {Object.entries(RARITIES).map(([k, r]) => <option key={k} value={k}>{r.label}</option>)}
        </select>
        <select className="input" aria-label="Filtrar por grado" value={grade} onChange={(e) => { setGrade(e.target.value); resetPage(); }}>
          <option value="">Todo grado</option>
          {GRADES.map((g, i) => i > 0 && <option key={g.id} value={i}>{g.label}</option>)}
        </select>
      </div>
      <label className="flex min-h-11 items-center gap-2 text-sm">
        <input type="checkbox" checked={repeatable} onChange={(e) => { setRepeatable(e.target.checked); resetPage(); }} />
        Solo repetibles
      </label>
      <details className="card text-sm">
        <summary className="min-h-11 content-center font-semibold">Resumen por rareza y grado</summary>
        <h3 className="font-semibold">Rareza (conseguidos de total)</h3>
        <ul>
          {Object.entries(RARITIES).map(([k, r]) => {
            const all = trophies.filter((t) => t.rarity === k);
            return <li key={k}>{r.label}: {all.filter((t) => t.unlocked_at).length} de {all.length}</li>;
          })}
        </ul>
        <h3 className="mt-2 font-semibold">Grado</h3>
        <ul>
          {GRADES.map((g, i) => i > 0 && <li key={g.id}>{g.label}: {trophies.filter((t) => t.grade === i).length}</li>)}
        </ul>
      </details>

      {filtered.length ? (
        <>
          <div
            ref={scroller}
            onScroll={syncPage}
            className="flex snap-x snap-mandatory overflow-x-auto overscroll-x-contain [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
            aria-label="Páginas de trofeos"
          >
            {pages.map((items, pageIndex) => (
              <ul key={`${filter}-${pageIndex}`} className="grid w-full shrink-0 snap-start grid-cols-[repeat(2,minmax(0,1fr))] gap-2 pr-1">
                {items.map((t) => (
                  <li key={t.key} data-grade={t.grade || undefined} className={`card trophy-grade flex min-w-0 flex-col gap-1 ${t.unlocked_at ? "" : "opacity-50 grayscale"}`}>
                    <TrophyCard
                      label={t.label}
                      anim={t.unlocked_at ? TROPHY_ANIM[t.key] ?? "boing" : "shake"}
                      onActivate={t.unlocked_at ? (event) => {
                        restoreFocus.current = event.currentTarget;
                        setSelected(t);
                        loadDetail(t);
                      } : undefined}
                    >
                      {t.unlocked_at ? <TrophyIcon k={t.key} emoji={t.emoji} /> : t.key.startsWith("secreto_") ? "❓" : "🔒"}
                    </TrophyCard>
                    <span className="break-words font-bold">{t.label}</span>
                    <RarityTag rarity={t.rarity} />
                    <Progress t={t} />
                    {t.unlocked_at && <span className="text-xs text-accent">{day(t.unlocked_at)}</span>}
                  </li>
                ))}
              </ul>
            ))}
          </div>
          {pages.length > 1 && (
            <nav aria-label="Navegación de trofeos" className="flex items-center justify-between gap-2">
              <button type="button" className="btn-ghost px-3" onClick={() => moveTo(page - 1)} disabled={page === 0} aria-label="Página anterior de trofeos">‹</button>
              <span aria-live="polite" className="text-sm text-muted">Página {page + 1} de {pages.length}</span>
              <button type="button" className="btn-ghost px-3" onClick={() => moveTo(page + 1)} disabled={page === pages.length - 1} aria-label="Página siguiente de trofeos">›</button>
            </nav>
          )}
        </>
      ) : (
        <p className="card text-sm text-muted">
          {extra ? "Ningún trofeo cumple esos filtros." : filter === "all" ? "No hay trofeos disponibles." : filter === "earned" ? "Aún no has conseguido trofeos." : "Ya has conseguido todos los trofeos."}
        </p>
      )}
      {selected && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) closeDetails();
          }}
        >
          <div
            ref={dialog}
            role="dialog"
            aria-modal="true"
            aria-labelledby="trophy-detail-title"
            aria-describedby="trophy-detail-reason"
            className="card flex max-h-[calc(100dvh-2rem)] w-full max-w-sm flex-col items-center gap-4 overflow-y-auto text-center shadow-2xl"
          >
            <BigTrophy key={selected.key} label={selected.label} anim={TROPHY_ANIM[selected.key] ?? "boing"}>
              <TrophyIcon k={selected.key} emoji={selected.emoji} className="h-28 w-28 shrink-0 text-7xl" />
            </BigTrophy>
            <h2 id="trophy-detail-title" className="max-w-full break-words text-xl font-extrabold">{selected.label}</h2>
            <RarityTag rarity={selected.rarity} />
            <Progress t={selected} />
            <div className="w-full min-w-0 rounded-xl bg-[var(--me-surface)] p-3">
              <p className="text-xs font-semibold uppercase tracking-wide text-muted">Lo que hiciste para ganarlo</p>
              <p id="trophy-detail-reason" className="mt-1 break-words">{selected.descripcion}</p>
            </div>
            <p className="text-sm text-muted">
              Conseguido el {day(selected.unlocked_at!, "long")}
            </p>
            <div className="w-full text-sm" aria-live="polite">
              {detail?.key !== selected.key ? (
                <p className="text-muted">Cargando historial…</p>
              ) : !detail.data ? (
                <p className="text-muted">No se pudo cargar el historial.</p>
              ) : (
                <>
                  <p>
                    {detail.data.pct === null
                      ? "Exclusividad no disponible."
                      : `${selected.mode === "unique" ? "Lo tiene" : "Bronce o superior"}: ${detail.data.pct.toLocaleString("es-ES")} % de la plantilla`}
                  </p>
                  <ul aria-label="Historial de grados">
                    {detail.data.history.map((h) => (
                      <li key={h.n}>
                        {h.grade ? GRADES[h.grade].label : "Conseguido"} · {h.effective_on ? day(h.effective_on) : "sin fecha"}
                      </li>
                    ))}
                  </ul>
                </>
              )}
            </div>
            <button type="button" className="btn min-h-11 w-full" onClick={closeDetails}>
              Cerrar
            </button>
          </div>
        </div>
      )}
    </section>
  );
}
