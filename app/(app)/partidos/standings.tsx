import { TEAM_URL, type StandingRow } from "@/lib/league";

// Si no hay datos (fallo de la web o del parseo) se oculta la tabla y queda el enlace.
export function Standings({ rows }: { rows: StandingRow[] | null }) {
  return (
    <section className="card">
      <h2 className="mb-2 font-semibold">Clasificación de la liga</h2>
      {rows ? (
        <table className="w-full text-sm">
          <thead className="text-muted">
            <tr className="text-right">
              <th className="text-left">#</th>
              <th className="text-left">Equipo</th>
              {["PJ", "G", "E", "P", "DG", "Pts"].map((h) => <th key={h}>{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.pos} className={`text-right ${r.isUs ? "font-bold text-accent" : ""}`}>
                <td className="text-left">{r.pos}</td>
                <td className="text-left">{r.name}</td>
                <td>{r.pj}</td><td>{r.g}</td><td>{r.e}</td><td>{r.p}</td><td>{r.dg}</td><td>{r.pts}</td>
              </tr>
            ))}
          </tbody>
        </table>
      ) : null}
      <a href={TEAM_URL} target="_blank" rel="noreferrer" className="mt-2 block text-sm text-accent">Ver en la web de la liga</a>
    </section>
  );
}
