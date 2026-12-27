import type { createClient } from "@/lib/supabase/server";
import { BadgeIcon } from "@/lib/badge-icon";
import type { CommentItem } from "@/lib/reactions";
import { ReactableComment } from "@/app/(app)/comment-reactions";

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
  cancelled: boolean;
};

export const MATCH_COLS = "id,played_on,opponent,goals_for,goals_against,coach_player_id,published,voting_opens_at,voting_closes_at,jornada,kickoff,is_home,venue,finished,cancelled";

export const fmtDate = (d: string) =>
  new Date(`${d}T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", weekday: "short", day: "numeric", month: "short" });

export const votingDeadlinePassed = (m: Match, now = Date.now()) => Date.parse(m.voting_closes_at) <= now;

// Informe personal disponible: publicado y con la votación ya abierta (o terminado).
export const reportOpen = (m: Match, now = Date.now()) =>
  m.published && !m.cancelled && (m.finished || (!!m.voting_opens_at && Date.parse(m.voting_opens_at) <= now));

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

export const fmtVotingTime = (date: string) => new Date(date).toLocaleString("es-ES", {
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
    .eq("cancelled", false)
    .lte("voting_opens_at", now)
    .gt("voting_closes_at", now)
    .order("played_on");
  return (data ?? []) as Match[];
}

export type MatchReport = {
  player_id: string; goals: number; yellow_cards: number; red_card: boolean; own_goals: number; assists: number; red_reason: string | null; yellow_talk?: number;
  pen_committed: number; pen_missed: number; pen_scored: number; pen_won: number; fk_goals: number; bicycle_goals: number; goals_conceded: number;
  normal_goals: number; bicycle_pending: number; bicycle_revision: number; pen_saved: number;
};
export const REPORT_COLS = "player_id,goals,yellow_cards,red_card,own_goals,assists,red_reason,pen_committed,pen_missed,pen_scored,pen_won,fk_goals,bicycle_goals,goals_conceded,normal_goals,bicycle_pending,bicycle_revision,pen_saved,yellow_talk";

export type Assist = { assister_id: string; scorer_id: string; n: number; counted: number };
export const ASSIST_COLS = "assister_id,scorer_id,n,counted";

// assister_id → "👟→Ana ×2 👟→Luis" (sin destinatario guardado, cae al "👟" repetido).
export function assistLabels(list: Assist[], names: Record<string, string>) {
  const out: Record<string, string> = {};
  for (const a of list) if (a.counted > 0) out[a.assister_id] = `${out[a.assister_id] ? `${out[a.assister_id]} ` : ""}👟→${names[a.scorer_id] ?? "?"}${a.counted > 1 ? ` ×${a.counted}` : ""}`;
  return out;
}

// Compañeros a los que se puede asistir (todos los que jugaron). Gol asistible = normal_goals.
// free = goles normales − asistencias ya contadas de otros (null sin informe): la asistencia solo cuenta si free >= lo dado.
export function assistMates(players: { id: string; name: string }[], reports: Record<string, MatchReport>, list: Assist[], selfId: string) {
  return players.filter((p) => p.id !== selfId).map((p) => {
    const rep = reports[p.id];
    const got = list.filter((a) => a.scorer_id === p.id && a.assister_id !== selfId).reduce((s, a) => s + a.counted, 0);
    return { id: p.id, name: p.name, free: rep ? rep.normal_goals - got : null };
  });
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
  const n = (key: string) => {
    const value = Number(fd.get(key) ?? 0);
    if (!Number.isSafeInteger(value) || value < 0 || value > 2_147_483_647) {
      throw new Error("Introduce números enteros válidos en el informe personal.");
    }
    return value;
  };
  return {
    p_goals: null,
    p_normal_goals: n("normal_goals"),
    p_bicycle_revision: n("bicycle_revision"),
    p_own_goals: n("own_goals"),
    p_yellow: fd.get("yellow2") === "on" ? 2 : fd.get("yellow1") === "on" ? 1 : 0,
    p_red: fd.get("red") === "on",
    p_yellow_talk: ["talk1", "talk2"].filter((k, i) => i < (fd.get("yellow2") === "on" ? 2 : fd.get("yellow1") === "on" ? 1 : 0) && fd.get(k) === "on").length,
    p_assists_to: readAssists(fd),
    p_red_reason: fd.get("red") === "on" && ["hablar", "patada", "otra"].includes(String(fd.get("red_reason"))) ? String(fd.get("red_reason")) : null,
    p_pen_committed: n("pen_committed"),
    p_pen_missed: n("pen_missed"),
    p_pen_scored: n("pen_scored"),
    p_pen_won: n("pen_won"),
    p_fk_goals: n("fk_goals"),
    p_bicycle_goals: n("bicycle_goals"),
    p_conceded: n("conceded"),
    // Solo el portero ve la casilla; sin ella se conserva lo guardado (null).
    p_pen_saved: fd.has("pen_saved") ? n("pen_saved") : null,
  };
}

// Aviso de cuadre de goles informados frente al marcador.
export function GoalsBalance({ reports, goalsFor }: { reports: MatchReport[]; goalsFor: number }) {
  const sum = reports.reduce((n, r) => n + r.goals, 0);
  if (sum === goalsFor) return <p className="mt-2 text-xs text-success">Los goles cuadran con el marcador ✓</p>;
  if (sum > goalsFor) return null;
  return <p className="mt-2 text-xs text-muted">Faltan {goalsFor - sum} goles por asignar al marcador ({sum} de {goalsFor})</p>;
}

// Partidos con la votación abierta (o terminados) en los que estoy en la alineación y aún no he dado mi informe.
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
    .eq("cancelled", false)
    .or(`finished.eq.true,voting_opens_at.lte.${new Date().toISOString()}`)
    .order("played_on");
  // Fuera los que ya no admiten mi informe (temporada cerrada o plazo de un reto vencido).
  const open = await Promise.all((data ?? []).map((m) => supabase.rpc("report_edit_open", { p_match: m.id })));
  return ((data ?? []) as Match[]).filter((_, i) => open[i].data !== false);
}

export function Score({ m }: { m: Pick<Match, "goals_for" | "goals_against"> }) {
  const color = m.goals_for > m.goals_against ? "text-success" : m.goals_for < m.goals_against ? "text-danger" : "text-muted";
  return (
    <span className={`shrink-0 whitespace-nowrap font-mono text-2xl font-bold ${color}`}>
      {m.goals_for} - {m.goals_against}
    </span>
  );
}
export const AWARDS = { mvp: "🏆 MVP", dandy: "🎩 Dandy", vaya_dia: "🗑️ ÑVP" } as const;

export type Result = {
  target_id: string;
  display_name: string;
  kind: "player" | "coach";
  avg_score: number;
  n_ratings: number;
  awards: Record<string, number>;
  badges: Record<string, number>;
};

type BadgeInfo = { emoji: string; label: string; kind: string };

// Resumen del partido: una tarjeta por jugador con nota, premios, chapas, goles/tarjetas y comentarios.
export function ResultsList({
  res,
  badges,
  comments = {},
  reports = {},
  assistTo = {},
  live = false,
  scores = {},
}: {
  res: Result[];
  badges: Record<string, BadgeInfo>;
  comments?: Record<string, CommentItem[]>;
  reports?: Record<string, MatchReport>;
  assistTo?: Record<string, string>;
  /** En vivo: media en pasos de 0,5 y sin recuentos (solo presencia). */
  live?: boolean;
  /** Notas anónimas por objetivo (match_all_ratings, 0085), ya ordenadas de mayor a menor. Solo final. */
  scores?: Record<string, number[]>;
}) {
  if (!res.length) return <p className="text-sm text-muted">Aparece en directo cuando hayan votado al menos 3 (si ya has votado) o al cerrar la votación.</p>;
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
                    {"⚽".repeat(rep.goals)}{assistTo[r.target_id] ? ` ${assistTo[r.target_id]} ` : "👟".repeat(rep.assists ?? 0)}{"🥅".repeat(rep.own_goals ?? 0)}{"🟨".repeat(rep.yellow_cards)}{rep.yellow_talk ? ` (${rep.yellow_talk === rep.yellow_cards ? "" : `${rep.yellow_talk} `}hablar)` : ""}{rep.red_card && "🟥"}
                    <ReportExtras rep={rep} />
                  </span>
                )}
              </span>
              <span className="text-right">
                {(() => {
                  const avg = Number(r.avg_score).toFixed(live ? 1 : 2).replace(".", ",");
                  const list = live ? undefined : scores[r.target_id];
                  return list?.length ? (
                    <details className="text-right">
                      <summary aria-label={`Ver las valoraciones de ${r.display_name}`} className="block cursor-pointer list-none font-mono text-2xl font-extrabold text-accent underline decoration-dotted">{avg}</summary>
                      <p className="mt-1 text-[10px] text-muted">Valoraciones anónimas, de mayor a menor</p>
                      {list.length >= 5 && <p className="text-[10px] text-muted">Las notas muy alejadas del resto pesan menos en la media.</p>}
                      <span className="mt-1 flex flex-wrap justify-end gap-1">
                        {list.map((s, i) => <span key={i} className="chip">{Number(s).toLocaleString("es-ES")}</span>)}
                      </span>
                    </details>
                  ) : <span className="block font-mono text-2xl font-extrabold text-accent">{avg}</span>;
                })()}
                {!live && <span className="text-[10px] text-muted">{r.n_ratings} votos</span>}
              </span>
            </div>
            {!!awards.length && (
              <p className="mt-2 flex flex-wrap gap-1.5 text-xs">
                {awards.map(([k, n]) => (
                  <span key={k} className="chip" aria-pressed="true">{AWARDS[k as keyof typeof AWARDS] ?? k}{live ? " (provisional)" : ` ×${n}`}</span>
                ))}
              </p>
            )}
            {!!chapas.length && (
              <p className="mt-2 flex flex-wrap gap-1.5 text-xs">
                {chapas.map(([k, n]) => (
                  <span key={k} className={`chip ${badges[k]?.kind === "negative" ? "text-danger" : "text-success"}`}>
                    <BadgeIcon k={k} emoji={badges[k]?.emoji} label={badges[k]?.label ?? k} className="h-7 w-7" /> {badges[k]?.label ?? k}{!live && ` ×${n}`}
                  </span>
                ))}
              </p>
            )}
            {!!notes.length && (
              <ul className="mt-2 flex flex-col gap-1 border-t border-line pt-2 text-sm">
                {notes.map((c, i) => (
                  <li key={c.key ?? i}><ReactableComment item={c} quote="“”" className="text-muted" /></li>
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
    [rep.pen_committed, "pen. cometido"], [rep.fk_goals, "falta"], [rep.bicycle_goals, "chilena"], [rep.goals_conceded, "🧤 encajados"], [rep.pen_saved, "🧤 pen. parado"],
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
