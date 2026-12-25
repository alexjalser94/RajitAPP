import Link from "next/link";
import type { createClient } from "@/lib/supabase/server";
import { RELATIONS, affinityLabel, type PlayerAffinities } from "@/lib/affinity";

type Db = Awaited<ReturnType<typeof createClient>>;

// Química (0093): relaciones del jugador solo con datos públicos; nombre + etiqueta, sin cifras de origen.
export async function QuimicaCard({ supabase, playerId }: { supabase: Db; playerId: string }) {
  const { data: seasons } = await supabase.rpc("season_list");
  const season = ((seasons ?? []) as { id: number; label: string; is_current: boolean }[]).find((s) => s.is_current);
  const [{ data, error }, { data: players, error: playersError }] = await Promise.all([
    supabase.rpc("player_affinities", { p_player: playerId, p_season: season?.id ?? null }),
    supabase.from("players").select("id,display_name"),
  ]);
  const a = data as PlayerAffinities | null;
  if (error) console.error("player_affinities", error.message);
  if (playersError) console.error("quimica players", playersError.message);
  if (!a) return null;
  const name = new Map(((players ?? []) as { id: string; display_name: string }[]).map((p) => [p.id, p.display_name]));
  const idx = new Map(a.pairs.map((p) => [p.player_id, p.index]));
  const rels = RELATIONS.flatMap((d) => {
    return a.relations.filter((x) => x.key === d.key && name.has(x.player_id)).map((x) => ({ ...d, id: x.player_id }));
  });
  return (
    <section className="card space-y-2" data-testid="quimica-jugador">
      <h2 className="font-semibold">Química{season && <span className="ml-1 text-xs font-normal text-muted">· {season.label}</span>}</h2>
      {playersError ? (
        <p className="text-sm text-danger" role="alert">No se ha podido cargar la química. Inténtalo de nuevo.</p>
      ) : !a.enough && !rels.length ? (
        <p className="text-sm text-muted">Sin datos suficientes todavía.</p>
      ) : (
        <ul className="space-y-1 text-sm">
          {rels.map((r) => (
            <li key={`${r.key}-${r.id}`} className="flex min-h-11 items-center justify-between gap-2">
              <span>{r.emoji} {r.label}</span>
              <Link href={`/jugadores/${r.id}`} className="truncate font-semibold">
                {name.get(r.id)}
                {idx.has(r.id) && (r.key === "hermano" || r.key === "enemigo_intimo") && (
                  <span className="ml-1 text-xs font-normal text-muted">· {affinityLabel(idx.get(r.id))}</span>
                )}
              </Link>
            </li>
          ))}
        </ul>
      )}
      <Link href="/vestuario" className="inline-flex min-h-11 items-center text-sm text-accent underline">Ver el mapa del vestuario</Link>
    </section>
  );
}
