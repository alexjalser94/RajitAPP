import Link from "next/link";
import { COMPETITION_URL, type StandingRow } from "@/lib/league";
import { TeamCrest } from "../../ui";

export function Standings({ rows }: { rows: StandingRow[] | null }) {
  return (
    <section className="card">
      {rows ? (
        <div className="w-full min-w-0">
          <table className="w-full table-fixed text-xs tabular-nums">
            <thead className="text-muted">
              <tr className="text-right">
                <th className="w-5 text-left">#</th>
                <th className="text-left">Equipo</th>
                {["PJ", "G", "E", "P", "GF", "GC", "DG", "Pts"].map((h) => <th key={h} className={`px-0 ${h === "GF" || h === "GC" ? "hidden w-6 min-[400px]:table-cell" : "w-6"}`}>{h}</th>)}
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.pos} className={`row border-t border-line text-right ${r.isUs ? "bg-[var(--brand-tint)] font-bold text-accent" : ""}`}>
                  <td className="py-2 pr-0 text-left">{r.pos}</td>
                  <td className="min-w-0 py-2 pl-0 text-left">
                    <span className="inline-flex min-w-0 max-w-full items-center gap-1">
                      <TeamCrest name={r.name} size={18} />
                      <span className="min-w-0 break-words leading-tight" title={r.name}>{r.name}</span>
                    </span>
                  </td>
                  <td className="px-0 py-2">{r.pj}</td><td className="px-0 py-2">{r.g}</td><td className="px-0 py-2">{r.e}</td><td className="px-0 py-2">{r.p}</td>
                  <td className="hidden px-0 py-2 min-[400px]:table-cell">{r.gf}</td><td className="hidden px-0 py-2 min-[400px]:table-cell">{r.gc}</td><td className="px-0 py-2">{r.dg}</td><td className="px-0 py-2 font-extrabold">{r.pts}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <p role="status" className="text-sm text-muted">No se pudo cargar la clasificación completa. Inténtalo más tarde o consúltala en la web oficial.</p>
      )}
      <Link href={`${COMPETITION_URL}#standings`} target="_blank" rel="noreferrer" className="mt-3 flex min-h-11 items-center text-sm text-accent underline-offset-2 hover:underline">
        Ver clasificación oficial
      </Link>
    </section>
  );
}
