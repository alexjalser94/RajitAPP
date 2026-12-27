"use client";

import Link from "next/link";
import { useRef, useState } from "react";
import { badgeTone } from "@/lib/badges";
import { BadgeIcon } from "@/lib/badge-icon";
import { AWARDS, fmtDate } from "@/lib/matches";
import { ShareButton } from "../../../ui";

type Game = { played_on: string; opponent: string; score: number } | null;
export type Wrapped = {
  year: number;
  season?: string; // 0078: "2026/27" (toda la temporada)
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
  // 0038: claves personales (null si no es tu propio Wrapped).
  reports: {
    goals: number; own_goals: number; yellows: number; reds: number;
    red_hablar: number; red_patada: number; red_otra: number;
    pen_committed: number; pen_missed: number; pen_scored: number; pen_won: number;
    fk_goals: number; bicycle_goals: number; conceded: number; gk_matches: number;
    assists_given: number; assists_received: number;
  } | null;
  coach: Tally | null;
  spectator: number | null;
  team_record: Tally & { gf: number; gc: number };
  best_streak: { attendance: number | null; wins: number };
  toughest_rival: { worst: Rival; best: Rival } | null;
  comments: number | null;
  trophies: { key: string; label: string; emoji: string }[] | null;
  season_awards: { goat: SeasonAward; elegido: SeasonAward };
};
type Tally = { pj: number; g: number; e: number; p: number };
type Rival = { opponent: string; pj: number; gf: number; gc: number };
type SeasonAward = { names: string[]; me: boolean } | null;

const n2 = (v: number | null) => (v == null ? "—" : Number(v).toFixed(2).replace(".", ","));

