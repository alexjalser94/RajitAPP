import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { Avatar } from "../../ui";

type Candidate = { player_id: string; display_name: string; avatar_path: string | null; avg_top3: number; n_matches: number };

// Histórico de "Jugador del mes": una fila por mes con partidos jugados; plegada muestra al ganador
// (el primer candidato) y desplegada el top 3. Los datos salen de month_candidates (ya aplica el anonimato).
export default async function MesesPage() {
  const { supabase } = await requireMember();
  const { data } = await supabase.from("matches").select("played_on").eq("finished", true);
  const months = [...new Set((data ?? []).map((m) => m.played_on.slice(0, 7)))].sort().reverse();
  const tops = await Promise.all(
    months.map(async (ym) => {
      const { data: c } = await supabase.rpc("month_candidates", { p_month: `${ym}-01` });
      return (c ?? []) as Candidate[];
    }),
  );
  const trozos = await Promise.all(
    months.map(async (ym) => {
      const { data: c } = await supabase.rpc("month_candidates", { p_month: `${ym}-01`, p_category: "trozo" });
      return ((c ?? []) as Candidate[])[0];
    }),
  );
  const urls = await signAvatars(supabase, [...tops.flat(), ...trozos.filter(Boolean)].map((c) => c.avatar_path));
  const label = (ym: string) =>
    new Date(`${ym}-01T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", month: "long", year: "numeric" });

  return (
    <>
      <h1>Jugador del mes</h1>
      {!months.length && <p className="card text-muted">Aún no hay meses con partidos jugados.</p>}
      <ul className="flex flex-col gap-2">
        {months.map((ym, i) => {
          const top = tops[i];
          const win = top[0];
          const trozo = trozos[i];
          return (
            <li key={ym}>
              <details className="card group">
                <summary className="flex min-h-11 cursor-pointer list-none items-center gap-3 [&::-webkit-details-marker]:hidden">
                  <span className="flex-1 font-semibold first-letter:uppercase">{label(ym)}</span>
                  {win ? (
                    <span className="flex items-center gap-2">
                      <span aria-hidden>🏆</span>
                      <Avatar url={urls[win.avatar_path ?? ""]} name={win.display_name} size={28} />
                      <span className="font-semibold">{win.display_name}</span>
                    </span>
                  ) : (
                    <span className="text-sm text-muted">—</span>
                  )}
                  {trozo && (
                    <span className="flex items-center gap-2" title="Trozo del mes (el peor)">
                      <span aria-hidden>🥔</span>
                      <span className="sr-only">Trozo del mes:</span>
                      <Avatar url={urls[trozo.avatar_path ?? ""]} name={trozo.display_name} size={28} />
                      <span className="font-semibold">{trozo.display_name}</span>
                    </span>
                  )}
                  <span aria-hidden className="text-muted transition-transform group-open:rotate-180">▾</span>
                </summary>
                <div className="mt-3 border-t border-line pt-3">
                  {top.length ? (
                    <ol className="flex flex-col gap-2">
                      {top.map((c, j) => (
                        <li key={c.player_id} className="flex items-center gap-3">
                          <span className="w-5 font-mono text-muted">{j + 1}</span>
                          <Avatar url={urls[c.avatar_path ?? ""]} name={c.display_name} size={36} />
                          <span className="flex-1">{c.display_name}</span>
                          <span className="text-xs text-muted">{c.n_matches} PJ</span>
                          <span className="font-mono font-bold text-accent">{Number(c.avg_top3).toFixed(2)}</span>
                        </li>
                      ))}
                    </ol>
                  ) : (
                    <p className="text-sm text-muted">Aún no hay datos visibles de este mes.</p>
                  )}
                  <Link href={`/mes/${ym}`} className="btn-ghost mt-3 w-full">Ver votación del mes</Link>
                </div>
              </details>
            </li>
          );
        })}
      </ul>
    </>
  );
}
