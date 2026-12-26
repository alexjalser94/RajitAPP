import Link from "next/link";
import { requireMember } from "@/lib/session";
import { dangerText, recordDef, type DangerRecord } from "@/lib/records";
import { fmtValue } from "./format";

/** records_danger (0145): como mucho 5 marcas al alcance. Sin datos o con error no se pinta nada. */
export async function RecordsPeligro() {
  const { supabase } = await requireMember();
  const [{ data, error }, { data: players, error: playersError }] = await Promise.all([
    supabase.rpc("records_danger"),
    supabase.from("players").select("id,display_name"),
  ]);
  if (error || playersError) console.error("records_danger:", (error ?? playersError)?.message);
  const rows = (data ?? []) as DangerRecord[];
  if (!rows.length) return null;
  const names = new Map(((players ?? []) as { id: string; display_name: string }[]).map((p) => [p.id, p.display_name]));
  return (
    <section className="card space-y-2" data-testid="records-peligro">
      <h2 className="font-semibold">⚠ Récords en peligro</h2>
      {rows.map((d) => {
        const def = recordDef(d);
        return (
          <Link key={`${d.key}-${d.player_id}`} href={`/records/${d.key}`} className="block min-h-11 text-sm">
            <span className="block break-words font-semibold">{d.player_id ? (names.get(d.player_id) ?? "Jugador") : "Equipo"} · {def.label}</span>
            <span className="block font-mono text-accent">{fmtValue(d.key, def.unit, d.value, def.section)} / {fmtValue(d.key, def.unit, d.record, def.section)}</span>
            <span className="block text-muted">{dangerText(d)}</span>
          </Link>
        );
      })}
    </section>
  );
}
