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

export type MatchReport = { player_id: string; goals: number; yellow_cards: number; red_card: boolean };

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

export function ResultsList({ res, badgeEmoji }: { res: Result[]; badgeEmoji: Record<string, string> }) {
  if (!res.length) return <p className="text-sm text-muted">Se publican al cerrar la votación si han votado al menos 3.</p>;
  return (
    <ol className="flex flex-col gap-3">
      {res.map((r) => (
        <li key={`${r.kind}-${r.target_id}`} className="border-b border-line pb-2 last:border-0">
          <div className="flex items-center justify-between">
            <span className="font-medium">
              {r.display_name} {r.kind === "coach" && <span className="text-xs text-muted">(DT)</span>}
            </span>
            <span className="font-mono font-bold text-accent">{Number(r.avg_score).toFixed(2)}</span>
          </div>
          <p className="text-xs text-muted">
            {Object.entries(r.awards).map(([k, n]) => `${AWARDS[k as keyof typeof AWARDS] ?? k} ×${n}`).join("  ")}{" "}
            {Object.entries(r.badges).map(([k, n]) => `${badgeEmoji[k] ?? k} ×${n}`).join("  ")}
          </p>
        </li>
      ))}
    </ol>
  );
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
