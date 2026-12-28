"use client";

import { Children, useEffect, useRef, useState, type ReactNode } from "react";

// Páginas del ejemplar: scroll-snap nativo; la altura sigue a la página activa para no dejar huecos.
export function PaperPages({ children }: { children: ReactNode }) {
  const pages = Children.toArray(children);
  const [page, setPage] = useState(0);
  const [height, setHeight] = useState<number>();
  const scroller = useRef<HTMLDivElement>(null);
  const last = pages.length - 1;
  const current = Math.min(page, last);

  useEffect(() => {
    const el = scroller.current?.children[current] as HTMLElement | undefined;
    if (!el) return;
    const observer = new ResizeObserver(() => setHeight(el.offsetHeight));
    observer.observe(el);
    return () => observer.disconnect();
  }, [current]);

  const go = (i: number) => {
    const el = scroller.current;
    el?.scrollTo({ left: Math.max(0, Math.min(i, last)) * el.clientWidth });
  };

  return (
    <section aria-label="Páginas del periódico" className="flex min-w-0 flex-col gap-2">
      <div
        ref={scroller}
        tabIndex={0}
        style={{ height }}
        onScroll={(e) => {
          const el = e.currentTarget;
          el.scrollTop = 0; // el foco en una página más alta puede desplazarlo en vertical
          if (el.clientWidth) setPage(Math.round(el.scrollLeft / el.clientWidth));
        }}
        onKeyDown={(e) => {
          if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
          e.preventDefault();
          go(current + (e.key === "ArrowLeft" ? -1 : 1));
        }}
        className="flex snap-x snap-mandatory items-start overflow-x-auto overflow-y-hidden overscroll-x-contain [scrollbar-width:none] motion-safe:scroll-smooth [&::-webkit-scrollbar]:hidden"
      >
        {pages.map((p, i) => <div key={i} className="w-full min-w-0 shrink-0 snap-start snap-always p-1">{p}</div>)}
      </div>
      {last > 0 && (
        <nav aria-label="Pasar página" className="flex items-center justify-between gap-2">
          <button type="button" className="btn-ghost px-3" onClick={() => go(current - 1)} disabled={current === 0}>‹ Anterior</button>
          <span aria-live="polite" className="text-center text-sm text-muted">Página {current + 1} de {pages.length}</span>
          <button type="button" className="btn-ghost px-3" onClick={() => go(current + 1)} disabled={current === last}>Siguiente ›</button>
        </nav>
      )}
    </section>
  );
}
