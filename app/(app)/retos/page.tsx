import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { fmtEur } from "@/lib/market";
import { Avatar } from "../../ui";

type Row = { player_id: string; played: number; wins: number; draws: number; losses: number; net: number; gross_win: number; gross_loss: number };

// Ranking de retos (0090, dos vistas en 0125): solo disputados. Empate en el criterio = mismo puesto; dentro, % de victorias y nombre.
export default async function RetosPage({ searchParams }: { searchParams: Promise<{ orden?: string }> }) {
  const key = (await searchParams).orden === "victorias" ? "wins" : "net";
  const { supabase } = await requireMember();
  const [{ data }, { data: players }] = await Promise.all([
    supabase.rpc("challenge_ranking"),
    supabase.from("players").select("id,display_name,avatar_path"),
  ]);
  const byId = new Map((players ?? []).map((p) => [p.id as string, p as { id: string; display_name: string; avatar_path: string | null }]));
  const rows = ((data ?? []) as Row[]).filter((r) => byId.has(r.player_id)).sort((a, b) =>
    b[key] - a[key] || b.wins / b.played - a.wins / a.played || byId.get(a.player_id)!.display_name.localeCompare(byId.get(b.player_id)!.display_name, "es"));
  const urls = await signAvatars(supabase, rows.map((r) => byId.get(r.player_id)?.avatar_path));
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Ranking de retos</h1>
      <p className="text-sm text-muted">{key === "net" ? "Beneficio neto de valor de mercado ficticio" : "Victorias"} en retos disputados. Los anulados no cuentan.</p>
      <nav className="flex gap-2" aria-label="Orden del ranking">
        {([["net", "Beneficio neto", "/retos"], ["wins", "Victorias", "/retos?orden=victorias"]] as const).map(([k, label, href]) => (
          <Link key={k} href={href} aria-current={k === key ? "page" : undefined} className={`btn min-h-11 flex-1 ${k === key ? "" : "btn-ghost"}`}>{label}</Link>
        ))}
      </nav>
      {rows.length ? (
        <ol className="space-y-2" data-testid="ranking-retos">
          {rows.map((r) => {
            const p = byId.get(r.player_id)!;
            return (
              <li key={r.player_id} className="card !py-3">
                <Link href={`/jugadores/${r.player_id}`} className="flex min-h-11 items-center gap-3">
                  <span className="w-6 text-center font-semibold text-muted">{rows.findIndex((x) => x[key] === r[key]) + 1}</span>
                  <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={36} />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-semibold">{p.display_name}</span>
                    <span className="block text-xs text-muted">{r.played} disputados · {r.wins}V {r.draws}E {r.losses}D · ganado {fmtEur(r.gross_win)}, perdido {fmtEur(r.gross_loss)}</span>
                  </span>
                  <span className={`shrink-0 font-semibold ${r.net > 0 ? "text-accent" : r.net < 0 ? "text-danger" : ""}`}>{r.net > 0 ? "+" : ""}{fmtEur(r.net)}</span>
                </Link>
              </li>
            );
          })}
        </ol>
      ) : (
        <p className="card text-muted">Aún no hay retos disputados.</p>
      )}
    </>
  );
}
