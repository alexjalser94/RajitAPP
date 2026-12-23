import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { ActionForm, Avatar } from "../../../ui";
import { submitMonthVote } from "./actions";
import { MonthlyAwards } from "./monthly-awards";

type Candidate = { player_id: string; display_name: string; avatar_path: string | null; avg_top3: number; n_matches: number };

const shift = (ym: string, d: number) => {
  const [y, m] = ym.split("-").map(Number);
  const t = new Date(Date.UTC(y, m - 1 + d, 1));
  return t.toISOString().slice(0, 7);
};

export default async function MesPage({ params }: PageProps<"/mes/[ym]">) {
  const { ym } = await params;
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(ym)) notFound();
  const month = `${ym}-01`;
  const { supabase, player } = await requireMember();
  const cats = await Promise.all(
    (["mejor", "trozo"] as const).map(async (category) => {
      const [{ data: cands }, { data: ballot }, { data: results }] = await Promise.all([
        supabase.rpc("month_candidates", { p_month: month, p_category: category }),
        supabase.from("month_ballots").select("month").eq("month", month).eq("voter_id", player.id).eq("category", category).maybeSingle(),
        supabase.rpc("month_results", { p_month: month, p_category: category }),
      ]);
      return { category, candidates: (cands ?? []) as Candidate[], ballot, res: (results ?? []) as { player_id: string; display_name: string; votes: number }[] };
    }),
  );
  const { data: poll } = await supabase.from("month_polls").select("closes_at").eq("month", month).maybeSingle();
  const urls = await signAvatars(supabase, cats.flatMap((c) => c.candidates.map((x) => x.avatar_path)));
  const open = !!poll && new Date(poll.closes_at) > new Date();
  const label = new Date(`${month}T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", month: "long", year: "numeric" });
  const TEXT = {
    mejor: { title: "🏆 Jugador del mes", hint: "Media de sus 3 mejores partidos del mes (mínimo 2)." },
    trozo: { title: "🥔 Trozo del mes", hint: "El peor del mes: media de sus 3 peores partidos (mínimo 2)." },
  };

  return (
    <>
      <nav className="flex items-center justify-between text-sm text-muted">
        <Link href={`/mes/${shift(ym, -1)}`} className="min-h-11 content-center">← Anterior</Link>
        <Link href={`/mes/${shift(ym, 1)}`} className="min-h-11 content-center">Siguiente →</Link>
      </nav>
      <h1 className="first-letter:uppercase">{label}</h1>
      <MonthlyAwards supabase={supabase} month={month} />

      {cats.map(({ category, candidates, ballot, res }) => (
      <div key={category} className="flex flex-col gap-4">
      <h2 className="text-lg font-bold">{TEXT[category].title}</h2>
      <section className="card">
        <h2 className="mb-1 font-semibold">Candidatos</h2>
        <p className="mb-3 text-xs text-muted">{TEXT[category].hint}</p>
        {!candidates.length ? (
          <p className="text-sm text-muted">Aún no hay candidatos con datos visibles.</p>
        ) : (
          <ol className="flex flex-col gap-2">
            {candidates.map((c, i) => (
              <li key={c.player_id} className="flex items-center gap-3">
                <span className="w-5 font-mono text-muted">{i + 1}</span>
                <Avatar url={urls[c.avatar_path ?? ""]} name={c.display_name} size={36} />
                <span className="flex-1">{c.display_name}</span>
                <span className="text-xs text-muted">{c.n_matches} PJ</span>
                <span className="font-mono font-bold text-accent">{Number(c.avg_top3).toFixed(2)}</span>
              </li>
            ))}
          </ol>
        )}
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Votación</h2>
        {!poll ? (
          <p className="text-sm text-muted">El admin aún no ha abierto la votación de este mes.</p>
        ) : ballot ? (
          <p className="text-sm text-accent">Ya has votado ✓</p>
        ) : !open ? (
          <p className="text-sm text-muted">Votación cerrada.</p>
        ) : (
          <ActionForm action={submitMonthVote.bind(null, ym, category)} className="flex flex-col gap-2">
            <p className="text-xs text-muted">
              Cierra {new Date(poll.closes_at).toLocaleString("es-ES", { timeZone: "Europe/Madrid" })}. Voto anónimo; solo si jugaste algún partido del mes.
            </p>
            <div className="flex flex-wrap gap-2" role="radiogroup" aria-label={`Candidatos: ${TEXT[category].title}`}>
              {candidates.filter((c) => c.player_id !== player.id).map((c) => (
                <label key={c.player_id} className="chip">
                  <input type="radio" name="target" value={c.player_id} required className="sr-only" />
                  {c.display_name}
                </label>
              ))}
            </div>
            <button className="btn">Votar</button>
          </ActionForm>
        )}
      </section>

      {!!res.length && (
        <section className="card">
          <h2 className="mb-2 font-semibold">Resultados</h2>
          <ol className="flex flex-col gap-1">
            {res.map((r, i) => (
              <li key={r.player_id} className="flex justify-between">
                <span>{i === 0 ? "1.º " : ""}{r.display_name}</span>
                <span className="font-mono">{r.votes}</span>
              </li>
            ))}
          </ol>
        </section>
      )}
      </div>
      ))}
    </>
  );
}
