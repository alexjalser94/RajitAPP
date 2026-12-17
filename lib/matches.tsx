import type { createClient } from "@/lib/supabase/server";

type Db = Awaited<ReturnType<typeof createClient>>;

export type Match = {
  id: string;
  played_on: string;
  opponent: string;
  goals_for: number;
  goals_against: number;
  coach_player_id: string | null;
  published: boolean;
  voting_opens_at: string | null;
  voting_closes_at: string;
  jornada: number | null;
  kickoff: string | null; // HH:MM:SS
  is_home: boolean;
  venue: string | null;
  finished: boolean;
};

export const MATCH_COLS = "id,played_on,opponent,goals_for,goals_against,coach_player_id,published,voting_opens_at,voting_closes_at,jornada,kickoff,is_home,venue,finished";

export const fmtDate = (d: string) =>
  new Date(`${d}T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", weekday: "short", day: "numeric", month: "short" });

export const votingDeadlinePassed = (m: Match, now = Date.now()) => Date.parse(m.voting_closes_at) <= now;

export function votingStatus(m: Match, now = Date.now()) {
  if (!m.published) return "draft";
  if (votingDeadlinePassed(m, now)) return "closed";
  if (!m.voting_opens_at) return "unscheduled";
  if (Date.parse(m.voting_opens_at) > now) return "scheduled";
  return "open";
}

export const VOTING_STATUS_LABEL = {
  draft: "Borrador",
  unscheduled: "Falta la hora de inicio",
  scheduled: "Votación aún no abierta",
  open: "Votación abierta",
  closed: "Votación cerrada",
};

const fmtVotingTime = (date: string) => new Date(date).toLocaleString("es-ES", {
  timeZone: "Europe/Madrid",
  dateStyle: "short",
  timeStyle: "short",
});

export function votingMessage(m: Match, status: ReturnType<typeof votingStatus>) {
  if (status === "unscheduled") return "Un administrador debe indicar la hora de inicio del partido.";
  if (status === "scheduled" && m.voting_opens_at) return `La votación se abre el ${fmtVotingTime(m.voting_opens_at)}.`;
  if (status === "open") return `Votación abierta hasta el ${fmtVotingTime(m.voting_closes_at)}.`;
  return VOTING_STATUS_LABEL[status];
}

export const SIGNUP_ROLES = { player: "Jugador", coach: "DT", spectator: "Espectador" } as const;
export type SignupRole = keyof typeof SIGNUP_ROLES;

// Partidos publicados y abiertos en los que estoy convocado y aún no he votado.
export async function pendingVotes(supabase: Db, me: string): Promise<Match[]> {
  const [{ data: att }, { data: ballots }] = await Promise.all([
    supabase.from("attendance").select("match_id").eq("player_id", me),
    supabase.from("ballots").select("match_id").eq("voter_id", me),
  ]);
  const voted = new Set((ballots ?? []).map((b) => b.match_id));
  const ids = (att ?? []).map((a) => a.match_id).filter((id) => !voted.has(id));
  if (!ids.length) return [];
  const now = new Date().toISOString();
  const { data } = await supabase
    .from("matches")
    .select(MATCH_COLS)
    .in("id", ids)
    .eq("published", true)
    .lte("voting_opens_at", now)
    .gt("voting_closes_at", now)
    .order("played_on");
  return (data ?? []) as Match[];
}

export type MatchReport = {
  player_id: string; goals: number; yellow_cards: number; red_card: boolean; own_goals: number; assists: number; red_reason: string | null;
  pen_committed: number; pen_missed: number; pen_scored: number; pen_won: number; fk_goals: number; bicycle_goals: number; goals_conceded: number;
};
export const REPORT_COLS = "player_id,goals,yellow_cards,red_card,own_goals,assists,red_reason,pen_committed,pen_missed,pen_scored,pen_won,fk_goals,bicycle_goals,goals_conceded";

// Campos extra del informe: [columna, etiqueta corta].
const EXTRA_FIELDS = [
  ["pen_scored", "Pen. marcado"],
  ["pen_missed", "Pen. fallado"],
  ["pen_won", "Pen. provocado"],
  ["pen_committed", "Pen. cometido"],
  ["fk_goals", "Gol de falta"],
  ["bicycle_goals", "Gol de chilena"],
] as const;

// Campos del informe (goles, en propia, tarjetas como casillas). La 2ª amarilla implica la 1ª (se resuelve al guardar).
// goalkeeper: muestra "Encajados"; concededDefault: propuesta (goles en contra) si es el único portero.
// mates: compañeros que jugaron (sin el del informe); given: asistencias ya guardadas por goleador.
export function ReportFields({ r, played, idPrefix, goalkeeper = false, concededDefault = 0, mates = [], given = {} }: {
  r?: MatchReport; played: boolean; idPrefix: string; goalkeeper?: boolean; concededDefault?: number;
  mates?: { id: string; name: string }[]; given?: Record<string, number>;
}) {
  const y = r?.yellow_cards ?? 0;
  // Informes antiguos (0022) con asistencias sin destinatario.
  const pending = (r?.assists ?? 0) - Object.values(given).reduce((a, n) => a + n, 0);
  return (
    <div className="flex flex-wrap items-center gap-3">
      {played && (
        <>
          <label htmlFor={`${idPrefix}-goals`} className="text-sm">⚽ Goles</label>
          <input id={`${idPrefix}-goals`} name="goals" type="number" min={0} max={30} defaultValue={r?.goals ?? 0} className="input w-16" />
          <label htmlFor={`${idPrefix}-own`} className="text-sm">🥅 En propia</label>
          <input id={`${idPrefix}-own`} name="own_goals" type="number" min={0} max={10} defaultValue={r?.own_goals ?? 0} className="input w-16" />
          {goalkeeper && (
            <>
              <label htmlFor={`${idPrefix}-conceded`} className="text-sm">🧤 Encajados</label>
              <input id={`${idPrefix}-conceded`} name="conceded" type="number" min={0} max={30} defaultValue={r?.goals_conceded ?? concededDefault} className="input w-16" />
            </>
          )}
          <details className="w-full">
            <summary className="cursor-pointer text-sm text-muted">Penaltis, faltas, chilena</summary>
            <div className="mt-2 flex flex-wrap gap-2">
              {EXTRA_FIELDS.map(([k, label]) => (
                <label key={k} htmlFor={`${idPrefix}-${k}`} className="flex flex-col text-xs">
                  {label}
                  <input id={`${idPrefix}-${k}`} name={k} type="number" min={0} max={10} defaultValue={r?.[k] ?? 0} className="input w-14" />
                </label>
              ))}
            </div>
          </details>
          <details className="w-full" open={pending > 0}>
            <summary className="cursor-pointer text-sm text-muted">👟 Asistencias: ¿a quién?</summary>
            {pending > 0 && <p className="mt-1 text-xs text-danger">Indica a quién diste tus {r?.assists} asistencias.</p>}
            <div className="mt-2 flex flex-wrap gap-2">
              {mates.map((p) => (
                <label key={p.id} htmlFor={`${idPrefix}-as-${p.id}`} className="flex flex-col text-xs">
                  {p.name}
                  <input id={`${idPrefix}-as-${p.id}`} name={`assist:${p.id}`} type="number" min={0} max={30} defaultValue={given[p.id] ?? 0} className="input w-14" />
                </label>
              ))}
              {!mates.length && <p className="text-xs text-muted">No hay compañeros que jugaran.</p>}
            </div>
          </details>
        </>
      )}
      <div className="flex gap-2">
        <label className="chip min-h-11 min-w-11 justify-center" aria-label="Primera tarjeta amarilla">
          <input name="yellow1" type="checkbox" className="sr-only" defaultChecked={y >= 1} />🟨
        </label>
        <label className="chip min-h-11 min-w-11 justify-center" aria-label="Segunda tarjeta amarilla (incluye la primera)">
          <input name="yellow2" type="checkbox" className="sr-only" defaultChecked={y >= 2} />🟨🟨
        </label>
        <label className="chip min-h-11 min-w-11 justify-center" aria-label="Tarjeta roja">
          <input name="red" type="checkbox" className="sr-only" defaultChecked={r?.red_card ?? false} />🟥
        </label>
        {/* Solo cuenta con la roja marcada: sin roja el servidor guarda null. */}
        <select name="red_reason" aria-label="Motivo de la roja" defaultValue={r?.red_reason ?? ""} className="input w-auto">
          <option value="">Motivo</option>
          <option value="hablar">Hablar</option>
          <option value="patada">Patada</option>
          <option value="otra">Otra</option>
        </select>
      </div>
    </div>
  );
}

export type Assist = { assister_id: string; scorer_id: string; n: number };
export const ASSIST_COLS = "assister_id,scorer_id,n";

// assister_id → "👟→Ana ×2 👟→Luis" (sin destinatario guardado, cae al "👟" repetido).
export function assistLabels(list: Assist[], names: Record<string, string>) {
  const out: Record<string, string> = {};
  for (const a of list) out[a.assister_id] = `${out[a.assister_id] ? `${out[a.assister_id]} ` : ""}👟→${names[a.scorer_id] ?? "?"}${a.n > 1 ? ` ×${a.n}` : ""}`;
  return out;
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Campos "assist:<uuid>" → [{ scorer, n }] (solo n de 1 a 30; el servidor revalida todo).
function readAssists(fd: FormData) {
  const out: { scorer: string; n: number }[] = [];
  for (const [k, v] of fd.entries()) {
    if (!k.startsWith("assist:")) continue;
    const scorer = k.slice(7);
    const n = Number.parseInt(String(v), 10);
    if (UUID_RE.test(scorer) && n >= 1 && n <= 30) out.push({ scorer, n });
  }
  return out;
}

export function readReport(fd: FormData) {
  const n = (k: string) => Number.parseInt(String(fd.get(k) ?? "0"), 10) || 0;
  return {
    p_goals: n("goals"),
    p_own_goals: n("own_goals"),
    p_yellow: fd.get("yellow2") === "on" ? 2 : fd.get("yellow1") === "on" ? 1 : 0,
    p_red: fd.get("red") === "on",
    p_assists_to: readAssists(fd),
    p_red_reason: fd.get("red") === "on" && ["hablar", "patada", "otra"].includes(String(fd.get("red_reason"))) ? String(fd.get("red_reason")) : null,
    p_pen_committed: n("pen_committed"),
    p_pen_missed: n("pen_missed"),
    p_pen_scored: n("pen_scored"),
    p_pen_won: n("pen_won"),
    p_fk_goals: n("fk_goals"),
    p_bicycle_goals: n("bicycle_goals"),
    p_conceded: n("conceded"),
  };
}

// Aviso de cuadre de goles informados frente al marcador.
export function GoalsBalance({ reports, goalsFor }: { reports: MatchReport[]; goalsFor: number }) {
  const sum = reports.reduce((n, r) => n + r.goals, 0);
  if (sum === goalsFor) return <p className="mt-2 text-xs text-success">Los goles cuadran con el marcador ✓</p>;
  if (sum > goalsFor) return null;
  return <p className="mt-2 text-xs text-muted">Faltan {goalsFor - sum} goles por asignar al marcador ({sum} de {goalsFor})</p>;
}

// Partidos terminados en los que estoy en la alineación y aún no he dado mi informe.
export async function pendingReports(supabase: Db, me: string): Promise<Match[]> {
  const [{ data: att }, { data: reps }] = await Promise.all([
    supabase.from("attendance").select("match_id").eq("player_id", me),
    supabase.from("match_reports").select("match_id").eq("player_id", me),
  ]);
  const done = new Set((reps ?? []).map((r) => r.match_id));
  const ids = (att ?? []).map((a) => a.match_id).filter((id) => !done.has(id));
  if (!ids.length) return [];
  const { data } = await supabase
    .from("matches")
    .select(MATCH_COLS)
    .in("id", ids)
    .eq("published", true)
    .eq("finished", true)
    .order("played_on");
  return (data ?? []) as Match[];
}

export function Score({ m }: { m: Pick<Match, "goals_for" | "goals_against"> }) {
  const color = m.goals_for > m.goals_against ? "text-success" : m.goals_for < m.goals_against ? "text-danger" : "text-muted";
  return (
    <span className={`shrink-0 whitespace-nowrap font-mono text-2xl font-bold ${color}`}>
      {m.goals_for} - {m.goals_against}
    </span>
  );
}
export const AWARDS = { mvp: "🏆 MVP", dandy: "🎩 Dandy", vaya_dia: "🤦 Vaya día" } as const;

export type Result = {
  target_id: string;
  display_name: string;
  kind: "player" | "coach";
  avg_score: number;
  n_ratings: number;
  awards: Record<string, number>;
  badges: Record<string, number>;
};

type BadgeInfo = { emoji: string; label: string };

// Resumen del partido: una tarjeta por jugador con nota, premios, chapas, goles/tarjetas y comentarios.
export function ResultsList({
  res,
  badges,
  comments = {},
  reports = {},
  assistTo = {},
}: {
  res: Result[];
  badges: Record<string, BadgeInfo>;
  comments?: Record<string, string[]>;
  reports?: Record<string, MatchReport>;
  assistTo?: Record<string, string>;
}) {
  if (!res.length) return <p className="text-sm text-muted">Se publican al cerrar la votación si han votado al menos 3.</p>;
  const sorted = [...res].sort((x, y) => (x.kind === y.kind ? Number(y.avg_score) - Number(x.avg_score) : x.kind === "coach" ? 1 : -1));
  return (
    <ol className="flex flex-col gap-3">
      {sorted.map((r) => {
        const rep = reports[r.target_id];
        const notes = comments[r.display_name] ?? [];
        const chapas = Object.entries(r.badges).sort((x, y) => y[1] - x[1]);
        const awards = Object.entries(r.awards);
        return (
          <li key={`${r.kind}-${r.target_id}`} className="rounded-xl border border-line p-3">
            <div className="flex items-center justify-between gap-2">
              <span className="min-w-0 font-semibold">
                {r.display_name} {r.kind === "coach" && <span className="text-xs text-muted">(DT)</span>}
                {rep && (
                  <span className="ml-2 text-sm">
                    {"⚽".repeat(rep.goals)}{assistTo[r.target_id] ? ` ${assistTo[r.target_id]} ` : "👟".repeat(rep.assists ?? 0)}{"🥅".repeat(rep.own_goals ?? 0)}{"🟨".repeat(rep.yellow_cards)}{rep.red_card && "🟥"}
                    <ReportExtras rep={rep} />
                  </span>
                )}
              </span>
              <span className="text-right">
                <span className="block font-mono text-2xl font-extrabold text-accent">{Number(r.avg_score).toFixed(2)}</span>
                <span className="text-[10px] text-muted">{r.n_ratings} votos</span>
              </span>
            </div>
            {!!awards.length && (
              <p className="mt-2 flex flex-wrap gap-1.5 text-xs">
                {awards.map(([k, n]) => (
                  <span key={k} className="chip" aria-pressed="true">{AWARDS[k as keyof typeof AWARDS] ?? k} ×{n}</span>
                ))}
              </p>
            )}
            {!!chapas.length && (
              <p className="mt-2 flex flex-wrap gap-1.5 text-xs">
                {chapas.map(([k, n]) => (
                  <span key={k} className="chip">
                    <span aria-hidden>{badges[k]?.emoji}</span> {badges[k]?.label ?? k} ×{n}
                  </span>
                ))}
              </p>
            )}
            {!!notes.length && (
              <ul className="mt-2 flex flex-col gap-1 border-t border-line pt-2 text-sm">
                {notes.map((c, i) => (
                  <li key={i} className="text-muted">“{c}”</li>
                ))}
              </ul>
            )}
          </li>
        );
      })}
    </ol>
  );
}

// Extras compactos del informe (solo los que no son 0).
function ReportExtras({ rep }: { rep: MatchReport }) {
  const parts = [
    [rep.pen_scored, "pen. ✓"], [rep.pen_missed, "pen. ✗"], [rep.pen_won, "pen. provocado"],
    [rep.pen_committed, "pen. cometido"], [rep.fk_goals, "falta"], [rep.bicycle_goals, "chilena"], [rep.goals_conceded, "🧤 encajados"],
  ].filter(([n]) => Number(n) > 0);
  if (!parts.length) return null;
  return <span className="ml-1 text-xs text-muted">{parts.map(([n, l]) => `${n} ${l}`).join(" · ")}</span>;
}

// "2026-12" (mes en hora de Madrid).
export const monthKey = (d = new Date()) => d.toLocaleDateString("sv-SE", { timeZone: "Europe/Madrid" }).slice(0, 7);

export const fmtTime = (k: string | null) => (k ? k.slice(0, 5) : "");
export const todayMadrid = () => new Date().toLocaleDateString("en-CA", { timeZone: "Europe/Madrid" });

// G / E / P desde nuestro punto de vista (null si no ha finalizado).
export const resultOf = (m: Match) => (!m.finished ? null : m.goals_for > m.goals_against ? "G" : m.goals_for < m.goals_against ? "P" : "E");

export function ResultChip({ m }: { m: Match }) {
  const r = resultOf(m);
  if (!r) return <span className="text-sm text-muted">Pendiente</span>;
  const color = r === "G" ? "text-success" : r === "P" ? "text-danger" : "text-muted";
  return (
    <span className="flex items-center gap-2">
      <span className={`font-bold ${color}`}>{r}</span>
      <Score m={m} />
    </span>
  );
}

export function seasonSummary(ms: Match[]) {
  const f = ms.filter((m) => m.finished);
  const n = (r: string) => f.filter((m) => resultOf(m) === r).length;
  return { pj: f.length, g: n("G"), e: n("E"), p: n("P"), gf: f.reduce((a, m) => a + m.goals_for, 0), gc: f.reduce((a, m) => a + m.goals_against, 0) };
}
