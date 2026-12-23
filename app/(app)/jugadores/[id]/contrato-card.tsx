import { EVENT, ROLE, STATUS, clause, report, type Contract } from "@/lib/contract";

const eur = (v: number) => `${Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 })} €`;
const J = (x: { jornada: number | null; played_on: string }) => (x.jornada ? `J${x.jornada}` : x.played_on.slice(5));
const COMP: [keyof NonNullable<Contract["components"]>, string][] = [["n", "Notas"], ["f", "Forma"], ["m", "Mercado"], ["a", "Asistencia"]];

// Contrato ficticio (0105): solo contract_state/contract_events vía player_contract; valor y cláusula en vivo desde el mercado.
export function ContratoCard({ c, value }: { c: Contract | null; value?: number }) {
  if (!c) return null;
  const live = value ?? c.value_at_update;
  const trend = c.trend != null && Math.abs(c.trend) >= 2 ? c.trend : null;
  return (
    <section className="card space-y-2 border border-[var(--me-brand)]" data-testid="contrato-jugador">
      <h2 className="flex items-center justify-between gap-2 font-semibold">Contrato · {c.season.label} {c.lifetime && <span className="chip !min-h-0 !py-0.5 text-xs">Vitalicio</span>}</h2>
      <p className="text-xs font-semibold uppercase tracking-wide text-[var(--me-brand)]">Contrato ficticio · sin efectos reales</p>
      <p className="text-sm"><span className="text-muted">Rol ficticio:</span> <strong>{c.role ? ROLE[c.role] : "Por asignar"}</strong></p>
      <p className="text-sm"><span className="text-muted">Estado contractual:</span> <strong>{STATUS[c.status]}</strong> <span className="text-xs text-muted">(no es el estatus de mercado)</span></p>
      <p className="text-sm">
        {c.confidence != null ? <>Confianza del club: <strong>{c.confidence}</strong>/100{trend != null && <> · {trend > 0 ? "▲ +" : "▼ "}{trend}</>}</> : "Confianza: en observación (faltan partidos)."}
      </p>
      <p className="text-sm">Valor {eur(live)} · cláusula ficticia <strong>{eur(clause(live, c.clause_multiplier))}</strong> <span className="text-xs text-muted">(×{c.clause_multiplier})</span></p>
      {c.goals && <p className="text-sm">Objetivos: {c.goals.completed} de {c.goals.valid} cumplidos</p>}
      {c.components && (
        <p className="flex flex-wrap gap-1 text-xs">
          {COMP.map(([k, l]) => <span key={k} className="chip !min-h-0 !py-0.5">{l} {c.components![k] != null ? Math.round(Number(c.components![k])) : "—"}</span>)}
        </p>
      )}
      <p className="text-xs text-muted">Emitido {J(c.issued)} · actualizado {J(c.updated)}</p>
      <p className="text-sm italic">{report(c.status, c.role)}</p>
      {c.history.length > 0 && (
        <details className="text-sm">
          <summary className="min-h-11 cursor-pointer py-2">Historial ({c.history.length})</summary>
          <ul className="space-y-1">
            {c.history.map((e, i) => (
              <li key={i}>
                <span className="text-xs text-muted">{J(e)}</span> {EVENT[e.type]}
                {e.new_role && <> · {e.old_role ? `${ROLE[e.old_role]} → ` : ""}{ROLE[e.new_role]}</>}
                {e.new_status && <> · {e.old_status ? `${STATUS[e.old_status]} → ` : ""}{STATUS[e.new_status]}</>}
              </li>
            ))}
          </ul>
        </details>
      )}
      {c.archive.length > 0 && (
        <details className="text-sm">
          <summary className="min-h-11 cursor-pointer py-2">Temporadas archivadas ({c.archive.length})</summary>
          <ul className="space-y-1">
            {c.archive.map((a) => (
              <li key={a.season}>{a.label}: {a.role ? ROLE[a.role] : "sin rol"} · {STATUS[a.status]}{a.confidence != null && ` · confianza ${a.confidence}`} · {eur(a.value)} · cláusula {eur(a.clause)}</li>
            ))}
          </ul>
        </details>
      )}
    </section>
  );
}
