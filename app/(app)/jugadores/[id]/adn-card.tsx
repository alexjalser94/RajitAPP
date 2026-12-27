import Link from "next/link";
import type { requireMember } from "@/lib/session";
import { adnEvidence, ADN_FAMILIES, type AdnArchetype, type AdnCut, type PlayerAdn } from "@/lib/adn";
import { fmtDate } from "@/lib/matches";

type Supabase = Awaited<ReturnType<typeof requireMember>>["supabase"];

// ADN futbolístico de un jugador (0163): solo lo publicado en cada corte.
export async function AdnCard({ supabase, playerId, catalogLink = true }: { supabase: Supabase; playerId: string; catalogLink?: boolean }) {
  const [adn, cat, bd, sl] = await Promise.all([
    supabase.rpc("player_adn", { p_player: playerId }),
    supabase.rpc("adn_catalog"),
    supabase.from("badges").select("key,label"),
    supabase.rpc("season_list"),
  ]);
  for (const [name, r] of [["player_adn", adn], ["adn_catalog", cat], ["badges", bd], ["season_list", sl]] as const)
    if (r.error) console.error(name, r.error.message);
  const data = adn.data as PlayerAdn | null;
  const types = new Map(((cat.data ?? []) as AdnArchetype[]).map((a) => [a.id, a]));
  const badges = Object.fromEntries(((bd.data ?? []) as { key: string; label: string }[]).map((b) => [b.key, b.label]));
  const season = new Map(((sl.data ?? []) as { id: number; label: string }[]).map((s) => [s.id, s.label]));
  const cur = data?.current ?? null;
  const ref = data?.reference ?? null;
  const shown: AdnCut | null = ref ?? cur;
  const when = (c: AdnCut) => `${season.get(c.season_id) ?? "Temporada"} · tras ${c.upto} partidos · ${fmtDate(c.published_at.slice(0, 10))}`;

  const identity = (title: string, id: string | null, score: number | null) => {
    const a = id ? types.get(id) : undefined;
    return a && (
      <div>
        <p className="text-xs font-semibold uppercase tracking-wide text-muted">{title}</p>
        <p className="font-semibold"><span aria-hidden>{a.emoji} </span>ADN: {a.name}</p>
        <p className="text-sm">{a.phrase}</p>
        <p className="text-xs text-muted">{ADN_FAMILIES[a.family]}{score != null && ` · Compatibilidad ${score}/100`}</p>
      </div>
    );
  };

  return (
    <section className="card space-y-2" data-testid="adn-jugador">
      <h2 className="font-semibold">ADN futbolístico</h2>
      {adn.error || cat.error ? (
        <p className="text-sm text-muted" role="alert">No se ha podido cargar el ADN. Inténtalo de nuevo.</p>
      ) : (
        <>
          {cur && <p className="text-xs text-muted">{cur.archived ? "Archivado · " : ""}{when(cur)}</p>}
          {(!cur || cur.state === "evaluacion") && <p className="text-sm font-semibold">En evaluación</p>}
          {(!cur || cur.state === "evaluacion") && <p className="text-xs text-muted">Todavía no hay muestra suficiente: hacen falta 5 partidos con nota.</p>}
          {cur?.state === "sin_dominante" && <p className="text-sm font-semibold">Sin arquetipo dominante</p>}
          {cur?.state === "desactualizado" && <p className="text-sm text-danger">Pendiente de actualización: faltan datos del último corte.</p>}
          {ref && <p className="text-sm">Histórico de referencia ({when(ref)}):</p>}
          {shown && identity("Principal", shown.primary_id, shown.primary_score)}
          {shown && identity("Secundario", shown.secondary_id, shown.secondary_score)}
          {!!cur?.evidence?.length && !!cur.primary_id && (
            <>
              <h3 className="text-sm font-semibold">Qué lo define</h3>
              <dl className="grid grid-cols-[1fr_auto] gap-x-3 text-sm">
                {cur.evidence.map((e) => {
                  const [label, value] = adnEvidence(e, badges);
                  return [<dt key={`${e.m}-t`}>{label}</dt>, <dd key={`${e.m}-d`} className="text-right font-mono">{value}</dd>];
                })}
              </dl>
            </>
          )}
          {shown?.primary_id && <p className="text-xs text-muted">La compatibilidad mide cuánto encaja con las reglas de ese ADN: no es una nota ni un porcentaje de talento.</p>}
          {!!data?.history.length && (
            <details>
              <summary className="min-h-11 content-center font-semibold">Ver evolución</summary>
              <ol className="space-y-1 text-sm">
                {data.history.map((h) => {
                  const a = h.primary_id ? types.get(h.primary_id) : undefined;
                  return (
                    <li key={`${h.season_id}-${h.upto}`}>
                      <span className="block text-xs text-muted">{when(h)}</span>
                      {a ? `ADN: ${a.name}${h.primary_score != null ? ` · ${h.primary_score}/100` : ""}` : h.state === "sin_dominante" ? "Sin arquetipo dominante" : "En evaluación"}
                    </li>
                  );
                })}
              </ol>
            </details>
          )}
        </>
      )}
      {catalogLink && <Link href="/vestuario/adn" className="inline-flex min-h-11 items-center text-sm text-accent underline">ADN de la plantilla</Link>}
    </section>
  );
}
