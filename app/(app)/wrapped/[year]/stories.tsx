"use client";

import Link from "next/link";
import { useRef, useState } from "react";
import { AWARDS, fmtDate } from "@/lib/matches";
import { ShareButton } from "../../../ui";

type Game = { played_on: string; opponent: string; score: number } | null;
export type Wrapped = {
  year: number;
  display_name: string;
  played: number;
  rated: number;
  avg_score: number | null;
  best: Game;
  worst: Game;
  badges: { key: string; label: string; emoji: string; n: number }[];
  awards: { mvp: number; dandy: number; vaya_dia: number };
  rank: number | null;
  ranked: number;
};

const n2 = (v: number | null) => (v == null ? "—" : Number(v).toFixed(2));

export function Stories({ w }: { w: Wrapped }) {
  const [i, setI] = useState(0);
  const x0 = useRef<number | null>(null);
  const awards = (Object.keys(AWARDS) as (keyof typeof AWARDS)[]).filter((k) => w.awards[k] > 0);
  const cards: { bg: string; body: React.ReactNode }[] = [
    { bg: "bg-sunken", body: <><p className="text-lg">{w.display_name}</p><p className="text-4xl font-bold">Tu {w.year}</p><p className="text-muted">en RajitAPP</p></> },
    { bg: "bg-surface", body: <><p className="text-5xl font-bold">{w.played}</p><p>partidos jugados</p><p className="mt-4 text-4xl font-bold text-accent">{n2(w.avg_score)}</p><p>nota media ({w.rated} puntuados)</p></> },
    ...(w.best ? [{ bg: "bg-sunken", body: <><p>Tu mejor partido</p><p className="text-5xl font-bold">{n2(w.best.score)}</p><p>vs {w.best.opponent} · {fmtDate(w.best.played_on)}</p>{w.worst && <p className="mt-6 text-sm text-muted">Y el peor: {n2(w.worst.score)} vs {w.worst.opponent}</p>}</> }] : []),
    ...(w.badges.length ? [{ bg: "bg-surface", body: <><p>Tus chapas más repetidas</p>{w.badges.map((b) => <p key={b.key} className="text-2xl"><span aria-hidden>{b.emoji}</span> {b.label} ×{b.n}</p>)}</> }] : []),
    { bg: "bg-sunken", body: <><p>Premios</p>{awards.length ? awards.map((k) => <p key={k} className="text-3xl font-bold">{AWARDS[k]} ×{w.awards[k]}</p>) : <p className="text-2xl">Ninguno. El año que viene, a por ellos.</p>}</> },
    { bg: "bg-surface", body: <><p>Posición en el ranking de medias</p><p className="text-5xl font-bold">{w.rank ? `#${w.rank}` : "—"}</p><p>de {w.ranked}</p></> },
  ];
  const go = (d: number) => setI((v) => Math.min(cards.length - 1, Math.max(0, v + d)));
  const c = cards[i];
  const last = i === cards.length - 1;

  return (
    <div
      className={`fixed inset-0 z-20 mx-auto flex max-w-md flex-col text-ink ${c.bg} p-4 pt-[max(1rem,env(safe-area-inset-top))]`}
      onPointerDown={(e) => (x0.current = e.clientX)}
      onPointerUp={(e) => {
        const dx = x0.current == null ? 0 : e.clientX - x0.current;
        x0.current = null;
        if ((e.target as HTMLElement).closest("a,button")) return;
        // Swipe > 40px; si no, tap: tercio izquierdo = atrás.
        const r = e.currentTarget.getBoundingClientRect();
        go(Math.abs(dx) > 40 ? (dx < 0 ? 1 : -1) : e.clientX < r.left + r.width / 3 ? -1 : 1);
      }}
    >
      <div className="flex gap-1" aria-hidden>
        {cards.map((_, k) => (
          <span key={k} className={`h-1 flex-1 rounded-full ${k <= i ? "bg-ink" : "bg-line"}`} />
        ))}
      </div>
      <div className="mt-2 flex justify-end">
        <Link href="/clasificacion" className="min-h-11 content-center px-2 text-2xl" aria-label="Cerrar">×</Link>
      </div>
      <section aria-live="polite" className="flex flex-1 select-none flex-col font-heading items-center justify-center gap-2 text-center">
        {c.body}
      </section>
      <div className="sr-only focus-within:not-sr-only flex gap-2">
        <button type="button" onClick={() => go(-1)}>Anterior</button>
        <button type="button" onClick={() => go(1)}>Siguiente</button>
      </div>
      {last && (
        <ShareButton
          title={`Mi ${w.year} en RajitAPP`}
          text={`Mi ${w.year} en RajitAPP: ${w.played} partidos, media ${n2(w.avg_score)}${w.rank ? `, #${w.rank} del ranking` : ""}.`}
          className="btn relative z-10 mb-[env(safe-area-inset-bottom)] w-full"
        />
      )}
    </div>
  );
}
