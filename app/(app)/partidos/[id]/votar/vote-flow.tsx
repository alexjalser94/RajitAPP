"use client";

import { useState, useTransition } from "react";
import { AWARDS } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { rivalTier } from "@/lib/rival";
import { Avatar } from "../../../../ui";
import { submitBallot, type Awards, type Rating } from "./actions";

export type Target = { id: string; name: string; positions: string[]; avatarUrl?: string };
export type Badge = { key: string; label: string; emoji: string; kind: "positive" | "negative" };

const MARKS = [
  [-2, "Deja el fútbol"],
  [1, "Desastre"],
  [5, "Cumplidor"],
  [7.5, "Notable"],
  [10, "Balón de Oro"],
] as const;

const tierOf = (score: number) => [...MARKS].reverse().find(([v]) => score >= v)?.[1] ?? MARKS[0][1];
const sectionTitle = "text-base font-bold";

function RatingStep({
  target,
  isCoach,
  badges,
  voterName,
  initial,
  onSave,
  onBack,
}: {
  target: Target;
  isCoach: boolean;
  badges: Badge[];
  voterName?: string;
  initial?: Rating;
  onSave: (r: Rating) => void;
  onBack?: () => void;
}) {
  const [score, setScore] = useState(initial?.score ?? 5);
  const [sel, setSel] = useState<string[]>(initial?.badges ?? []);
  const toggle = (k: string) => setSel((s) => (s.includes(k) ? s.filter((x) => x !== k) : s.length < 3 ? [...s, k] : s));
  const [comment, setComment] = useState(initial?.comment ?? "");

  return (
    <div className="flex flex-col gap-4">
      <header className="card flex items-center gap-3 !py-3">
        <Avatar url={target.avatarUrl} name={target.name} size={48} square />
        <div className="min-w-0">
          <h2 className="truncate text-lg font-bold leading-tight">
            {target.name} {isCoach && <span className="text-sm text-muted">(DT)</span>}
          </h2>
          <p className="mt-0.5 truncate text-xs text-muted">
            {isCoach ? "DT" : positionsText(target.positions)}
            {voterName && <> • Votando como <span className="text-accent">{voterName}</span></>}
          </p>
        </div>
      </header>

      <section className="card">
        <div className="mb-1 flex items-end justify-between gap-3">
          <label htmlFor="score" className={sectionTitle}>Puntuación del partido</label>
          <div className="text-right">
            <output htmlFor="score" className="block text-4xl font-extrabold leading-none text-accent">{score.toFixed(1)}</output>
            <span className="text-xs font-semibold text-muted">{tierOf(score)}</span>
          </div>
        </div>
        <input
          id="score"
          type="range"
          min={-2}
          max={10}
          step={0.5}
          value={score}
          onChange={(e) => setScore(Number(e.target.value))}
          className="range"
        />
        <div aria-hidden className="relative h-10 text-[10px] leading-tight text-muted">
          {MARKS.map(([v, l], i) => {
            const pct = ((v + 2) / 12) * 100;
            const edge = i === 0 ? "0%" : i === MARKS.length - 1 ? "-100%" : "-50%";
            return (
              <span
                key={v}
                className={`absolute top-0 flex w-14 flex-col ${i === 0 ? "items-start text-left" : i === MARKS.length - 1 ? "items-end text-right" : "items-center text-center"}`}
                style={{ left: `${pct}%`, transform: `translateX(${edge})` }}
              >
                <span className="text-xs font-bold text-ink">{v}</span>
                {l}
              </span>
            );
          })}
        </div>
      </section>

      {!isCoach && (
        <section className="card">
          <div className="mb-3 flex items-baseline justify-between gap-2">
            <h3 className={sectionTitle}>Chapas del partido</h3>
            <span className={`text-xs font-semibold ${sel.length >= 3 ? "text-accent" : "text-muted"}`}>
              {sel.length >= 3 ? "Máx. 3 chapas" : `${sel.length} de 3`}
            </span>
          </div>
          {(["positive", "negative"] as const).map((kind) => {
            return (
              <div key={kind} className="mb-4 last:mb-0" role="group" aria-label={kind === "positive" ? "Positivas" : "Negativas"}>
                <p className={`eyebrow mb-2 border-b border-[var(--me-border)] pb-1 ${kind === "positive" ? "text-success" : "text-danger"}`}>
                  {kind === "positive" ? "Positivas" : "Negativas (mala actuación)"}
                </p>
                <div className="chip-grid">
                {badges
                  .filter((b) => b.kind === kind)
                  .map((b) => (
                    <button
                      key={b.key}
                      type="button"
                      className="chip justify-start disabled:opacity-40"
                      aria-pressed={sel.includes(b.key)}
                      disabled={!sel.includes(b.key) && sel.length >= 3}
                      onClick={() => toggle(b.key)}
                    >
                      <span aria-hidden>{b.emoji}</span>
                      <span className="min-w-0 flex-1 text-left leading-tight">{b.label}</span>
                      {sel.includes(b.key) && <span aria-hidden className="text-accent">✓</span>}
                    </button>
                  ))}
                </div>
              </div>
            );
          })}
        </section>
      )}

      <section className="card">
        <label htmlFor="comment" className={`${sectionTitle} mb-2 block`}>Comentario (opcional)</label>
        <textarea
          id="comment"
          maxLength={280}
          rows={3}
          value={comment}
          onChange={(e) => setComment(e.target.value)}
          className="input py-3"
          placeholder="Ej.: Gran partido, cerró bien la banda…"
        />
        <p className="text-right text-xs text-muted">{comment.length}/280</p>
      </section>

      <div className="grid gap-2" style={{ gridTemplateColumns: onBack ? "1fr 2fr" : "1fr" }}>
        {onBack && <button type="button" onClick={onBack} className="btn-ghost">Atrás</button>}
        <button
          type="button"
          className="btn"
          onClick={() =>
            onSave({
              target_id: target.id,
              kind: isCoach ? "coach" : "player",
              score,
              comment,
              badges: isCoach ? [] : sel,
            })
          }
        >
          Guardar valoración
        </button>
      </div>
    </div>
  );
}

