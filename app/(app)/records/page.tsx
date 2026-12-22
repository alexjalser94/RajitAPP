import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { fmtEur } from "@/lib/market";
import { RECORDS, SECTIONS, type RecordRow } from "@/lib/records";
import { Avatar } from "../../ui";

type P = { id: string; display_name: string; avatar_path: string | null };

const NOTES = new Set(["nota_max", "nota_min", "forma_max"]);
const num = (v: number, d = 0) => Number(v).toLocaleString("es-ES", { maximumFractionDigits: d });

// Valor con su unidad: euros, notas (2 decimales), rachas en partidos, diferencias de goles.
function fmtValue(key: string, unit: string | undefined, v: number, section: string) {
  if (unit === "€") return `${key.includes("subida") || key === "retos_balance" ? (v > 0 ? "+" : "") : ""}${fmtEur(v)}`;
  if (NOTES.has(key)) return num(v, 2);
  if (section === "racha" || key === "partidos_total") return `${num(v)} partido${v === 1 ? "" : "s"}`;
  if (key === "victoria_max" || key === "derrota_max") return `${num(v)} goles de diferencia`;
  if (section === "equipo") return `${num(v)} goles`;
  const u = unit ?? (key.startsWith("goles") ? "goles" : key.startsWith("asistencias") ? "asist." : undefined);
  return u ? `${num(v)} ${u}` : num(v);
}

const fmtDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" });

// Libro de Récords (0092): solo agregados visibles (records_book); sin recuentos de votos ni votantes.
export default async function RecordsPage() {
  const { supabase } = await requireMember();
  const [{ data }, { data: players }] = await Promise.all([
    supabase.rpc("records_book"),
    supabase.from("players").select("id,display_name,avatar_path"),
  ]);
  const rows = new Map(((data ?? []) as RecordRow[]).map((r) => [r.key, r]));
  const byId = new Map(((players ?? []) as P[]).map((p) => [p.id, p]));
  const urls = await signAvatars(supabase, [...byId.values()].map((p) => p.avatar_path));
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Libro de Récords</h1>
      {!rows.size && <p className="card text-muted" data-testid="records-vacio">Aún no hay récords: se escriben con los partidos terminados.</p>}
      {SECTIONS.map((s) => {
        const recs = RECORDS.filter((r) => r.section === s.key && rows.has(r.key));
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
                      <span className="block font-semibold">{def.label}</span>
                      <span className="block font-mono text-xl font-extrabold text-accent">{fmtValue(def.key, def.unit, r.value, s.key)}</span>
                    </span>
                  </div>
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
