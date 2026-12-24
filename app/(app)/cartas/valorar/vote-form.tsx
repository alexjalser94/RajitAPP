"use client";

import Link from "next/link";
import { useEffect, useState, useSyncExternalStore, useTransition } from "react";
import { clearLegacyDrafts, draftKey } from "@/lib/card-drafts";
import { ATTR_LABELS, FIELD_ATTRS, GK_ATTRS, voteReady, type VoteDraft } from "@/lib/cards";
import { submitCardVote } from "./actions";

export type VoteTarget = { player_id: string; display_name: string; family: "field" | "gk"; position: string; done: boolean };

const noop = () => () => {};

// El borrador vive SOLO en este dispositivo (localStorage); el servidor recibe únicamente el envío definitivo.
function loadDraft(k: string): VoteDraft {
  try {
    const raw = JSON.parse(localStorage.getItem(k) ?? "{}");
    return raw && typeof raw === "object" ? raw : {};
  } catch {
    return {};
  }
}

function TargetForm({ player, campaign, t, index, total, onSent }: { player: string; campaign: string; t: VoteTarget; index: number; total: number; onSent: () => void }) {
  const k = draftKey(player, campaign, t.player_id);
  const [draft, setDraft] = useState<VoteDraft>(() => loadDraft(k));
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();
  const attrs = t.family === "gk" ? GK_ATTRS : FIELD_ATTRS;
  const set = (a: string, v: number | null | undefined) => {
    const next = { ...draft };
    if (v === undefined) delete next[a]; else next[a] = v;
    setDraft(next);
    try { localStorage.setItem(k, JSON.stringify(next)); } catch (e) { console.error("borrador no guardado:", e); }
  };
  const send = () => start(async () => {
    setError(null);
    const r = await submitCardVote(campaign, t.player_id, t.family, draft);
    if (r?.error && !/Ya valoraste/.test(r.error)) { setError(r.error); return; }
    try { localStorage.removeItem(k); } catch { /* sin acceso al almacenamiento */ }
    onSent();
  });
  return (
    <section className="card space-y-3" data-testid="valorar-jugador">
      <h2 className="font-semibold">Jugador {index} de {total}: {t.display_name} <span className="text-sm font-normal text-muted">({t.position})</span></h2>
      <ul className="space-y-3">
        {attrs.map((a) => {
          const v = draft[a];
          return (
            <li key={a} className="space-y-1">
              <label htmlFor={`${t.player_id}-${a}`} className="flex items-baseline justify-between text-sm font-semibold">
                <span>{ATTR_LABELS[a]} ({a})</span>
                <span className="font-mono">{v === undefined ? "sin elegir" : v === null ? "No tengo criterio" : v}</span>
              </label>
              {typeof v === "number" && (
                <input id={`${t.player_id}-${a}`} type="range" min={0} max={99} step={1} value={v} className="h-11 w-full"
                  onChange={(e) => set(a, Number(e.target.value))} />
              )}
              <div className="flex flex-wrap gap-2">
                <button type="button" className="btn-ghost min-h-11 text-sm" aria-pressed={typeof v === "number"}
                  onClick={() => set(a, typeof v === "number" ? v : 50)}>Puntuar</button>
                <button type="button" className="btn-ghost min-h-11 text-sm" aria-pressed={v === null}
                  onClick={() => set(a, null)}>No tengo criterio</button>
              </div>
            </li>
          );
        })}
      </ul>
      <p className="text-xs text-muted">El envío es definitivo y no se puede cambiar después. Tu borrador se guarda solo en este dispositivo.</p>
      {error && <p role="alert" className="text-sm font-semibold text-danger">{error}</p>}
      <button type="button" className="btn min-h-11 w-full" disabled={pending || !voteReady(draft, t.family)} onClick={send}>
        {pending ? "Enviando…" : "Guardar y siguiente"}
      </button>
    </section>
  );
}

export function VoteForm({ player, campaign, closesAt, complementary, targets }: { player: string; campaign: string; closesAt: string; complementary: boolean; targets: VoteTarget[] }) {
  const mounted = useSyncExternalStore(noop, () => true, () => false);
  const [sent, setSent] = useState<string[]>([]);
  const todo = targets.filter((t) => !t.done && !sent.includes(t.player_id));
  const total = targets.length;
  const closes = new Date(closesAt).toLocaleString("es-ES", { dateStyle: "long", timeStyle: "short", timeZone: "Europe/Madrid" });
  useEffect(() => {
    try { clearLegacyDrafts(localStorage); } catch { /* sin acceso al almacenamiento */ }
  }, []);
  if (!mounted) return <p className="text-sm text-muted">Cargando…</p>;
  if (todo.length === 0) {
    return (
      <section className="card space-y-2" role="status">
        <p className="font-semibold">Has valorado a todos tus compañeros. ¡Gracias!</p>
        <Link href="/perfil/cartas" className="inline-flex min-h-11 items-center text-sm text-accent underline">Ir a mis cartas</Link>
      </section>
    );
  }
  return (
    <>
      <p className="text-sm text-muted">
        {complementary ? "Fase complementaria: solo faltan algunos jugadores. " : ""}Puedes valorar hasta el {closes}. Sin criterio, di «No tengo criterio».
      </p>
      <TargetForm player={player} key={todo[0].player_id} campaign={campaign} t={todo[0]} index={total - todo.length + 1} total={total}
        onSent={() => setSent((s) => [...s, todo[0].player_id])} />
    </>
  );
}
