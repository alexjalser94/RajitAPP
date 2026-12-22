import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { fmtEur } from "@/lib/market";
import { Avatar } from "../../ui";

type Row = { player_id: string; played: number; wins: number; draws: number; losses: number; net: number };

// Ranking de retos (0090): solo disputados (los anulados no cuentan). Orden por beneficio neto y victorias.
export default async function RetosPage() {
  const { supabase } = await requireMember();
  const [{ data }, { data: players }] = await Promise.all([
    supabase.rpc("challenge_ranking"),
    supabase.from("players").select("id,display_name,avatar_path"),
  ]);
  const byId = new Map((players ?? []).map((p) => [p.id as string, p as { id: string; display_name: string; avatar_path: string | null }]));
  const rows = ((data ?? []) as Row[]).filter((r) => byId.has(r.player_id));
  const urls = await signAvatars(supabase, rows.map((r) => byId.get(r.player_id)?.avatar_path));
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Ranking de retos</h1>
      <p className="text-sm text-muted">Beneficio neto de valor de mercado ficticio en retos disputados. Los anulados no cuentan.</p>
      {rows.length ? (
        <ol className="space-y-2" data-testid="ranking-retos">
          {rows.map((r, i) => {
            const p = byId.get(r.player_id)!;
            return (
              <li key={r.player_id} className="card !py-3">
                <Link href={`/jugadores/${r.player_id}`} className="flex min-h-11 items-center gap-3">
                  <span className="w-6 text-center font-semibold text-muted">{i + 1}</span>
                  <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={36} />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-semibold">{p.display_name}</span>
                    <span className="block text-xs text-muted">{r.played} disputados · {r.wins}V {r.draws}E {r.losses}D</span>
                  </span>
                  <span className={`font-semibold ${r.net > 0 ? "text-accent" : r.net < 0 ? "text-danger" : ""}`}>{r.net > 0 ? "+" : ""}{fmtEur(r.net)}</span>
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
