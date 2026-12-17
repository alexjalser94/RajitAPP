import { requireMember } from "@/lib/session";
import { fmtDate } from "@/lib/matches";

type M = { id: string; opponent: string; jornada: number | null; played_on: string };

// Comentarios anónimos recibidos, agrupados por partido. match_comments ya aplica el umbral
// (votación cerrada, ≥3 recibos y ≥3 valoraciones por objetivo); aquí solo filtramos los míos.
// ponytail: filtra por display_name (lo que devuelve la RPC); con nombres repetidos se mezclarían.
export async function MyComments() {
  const { supabase, player } = await requireMember();
  const { data } = await supabase
    .from("matches")
    .select("id,opponent,jornada,played_on")
    .eq("published", true)
    .eq("finished", true)
    .order("played_on", { ascending: false });
  const matches = (data ?? []) as M[];
  const groups = (
    await Promise.all(
      matches.map(async (m) => {
        const { data: c } = await supabase.rpc("match_comments", { p_match: m.id });
        const mine = ((c ?? []) as { target: string; comment: string }[]).filter((x) => x.target === player.display_name);
        return { m, comments: mine.map((x) => x.comment) };
      }),
    )
  ).filter((g) => g.comments.length);

  return (
    <section aria-labelledby="coment-t" className="flex flex-col gap-2">
      <h2 id="coment-t">Comentarios recibidos</h2>
      {groups.length ? (
        groups.map(({ m, comments }) => (
          <div key={m.id} className="card">
            <p className="eyebrow mb-2 text-muted">
              {m.jornada ? `J${m.jornada} · ` : ""}vs {m.opponent} · {fmtDate(m.played_on)}
            </p>
            <ul className="flex flex-col gap-2 text-sm">
              {comments.map((c, i) => (
                <li key={i}>“{c}”</li>
              ))}
            </ul>
          </div>
        ))
      ) : (
        <p className="card text-sm text-muted">
          Aún no hay comentarios. Aparecen cuando cierra la votación de un partido y hay suficientes valoraciones para mantener el anonimato.
        </p>
      )}
    </section>
  );
}
