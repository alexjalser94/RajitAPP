import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { ATTR_LABELS } from "@/lib/cards";
import { ActionForm, ConfirmButton } from "../../../ui";
import { cardCampaignSession, createCardCampaign } from "./actions";

type Status = {
  id: string; kind: "initial" | "recalibration"; status: "draft" | "open" | "closed"; min_votes: number; closes_at: string | null;
  targets: { player_id: string; display_name: string; family: string }[];
  short: { player_id: string; attrs: string[] }[] | null;
};
const STATE = { draft: "Borrador", open: "Abierta", closed: "Cerrada" } as const;
const field = "min-h-11 w-full rounded-xl border border-line bg-transparent px-3";

// Campañas de cartas (0112). Nunca se muestra participación ni quién votó; tras cerrar solo qué atributos quedan cortos.
export default async function AdminCartasPage() {
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [{ data, error }, { data: players }] = await Promise.all([
    supabase.rpc("card_campaign_status"),
    supabase.from("players").select("id,display_name").eq("active", true).order("display_name"),
  ]);
  if (error) console.error("card_campaign_status:", error.message);
  const c = data as Status | null;
  const name = new Map(c?.targets.map((t) => [t.player_id, t.display_name]));
  const when = (v: string | null) => (v ? new Date(v).toLocaleString("es-ES", { dateStyle: "long", timeStyle: "short", timeZone: "Europe/Madrid" }) : "sin fecha");
  const closesInput = (
    <label className="block text-sm">Cierre (hora de Madrid)
      <input type="datetime-local" name="closes_at" required className={field} />
    </label>
  );
  return (
    <>
      <header>
        <h1>Cartas</h1>
        <Link href="/admin" className="inline-flex min-h-11 items-center text-sm text-accent underline">Volver a admin</Link>
      </header>
      {!c ? (
        <section className="card space-y-3">
          <h2 className="font-semibold">Nueva campaña de valoración</h2>
          <ActionForm action={createCardCampaign} className="space-y-3">
            <label className="block text-sm">Tipo
              <select name="kind" className={field} defaultValue="initial">
                <option value="initial">Valoración inicial (jugadores sin carta)</option>
                <option value="recalibration">Recalibración (jugadores elegidos)</option>
              </select>
            </label>
            <label className="block text-sm">Mínimo de valoraciones por atributo (3-15)
              <input type="number" name="min_votes" min={3} max={15} defaultValue={5} className={field} />
            </label>
            <label className="block text-sm">Cierre previsto (hora de Madrid, opcional ahora)
              <input type="datetime-local" name="closes_at" className={field} />
            </label>
            <fieldset className="space-y-1 text-sm">
              <legend>Solo para recalibración: jugadores</legend>
              {(players as { id: string; display_name: string }[] | null)?.map((p) => (
                <label key={p.id} className="flex min-h-11 items-center gap-2"><input type="checkbox" name="targets" value={p.id} />{p.display_name}</label>
              ))}
            </fieldset>
            <button className="btn min-h-11 w-full">Crear campaña</button>
          </ActionForm>
        </section>
      ) : (
        <section className="card space-y-3" data-testid="campana">
          <h2 className="font-semibold">{c.kind === "initial" ? "Valoración inicial" : "Recalibración"} · {STATE[c.status]}</h2>
          <p className="text-sm text-muted">Mínimo {c.min_votes} valoraciones por atributo · cierre: {when(c.closes_at)}</p>
          <p className="text-sm">Jugadores a valorar: {c.targets.map((t) => t.display_name).join(", ")}</p>
          {c.status === "draft" && (
            <ActionForm action={cardCampaignSession.bind(null, c.id, "open")} className="space-y-2">
              {closesInput}
              <button className="btn min-h-11 w-full">Abrir campaña</button>
            </ActionForm>
          )}
          {c.status === "open" && (
            <ActionForm action={cardCampaignSession.bind(null, c.id, "close")}>
              <ConfirmButton message="¿Cerrar la campaña? Nadie podrá votar más." className="btn min-h-11 w-full">Cerrar campaña</ConfirmButton>
            </ActionForm>
          )}
          {c.status === "closed" && (
            <>
              {c.short && c.short.length > 0 ? (
                <div className="space-y-1 text-sm">
                  <p className="font-semibold">Atributos por debajo del mínimo</p>
                  <ul className="list-disc pl-5">
                    {c.short.map((s) => <li key={s.player_id}>{name.get(s.player_id) ?? "Jugador"}: {s.attrs.map((a) => ATTR_LABELS[a] ?? a).join(", ")}</li>)}
                  </ul>
                </div>
              ) : <p className="text-sm text-muted">Todos los atributos alcanzan el mínimo.</p>}
              {c.short && c.short.length > 0 && (
                <ActionForm action={cardCampaignSession.bind(null, c.id, "reopen")} className="space-y-2">
                  {closesInput}
                  <button className="btn-ghost min-h-11 w-full">Reabrir solo los jugadores cortos (fase complementaria)</button>
                </ActionForm>
              )}
              <ActionForm action={cardCampaignSession.bind(null, c.id, "publish")}>
                <ConfirmButton message="¿Publicar? Se calculan las cartas y se borran los votos. Solo se puede hacer una vez." className="btn min-h-11 w-full">Publicar cartas</ConfirmButton>
              </ActionForm>
            </>
          )}
          <ActionForm action={cardCampaignSession.bind(null, c.id, "cancel")}>
            <ConfirmButton message="¿Cancelar la campaña? Se borran todos los votos." className="btn-ghost min-h-11 w-full text-danger">Cancelar campaña</ConfirmButton>
          </ActionForm>
        </section>
      )}
    </>
  );
}