export function VoteFlow({
  matchId,
  opponent,
  players,
  coach,
  badges,
  voterName,
}: {
  matchId: string;
  opponent: string;
  players: Target[];
  coach: Target | null;
  badges: Badge[];
  voterName?: string;
}) {
  const targets = [...players.map((t) => ({ t, isCoach: false })), ...(coach ? [{ t: coach, isCoach: true }] : [])];
  const [step, setStep] = useState(0);
  const [inList, setInList] = useState(true); // true: lista de pendientes; false: puntuando a targets[step]
  const [ratings, setRatings] = useState<Record<string, Rating>>({});
  const [awards, setAwards] = useState<Partial<Awards>>({});
  const [rival, setRival] = useState<number | null>(null); // null = sin valorar
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();

  if (!players.length) return <p className="card">No hay compañeros que puntuar en este partido.</p>;

  const keyOf = (t: Target, isCoach: boolean) => `${isCoach ? "c" : "p"}:${t.id}`;
  const done = targets.filter(({ t, isCoach }) => ratings[keyOf(t, isCoach)]).length;
  const progress = (
    <div>
      <p className="flex items-baseline justify-between text-sm text-muted">
        <span className="min-w-0 truncate">vs {opponent}</span>
        <span className="shrink-0 font-semibold">{done} de {targets.length} valorados</span>
      </p>
      <div role="progressbar" aria-label="Valoraciones completadas" aria-valuemin={0} aria-valuemax={targets.length} aria-valuenow={done} className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-[var(--me-border)]">
        <div className="h-full rounded-full bg-[var(--me-brand)] transition-[width]" style={{ width: `${targets.length ? (done / targets.length) * 100 : 0}%` }} />
      </div>
    </div>
  );
  const edit = (i: number) => {
    setStep(i);
    setInList(false);
  };

  if (step < targets.length && inList)
    return (
      <>
        {progress}
        <h2 className="text-lg font-bold">¿A quién valoras?</h2>
        <ul className="flex flex-col gap-3">
          {targets.map(({ t, isCoach }, i) => {
            const r = ratings[keyOf(t, isCoach)];
            return (
              <li key={keyOf(t, isCoach)}>
                <button type="button" onClick={() => edit(i)} className="card flex min-h-14 w-full items-center gap-3 text-left">
                  <Avatar url={t.avatarUrl} name={t.name} size={40} square />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-semibold">
                      {t.name} {isCoach && <span className="text-sm text-muted">(DT)</span>}
                    </span>
                    <span className="eyebrow text-muted">{isCoach ? "DT" : positionsText(t.positions)}</span>
                  </span>
                  {r ? (
                    <span className="font-mono font-bold text-accent">{r.score.toFixed(1)}</span>
                  ) : (
                    <span className="text-sm font-semibold text-muted">Pendiente</span>
                  )}
                </button>
              </li>
            );
          })}
        </ul>
        <button type="button" className="btn" disabled={done < targets.length} onClick={() => setStep(targets.length)}>
          {done < targets.length ? `Faltan ${targets.length - done} por valorar` : "Continuar a premios"}
        </button>
      </>
    );

  if (step < targets.length) {
    const { t, isCoach } = targets[step];
    const key = keyOf(t, isCoach);
    return (
      <>
        {progress}
        <RatingStep
          key={key}
          target={t}
          isCoach={isCoach}
          badges={badges}
          voterName={voterName}
          initial={ratings[key]}
          onBack={() => setInList(true)}
          onSave={(r) => {
            setRatings((s) => ({ ...s, [key]: r }));
            setInList(true);
          }}
        />
      </>
    );
  }

  const missingAwards = (Object.keys(AWARDS) as (keyof Awards)[]).filter((k) => !awards[k]).map((k) => AWARDS[k]);
  const awardsDone = missingAwards.length === 0;

  if (step === targets.length)
    return (
      <>
        {progress}
        <h2 className="text-lg font-bold">Premios del partido</h2>
        {(Object.keys(AWARDS) as (keyof Awards)[]).map((k) => (
          <section key={k} className="card">
            <h3 className={`mb-3 ${sectionTitle}`}>{AWARDS[k]}</h3>
            <div className="flex flex-wrap gap-2" role="group" aria-label={AWARDS[k]}>
              {players.map((p) => (
                <button key={p.id} type="button" className="chip" aria-pressed={awards[k] === p.id} onClick={() => setAwards((s) => ({ ...s, [k]: p.id }))}>
                  {p.name}
                </button>
              ))}
            </div>
          </section>
        ))}
        <section className="card">
          <div className="mb-2 flex items-baseline justify-between">
            <label htmlFor="rival" className={sectionTitle}>Valora al rival ({opponent}) · opcional</label>
            <output htmlFor="rival" className="text-2xl font-extrabold text-accent">{rival === null ? "—" : rival.toFixed(1)}</output>
          </div>
          <input
            id="rival"
            type="range"
            min={0}
            max={10}
            step={0.5}
            value={rival ?? 5}
            aria-valuetext={rival === null ? "Sin valorar" : undefined}
            onChange={(e) => setRival(Number(e.target.value))}
            onPointerDown={() => rival === null && setRival(5)}
            onTouchStart={() => rival === null && setRival(5)}
            onKeyDown={() => rival === null && setRival(5)}
            className="range"
          />
          <p className="mt-1 text-sm text-muted">{rival === null ? "Sin valorar" : rivalTier(rival)}</p>
          <button type="button" className="chip mt-2" aria-pressed={rival === null} onClick={() => setRival(null)}>
            No valorar
          </button>
        </section>
        <div className="grid grid-cols-[1fr_2fr] gap-2">
          <button type="button" onClick={() => { setStep(0); setInList(true); }} className="btn-ghost">Atrás</button>
          <button type="button" className="btn" disabled={!awardsDone} onClick={() => setStep(step + 1)}>
            {awardsDone ? "Continuar" : `Falta elegir: ${missingAwards.join(", ")}`}
          </button>
        </div>
      </>
    );

  const name = (id?: string) => players.find((p) => p.id === id)?.name;
  const badge = (k: string) => badges.find((b) => b.key === k)?.emoji ?? "";

  return (
    <>
      {progress}
      <h2 className="text-lg font-bold">Confirma tu voto</h2>
      <ul className="card flex flex-col divide-y divide-[var(--me-border)]">
        {targets.map(({ t, isCoach }, i) => {
          const r = ratings[`${isCoach ? "c" : "p"}:${t.id}`];
          return (
            <li key={t.id + isCoach}>
              <button type="button" onClick={() => edit(i)} className="flex min-h-11 w-full items-center justify-between gap-3 text-left">
                <span>
                  {t.name} {isCoach && "(DT)"} {r.badges.map(badge).join(" ")}
                </span>
                <span className="font-mono font-bold text-accent">{r.score.toFixed(1)}</span>
              </button>
            </li>
          );
        })}
      </ul>
      <ul className="card flex flex-col gap-2 text-sm">
        {(Object.keys(AWARDS) as (keyof Awards)[]).map((k) => (
          <li key={k}>
            {AWARDS[k]}: <strong>{name(awards[k])}</strong>
          </li>
        ))}
      </ul>
      {rival !== null && (
        <p className="card text-sm">
          Rival ({opponent}): <strong>{rival.toFixed(1)}</strong> · {rivalTier(rival)}
        </p>
      )}
      {error && <p role="alert" className="text-sm text-danger font-semibold">{error}</p>}
      <div className="grid grid-cols-[1fr_2fr] gap-2">
        <button type="button" onClick={() => setStep(step - 1)} className="btn-ghost" disabled={pending}>Atrás</button>
        <button
          type="button"
          className="btn"
          disabled={pending}
          onClick={() =>
            startTransition(async () => {
              setError("");
              const res = await submitBallot(matchId, Object.values(ratings), awards as Awards, rival);
              if (res?.error) setError(res.error);
            })
          }
        >
          {pending ? "Enviando…" : "Confirmar voto"}
        </button>
      </div>
    </>
  );
}
