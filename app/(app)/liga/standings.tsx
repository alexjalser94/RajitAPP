import Link from "next/link";
import { COMPETITION_URL, type StandingRow } from "@/lib/league";
import { TeamCrest } from "../../ui";

export function Standings({ rows }: { rows: StandingRow[] | null }) {
  return (
    <section className="card">
      {rows ? (
        <div className="overflow-x-auto">
          <table className="w-full min-w-[36rem] text-sm">
            <thead className="text-muted">
              <tr className="text-right">
                <th className="text-left">#</th>
                <th className="text-left">Equipo</th>
                {["PJ", "G", "E", "P", "GF", "GC", "DG", "Pts"].map((h) => <th key={h}>{h}</th>)}
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.pos} className={`border-t border-line text-right ${r.isUs ? "font-bold text-accent" : ""}`}>
                  <td className="text-left">{r.pos}</td>
                  <td className="text-left">
                    <span className="inline-flex items-center gap-2 whitespace-nowrap">
                      <TeamCrest name={r.name} size={28} />
                      {r.name}
                    </span>
                  </td>
                  <td>{r.pj}</td><td>{r.g}</td><td>{r.e}</td><td>{r.p}</td>
                  <td>{r.gf}</td><td>{r.gc}</td><td>{r.dg}</td><td>{r.pts}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <p role="status" className="text-sm text-muted">No se pudo cargar la clasificación completa. Inténtalo más tarde o consúltala en la web oficial.</p>
      )}
      <Link href={`${COMPETITION_URL}#standings`} target="_blank" rel="noreferrer" className="mt-3 block text-sm text-accent">
        Ver clasificación oficial
      </Link>
    </section>
  );
}
