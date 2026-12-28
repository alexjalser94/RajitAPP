import Link from "next/link";
import type { requireMember } from "@/lib/session";
import { RARITIES, type Rarity } from "@/lib/trophy-grades";
import { Avatar } from "../../ui";

type P = { id: string; display_name: string; avatar_path: string | null };
type Row = Record<Rarity, number> & { player_id: string; families: number; diamonds: number; occurrences: number; ascents: number };

// Ranking de coleccionistas (trophy_rankings, 0157): sin trofeos privados.
export async function Coleccionistas({ supabase, season, players, urls, meId }: {
  supabase: Awaited<ReturnType<typeof requireMember>>["supabase"];
  season: boolean;
  players: P[];
  urls: Record<string, string>;
  meId: string;
}) {
  let id: number | null = null;
  if (season) {
    const { data, error } = await supabase.rpc("season_list");
    if (error) console.error("season_list", error.message);
    id = ((data ?? []) as { id: number; is_current: boolean }[]).find((s) => s.is_current)?.id ?? null;
  }
  const { data, error } = season && id === null ? { data: [], error: null } : await supabase.rpc("trophy_rankings", { p_season: id });
  if (error) console.error("trophy_rankings", error.message);
  const by = new Map(players.map((p) => [p.id, p]));
  const rows = ((data ?? []) as Row[]).filter((r) => by.has(r.player_id));
  return (
    <>
      <nav className="flex gap-2" aria-label="Periodo de coleccionistas">
        {([[false, "Histórico", ""], [true, "Esta temporada", "&o=temporada"]] as const).map(([v, label, q]) => (
          <Link key={label} href={`/clasificacion?t=coleccion${q}`} scroll={false}className="chip flex-1 justify-center text-xs" aria-pressed={v === season}>{label}</Link>
        ))}
      </nav>
      {error ? (
        <p role="alert" className="card text-sm text-muted">No se pudo cargar el ranking.</p>
      ) : !rows.length ? (
        <p className="card text-sm text-muted">Aún no hay coleccionistas.</p>
      ) : (
        <ol className="card flex flex-col gap-1" aria-label="Coleccionistas">
          {rows.map((r) => {
            const p = by.get(r.player_id)!;
            const rank = 1 + rows.filter((x) => x.families > r.families).length;
            return (
              <li key={p.id} className={`row rounded-xl px-2 py-2 ${p.id === meId ? "bg-[var(--brand-tint)] font-semibold text-accent" : ""}`}>
                <div className="flex items-center gap-3">
                  <span className="min-w-6 shrink-0 text-center font-mono text-muted" aria-label={`Puesto ${rank}`}>{rank}</span>
                  <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={32} />
                  <Link href={`/jugadores/${p.id}`} className="flex min-h-11 min-w-0 flex-1 items-center"><span className="truncate">{p.display_name}{p.id === meId ? " (tú)" : ""}</span></Link>
                  <span className="shrink-0 font-mono font-extrabold">{r.families} <span className="text-xs font-normal text-muted">trofeos</span></span>
                </div>
                <p className="pl-9 text-xs text-muted">
                  {Object.entries(RARITIES).map(([k, x]) => `${x.label}: ${r[k as Rarity]}`).join(" · ")} · Diamantes: {r.diamonds} · Obtenciones: {r.occurrences} · Ascensos: {r.ascents}
                </p>
              </li>
            );
          })}
        </ol>
      )}
    </>
  );
}
