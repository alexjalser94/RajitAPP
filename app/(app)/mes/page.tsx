import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { MONTH_AWARDS, type MonthAward } from "@/lib/monthly";
import { Avatar } from "../../ui";

// Histórico de premios del mes: una fila por mes con partidos jugados, con los dos principales ya congelados
// (month_winners, 0140). El mes completo, con el cálculo en vivo, en /mes/[ym].
export default async function MesesPage() {
  const { supabase } = await requireMember();
  const [{ data }, { data: mw, error }] = await Promise.all([
    supabase.from("matches").select("played_on").eq("finished", true),
    supabase.rpc("month_winners"),
  ]);
  if (error) console.error("month_winners:", error.message);
  const months = [...new Set((data ?? []).map((m) => m.played_on.slice(0, 7)))].sort().reverse();
  const frozen = new Map(((mw ?? []) as { month: string; awards: MonthAward[] }[]).map((w) => [w.month.slice(0, 7), w.awards]));
  const urls = await signAvatars(supabase, [...frozen.values()].flatMap((as) => as.flatMap((a) => a.holders.map((h) => h.avatar_path))));
  const label = (ym: string) =>
    new Date(`${ym}-01T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", month: "long", year: "numeric" });

  return (
    <>
      <h1>Premios del mes</h1>
      {!months.length && <p className="card text-muted">Aún no hay meses con partidos jugados.</p>}
      <ul className="flex flex-col gap-2">
        {months.map((ym) => (
          <li key={ym}>
            <Link href={`/mes/${ym}`} className="card flex min-h-11 flex-wrap items-center gap-3">
              <span className="flex-1 font-semibold first-letter:uppercase">{label(ym)}</span>
              {!frozen.has(ym) && <span className="text-sm text-muted">Sin cerrar</span>}
              {MONTH_AWARDS.slice(0, 2).map((def) =>
                frozen.get(ym)?.find((a) => a.key === def.key)?.holders.map((h) => (
                  <span key={`${def.key}-${h.player_id}`} className="flex items-center gap-2" title={def.label}>
                    <span aria-hidden>{def.emoji}</span>
                    <span className="sr-only">{def.label}:</span>
                    <Avatar url={urls[h.avatar_path ?? ""]} name={h.display_name} size={28} />
                    <span className="font-semibold">{h.display_name}</span>
                  </span>
                )),
              )}
            </Link>
          </li>
        ))}
      </ul>
    </>
  );
}
