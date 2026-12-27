import { TeamCrest } from "../../../ui";

export type StatsWrapped = {
  played: number; rated: number; avg_score: number | null; rank: number | null; ranked: number;
  awards: { mvp: number; dandy: number; vaya_dia: number };
  season?: string; best: { opponent: string; score: number } | null; worst: { opponent: string; score: number } | null;
};
export type StatsActions = {
  goals: number; assists: number; yellow: number; reds: number; penScored: number; penMissed: number; own: number;
  keeper: { saved: number; conceded: number } | null;
};

const n = (v: number | null | undefined) => (v == null ? "—" : Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 }));
const MEDAL = ["🥇", "🥈", "🥉"];
// Verde >= 7, ámbar 5-7, rojo < 5.
const level = (s: number | null) =>
  s == null ? "text-muted" : s >= 7 ? "text-emerald-600 dark:text-emerald-400" : s >= 5 ? "text-amber-600 dark:text-amber-400" : "text-red-600 dark:text-red-400";

function Hero({ value, label, sub, cls = "" }: { value: string; label: string; sub?: string; cls?: string }) {
  return (
    <div className="flex min-w-0 flex-col items-center rounded-xl border border-line px-1 py-3 text-center">
      <span className={`whitespace-nowrap text-[clamp(1.25rem,7vw,1.875rem)] font-extrabold leading-none ${cls}`}>{value}</span>
      <span className="mt-1.5 text-xs font-semibold leading-tight [overflow-wrap:anywhere]">{label}</span>
      {sub && <span className="text-[11px] text-muted">{sub}</span>}
    </div>
  );
}

function Cell({ emoji, value, label, accent }: { emoji: string; value: number; label: string; accent?: boolean }) {
  const on = value > 0;
  return (
    <div
      className={`flex min-w-0 flex-col items-center rounded-xl border px-1 py-2 text-center ${on ? (accent ? "border-brand bg-brand/10" : "border-line-strong") : "border-line opacity-50"}`}
    >
      <span aria-hidden className="text-xl leading-none">{emoji}</span>
      <span className="mt-1 text-2xl font-extrabold leading-none">{value}</span>
      <span className="mt-1 break-words text-[11px] leading-tight text-muted [overflow-wrap:anywhere]">{label}</span>
    </div>
  );
}

function Match({ kind, m }: { kind: "best" | "worst"; m: { opponent: string; score: number } }) {
  const best = kind === "best";
  const tone = best ? "bg-emerald-500/10 border-emerald-500/30" : "bg-red-500/10 border-red-500/30";
  return (
    <div className={`rounded-xl border p-3 ${tone}`}>
      <div className="flex items-center justify-between gap-3">
        <div className="min-w-0">
          <p className="text-xs font-semibold text-muted">{best ? "⬆️ Mejor partido" : "⬇️ Peor partido"}</p>
          <p className="mt-1 flex items-center gap-2 text-sm font-semibold">
            <TeamCrest name={m.opponent} size={22} />
            <span className="min-w-0 break-words [overflow-wrap:anywhere]">{m.opponent}</span>
          </p>
        </div>
        <span className={`text-3xl font-extrabold leading-none ${level(m.score)}`}>{n(m.score)}</span>
      </div>
      <div className="mt-2 h-1.5 overflow-hidden rounded-full bg-line" role="img" aria-label={`${n(m.score)} sobre 10`}>
        <div className={`h-full rounded-full ${best ? "bg-emerald-500" : "bg-red-500"}`} style={{ width: `${Math.max(0, Math.min(10, m.score)) * 10}%` }} />
      </div>
    </div>
  );
}

export function StatsCard({ w, acts }: { w: StatsWrapped; acts: StatsActions | null }) {
  const top = w.rank && w.rank <= 3 ? MEDAL[w.rank - 1] : "";
  return (
    <section className="card flex flex-col gap-3">
      <h2>Estadísticas {w.season ? `temporada ${w.season}` : "de la temporada"}</h2>
      <div className="grid grid-cols-3 gap-2">
        <Hero value={n(w.avg_score)} label="Nota media" cls={level(w.avg_score)} />
        <Hero value={w.rank ? `${top}${w.rank}º` : "—"} label="Puesto en medias" sub={w.rank ? `de ${w.ranked}` : undefined} />
        <Hero value={String(w.played)} label="Partidos jugados" sub={`${w.rated} ${w.rated === 1 ? "valorado" : "valorados"}`} />
      </div>
      <div className="grid grid-cols-3 gap-2">
        <Cell emoji="🏆" value={w.awards.mvp} label="MVP" accent />
        <Cell emoji="🎩" value={w.awards.dandy} label="Dandy" accent />
        <Cell emoji="🗑️" value={w.awards.vaya_dia} label="ÑVP" accent />
      </div>
      {acts && (
        <div className={`grid gap-2 ${acts.keeper ? "grid-cols-3" : "grid-cols-4"}`}>
          <Cell emoji="⚽" value={acts.goals} label="Goles" />
          <Cell emoji="🅰️" value={acts.assists} label="Asistencias" />
          <Cell emoji="🟨" value={acts.yellow} label="Amarillas" />
          <Cell emoji="🟥" value={acts.reds} label="Rojas" />
          <Cell emoji="🎯" value={acts.penScored} label="Penaltis marcados" />
          <Cell emoji="❌" value={acts.penMissed} label="Penaltis fallados" />
          <Cell emoji="🥅" value={acts.own} label="Goles en propia" />
          {acts.keeper && <Cell emoji="🧤" value={acts.keeper.saved} label="Penaltis parados" />}
          {acts.keeper && <Cell emoji="🚫" value={acts.keeper.conceded} label="Goles encajados" />}
        </div>
      )}
      {w.best && <Match kind="best" m={w.best} />}
      {w.worst && <Match kind="worst" m={w.worst} />}
    </section>
  );
}
