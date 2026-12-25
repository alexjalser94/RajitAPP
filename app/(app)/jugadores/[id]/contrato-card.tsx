import { EVENT, OFFER, ROLE, STATUS, clause, jornadaLabel, offerReasons, report, type Contract, type ContractOffer } from "@/lib/contract";
import { OfferButtons } from "./offer-buttons";

const eur = (v: number) => `${Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 })} €`;
const J = (x: Parameters<typeof jornadaLabel>[0]) => jornadaLabel(x, "—");
const NOVAL = "—";
const ANSWER = { pending: "Pendiente de respuesta", accepted: "Aceptada", rejected: "Rechazada", expired: "Caducada" };
const day = (iso: string) => new Date(iso).toLocaleString("es-ES", { timeZone: "Europe/Madrid", day: "numeric", month: "long", hour: "2-digit", minute: "2-digit" });

// Informe y oferta (0129): a terceros la BD solo les da el tipo firmado.
function Offer({ o }: { o: ContractOffer }) {
  const next = o.next ?? "temporada pendiente";
  return (
    <div className="space-y-1 rounded border border-brand p-2 text-sm" data-testid="oferta-renovacion">
      <h3 className="font-semibold">{o.own ? `Informe de fin de temporada ${o.season}` : "Renovación"}</h3>
      <p className="text-xs text-muted">Oferta ficticia, sin efectos reales.</p>
      {o.own && <>
        <ul className="text-xs">{offerReasons(o).map((l) => <li key={l}>{l}</li>)}</ul>
        <p>Propuesta para {next}: <strong>{OFFER[o.type]}</strong></p>
        <p>{ANSWER[o.status]}{o.status === "pending" && ` · responde antes del ${day(o.expires_at)}`}</p>
        {o.status === "pending" && <OfferButtons id={o.id} />}
      </>}
      {o.signed && <p>{o.active ? "Contrato firmado" : "Contrato registrado"} ({next}): <strong>{OFFER[o.signed]}</strong></p>}
    </div>
  );
}
const COMP: [keyof NonNullable<Contract["components"]>, string][] = [["n", "Notas"], ["f", "Forma"], ["m", "Valor deportivo"], ["a", "Asistencia"]];

// Contrato ficticio (0105): solo contract_state/contract_events vía player_contract; valor y cláusula en vivo desde el mercado.
export function ContratoCard({ c, offer, value, humo }: { c: Contract | null; offer?: ContractOffer | null; value?: number; humo?: string }) {
  if (!c) return null;
  const live = value ?? c.value_at_update; // puede faltar sin contract_state
  const trend = c.trend != null && Math.abs(c.trend) >= 2 ? c.trend : null;
  // Rehabilitado es de paso: se muestra hasta la siguiente participación válida.
  const rehab = c.history.some((e) => e.type === "rehabilitado" && e.jornada === c.updated?.jornada && e.played_on === c.updated?.played_on);
  return (
    <section className="card space-y-2 border-brand" data-testid="contrato-jugador">
      <h2 className="flex items-center justify-between gap-2 font-semibold">Contrato{c.season ? ` · ${c.season.label}` : ""} {c.lifetime && <span className="chip !min-h-0 !py-0.5 text-xs">Vitalicio</span>}</h2>
      <p className="text-xs font-semibold uppercase tracking-wide text-[var(--me-brand)]">Contrato ficticio · sin efectos reales</p>
      <p className="text-sm"><span className="text-muted">Rol ficticio:</span> <strong>{c.role ? ROLE[c.role] : "Por asignar"}</strong></p>
      <p className="text-sm"><span className="text-muted">Estado contractual:</span> <strong>{c.status ? STATUS[c.status] : "Pendiente de emisión"}</strong> {rehab && <span className="chip !min-h-0 !py-0.5 text-xs">{STATUS.rehabilitado}</span>} <span className="text-xs text-muted">(no es el estatus de mercado)</span></p>
      {/* M4: confianza y tendencia solo llegan para uno mismo (components != null); a terceros no se muestran. */}
      {(c.confidence != null || c.components != null) && <p className="text-sm">
        {c.confidence != null ? <>Confianza del club: <strong>{c.confidence}</strong>/100{trend != null && <> · {trend > 0 ? "▲ +" : "▼ "}{trend}</>}</> : "Confianza: en observación (faltan partidos)."}
      </p>}
      <p className="text-sm">{live != null ? <>Valor {eur(live)} · cláusula ficticia <strong>{eur(clause(live, c.clause_multiplier))}</strong> <span className="text-xs text-muted">(×{c.clause_multiplier})</span></> : "Valor y cláusula: pendientes de emisión."}</p>
      {humo && <p className="text-sm"><span className="text-muted">Expectativas:</span> {humo}</p>}

      {c.goals && <p className="text-sm">Objetivos: {c.goals.completed} de {c.goals.valid} cumplidos</p>}
      {c.components && (
        <p className="flex flex-wrap gap-1 text-xs">
          {COMP.map(([k, l]) => <span key={k} className="chip !min-h-0 !py-0.5">{l} {c.components![k] != null ? Math.round(Number(c.components![k])) : "—"}</span>)}
        </p>
      )}
      <p className="text-xs text-muted">{c.issued ? `Emitido ${J(c.issued)}` : "Pendiente de emisión"} · {c.updated ? `actualizado ${J(c.updated)}` : "Sin partidos aún"}</p>
      <p className="text-sm italic">{c.status ? report(c.status, c.role) : ""}</p>
      {offer && <Offer o={offer} />}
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
              <li key={a.season}>{a.label ?? NOVAL}: {a.role ? ROLE[a.role] : "sin rol"} · {a.status ? STATUS[a.status] : NOVAL}{a.confidence != null && ` · confianza ${a.confidence}`} · {a.value != null ? eur(a.value) : NOVAL} · cláusula {a.clause != null ? eur(a.clause) : NOVAL}</li>
            ))}
          </ul>
        </details>
      )}
    </section>
  );
}
