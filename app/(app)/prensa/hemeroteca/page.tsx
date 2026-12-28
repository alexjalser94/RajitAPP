import Link from "next/link";
import { requireMember } from "@/lib/session";
import { modalityLabel } from "@/lib/challenges";
import { recordLabel } from "@/lib/records";
import { label as humoLabel } from "@/lib/humometro";
import { editionDate, headline, issueLabel, type IssueRow } from "@/lib/press";

const PAGE = 20;

// Hemeroteca: ejemplares publicados, del más reciente al más antiguo. El histórico sin numerar sale como «Archivo».
export default async function HemerotecaPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const sp = await searchParams;
  // Entero >= 0 y con p_offset (page * PAGE) dentro de int4.
  const page = Math.min(Math.max(0, Math.floor(Number(sp.p)) || 0), Math.floor(2147483647 / PAGE));
  const type = sp.t === "extra" || sp.t === "ordinaria" ? sp.t : null;
  const { supabase } = await requireMember();
  const { data, error } = await supabase.rpc("press_issues", { p_type: type, p_limit: PAGE, p_offset: page * PAGE });
  if (error) throw new Error(`press_issues: ${error.message}`);
  const rows = (data ?? []) as IssueRow[];
  const q = (p: number) => `/prensa/hemeroteca?p=${p}${type ? `&t=${type}` : ""}`;
  return (
    <>
      <Link href="/prensa" className="inline-flex min-h-11 items-center text-sm text-muted">← El Rajitas</Link>
      <h1 className="font-serif">Hemeroteca</h1>
      <form className="flex gap-2" aria-label="Filtrar ejemplares">
        <select name="t" defaultValue={type ?? ""} aria-label="Tipo" className="min-h-11 rounded border border-line bg-transparent p-1">
          <option value="">Todos</option>
          <option value="ordinaria">Ordinarios</option>
          <option value="extra">Extraordinarios</option>
        </select>
        <button className="btn-ghost min-h-11">Filtrar</button>
      </form>
      {!rows.length && <p className="card text-muted">No hay ejemplares.</p>}
      {rows.map((r) => (
        <Link key={r.id} href={`/prensa?n=${r.id}`} className="card block min-w-0 break-words" data-testid="ejemplar">
          <p className="text-xs uppercase tracking-wide text-accent">
            {issueLabel(r)}{r.nominal_monday ? ` · ${editionDate(r)}` : ""}{r.partial ? " · Parcial" : ""}
          </p>
          {r.cover && <p className="font-serif text-lg font-extrabold">{headline(r.cover, modalityLabel, recordLabel, humoLabel).title}</p>}
        </Link>
      ))}
      <div className="flex justify-between text-sm">
        {page > 0 ? <Link href={q(page - 1)}>← Más recientes</Link> : <span />}
        {rows.length === PAGE && <Link href={q(page + 1)}>Anteriores →</Link>}
      </div>
    </>
  );
}
