import Link from "next/link";
import { RECORDS, recordDef, type PersonalRecord } from "@/lib/records";
import { fmtValue } from "../../records/format";

// Récords y marcas personales (player_records, 0144).
export async function RecordsCard({ req }: { req: PromiseLike<{ data: unknown; error: { message: string } | null }> }) {
  const { data, error } = await req;
  if (error) console.error("player_records", error.message);
  const own = (data ?? []) as PersonalRecord[];
  const mine = new Set(own.filter((r) => r.holds && !r.provisional).map((r) => r.key));
  const defs = RECORDS.filter((r) => mine.has(r.key));
  return own.length > 0 && (
    <>
      {defs.length > 0 && (
        <section className="card space-y-2" data-testid="records-jugador">
          <h2 className="font-semibold">Récords que posee</h2>
          <ul className="space-y-1 text-sm">{defs.map((d) => <li key={d.key}><Link href={`/records/${d.key}`} className="inline-flex min-h-11 items-center">{d.emoji} {d.label}</Link></li>)}</ul>
          <Link href="/records" className="inline-flex min-h-11 items-center text-sm text-accent underline">Ver el Libro de Récords</Link>
        </section>
      )}
      <section className="card space-y-2" data-testid="records-personales">
        <h2 className="font-semibold">Marcas personales</h2>
        <p className="text-xs text-muted">Superadas esta temporada: {own.filter((r) => r.improved_season).length}</p>
        {([[false, "Mejores"], [true, "Peores"]] as const).map(([neg, title]) => (
          <details key={title}>
            <summary className="min-h-11 content-center font-semibold">{title} ({own.filter((r) => r.neg === neg).length})</summary>
            <ul className="space-y-1 text-sm">
              {own.filter((r) => r.neg === neg).map((r) => {
                const d = recordDef(r);
                return (
                  <li key={r.key}>
                    <Link href={`/records/${r.key}`} className="flex min-h-11 items-center gap-2">
                      <span className="min-w-0 flex-1">{d.emoji} {d.label}
                        <span className="block text-xs text-muted">
                          {r.holds ? (r.shared ? "Récord del equipo, compartido" : "Récord del equipo") : `Récord: ${fmtValue(r.key, d.unit, r.absolute, d.section)}`}
                          {r.provisional ? " · provisional" : ""}
                        </span>
                      </span>
                      <span className="shrink-0 font-mono">{fmtValue(r.key, d.unit, r.value, d.section)}</span>
                    </Link>
                  </li>
                );
              })}
            </ul>
          </details>
        ))}
      </section>
    </>
  );
}
