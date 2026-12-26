import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { NEG_RECORDS, RECORDS, SECTIONS, matchesFilter, recordDef, type RecordRow } from "@/lib/records";
import { Avatar } from "../../ui";
import { fmtValue, fmtDate } from "./format";

type P = { id: string; display_name: string; avatar_path: string | null };

// Libro de Récords (0092): solo agregados visibles (copia de hasta 3 min, 0141); sin recuentos de votos ni votantes.
export default async function RecordsPage({ searchParams }: PageProps<"/records">) {
  const sp = await searchParams;
  const one = (v: string | string[] | undefined) => (Array.isArray(v) ? v[0] : v);
  const f = { ambito: one(sp.ambito), pol: one(sp.pol), sec: one(sp.sec) };
  const { supabase } = await requireMember();
  const [{ data }, { data: players }, { data: badges }] = await Promise.all([
    supabase.rpc("records_book_cached"),
    supabase.from("players").select("id,display_name,avatar_path"),
    supabase.from("badges").select("key").eq("kind", "negative"),
  ]);
  const negBadges = new Set((badges ?? []).map((b) => b.key as string));
  const isNeg = (key: string) => (key.startsWith("chapa:") ? negBadges.has(key.split(":")[1]) : NEG_RECORDS.has(key));
  const href = (k: keyof typeof f, v?: string) => {
    const q = new URLSearchParams(Object.entries({ ...f, [k]: v }).filter((e): e is [string, string] => !!e[1])).toString();
    return q ? `/records?${q}` : "/records";
  };
  const chips = (k: keyof typeof f, label: string, opts: readonly (readonly [string | undefined, string])[]) => (
    <nav className="flex flex-wrap gap-2" aria-label={label}>
      {opts.map(([v, text]) => (
        <Link key={text} href={href(k, v)} aria-current={f[k] === v ? "page" : undefined}
          className={`chip min-h-11 content-center text-sm ${f[k] === v ? "text-accent" : "text-muted"}`}>{text}</Link>
      ))}
    </nav>
  );
  const rows = new Map(((data ?? []) as RecordRow[]).map((r) => [r.key, r]));
  const byId = new Map(((players ?? []) as P[]).map((p) => [p.id, p]));
  const urls = await signAvatars(supabase, [...byId.values()].map((p) => p.avatar_path));
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Libro de Récords</h1>
      {chips("ambito", "Ámbito", [[undefined, "Todos"], ["individual", "Individuales"], ["equipo", "Equipo"]])}
      {chips("pol", "Polaridad", [[undefined, "Todos"], ["pos", "Positivos"], ["neg", "Negativos"]])}
      {chips("sec", "Sección", [[undefined, "Todas las secciones"], ...SECTIONS.map((s) => [s.key, s.label] as const)])}
      {!rows.size && <p className="card text-muted" data-testid="records-vacio">Aún no hay récords: se escriben con los partidos terminados.</p>}
      {SECTIONS.map((s) => {
        const recs = (s.key !== "chapas"
          ? RECORDS.filter((r) => r.section === s.key && rows.has(r.key))
          : [...rows.values()].filter((r) => r.minor).map(recordDef)
        ).filter((r) => matchesFilter(f, s.key, isNeg(r.key)));
        if (!recs.length) return null;
        return (
          <section key={s.key} className="space-y-2">
            <h2 className="font-semibold">{s.label}</h2>
            {recs.map((def) => {
              const r = rows.get(def.key)!;
              const team = r.holders.every((h) => !h.player_id);
              return (
                <article key={def.key} className="card space-y-2" data-testid={`record-${def.key}`}>
                  <div className="flex items-start gap-3">
                    <span className="text-2xl" aria-hidden>{def.emoji}</span>
                    <span className="min-w-0 flex-1">
                      <Link href={`/records/${def.key}`} className="block min-h-11 content-center font-semibold underline">{def.label}</Link>
                      <span className="block font-mono text-xl font-extrabold text-accent">{fmtValue(def.key, def.unit, r.value, s.key)}</span>
                    </span>
                  </div>
                  {r.holders.some((h) => h.provisional) && <p className="text-xs text-muted">Provisional hasta que acabe la temporada</p>}
                  {r.holders.length > 1 && <p className="text-xs text-muted">{team ? `Igualado en ${r.holders.length} partidos` : `Compartido por ${r.holders.length}`}</p>}
                  <ul className="space-y-1 text-sm">
                    {r.holders.map((h, i) => {
                      const p = h.player_id ? byId.get(h.player_id) : null;
                      const when = h.match_id ? `${h.jornada ? `J${h.jornada} · ` : ""}desde ${h.played_on ? fmtDate(h.played_on) : "?"}` : "";
                      return (
                        <li key={`${h.player_id}-${h.match_id}-${i}`} className="flex min-h-11 items-center gap-2">
                          {p ? (
                            <Link href={`/jugadores/${p.id}`} className="flex min-w-0 flex-1 items-center gap-2">
                              <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={32} />
                              <span className="truncate font-semibold">{p.display_name}</span>
                            </Link>
                          ) : (
                            <span className="flex-1 font-semibold">{h.player_id ? "Jugador" : "Equipo"}</span>
                          )}
                          {when && (h.match_id
                            ? <Link href={`/partidos/${h.match_id}`} className="shrink-0 text-xs text-muted underline">{when}</Link>
                            : <span className="shrink-0 text-xs text-muted">{when}</span>)}
                        </li>
                      );
                    })}
                  </ul>
                  {r.times_broken != null && r.times_broken > 0 && <p className="text-xs text-muted">Batido {r.times_broken} {r.times_broken === 1 ? "vez" : "veces"}</p>}
                </article>
              );
            })}
          </section>
        );
      })}
    </>
  );
}
