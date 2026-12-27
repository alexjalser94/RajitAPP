import Link from "next/link";
import { requireMember } from "@/lib/session";
import { ADN_FAMILIES, type AdnArchetype, type TeamAdn } from "@/lib/adn";
import { fmtDate } from "@/lib/matches";
import { AdnCard } from "../../jugadores/[id]/adn-card";

// ADN colectivo (0163): recuentos de principales consolidados y catálogo, sin nombres ni ranking.
export default async function AdnPage({ searchParams }: PageProps<"/vestuario/adn">) {
  const sp = await searchParams;
  const { supabase, player: me } = await requireMember();
  const { data: seasonRows, error: seasonError } = await supabase.rpc("season_list");
  if (seasonError) console.error("season_list", seasonError.message);
  const seasons = (seasonRows ?? []) as { id: number; label: string; is_current: boolean }[];
  const season = (seasons.find((s) => String(s.id) === sp.t) ?? seasons.find((s) => s.is_current))?.id ?? null;
  const [team, cat] = await Promise.all([supabase.rpc("team_adn", { p_season: season }), supabase.rpc("adn_catalog")]);
  if (team.error) console.error("team_adn", team.error.message);
  if (cat.error) console.error("adn_catalog", cat.error.message);
  const t = team.data as TeamAdn | null;
  const types = (cat.data ?? []) as AdnArchetype[];
  return (
    <>
      <Link href="/vestuario" className="inline-flex min-h-11 items-center text-sm text-muted">← Vestuario</Link>
      <h1>ADN de la plantilla</h1>
      <AdnCard supabase={supabase} playerId={me.id} catalogLink={false} />
      <form className="flex gap-2">
        <select name="t" defaultValue={season ?? ""} aria-label="Temporada" className="min-h-11 flex-1">
          {seasons.map((s) => <option key={s.id} value={s.id}>{s.label}</option>)}
        </select>
        <button className="btn min-h-11">Ver</button>
      </form>
      {team.error || cat.error ? (
        <p className="card text-muted" role="alert">No se ha podido cargar el ADN de la plantilla. Inténtalo de nuevo.</p>
      ) : (
        <>
          {t ? (
            <p className="card text-sm" data-testid="adn-resumen">
              Tras {t.upto} partidos ({fmtDate(t.published_at.slice(0, 10))}): {t.classified} clasificados · {t.evaluating} en evaluación · {t.no_dominant} sin dominante
              {t.stale > 0 && ` · ${t.stale} pendientes de actualización`}
            </p>
          ) : <p className="card text-muted">Todavía no hay ninguna publicación de ADN en esta temporada.</p>}
          {Object.entries(ADN_FAMILIES).map(([key, label]) => (
            <details key={key} className="card">
              <summary className="min-h-11 content-center font-semibold">{label} ({t?.families[key] ?? 0})</summary>
              <ul className="space-y-2 text-sm">
                {types.filter((a) => a.family === key).map((a) => (
                  <li key={a.id}>
                    <p className="font-semibold"><span aria-hidden>{a.emoji} </span>ADN: {a.name} <span className="font-mono">· {t?.archetypes[a.id] ?? 0}</span></p>
                    <p className="text-muted">{a.phrase}</p>
                  </li>
                ))}
              </ul>
            </details>
          ))}
        </>
      )}
    </>
  );
}
