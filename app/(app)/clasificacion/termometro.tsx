import Link from "next/link";
import { RANKINGS, TEAM_STREAKS, fmtTrend, formLevel, teamLevel, trendArrow, type FormRank, type PlayerForm, type TeamForm } from "@/lib/form";
import { FormBadge, TeamResults } from "@/lib/form-ui";
import { POSITIONS, normalizePositions } from "@/lib/positions";
import { Avatar } from "../../ui";

type P = { id: string; display_name: string; avatar_path: string | null; positions: string[] };

// Termómetro de forma (0137): ranking por índice; inactivos (4 o más ausencias seguidas) y sin datos van aparte.
export function Termometro({ team, players: all, forms, ranks, pos, solid, urls, meId }: {
  team: TeamForm | null; players: P[]; forms: PlayerForm[]; ranks: FormRank[]; pos: string | null; solid: boolean; urls: Record<string, string>; meId: string;
}) {
  const by = new Map(forms.map((f) => [f.player_id, f]));
  const players = all.filter((p) => (!pos || normalizePositions(p.positions)[0] === pos) && (!solid || by.get(p.id)?.provisional === false));
  const href = (p: string | null, s: boolean) => `/clasificacion?t=forma${p ? `&pos=${p}` : ""}${s ? "&solo=consolidados" : ""}`;
  const name = (a: P, b: P) => a.display_name.localeCompare(b.display_name);
  const rank = players.filter((p) => by.get(p.id)?.form != null && !by.get(p.id)!.rusty)
    .sort((a, b) => by.get(b.id)!.form! - by.get(a.id)!.form! || name(a, b));
  const rusty = players.filter((p) => by.get(p.id)?.form != null && by.get(p.id)!.rusty)
    .sort((a, b) => by.get(b.id)!.form! - by.get(a.id)!.form! || name(a, b));
  const evalu = players.filter((p) => by.get(p.id)?.form == null).sort(name);
  const names = new Map(all.map((p) => [p.id, p.display_name]));
  const row = (p: P, i: number | null) => {
    const f = by.get(p.id);
    return (
    <li key={p.id} className={`row flex items-center gap-2 rounded-xl px-2 py-2 ${p.id === meId ? "bg-[var(--brand-tint)] font-semibold text-accent" : ""}`} data-testid="forma-row">
      <span className="min-w-6 shrink-0 text-center font-mono text-muted">{i == null ? "–" : i + 1}</span>
      <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={32} />
      <Link href={`/jugadores/${p.id}`} className="flex min-h-11 min-w-0 flex-1 items-center"><span className="min-w-0">
        <span className="line-clamp-2 [overflow-wrap:anywhere]">{p.display_name}{p.id === meId ? " (tú)" : ""}</span>
        {f?.form != null && <span className="block text-[11px] font-normal text-muted">{formLevel(f.form)} · <span className={f.trend == null ? "" : f.trend >= 3 ? "text-success" : f.trend <= -3 ? "text-danger" : ""}>{trendArrow(f.trend)} {fmtTrend(f.trend)}</span></span>}
      </span></Link>
      <FormBadge f={f} compact />
    </li>
    );
  };
  if (!all.length) return <p className="card text-sm text-muted">Aún no hay jugadores.</p>;
  const on = team ? (Object.keys(TEAM_STREAKS) as (keyof typeof TEAM_STREAKS)[]).filter((k) => team.streaks[k].current >= 2) : [];
  return (
    <>
      {team && (
        <section id="equipo" className="card" data-testid="forma-equipo-detalle">
          <h2 className="text-sm text-muted">Forma del equipo</h2>
          <div className="flex items-center justify-between gap-3">
            <p className="min-w-0 font-semibold">{team.form == null ? "En evaluación" : `${teamLevel(team.form)} · ${team.form}`}</p>
            <TeamResults last={team.last} />
          </div>
          {on.length > 0 && <p className="mt-1 text-xs text-muted">Rachas: {on.map((k) => `${team.streaks[k].current} ${TEAM_STREAKS[k]}`).join(" · ")}</p>}
          {team.last.some((l) => l.incomplete) && <p className="mt-1 text-xs text-muted">Incompleta: algún partido no tiene nota colectiva y cuenta como neutral.</p>}
        </section>
      )}
      <p className="text-xs text-muted">Forma de los últimos 5 partidos jugados (la nota pesa 80 %, premios 15 %, chapas 5 %) menos la falta de rodaje. Con menos de 5 partidos es provisional; tras 4 partidos seguidos sin jugar, inactivo.</p>
      <nav className="flex flex-wrap gap-2" aria-label="Filtros del termómetro">
        {[null, ...POSITIONS].map((p) => (
          <Link key={p ?? "todas"} href={href(p, solid)} scroll={false}className="chip min-h-11 flex-auto justify-center text-xs" aria-pressed={p === pos}>{p ?? "Todas"}</Link>
        ))}
        <Link href={href(pos, !solid)} scroll={false}className="chip min-h-11 flex-auto justify-center whitespace-nowrap text-xs" aria-pressed={solid}>Sin provisionales</Link>
      </nav>
      {rank.length > 0 ? <ol className="card flex flex-col gap-1" aria-label="Termómetro de forma">{rank.map((p, i) => row(p, i))}</ol>
        : <p className="card text-sm text-muted">{pos || solid ? "Nadie en activo con estos filtros." : "Nadie tiene aún forma: hace falta un partido jugado con nota."}</p>}
      {rusty.length > 0 && <section><h2 className="mb-1 text-sm font-semibold">Inactivos</h2><ul className="card flex flex-col gap-1">{rusty.map((p) => row(p, null))}</ul></section>}
      {evalu.length > 0 && <section><h2 className="mb-1 text-sm font-semibold">Sin datos</h2><ul className="card flex flex-col gap-1">{evalu.map((p) => row(p, null))}</ul></section>}
      {ranks.length > 0 && (
        <section data-testid="forma-rankings">
          <h2 className="mb-1 text-sm font-semibold">Rankings de forma</h2>
          <p className="mb-2 text-xs text-muted">De toda la plantilla en activo, con empates compartidos.</p>
          <div className="card grid gap-4 sm:grid-cols-2">
            {Object.entries(RANKINGS).map(([k, r]) => {
              const list = ranks.filter((x) => x.key === k && names.has(x.player_id));
              return list.length > 0 && (
                <div key={k} className="min-w-0">
                  <h3 className="text-sm font-semibold">{r.label}</h3>
                  <p className="text-xs text-muted">{r.hint}</p>
                  <ul>
                    {list.map((x) => (
                      <li key={x.player_id} className="flex items-center gap-2 text-sm">
                        <span className="min-w-5 shrink-0 text-center font-mono text-muted">{x.pos}</span>
                        <Link href={`/jugadores/${x.player_id}`} className="flex min-h-11 min-w-0 flex-1 items-center"><span className="truncate">{names.get(x.player_id)}</span></Link>
                        <span className="shrink-0 font-mono">{r.fmt(Number(x.value))}{x.provisional && <span className="text-[10px] text-muted"> prov.</span>}</span>
                      </li>
                    ))}
                  </ul>
                </div>
              );
            })}
          </div>
        </section>
      )}
    </>
  );
}
