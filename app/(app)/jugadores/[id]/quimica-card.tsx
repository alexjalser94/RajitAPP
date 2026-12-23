import Link from "next/link";
import type { createClient } from "@/lib/supabase/server";
import { RELATIONS, affinityLabel, type PlayerAffinities } from "@/lib/affinity";

type Db = Awaited<ReturnType<typeof createClient>>;

// Química (0093): relaciones del jugador solo con datos públicos; nombre + etiqueta, sin cifras de origen.
export async function QuimicaCard({ supabase, playerId }: { supabase: Db; playerId: string }) {
  const [{ data }, { data: players }] = await Promise.all([
    supabase.rpc("player_affinities", { p_player: playerId }),
    supabase.from("players").select("id,display_name"),
  ]);
  const a = data as PlayerAffinities | null;
  if (!a) return null;
  const name = new Map(((players ?? []) as { id: string; display_name: string }[]).map((p) => [p.id, p.display_name]));
  const idx = new Map(a.pairs.map((p) => [p.player_id, p.index]));
  const rels = RELATIONS.flatMap((d) => {
    const r = a.relations.find((x) => x.key === d.key);
    return r && name.has(r.player_id) ? [{ ...d, id: r.player_id }] : [];
  });
  return (
    <section className="card space-y-2" data-testid="quimica-jugador">
      <h2 className="font-semibold">Química</h2>
      {!a.enough && !rels.length ? (
        <p className="text-sm text-muted">Sin datos suficientes todavía.</p>
      ) : (
        <ul className="space-y-1 text-sm">
          {rels.map((r) => (
            <li key={r.key} className="flex min-h-11 items-center justify-between gap-2">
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
