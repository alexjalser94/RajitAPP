import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { GALA_STATUS, awardDef, type AwardItem, type GalaState, type Person } from "@/lib/museum";
import { ActionForm, ConfirmButton } from "../../../ui";
import { AwardCard, avatarPaths } from "../award-card";
import { galaAction, revealAward, voteGala } from "../actions";
import { GalaPoll } from "./gala-poll";

type Candidates = {
  season_id: number;
  closes_at: string;
  can_vote: boolean;
  awards: { key: string; voted: boolean }[];
  candidates: Person[];
};

// Gala del vestuario (0101): votación (voto definitivo y anónimo) y modo presentador. Solo se ven ganadores revelados.
export default async function GalaPage() {
  const { supabase, player } = await requireMember();
  const [{ data: cand }, { data: st }] = await Promise.all([supabase.rpc("gala_candidates"), supabase.rpc("gala_state")]);
  const c = cand as Candidates | null;
  const s = st as GalaState | null;
  const items = s?.items ?? [];
  const urls = await signAvatars(supabase, avatarPaths(items));
  const current = items.find((i) => i.key === s?.current);
  const pending = items.filter((i) => !i.revealed);
  return (
    <>
      <Link href="/museo" className="inline-flex min-h-11 items-center text-sm text-muted">← Museo</Link>
      <h1>Gala del vestuario {s?.label ?? ""}</h1>
      {!s && <p className="card text-muted">No hay ninguna gala programada.</p>}
      {s && <p className="text-sm text-muted">{GALA_STATUS[s.status]}</p>}

      {c && (
        <section className="space-y-2">
          <h2 className="font-semibold">Vota</h2>
          <p className="text-xs text-muted">
            Voto anónimo y definitivo: no se puede cambiar. Cierra el {new Date(c.closes_at).toLocaleString("es-ES", { timeZone: "Europe/Madrid", dateStyle: "medium", timeStyle: "short" })}.
            Con menos de 5 votos el premio queda desierto.
          </p>
          {!c.can_vote && <p className="card text-sm text-muted">Solo votan quienes participaron en la temporada.</p>}
          {c.can_vote && c.awards.map((a) => {
            const def = awardDef(a.key);
            return (
              <article key={a.key} className="card space-y-2" data-testid={`gala-vote-${a.key}`}>
                <p className="font-semibold"><span aria-hidden>{def.emoji}</span> {def.label}</p>
                <p className="text-sm text-muted">{def.question}</p>
                {a.voted ? (
                  <p className="text-sm text-accent">Ya has votado.</p>
                ) : (
                  <ActionForm action={voteGala.bind(null, a.key)} className="flex gap-2">
                    <select name="target" required defaultValue="" className="input min-w-0 flex-1">
                      <option value="" disabled>Elige</option>
                      {c.candidates.map((p) => <option key={p.player_id} value={p.player_id}>{p.display_name}</option>)}
                    </select>
                    <ConfirmButton message="Tu voto no se puede cambiar. ¿Confirmas?" className="btn">Votar</ConfirmButton>
                  </ActionForm>
                )}
              </article>
            );
          })}
        </section>
      )}

      {s && (s.status === "live" || s.status === "ready" || s.status === "finished") && (
        <section className="space-y-2">
          {s.status === "live" && <GalaPoll signature={`${s.current ?? ""}`} />}
          {current && (
            <div className="space-y-2" data-testid="gala-actual">
              <h2 className="font-semibold">Último premio</h2>
              <AwardCard item={current} urls={urls} />
            </div>
          )}
          {player.is_admin && s.status === "ready" && (
            <ActionForm action={galaAction.bind(null, s.season_id, "start")}><button className="btn w-full">Empezar la gala</button></ActionForm>
          )}
          {player.is_admin && s.status === "live" && (
            <>
              {pending[0] && (
                <ActionForm action={revealAward.bind(null, pending[0].key)}>
                  <button className="btn w-full">Abrir el sobre: {awardDef(pending[0].key).label}</button>
                </ActionForm>
              )}
              <ActionForm action={galaAction.bind(null, s.season_id, "finish")}>
                <ConfirmButton message="Se revelará todo lo pendiente. ¿Terminar la gala?" className="btn-ghost w-full">Terminar la gala</ConfirmButton>
              </ActionForm>
            </>
          )}
          <h2 className="font-semibold">Premios</h2>
          {items.map((i: AwardItem) => <AwardCard key={i.key} item={i} urls={urls} />)}
        </section>
      )}
    </>
  );
}
