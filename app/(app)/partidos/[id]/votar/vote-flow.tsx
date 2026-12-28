"use client";

import { useEffect, useRef, useState, useSyncExternalStore, useTransition } from "react";
import { AWARDS } from "@/lib/matches";
import { BadgeImg } from "@/lib/badge-icon";
import { positionsText } from "@/lib/positions";
import { rivalTier } from "@/lib/rival";
import { Avatar, TeamCrest } from "../../../../ui";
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
const RIVAL_QUICK = [0, 2, 4, 5, 6, 8, 10];
const RIVAL_LEGEND = [
  ["< 2", "Liga Leyends"],
  ["< 4", "Trozos"],
  ["< 6", "Nuestra Liga"],
  ["< 8", "Chavalitos que Corren"],
  ["≥ 8", "Cantera del Electrocor"],
] as const;
const sectionTitle ="text-base font-bold";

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
            <output htmlFor="score" className="block text-4xl font-extrabold leading-none text-accent">{score.toFixed(1).replace(".", ",")}</output>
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
                      <BadgeImg k={b.key} emoji={b.emoji} className="h-8 w-8" />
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
          maxLength={250}
          rows={3}
          value={comment}
          onChange={(e) => setComment(e.target.value)}
          className="input py-3"
          placeholder="Ej.: Gran partido, cerró bien la banda…"
        />
        <p className="text-right text-xs text-muted">{comment.length}/250</p>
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

type Props = {
  matchId: string;
  voterId: string;
  opponent: string;
  players: Target[];
  coach: Target | null;
  badges: Badge[];
  voterName?: string;
};

// Borrador SOLO en este dispositivo (localStorage): nunca se envía al servidor, para no ligar notas a su autor.
type Draft = { v: 1; savedAt: number; step: number; inList: boolean; ratings: Record<string, Rating>; awards: Partial<Awards>; rival: number | null; team?: number | null; teamComment?: string };
const DRAFT_MAX_AGE = 3 * 24 * 3600 * 1000;
const draftKey = (matchId: string, voterId: string) => `rajit-vote-draft:${matchId}:${voterId}`;
const halfStep = (n: unknown): n is number => typeof n === "number" && Number.isInteger(n * 2);

function clearDraft(key: string) {
  try {
    localStorage.removeItem(key);
  } catch {}
}

// Ante cualquier duda (formato, rangos) devuelve null y descarta el borrador. Si el admin ha quitado a alguien,
// solo se quitan sus notas y premios: el resto se conserva.
function loadDraft(key: string, players: Target[], coach: Target | null, badges: Badge[]): Draft | null {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return null;
    const d = JSON.parse(raw) as Draft;
    const ids = new Set(players.map((p) => p.id));
    const badgeKeys = new Set(badges.map((b) => b.key));
    const valid =
      d?.v === 1 &&
      typeof d.savedAt === "number" && Date.now() - d.savedAt <= DRAFT_MAX_AGE && d.savedAt <= Date.now() + 60000 &&
      Number.isInteger(d.step) && d.step >= 0 &&
      typeof d.inList === "boolean" &&
      (d.rival === null || (halfStep(d.rival) && d.rival >= 0 && d.rival <= 10)) &&
      (d.team == null || (halfStep(d.team) && d.team >= 0 && d.team <= 10)) &&
      (d.teamComment === undefined || (typeof d.teamComment === "string" && d.teamComment.length <= 250)) &&
      d.awards && typeof d.awards === "object" &&
      Object.entries(d.awards).every(([k, id]) => k in AWARDS && typeof id === "string") &&
      d.ratings && typeof d.ratings === "object" &&
      Object.entries(d.ratings).every(([k, r]) => {
        const isCoach = k.startsWith("c:");
        const id = k.slice(2);
        return (
          r?.target_id === id && r.kind === (isCoach ? "coach" : "player") &&
          halfStep(r.score) && r.score >= -2 && r.score <= 10 &&
          typeof r.comment === "string" && r.comment.length <= 250 &&
          Array.isArray(r.badges) && r.badges.length <= (isCoach ? 0 : 3) && new Set(r.badges).size === r.badges.length &&
          r.badges.every((b) => badgeKeys.has(b))
        );
      });
    if (!valid) {
      clearDraft(key);
      return null;
    }
    const total = players.length + (coach ? 1 : 0);
    const awards = Object.fromEntries(Object.entries(d.awards).filter(([, id]) => ids.has(id)));
    return {
      ...d,
      // Con un premio por reponer, de vuelta a premios; si sobran pasos, a la confirmación.
      step: Math.min(d.step, Object.keys(awards).length < Object.keys(AWARDS).length ? total : total + 2),
      ratings: Object.fromEntries(Object.entries(d.ratings).filter(([k, r]) => (k.startsWith("c:") ? coach?.id === r.target_id : ids.has(r.target_id)))),
      awards,
    };
  } catch {
    return null;
  }
}

