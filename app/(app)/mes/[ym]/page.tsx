import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { todayMadrid } from "@/lib/matches";
import { MonthlyAwards } from "./monthly-awards";

type Result = { player_id: string; display_name: string; votes: number };

const shift = (ym: string, d: number) => {
  const [y, m] = ym.split("-").map(Number);
  const t = new Date(Date.UTC(y, m - 1 + d, 1));
  return t.toISOString().slice(0, 7);
};

export default async function MesPage({ params }: PageProps<"/mes/[ym]">) {
  const { ym } = await params;
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(ym)) notFound();
  const month = `${ym}-01`;
  const { supabase } = await requireMember();
  // Votación retirada en 0140: las encuestas antiguas solo se consultan (month_results ya exige >= 3 votos).
  const archive = await Promise.all(
    ([["mejor", "🏆 Jugador del mes"], ["trozo", "🥔 Trozo del mes"]] as const).map(async ([category, title]) => {
      const { data, error } = await supabase.rpc("month_results", { p_month: month, p_category: category });
      if (error) console.error("month_results", error.message);
      return { title, res: (data ?? []) as Result[] };
    }),
  );
  // Navegación acotada: del primer mes con partidos en el calendario al mes actual.
  const { data: firstMatch, error: firstError } = await supabase.from("matches").select("played_on").order("played_on").limit(1);
  if (firstError) console.error("matches:", firstError.message);
  const now = todayMadrid().slice(0, 7);
  const first = firstMatch?.[0]?.played_on.slice(0, 7) ?? now;
  const prev = [shift(ym, -1), now].sort()[0];
  const next = [shift(ym, 1), first].sort()[1];
  const label = new Date(`${month}T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", month: "long", year: "numeric" });

  return (
    <>
      <nav className="flex items-center justify-between text-sm text-muted">
        {prev >= first ? <Link href={`/mes/${prev}`} className="min-h-11 content-center">← Anterior</Link> : <span />}
        {next <= now ? <Link href={`/mes/${next}`} className="min-h-11 content-center">Siguiente →</Link> : <span />}
      </nav>
      <h1 className="first-letter:uppercase">{label}</h1>
      <MonthlyAwards supabase={supabase} month={month} />

      {archive.some((a) => a.res.length) && (
        <section className="card flex flex-col gap-3">
          <h2 className="font-semibold">Votación (archivo)</h2>
          {archive.filter((a) => a.res.length).map(({ title, res }) => (
            <div key={title}>
              <h3 className="mb-1 text-sm font-semibold">{title}</h3>
              <ol className="flex flex-col gap-1">
                {res.map((r, i) => (
                  <li key={r.player_id} className="flex justify-between">
                    <span>{i === 0 ? "1.º " : ""}{r.display_name}</span>
                    <span className="font-mono">{r.votes}</span>
                  </li>
                ))}
              </ol>
            </div>
          ))}
        </section>
      )}
    </>
  );
}
