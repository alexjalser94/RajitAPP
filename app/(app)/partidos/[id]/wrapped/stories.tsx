"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { AWARDS, fmtDate } from "@/lib/matches";
import { badgeTone } from "@/lib/badges";
import { BadgeIcon } from "@/lib/badge-icon";
import { fmtEur } from "@/lib/market";
import { Avatar, ShareButton } from "../../../../ui";
import { RajadaBody, type Rajada } from "../rajada";

type Ref = { player_id: string; name: string };
export type Row = {
  player_id: string;
  name: string;
  avatar_url?: string;
  avatar_path?: string | null;
  avg_score: number | null;
  badges: { key: string; label: string; emoji: string; n: number }[];
  goals: number;
  assists: number;
  market: { value_after: number; delta: number } | null;
};
export type MatchWrapped = {
  match: { jornada: number | null; played_on: string; opponent: string; goals_for: number; goals_against: number };
  awards: Record<keyof typeof AWARDS, Ref[]>;
  players: Row[];
};

const n2 = (v: number) => Number(v).toFixed(2).replace(".", ",");
const big = "text-5xl font-bold";

export function MatchStories({ id, w, avatars, rajada }: { id: string; w: MatchWrapped; avatars: Record<string, string | undefined>; rajada: Rajada | null }) {
  const router = useRouter();
  const [i, setI] = useState(0);
  const x0 = useRef<number | null>(null);
  const { match: m, awards } = w;
  const players = w.players.map((p) => ({ ...p, avatar_url: avatars[p.player_id] }));

  const who = (p: { name: string; avatar_url?: string }, size = 56) => (
    <span className="flex min-w-0 items-center gap-3">
      <Avatar url={p.avatar_url} name={p.name} size={size} />
      <span className="min-w-0 break-words text-left text-xl font-bold leading-tight">{p.name}</span>
    </span>
  );

  const rated = players.filter((p) => p.avg_score != null).sort((a, b) => b.avg_score! - a.avg_score!);
  const best = rated[0];
  const worst = rated.length > 1 ? rated[rated.length - 1] : null;
  const tally = new Map<string, { key: string; emoji: string; label: string; n: number }>();
  for (const p of players) for (const b of p.badges) {
    const t = tally.get(b.key);
    tally.set(b.key, { key: b.key, emoji: b.emoji, label: b.label, n: (t?.n ?? 0) + b.n });
  }
  const topBadges = [...tally.values()].sort((a, b) => b.n - a.n).slice(0, 3);
  const scorers = players.filter((p) => p.goals > 0).sort((a, b) => b.goals - a.goals);
  const assisters = players.filter((p) => p.assists > 0).sort((a, b) => b.assists - a.assists);
  const mk = players.filter((p) => p.market);
  const up = mk.reduce<(typeof mk)[number] | null>((r, p) => (p.market!.delta > 0 && (!r || p.market!.delta > r.market!.delta) ? p : r), null);
  const down = mk.reduce<(typeof mk)[number] | null>((r, p) => (p.market!.delta < 0 && (!r || p.market!.delta < r.market!.delta) ? p : r), null);
  const awardKeys = (Object.keys(AWARDS) as (keyof typeof AWARDS)[]).filter((k) => awards[k].length > 0);

  const cards: { bg: string; body: React.ReactNode }[] = [
    {
      bg: "bg-sunken",
      body: (
        <>
          <p className="text-muted">{m.jornada ? `J${m.jornada} · ` : ""}{fmtDate(m.played_on)}</p>
          <p className="text-lg">RajitAPP vs</p>
          <p className="break-words text-3xl font-bold">{m.opponent}</p>
          <p className="mt-4 font-mono text-6xl font-extrabold">{m.goals_for} – {m.goals_against}</p>
        </>
      ),
    },
    ...(awardKeys.length ? [{
      bg: "bg-surface",
      body: (
        <>
          <p className="text-lg">Premios del partido</p>
          {awardKeys.map((k) => (
            <div key={k} className="mt-3 flex w-full flex-col items-center gap-2">
              <p className="text-2xl font-bold">{AWARDS[k]}</p>
              {awards[k].map((a) => <span key={a.player_id}>{who({ name: a.name, avatar_url: avatars[a.player_id] })}</span>)}
            </div>
          ))}
        </>
      ),
    }] : []),
    ...(scorers.length || assisters.length ? [{
      bg: "bg-sunken",
      body: (
        <>
          {scorers.length > 0 && <><p className="text-lg">⚽ Goleadores</p>{scorers.map((p) => <p key={p.player_id} className="text-2xl font-bold">{p.name} ×{p.goals}</p>)}</>}
          {assisters.length > 0 && <><p className="mt-6 text-lg">🅰️ Asistentes</p>{assisters.map((p) => <p key={p.player_id} className="text-2xl font-bold">{p.name} ×{p.assists}</p>)}</>}
        </>
      ),
    }] : []),
    ...(best ? [{
      bg: "bg-surface",
      body: (
        <>
          <p className="text-lg">Mejor nota media</p>
          <p className="text-accent font-mono text-5xl font-bold">{n2(best.avg_score!)}</p>
          {who(best)}
          {worst && <><p className="mt-6 text-sm text-muted">Peor nota media</p><p className="font-mono text-3xl font-bold text-danger">{n2(worst.avg_score!)}</p>{who(worst, 40)}</>}
          {topBadges.length > 0 && <><p className="mt-6 text-sm text-muted">Chapas más repetidas</p>{topBadges.map((b) => <p key={b.label} className={`text-xl ${badgeTone(b.key)}`}><BadgeIcon k={b.key} emoji={b.emoji} label={b.label} className="h-9 w-9" /> {b.label} ×{b.n}</p>)}</>}
        </>
      ),
    }] : []),
    ...(up || down ? [{
      bg: "bg-sunken",
      body: (
        <>
          <p className="text-lg">💶 Valor de mercado</p>
          {up && <><p className="mt-3 text-sm text-muted">▲ Quien más sube</p>{who(up, 48)}<p className="font-mono text-2xl font-bold text-success">+{fmtEur(up.market!.delta)}</p></>}
          {down && <><p className="mt-6 text-sm text-muted">▼ Quien más baja</p>{who(down, 48)}<p className="font-mono text-2xl font-bold text-danger">−{fmtEur(Math.abs(down.market!.delta))}</p></>}
        </>
      ),
    }] : []),
    ...(rajada ? [{
      bg: "bg-sunken",
      body: (
        <>
          <p className="text-lg">La rajada de la jornada</p>
          <RajadaBody r={rajada} />
        </>
      ),
    }] : []),
    {
      bg: "bg-surface",
      body: (
        <>
          <p className={big}>🏁</p>
          <p className="text-2xl font-bold">Eso fue todo</p>
          <Link href={`/partidos/${id}/resumen`} className="btn relative z-10 mt-4">Ver resumen completo</Link>
        </>
      ),
    },
  ];

  const go = (d: number) => setI((v) => Math.min(cards.length - 1, Math.max(0, v + d)));
  const count = cards.length;
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "ArrowRight") setI((v) => Math.min(count - 1, v + 1));
      else if (e.key === "ArrowLeft") setI((v) => Math.max(0, v - 1));
      else if (e.key === "Escape") router.push("/partidos");
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [router, count]);

  const c = cards[i];
  const last = i === cards.length - 1;
  const sign = m.goals_for > m.goals_against ? "✅" : m.goals_for < m.goals_against ? "❌" : "🤝";

  return (
    <div
      className={`fixed inset-0 z-20 mx-auto flex max-w-md flex-col overflow-y-auto text-ink ${c.bg} p-4 pt-[max(1rem,env(safe-area-inset-top))]`}
      onPointerDown={(e) => (x0.current = e.clientX)}
      onPointerUp={(e) => {
        const dx = x0.current == null ? 0 : e.clientX - x0.current;
        x0.current = null;
        if ((e.target as HTMLElement).closest("a,button")) return;
        const r = e.currentTarget.getBoundingClientRect();
        go(Math.abs(dx) > 40 ? (dx < 0 ? 1 : -1) : e.clientX < r.left + r.width / 2 ? -1 : 1);
      }}
    >
      <div className="flex gap-1" aria-hidden>
        {cards.map((_, k) => (
          <span key={k} className={`h-1 flex-1 rounded-full ${k <= i ? "bg-ink" : "bg-line"}`} />
        ))}
      </div>
      <div className="mt-2 flex justify-end">
        <Link href="/partidos" className="min-h-11 content-center px-2 text-2xl" aria-label="Cerrar">×</Link>
      </div>
      <section key={i} aria-live="polite" className="flex flex-1 select-none flex-col items-center justify-center gap-2 text-center font-heading motion-safe:animate-[rise_.25s_ease-out]">
        {c.body}
      </section>
      <div className="sr-only focus-within:not-sr-only flex gap-2">
        <button type="button" onClick={() => go(-1)}>Anterior</button>
        <button type="button" onClick={() => go(1)}>Siguiente</button>
      </div>
      {last && (
        <ShareButton
          title={`vs ${m.opponent}`}
          text={`⚽ RajitAPP ${m.goals_for} – ${m.goals_against} ${m.opponent} ${sign} · ${fmtDate(m.played_on)}`}
          className="btn relative z-10 mt-2 mb-[env(safe-area-inset-bottom)] w-full"
        />
      )}
    </div>
  );
}