// Quita el borrador al abrir un partido ya votado (el envío redirige y puede no volver a este componente).
export function ClearVoteDraft({ matchId, voterId }: { matchId: string; voterId: string }) {
  useEffect(() => clearDraft(draftKey(matchId, voterId)), [matchId, voterId]);
  return null;
}

// Solo se monta en cliente: el borrador se lee en el inicializador de useState sin desajuste de hidratación.
export function VoteFlow(props: Props) {
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  return hydrated ? <VoteFlowInner {...props} /> : null;
}

function VoteFlowInner({ matchId, voterId, opponent, players, coach, badges, voterName }: Props) {
  const targets = [...players.map((t) => ({ t, isCoach: false })), ...(coach ? [{ t: coach, isCoach: true }] : [])];
  const storageKey = draftKey(matchId, voterId);
  const [draft] = useState(() => loadDraft(storageKey, players, coach, badges));
  const [restored, setRestored] = useState(draft !== null);
  const [step, setStep] = useState(draft?.step ?? 0);
  const [inList, setInList] = useState(draft?.inList ?? true); // true: lista de pendientes; false: puntuando a targets[step]
  const [ratings, setRatings] = useState<Record<string, Rating>>(draft?.ratings ?? {});
  const [awards, setAwards] = useState<Partial<Awards>>(draft?.awards ?? {});
  const [rival, setRival] = useState<number | null>(draft?.rival ?? null); // null = sin valorar
  const [team, setTeam] = useState<number | null>(draft?.team ?? null);
  const [teamComment, setTeamComment] = useState(draft?.teamComment ?? "");
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();
  const stopSaving = useRef(false);

  useEffect(() => {
    if (stopSaving.current) return;
    const t = setTimeout(() => {
      if (stopSaving.current) return;
      try {
        const d: Draft = { v: 1, savedAt: Date.now(), step, inList, ratings, awards, rival, team, teamComment };
        localStorage.setItem(storageKey, JSON.stringify(d));
      } catch {} // sin almacenamiento: se vota igual, sin guardado
    }, 300);
    return () => clearTimeout(t);
  }, [storageKey, step, inList, ratings, awards, rival, team, teamComment]);

  const restart = () => {
    clearDraft(storageKey);
    setRestored(false);
    setStep(0);
    setInList(true);
    setRatings({});
    setAwards({});
    setRival(null);
    setTeam(null);
    setTeamComment("");
  };

  if (!players.length) return <p className="card">No hay compañeros que puntuar en este partido.</p>;

  const keyOf = (t: Target, isCoach: boolean) => `${isCoach ? "c" : "p"}:${t.id}`;
  const done = targets.filter(({ t, isCoach }) => ratings[keyOf(t, isCoach)]).length;
  const progress = (
    <div>
      {restored && (
        <p className="mb-2 flex items-center justify-between gap-3 text-xs text-muted">
          <span>Hemos recuperado tu votación en curso</span>
          <button type="button" onClick={restart} className="shrink-0 font-semibold text-accent underline">Empezar de cero</button>
        </p>
      )}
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

  // El paso es relativo al número de puntuables: si ha cambiado, no se avanza con notas o premios sin poner.
  if (step < targets.length ? inList : done < targets.length)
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
                    <span className="font-mono font-bold text-accent">{r.score.toFixed(1).replace(".", ",")}</span>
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
        <div className="grid grid-cols-[1fr_2fr] gap-2">
          <button type="button" onClick={() => { setStep(0); setInList(true); }} className="btn-ghost">Atrás</button>
          <button type="button" className="btn" disabled={!awardsDone} onClick={() => setStep(step + 1)}>
            {awardsDone ? "Continuar" : `Falta elegir: ${missingAwards.join(", ")}`}
          </button>
        </div>
      </>
    );

  if (step === targets.length + 1)
    return (
      <>
        {progress}
        <section className="card flex flex-col items-center gap-3 text-center">
          <TeamCrest name={opponent} size={72} />
          <div>
            <h2 className="text-lg font-bold">¿Qué tal el rival?</h2>
            <p className="text-sm text-muted">{opponent} · opcional</p>
          </div>
          <output htmlFor="rival" className="text-4xl font-extrabold leading-none text-accent">{rival === null ? "—" : rival.toFixed(1).replace(".", ",")}</output>
          <p className="text-sm font-semibold text-muted">{rival === null ? "Sin valorar" : rivalTier(rival)}</p>
          <input
            id="rival"
            type="range"
            min={0}
            max={10}
            step={0.5}
            value={rival ?? 5}
            aria-label={`Nota para ${opponent}`}
            aria-valuetext={rival === null ? "Sin valorar" : undefined}
            onChange={(e) => setRival(Number(e.target.value))}
            onPointerDown={() => rival === null && setRival(5)}
            onTouchStart={() => rival === null && setRival(5)}
            onKeyDown={() => rival === null && setRival(5)}
            className="range w-full"
          />
          <div className="flex flex-wrap justify-center gap-2" role="group" aria-label="Nota rápida">
            {RIVAL_QUICK.map((n) => (
              <button key={n} type="button" className="chip min-h-11 min-w-11 justify-center" aria-pressed={rival === n} onClick={() => setRival(n)}>
                {n}
              </button>
            ))}
          </div>
          <button type="button" className="chip" aria-pressed={rival === null} onClick={() => setRival(null)}>
            No valorar
          </button>
          <ul className="w-full text-left text-xs text-muted">
            {RIVAL_LEGEND.map(([range, label]) => (
              <li key={label} className="flex justify-between gap-2 border-t border-[var(--me-border)] py-1 first:border-t-0">
                <span>{label}</span>
                <span className="font-mono">{range}</span>
              </li>
            ))}
          </ul>
          <p className="text-xs text-muted">Tu nota es anónima; solo se muestra la media cuando hay votos suficientes.</p>
        </section>
        <section className="card flex flex-col items-center gap-3 text-center">
          <div>
            <h2 className="text-lg font-bold">Valora a tu equipo</h2>
            <p className="text-sm text-muted">Cómo ha jugado el equipo en general · opcional</p>
          </div>
          <output htmlFor="team" className="text-4xl font-extrabold leading-none text-accent">{team === null ? "—" : team.toFixed(1).replace(".", ",")}</output>
          <input
            id="team"
            type="range"
            min={0}
            max={10}
            step={0.5}
            value={team ?? 5}
            aria-label="Nota para tu equipo"
            aria-valuetext={team === null ? "Sin valorar" : undefined}
            onChange={(e) => setTeam(Number(e.target.value))}
            onPointerDown={() => team === null && setTeam(5)}
            onTouchStart={() => team === null && setTeam(5)}
            onKeyDown={() => team === null && setTeam(5)}
            className="range w-full"
          />
          <div className="flex flex-wrap justify-center gap-2" role="group" aria-label="Nota rápida del equipo">
            {RIVAL_QUICK.map((n) => (
              <button key={n} type="button" className="chip min-h-11 min-w-11 justify-center" aria-pressed={team === n} onClick={() => setTeam(n)}>
                {n}
              </button>
            ))}
          </div>
          <button type="button" className="chip" aria-pressed={team === null} onClick={() => setTeam(null)}>
            No valorar
          </button>
          <label htmlFor="team-comment" className="sr-only">Comentario sobre el equipo</label>
          <textarea
            id="team-comment"
            maxLength={250}
            rows={3}
            value={teamComment}
            onChange={(e) => setTeamComment(e.target.value)}
            className="input w-full py-3 text-left"
            placeholder="Comentario sobre el equipo (opcional)"
          />
          <p className="w-full text-right text-xs text-muted">{teamComment.length}/250</p>
        </section>
        <div className="grid grid-cols-[1fr_2fr] gap-2">
          <button type="button" onClick={() => setStep(targets.length)} className="btn-ghost">Atrás</button>
          <button type="button" className="btn" onClick={() => setStep(step + 1)}>Continuar</button>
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
                  {t.name} {isCoach && "(DT)"} {r.badges.map((k) => <BadgeImg key={k} k={k} emoji={badge(k)} className="h-5 w-5 align-middle" />)}
                </span>
                <span className="font-mono font-bold text-accent">{r.score.toFixed(1).replace(".", ",")}</span>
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
      <p className="card flex items-center justify-between gap-3 text-sm">
        <span>
          Rival ({opponent}): <strong>{rival === null ? "Sin valorar" : rival.toFixed(1).replace(".", ",")}</strong>
          {rival !== null && <> · {rivalTier(rival)}</>}
        </span>
        <button type="button" onClick={() => setStep(targets.length + 1)} className="min-h-11 shrink-0 font-semibold text-accent underline">Cambiar</button>
      </p>
      <p className="card flex items-center justify-between gap-3 text-sm">
        <span>
          Tu equipo: <strong>{team === null ? "Sin valorar" : team.toFixed(1).replace(".", ",")}</strong>
          {teamComment.trim() && <> · con comentario</>}
        </span>
        <button type="button" onClick={() => setStep(targets.length + 1)} className="min-h-11 shrink-0 font-semibold text-accent underline">Cambiar</button>
      </p>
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
              const res = await submitBallot(matchId, Object.values(ratings), awards as Awards, rival, team, teamComment);
              if (res?.error) setError(res.error);
              else {
                stopSaving.current = true;
                clearDraft(storageKey);
              }
            })
          }
        >
          {pending ? "Enviando…" : "Confirmar voto"}
        </button>
      </div>
    </>
  );
}
