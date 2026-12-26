import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { recordDef, recordRule, type RecordDetail, type RecordMark } from "@/lib/records";
import { fmtValue, when } from "../format";

const EVENTS = { ESTABLISHED: "Primera marca", TIED: "Igualada", BROKEN: "Batida", SELF_IMPROVED: "Mejora propia", RECAPTURED: "Reconquista" };

// Ficha de un récord (0144): marca, dueños, anterior, jornadas en propiedad, top 5 e historial.
export default async function RecordPage({ params, searchParams }: PageProps<"/records/[key]">) {
  const key = (await params).key.replaceAll("%3A", ":");
  if (!/^[a-z0-9_:]{1,80}$/.test(key)) notFound();
  const t = Number((await searchParams).t);
  const season = Number.isInteger(t) && t > 0 ? t : null;
  const { supabase } = await requireMember();
  const [{ data, error }, { data: players }, { data: seasonRows }] = await Promise.all([
    supabase.rpc("record_detail", { p_key: key, p_season: season }),
    supabase.from("players").select("id,display_name"),
    supabase.rpc("season_list"),
  ]);
  if (error) throw new Error(error.message);
  if (!data) notFound();
  const r = data as RecordDetail;
  const def = recordDef(r);
  const names = new Map(((players ?? []) as { id: string; display_name: string }[]).map((p) => [p.id, p.display_name]));
  const seasons = (seasonRows ?? []) as { id: number; label: string }[];
  const fmt = (v: number) => fmtValue(r.key, def.unit, v, def.section);
  const who = (ids: string[]) => ids.map((id) => names.get(id) ?? "Jugador").join(", ") || "Equipo";
  const mark = (m: RecordMark) => (
    <>
      {m.player_id ? <Link href={`/jugadores/${m.player_id}`} className="min-w-0 flex-1 truncate font-semibold">{who([m.player_id])}</Link>
        : <span className="flex-1 font-semibold">Equipo</span>}
      {m.match_id && <Link href={`/partidos/${m.match_id}`} className="shrink-0 text-xs text-muted underline">{when(m)}</Link>}
    </>
  );
  const chip = (href: string, label: string, on: boolean) => (
    <Link key={href} href={href} aria-current={on ? "page" : undefined} className={`chip min-h-11 content-center text-sm ${on ? "text-accent" : "text-muted"}`}>{label}</Link>
  );
  const base = `/records/${r.key}`;
  return (
    <>
      <Link href="/records" className="inline-flex min-h-11 items-center text-sm text-muted">← Libro de Récords</Link>
      <h1><span aria-hidden>{def.emoji}</span> {def.label}</h1>
      <p className="text-sm text-muted">{r.neg ? "Récord negativo" : "Récord positivo"} · {r.dir === "max" ? "cuanto más, más récord" : "cuanto menos, más récord"}</p>
      {seasons.length > 0 && (
        <nav className="flex flex-wrap gap-2" aria-label="Temporada">
          {chip(base, "Histórico", !season)}
          {seasons.map((s) => chip(`${base}?t=${s.id}`, s.label, season === s.id))}
        </nav>
      )}
      <section className="card space-y-2" data-testid="record-marca">
        {r.value == null ? <p className="text-muted">Sin datos{season ? " en esta temporada" : ""}.</p> : (
          <>
            <p className="font-mono text-2xl font-extrabold text-accent">{fmt(r.value)}</p>
            {r.holders.some((h) => h.provisional) && <p className="text-xs text-muted">Provisional hasta que acabe la temporada</p>}
            {r.holders.length > 1 && <p className="text-xs text-muted">Compartido ({r.holders.length})</p>}
            <ul className="space-y-1 text-sm">{r.holders.map((h) => <li key={`${h.player_id}-${h.match_id}`} className="flex min-h-11 items-center gap-2">{mark(h)}</li>)}</ul>
          </>
        )}
        {r.previous && <p className="text-sm">Marca anterior: {fmt(r.previous.value)}{r.previous.owners.length ? ` (${who(r.previous.owners)})` : ""}</p>}
        {r.held.map((h) => <p key={h.player_id} className="text-sm">{who([h.player_id])}: {h.jornadas} {h.jornadas === 1 ? "jornada" : "jornadas"} en propiedad</p>)}
        {!season && <p className="text-xs text-muted">Batido por otros: {r.broken} · Mejoras propias: {r.self_improved}</p>}
        {recordRule(r.key) && <p className="text-xs text-muted">{recordRule(r.key)}</p>}
      </section>
      {r.top.length > 0 && (
        <section className="card space-y-1" data-testid="record-top">
          <h2 className="font-semibold">Top 5</h2>
          <ol className="text-sm">
            {r.top.map((m) => (
              <li key={`${m.player_id}-${m.match_id}`} className="flex min-h-11 items-center gap-2">
                <span className="w-6 text-muted">{m.rank}.</span>{mark(m)}<span className="shrink-0 font-mono">{fmt(m.value)}</span>
              </li>
            ))}
          </ol>
        </section>
      )}
      {r.history.length > 0 && (
        <section className="card space-y-2" data-testid="record-historial">
          <h2 className="font-semibold">Historial</h2>
          {r.key === "retos_balance" && <p className="text-xs text-muted">El historial guarda el máximo alcanzado; la marca de arriba es el neto actual.</p>}
          <ol className="space-y-1 text-sm">
            {[...r.history].reverse().map((e) => (
              <li key={`${e.match_id}-${e.type}`} className="flex flex-wrap items-center gap-x-2">
                <Link href={`/partidos/${e.match_id}`} className="min-h-11 content-center text-xs text-muted underline">{when(e)}</Link>
                <span>{EVENTS[e.type]}: <b>{fmt(e.value)}</b>{e.owners.length ? ` · ${who(e.owners)}` : ""}</span>
              </li>
            ))}
          </ol>
        </section>
      )}
    </>
  );
}