export function Stories({ w }: { w: Wrapped }) {
  const [i, setI] = useState(0);
  const x0 = useRef<number | null>(null);
  const awards = (Object.keys(AWARDS) as (keyof typeof AWARDS)[]).filter((k) => w.awards[k] > 0);
  const cards: { bg: string; body: React.ReactNode }[] = [
    { bg: "bg-sunken", body: <><p className="text-lg">{w.display_name}</p><p className="text-4xl font-bold">Tu temporada</p><p className="text-muted">en RajitAPP</p></> },
    { bg: "bg-surface", body: <><p className="text-5xl font-bold">{w.played}</p><p>partidos jugados</p><p className="mt-4 text-4xl font-bold text-accent">{n2(w.avg_score)}</p><p>nota media ({w.rated} puntuados)</p></> },
    ...(w.best ? [{ bg: "bg-sunken", body: <><p>Tu mejor partido</p><p className="text-5xl font-bold">{n2(w.best.score)}</p><p>vs {w.best.opponent} · {fmtDate(w.best.played_on)}</p>{w.worst && <p className="mt-6 text-sm text-muted">Y el peor: {n2(w.worst.score)} vs {w.worst.opponent}</p>}</> }] : []),
    ...(w.badges.length ? [{ bg: "bg-surface", body: <><p>Tus chapas más repetidas</p>{w.badges.map((b) => <p key={b.key} className={`text-2xl ${badgeTone(b.key)}`}><BadgeIcon k={b.key} emoji={b.emoji} label={b.label} className="h-10 w-10" /> {b.label} ×{b.n}</p>)}</> }] : []),
    { bg: "bg-sunken", body: <><p>Premios</p>{awards.length ? awards.map((k) => <p key={k} className="text-3xl font-bold">{AWARDS[k]} ×{w.awards[k]}</p>) : <p className="text-2xl">Ninguno. El año que viene, a por ellos.</p>}</> },
    { bg: "bg-surface", body: <><p>Posición en el ranking de medias</p><p className="text-5xl font-bold">{w.rank ? `#${w.rank}` : "—"}</p><p>de {w.ranked}</p></> },
    ...slides2(w),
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
      <section aria-live="polite" className="flex min-h-0 flex-1 select-none touch-pan-y overflow-y-auto font-heading text-center">
        <div className="m-auto flex w-full min-w-0 flex-col items-center gap-2 break-words py-2">{c.body}</div>
      </section>
      <div className="sr-only focus-within:not-sr-only flex gap-2">
        <button type="button" onClick={() => go(-1)}>Anterior</button>
        <button type="button" onClick={() => go(1)}>Siguiente</button>
      </div>
      {last && (
        <ShareButton
          title={`Mi temporada ${w.season ?? w.year} en RajitAPP`}
          text={`Mi temporada ${w.season ?? w.year} en RajitAPP: ${w.played} partidos, media ${n2(w.avg_score)}${w.rank ? `, #${w.rank} del ranking` : ""}.`}
          className="btn relative z-10 mb-[env(safe-area-inset-bottom)] w-full"
        />
      )}
    </div>
  );
}

const big = "text-5xl font-bold";
const rec = (r: Tally) => `${r.g}G · ${r.e}E · ${r.p}P`;

/** Diapositivas de 0038; se omiten las que no tienen datos. Sin descripciones de trofeos. */
function slides2(w: Wrapped): { bg: string; body: React.ReactNode }[] {
  const out: { bg: string; body: React.ReactNode }[] = [];
  const add = (body: React.ReactNode) => out.push({ bg: out.length % 2 ? "bg-surface" : "bg-sunken", body });
  const r = w.reports;
  if (r) {
    const lines = ([
      [r.assists_given, "asistencias dadas"], [r.assists_received, "asistencias recibidas"],
      [r.pen_scored, "penaltis marcados"], [r.pen_won, "penaltis provocados"], [r.pen_missed, "penaltis fallados"],
      [r.pen_committed, "penaltis cometidos"], [r.fk_goals, "goles de falta"], [r.bicycle_goals, "goles de chilena"],
      [r.own_goals, "goles en propia"], [r.yellows, "amarillas"], [r.reds, "rojas"],
    ] as const).filter(([n]) => n > 0);
    if (r.goals || lines.length) add(<><p>Tu informe personal</p><p className={big}>{r.goals}</p><p>goles</p>{lines.map(([n, t]) => <p key={t} className="text-xl">{n} {t}</p>)}{r.reds > 0 && <p className="text-sm text-muted">Rojas: {r.red_hablar} por hablar · {r.red_patada} por patada · {r.red_otra} otras</p>}</>);
    if (r.gk_matches) add(<><p>Bajo palos</p><p className={big}>{r.gk_matches}</p><p>partidos de portero</p><p className="mt-4 text-3xl font-bold">{r.conceded}</p><p>goles encajados</p></>);
  }
  if (w.coach?.pj) add(<><p>Desde el banquillo</p><p className={big}>{w.coach.pj}</p><p>partidos como DT</p><p className="text-xl">{rec(w.coach)}</p></>);
  if (w.spectator) add(<><p>Desde la grada</p><p className={big}>{w.spectator}</p><p>partidos como espectador</p></>);
  if (w.team_record?.pj) add(<><p>El equipo en {w.season ?? w.year}</p><p className={big}>{w.team_record.pj}</p><p>partidos</p><p className="text-xl">{rec(w.team_record)}</p><p className="text-xl">{w.team_record.gf} a favor · {w.team_record.gc} en contra</p></>);
  const st = w.best_streak;
  if (st && (st.attendance || st.wins)) add(<><p>Rachas</p>{!!st.attendance && <><p className={big}>{st.attendance}</p><p>partidos seguidos jugando</p></>}{!!st.wins && <><p className="mt-4 text-4xl font-bold text-accent">{st.wins}</p><p>victorias seguidas del equipo</p></>}</>);
  const tr = w.toughest_rival;
  if (tr) add(<><p>El rival más duro</p><p className="text-3xl font-bold">{tr.worst.opponent}</p><p>{tr.worst.gf}-{tr.worst.gc} en {tr.worst.pj} partidos</p>{tr.best.opponent !== tr.worst.opponent && <><p className="mt-6">Y el favorito</p><p className="text-3xl font-bold">{tr.best.opponent}</p><p>{tr.best.gf}-{tr.best.gc} en {tr.best.pj} partidos</p></>}</>);
  if (w.comments) add(<><p className={big}>{w.comments}</p><p>comentarios recibidos</p></>);
  if (w.trophies?.length) add(<><p>Trofeos de {w.season ?? w.year}</p><div className="flex flex-wrap justify-center gap-3">{w.trophies.map((t) => <p key={t.key} className="text-lg"><span aria-hidden>{t.emoji}</span> {t.label}</p>)}</div></>);
  const sa = w.season_awards;
  const award = (t: string, a: SeasonAward) => a && <><p className="mt-4">{t}</p><p className="text-2xl font-bold">{a.me ? "¡Tú!" : a.names.join(", ")}</p></>;
  if (sa?.goat || sa?.elegido) add(<><p>Premios de temporada</p>{award("🐐 GOAT (mejor media)", sa.goat)}{award("🏆 El elegido (más MVP)", sa.elegido)}</>);
  return out;
}
