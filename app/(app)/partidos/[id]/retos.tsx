import type { SupabaseClient } from "@supabase/supabase-js";
import { fmtEur } from "@/lib/market";
import { PENDING_LABEL, STATE_LABEL, modalityLabel, type MatchChallenges } from "@/lib/challenges";
import { ActionForm } from "../../../ui";
import { challengeRespond, challengeSend, challengeWithdraw } from "./actions";
import { RetoForm } from "./reto-form";

// Popularidad y desgraciados miden sí/no (MVP, ÑVP); el resto, cifras.
const metric = (modality: string, v: number) =>
  modality === "popularidad" || modality === "desgraciados" ? (v ? "sí" : "no") : Number(v).toLocaleString("es-ES");

// Retos del partido (0090). Solo agregados por reto: nunca papeletas, recuentos ni votantes.
export async function Retos({ supabase, matchId, cancelled }: { supabase: SupabaseClient; matchId: string; cancelled: boolean }) {
  const { data, error } = await supabase.rpc("match_challenges", { p_match: matchId });
  const c = data as MatchChallenges | null;
  if (error) return <section id="retos" className="card text-sm text-muted">No se pudieron cargar los retos.</section>;
  if (!c) return null;
  if (!c.accepted.length && !c.pending.length && (cancelled || !c.can_challenge)) return null;
  return (
    <section id="retos" className="card space-y-3">
      <h2 className="font-semibold">Retos</h2>
      {c.pending.map((p) => (
        <div key={p.id} className="rounded-[var(--me-radius-sm)] border border-line p-3 text-sm" data-testid="reto-pendiente">
          <p>
            {p.incoming ? <><strong>{p.sender_name}</strong> te reta</> : <>Retas a <strong>{p.receiver_name}</strong></>}
            {" · "}{modalityLabel(p.modality)} · {fmtEur(p.stake)}
          </p>
          {p.status !== "pending" ? (
            <p className="mt-1 text-muted">{PENDING_LABEL[p.status]}</p>
          ) : p.incoming ? (
            <div className="mt-2 flex gap-2">
              <ActionForm action={challengeRespond.bind(null, matchId, p.id, true)} className="flex-1"><button className="btn min-h-11 w-full">Aceptar</button></ActionForm>
              <ActionForm action={challengeRespond.bind(null, matchId, p.id, false)} className="flex-1"><button className="btn btn-ghost min-h-11 w-full">Rechazar</button></ActionForm>
            </div>
          ) : (
            <ActionForm action={challengeWithdraw.bind(null, matchId, p.id)} className="mt-2"><button className="btn btn-ghost min-h-11 w-full">Retirar reto</button></ActionForm>
          )}
        </div>
      ))}
      {c.accepted.map((a) => (
        <div key={a.id} className="rounded-[var(--me-radius-sm)] border border-line p-3 text-sm" data-testid="reto-aceptado">
          <p className="font-semibold">{a.sender_name} vs {a.receiver_name}</p>
          <p className="text-muted">{modalityLabel(a.modality)} · {fmtEur(a.stake)}</p>
          <p className="mt-1">
            {a.state === "win"
              ? `Gana ${a.winner_id === a.sender_id ? a.sender_name : a.receiver_name}: ${fmtEur(a.stake)} de valor de mercado`
              : STATE_LABEL[a.state]}
          </p>
          {a.state !== "pending_result" && a.metric_a != null && a.metric_b != null && (
            <p className="text-xs text-muted">{a.sender_name} {metric(a.modality, a.metric_a)} · {a.receiver_name} {metric(a.modality, a.metric_b)}</p>
          )}
        </div>
      ))}
      {!cancelled && c.can_challenge && (
        c.rivals.length ? (
          <details>
            <summary className="btn min-h-11 w-full cursor-pointer text-center">Retar</summary>
            <RetoForm action={challengeSend.bind(null, matchId)} rivals={c.rivals} />
          </details>
        ) : <p className="text-sm text-muted">No hay rivales disponibles para retar ahora mismo.</p>
      )}
    </section>
  );
}
