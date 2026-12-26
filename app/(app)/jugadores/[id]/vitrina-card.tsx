import Link from "next/link";
import { LEGENDS, awardDef, fmtMetric, type Showcase } from "@/lib/museum";
import { MONTH_AWARDS } from "@/lib/monthly";
import { fmtEur } from "@/lib/market";
import { ActionForm } from "../../../ui";
import { setShowcase } from "../../museo/actions";

const signed = (v: number) => `${v > 0 ? "+" : ""}${fmtEur(v)}`;

// Vitrina del Museo (player_showcase, 0152): solo premios revelados; mensuales aparte y sin sumar.
export function VitrinaCard({ s, self }: { s: Showcase | null; self: boolean }) {
  if (!s || !(s.awards.length || s.nominations.length || s.legends.length || s.monthly.length)) return null;
  const isFeatured = (a: { season_id: number; key: string }) => s.featured?.season_id === a.season_id && s.featured.key === a.key;
  const awards = (shame: boolean) => s.awards.filter((a) => a.shame === shame).map((a) => {
    const d = awardDef(a.key);
    return (
      <li key={`${a.season_id}-${a.key}`} className="space-y-1">
        <Link href={`/museo/${a.season_id}`} className="flex min-h-11 items-center gap-2">
          <span className="min-w-0 flex-1"><span aria-hidden>{d.emoji}</span> {d.label}
            <span className="block text-xs text-muted">
              {[a.label, a.shared && "compartido", a.source === "vote" && "votado por el vestuario", fmtMetric(a.key, a.metric)].filter(Boolean).join(" · ")}
            </span>
          </span>
          {!!a.pay && <span className={`shrink-0 font-mono ${a.pay > 0 ? "text-success" : "text-danger"}`}>{signed(a.pay)}</span>}
        </Link>
        {self && !isFeatured(a) && (
          <ActionForm action={setShowcase.bind(null, a.season_id, a.key)}>
            <button className="btn-ghost text-xs" aria-label={`Destacar ${d.label} ${a.label}`}>Destacar en mi perfil</button>
          </ActionForm>
        )}
      </li>
    );
  });
  const tabs = [
    { title: "Fama", rows: awards(false) },
    { title: "Vergüenza", rows: awards(true) },
    { title: "Leyendas", rows: s.legends.map((l) => <li key={l.key}><span aria-hidden>{LEGENDS[l.key]?.emoji ?? "🏛️"}</span> {LEGENDS[l.key]?.label ?? l.key}</li>) },
    { title: "Nominaciones", rows: s.nominations.map((n) => <li key={`${n.season_id}-${n.key}`}>{awardDef(n.key).label} <span className="text-xs text-muted">{n.label}</span></li>) },
    { title: "Premios del mes", rows: s.monthly.map((m) => {
      const d = MONTH_AWARDS.find((x) => x.key === m.key);
      return <li key={`${m.month}-${m.key}`}><Link href={`/mes/${m.month}`} className="inline-flex min-h-11 items-center">{d?.emoji ?? "📅"} {d?.label ?? m.key} · {m.month.slice(5)}/{m.month.slice(0, 4)}</Link></li>;
    }) },
  ].filter((t) => t.rows.length);
  return (
    <section className="card space-y-2" data-testid="vitrina">
      <h2 className="font-semibold">Vitrina</h2>
      {s.featured && (
        <div className="rounded-lg border border-line p-3" data-testid="vitrina-destacado">
          <p className="text-xs text-muted">Premio destacado</p>
          <p className="font-semibold"><span aria-hidden>{awardDef(s.featured.key).emoji}</span> {awardDef(s.featured.key).label} · {s.featured.label}</p>
          {self && <ActionForm action={setShowcase.bind(null, null, null)}><button className="btn-ghost text-xs">Quitar destacado</button></ActionForm>}
        </div>
      )}
      <p className="text-sm">Premios positivos: <strong>{s.positive}</strong> · Negativos: <strong>{s.negative}</strong></p>
      {s.balance.map((b) => <p key={b.season_id} className="text-sm">Balance de la gala {b.label}: <strong>{signed(b.total)}</strong></p>)}
      {tabs.map((t) => (
        <details key={t.title}>
          <summary className="min-h-11 content-center font-semibold">{t.title} ({t.rows.length})</summary>
          <ul className="space-y-1 text-sm">{t.rows}</ul>
        </details>
      ))}
      <Link href="/museo" className="inline-flex min-h-11 items-center text-sm text-accent underline">Ver el Museo</Link>
    </section>
  );
}
