import Link from "next/link";
import { requireMember, signAvatars } from "@/lib/session";
import { DIFFICULTIES, DIFFICULTY, STATE_LABEL, lastTen, rankBy, xpRank, type MissionProfile, type MissionRankRow } from "@/lib/missions";
import { Avatar } from "../../ui";

type P = { id: string; display_name: string; avatar_path: string | null };
const eur = (v: number) => `+${Number(v).toLocaleString("es-ES")} €`;

// Misiones secretas (0095): perfil de agente propio y ranking de XP. Solo misiones desclasificadas (votación cerrada).
export default async function MisionesPage() {
  const { supabase, player } = await requireMember();
  const [{ data: prof }, { data: rank }, { data: players }] = await Promise.all([
    supabase.rpc("mission_profile", { p_player: player.id }),
    supabase.rpc("mission_ranking"),
    supabase.from("players").select("id,display_name,avatar_path"),
  ]);
  const p = prof as MissionProfile | null;
  const byId = new Map(((players ?? []) as P[]).map((x) => [x.id, x]));
  const rows = ((rank ?? []) as MissionRankRow[]).filter((r) => byId.has(r.player_id));
  const urls = await signAvatars(supabase, rows.map((r) => byId.get(r.player_id)?.avatar_path));
  const r = xpRank(p?.xp ?? 0);
  const recent = lastTen(p?.history ?? []);
  const rankings = [
    { title: "Ranking por éxito", note: "Mínimo 5 misiones válidas.", list: rankBy(rows.filter((x) => x.valid >= 5), (x) => Number(x.success)), unit: " %" },
    { title: "Ranking por legendarias", note: "Legendarias cumplidas.", list: rankBy(rows.filter((x) => x.legendary > 0), (x) => x.legendary), unit: " 🔴" },
  ];
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Misiones secretas</h1>

      <section className="card space-y-2" data-testid="perfil-agente">
        <h2 className="font-semibold">🕵️ Tu perfil de agente</h2>
        <p className="text-lg font-extrabold text-accent">{r.label}</p>
        <p className="text-sm text-muted">{p?.xp ?? 0} XP{r.next ? ` · faltan ${r.next.missing} para ${r.next.label}` : ""}</p>
        {r.next && (
          <div role="progressbar" aria-label={`Progreso hacia ${r.next.label}`} aria-valuemin={0} aria-valuemax={100} aria-valuenow={r.next.progress} className="h-2 overflow-hidden rounded-full bg-line">
            <div className="h-full bg-accent" style={{ width: `${r.next.progress}%` }} />
          </div>
        )}
        <p className="text-sm">
          {p?.completed ?? 0}/{p?.valid ?? 0} cumplidas{p?.valid ? ` · ${Math.round((100 * p.completed) / p.valid)} %` : ""}
          {" · "}{eur(p?.value ?? 0)} logrados · racha {p?.streak ?? 0} (mejor {p?.best_streak ?? 0})
        </p>
        {recent.valid > 0 && <p className="text-sm">Últimas 10: {recent.completed}/{recent.valid} · {recent.pct} %</p>}
        <ul className="space-y-1 text-sm">
          {DIFFICULTIES.map((d) => {
            const b = p?.by_difficulty?.[d] ?? { completed: 0, valid: 0 };
            return <li key={d}>{DIFFICULTY[d].emoji} {DIFFICULTY[d].label}: {b.completed}/{b.valid}</li>;
          })}
        </ul>
        {!!p?.history.length && (
          <details>
            <summary className="cursor-pointer text-sm text-muted">Historial</summary>
            <ul className="mt-2 space-y-1 text-sm">
              {p.history.map((h) => (
                <li key={h.match_id}>
                  <Link href={`/partidos/${h.match_id}`} className="underline">{h.jornada ? `J${h.jornada}` : h.opponent}</Link>
                  {" · "}{h.name}: {STATE_LABEL[h.state]}
                </li>
              ))}
            </ul>
          </details>
        )}
        <p className="text-xs text-muted">Las anuladas (no jugaste o faltan datos) no cuentan. El fallo no resta valor.</p>
      </section>

      <h2 className="font-semibold">Ranking de XP de la temporada</h2>
      {rows.length ? (
        <ol className="space-y-2" data-testid="ranking-misiones">
          {rows.map((x) => {
            const pl = byId.get(x.player_id)!;
            return (
              <li key={x.player_id} className="card !py-3">
                <Link href={`/jugadores/${x.player_id}`} className="flex min-h-11 items-center gap-3">
                  <span className="w-6 text-center font-semibold text-muted">{x.pos}</span>
                  <Avatar url={urls[pl.avatar_path ?? ""]} name={pl.display_name} size={36} />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-semibold">{pl.display_name}</span>
                    <span className="block text-xs text-muted">{xpRank(x.xp).label} · {x.completed}/{x.valid} · {x.success} %</span>
                  </span>
                  <span className="font-semibold text-accent">{x.xp} XP</span>
                </Link>
              </li>
            );
          })}
        </ol>
      ) : (
        <p className="card text-muted">Aún no hay misiones desclasificadas.</p>
      )}

      {rankings.map((k) => k.list.length > 0 && (
        <details key={k.title} className="card">
          <summary className="min-h-11 cursor-pointer content-center font-semibold">{k.title}</summary>
          <p className="text-xs text-muted">{k.note}</p>
          <ol className="mt-2 text-sm">
            {k.list.map(({ row, pos, value }) => (
              <li key={row.player_id}>
                <Link href={`/jugadores/${row.player_id}`} className="flex min-h-11 items-center gap-3">
                  <span className="w-6 text-center font-semibold text-muted">{pos}</span>
                  <span className="min-w-0 flex-1 truncate">{byId.get(row.player_id)!.display_name}</span>
                  <span className="font-semibold text-accent">{value}{k.unit}</span>
                </Link>
              </li>
            ))}
          </ol>
        </details>
      ))}
    </>
  );
}
