"use client";

import { useOptimistic, useState, useTransition } from "react";
import { REACTIONS, type ReactionKey, type Reactions } from "@/lib/reactions";
import { QUESTION, type MyInterview } from "@/lib/press";
import { answerInterview, reactToNews } from "./actions";

// Reacciones a una noticia: recuentos por emoji y la propia (nunca quién reaccionó).
export function NewsReactions({ id, reactions }: { id: string; reactions: Reactions }) {
  const [mine, setMine] = useOptimistic<ReactionKey | null, ReactionKey | null>(reactions.mine, (_, n) => n);
  const [pending, start] = useTransition();
  const [error, setError] = useState<string | null>(null);
  const react = (k: ReactionKey) => {
    const next = mine === k ? null : k;
    setError(null);
    start(async () => {
      setMine(next);
      const r = await reactToNews(id, next);
      if (!r.ok) setError(r.error);
    });
  };
  return (
    <div className="mt-2">
      <div className="flex flex-wrap gap-1" role="group" aria-label="Reacciones">
        {REACTIONS.map((r) => {
          const n = (reactions.counts?.[r.key] ?? 0) - (reactions.mine === r.key ? 1 : 0) + (mine === r.key ? 1 : 0);
          return (
            <button key={r.key} type="button" aria-label={r.label} aria-pressed={mine === r.key} disabled={pending} onClick={() => react(r.key)}
              className={`inline-flex min-h-11 items-center gap-1 rounded-full px-3 text-sm ${mine === r.key ? "bg-sunken ring-1 ring-line" : ""}`}>
              {r.emoji}{n > 0 && <span className="font-semibold">{n}</span>}
            </button>
          );
        })}
      </div>
      {error && <p role="status" className="mt-1 text-xs text-danger">{error}</p>}
    </div>
  );
}

// Entrevista pendiente: texto plano (React lo escapa), sin edición posterior.
export function InterviewForm({ iv }: { iv: MyInterview }) {
  const [text, setText] = useState("");
  const [pending, start] = useTransition();
  const [msg, setMsg] = useState<string | null>(null);
  const send = (answer: string | null) => start(async () => {
    const r = await answerInterview(iv.id, answer);
    setMsg(r.ok ? (answer === null ? "Sin comentarios." : "Declaración publicada.") : r.error);
  });
  if (msg === "Declaración publicada." || msg === "Sin comentarios.") return <p className="card text-sm" role="status">{msg}</p>;
  return (
    <div className="card border-brand" data-testid="entrevista">
      <p className="text-sm text-accent">Zona mixta · vs {iv.opponent}</p>
      <p className="font-semibold">{QUESTION[iv.question_key]}</p>
      <textarea value={text} onChange={(e) => setText(e.target.value)} maxLength={300} rows={3} aria-label="Tu respuesta"
        className="mt-2 w-full rounded border border-line bg-transparent p-2 text-sm" />
      <p className="text-xs text-muted">{text.length}/300 · no se puede editar · plazo {new Date(iv.deadline).toLocaleString("es-ES", { timeZone: "Europe/Madrid" })}</p>
      <div className="mt-2 flex gap-2">
        <button type="button" className="btn flex-1" disabled={pending || !text.trim()} onClick={() => send(text)}>Publicar declaración</button>
        <button type="button" className="btn-ghost flex-1" disabled={pending} onClick={() => send(null)}>Sin comentarios</button>
      </div>
      {msg && <p role="status" className="mt-1 text-xs text-danger">{msg}</p>}
    </div>
  );
}
