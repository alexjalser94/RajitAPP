import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { ASSIST_COLS, GoalsBalance, MATCH_COLS, assistLabels, type Assist, REPORT_COLS, ResultsList, SIGNUP_ROLES, Score, fmtDate, todayMadrid, votingMessage, votingStatus, type Match, type MatchReport, type Result, type SignupRole } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { ActionForm, Avatar, TeamCrest } from "../../../ui";
import { saveReport, signupMatch } from "./actions";
import { LiveRefresh } from "./live-refresh";
import { RefreshAtOpening } from "./refresh-at-opening";
import { ReportFields } from "./report-fields";


const SIGNUP_LABEL: Record<string, string> = {
  pending: "pendiente de aprobación",
  approved: "aprobada",
  rejected: "rechazada",
  attended: "asististe",
  absent: "no asististe",
};

type Signup = { signup_role: SignupRole; status: string };
type SignupEntry = Signup & { player_id: string; display_name: string };

export default async function PartidoPage({ params }: PageProps<"/partidos/[id]">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  const { data: m } = await supabase.from("matches").select(MATCH_COLS).eq("id", id).maybeSingle<Match>();
  // La RLS deja ver borradores solo si son próximos (para apuntarse) o al admin.
  if (!m) notFound();

  const [{ data: att }, { data: ballot }, { data: results }, { data: comments }, { data: badges }, { data: signup }, { data: roster, error: rosterError }, { data: reps }, { data: asts }, { data: live }, { data: editOpen }] = await Promise.all([
    supabase.from("attendance").select("player_id,role,starter,goalkeeper,players(display_name,avatar_path,positions)").eq("match_id", id),
    supabase.from("ballots").select("match_id").eq("match_id", id).eq("voter_id", player.id).maybeSingle(),
    supabase.rpc("match_results", { p_match: id }),
    supabase.rpc("match_comments", { p_match: id }),
    supabase.from("badges").select("key,emoji,label"),
    supabase.from("match_signups").select("status,signup_role").eq("match_id", id).eq("player_id", player.id).maybeSingle<Signup>(),
    supabase.rpc("match_signup_roster", { p_match: id }),
    supabase.from("match_reports").select(REPORT_COLS).eq("match_id", id),
    supabase.from("match_assists").select(ASSIST_COLS).eq("match_id", id),
    supabase.rpc("match_live_results", { p_match: id }),
    supabase.rpc("report_edit_open", { p_match: id }),
  ]);
  type Att = { player_id: string; role: string; starter: boolean; goalkeeper: boolean; players: { display_name: string; avatar_path: string | null; positions: string[] } | null };
  const attendance = (att ?? []) as unknown as Att[];
  const urls = await signAvatars(supabase, attendance.map((a) => a.players?.avatar_path));
  const mine = attendance.some((a) => a.player_id === player.id);
  const status = votingStatus(m);
  const res = (results ?? []) as Result[];
  const listed = new Set(attendance.map((a) => a.player_id));
  const reports = Object.fromEntries(((reps ?? []) as MatchReport[]).map((r) => [r.player_id, r]));
  const commentsByName: Record<string, string[]> = {};
  for (const c of (comments ?? []) as { target: string; comment: string }[]) (commentsByName[c.target] ??= []).push(c.comment);
  const myReport = reports[player.id];
  const myRole = attendance.find((a) => a.player_id === player.id)?.role;
  const assists = (asts ?? []) as Assist[];
  const names = Object.fromEntries(attendance.map((a) => [a.player_id, a.players?.display_name ?? "?"]));
  const assistTo = assistLabels(assists, names);
  const mates = attendance.filter((a) => a.role === "played" && a.player_id !== player.id).map((a) => ({ id: a.player_id, name: names[a.player_id], noReport: !reports[a.player_id] }));
  const given = Object.fromEntries(assists.filter((a) => a.assister_id === player.id).map((a) => [a.scorer_id, a.n]));
  // Resultados en vivo (provisionales): solo con la votación abierta; null si no aplica.
  type Live = { state: "needs_vote" | "final" | "waiting" | "live"; published_ballots?: number; results?: Result[] };
  const liveData = status === "open" ? (live as Live | null) : null;
  const badgeMap = Object.fromEntries((badges ?? []).map((b) => [b.key, { emoji: b.emoji, label: b.label }]));
  const applicants = ((roster ?? []) as SignupEntry[]).filter((entry) => !listed.has(entry.player_id));

  return (
    <>
      <div className="flex items-center justify-between">
        <Link href="/partidos" className="inline-flex min-h-11 items-center text-sm text-muted">← Partidos</Link>
        {player.is_admin && <Link href={`/admin/partidos/${id}`} className="chip">Gestionar partido</Link>}
      </div>
      <section className="card text-center">
        <p className="text-sm text-muted">{fmtDate(m.played_on)}</p>
        <p className="my-1 flex items-center justify-center gap-2 text-lg font-semibold">vs <TeamCrest name={m.opponent} size={30} />{m.opponent}</p>
        <Score m={m} />
        <p className="mt-2 text-sm text-muted">
          {votingMessage(m, status)}
        </p>
        {status === "scheduled" && mine && !ballot && m.voting_opens_at && <RefreshAtOpening opensAt={m.voting_opens_at} />}
        {status === "open" && mine && !ballot && (
          <Link href={`/partidos/${id}/votar`} className="btn mt-3 w-full">Votar</Link>
        )}
        {ballot && <p className="mt-2 text-sm text-accent">Ya has votado ✓</p>}

        {!mine && !m.finished && m.played_on >= todayMadrid() && (signup ? (
          <p className="mt-2 text-sm text-muted">
            Inscripción como {SIGNUP_ROLES[signup.signup_role]}: {SIGNUP_LABEL[signup.status] ?? signup.status}
          </p>
        ) : (
          <ActionForm action={signupMatch.bind(null, id)} className="mt-3 flex flex-col gap-2 text-left">
            <label htmlFor="signup-role" className="label">¿Cómo quieres apuntarte?</label>
            <select id="signup-role" name="signup_role" defaultValue="" required className="input">
              <option value="" disabled>Elige tu rol</option>
              {Object.entries(SIGNUP_ROLES).map(([role, label]) => <option key={role} value={role}>{label}</option>)}
            </select>
            <button className="btn w-full">Apuntarme</button>
          </ActionForm>
        ))}
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Convocatoria</h2>
        {rosterError && <p className="mb-2 text-sm text-muted">No se han podido cargar las inscripciones.</p>}
        {!rosterError && !attendance.length && !applicants.length && (
          <p className="text-sm text-muted">Aún no hay nadie en la convocatoria.</p>
        )}
        <ul className="flex flex-col gap-2">
          {attendance.map((a) => (
            <li key={a.player_id} className="flex items-center gap-3">
              <Avatar url={urls[a.players?.avatar_path ?? ""]} name={a.players?.display_name ?? "?"} size={36} />
              <span className="flex-1">
                {a.players?.display_name}
                {a.starter && <span className="ml-1" title="Titular">⭐</span>}
                {a.goalkeeper && <span className="ml-1" title="Portero">🧤</span>}
                {reports[a.player_id] && (
                  <span className="ml-2 text-sm">
                    {"⚽".repeat(reports[a.player_id].goals)}{assistTo[a.player_id] ? ` ${assistTo[a.player_id]} ` : "👟".repeat(reports[a.player_id].assists ?? 0)}{"🟨".repeat(reports[a.player_id].yellow_cards)}{reports[a.player_id].yellow_talk ? " (hablar)" : ""}{reports[a.player_id].red_card && "🟥"}
                  </span>
                )}
              </span>
              <span className="text-xs text-muted">
                {a.player_id === m.coach_player_id ? "DT" : a.role === "played" ? a.players && positionsText(a.players.positions) : "Lesionado o banquillo"}
              </span>
            </li>
          ))}
          {applicants.map((entry) => (
            <li key={entry.player_id} className="flex items-center gap-3">
              <Avatar name={entry.display_name} size={36} />
              <span className="min-w-0 flex-1">
                <span className="block">{entry.display_name}</span>
                <span className="text-xs text-muted">{SIGNUP_ROLES[entry.signup_role]}</span>
              </span>
              <span className={entry.status === "pending" ? "text-xs text-muted" : "text-xs text-accent"}>
                {entry.status === "pending" ? "Pendiente" : entry.status === "approved" ? "Confirmado" : "Asistió"}
              </span>
            </li>
          ))}
        </ul>
        {m.finished && <GoalsBalance reports={Object.values(reports)} goalsFor={m.goals_for} />}
      </section>

      {mine && m.finished && m.published && (
        <section id="informe" className="card">
          <h2 className="mb-2 font-semibold">Tu informe personal</h2>
          {editOpen === false ? (
            <p className="text-sm text-muted">Informe personal cerrado: la temporada ha terminado.</p>
          ) : (
          <ActionForm action={saveReport.bind(null, id)} className="flex flex-col gap-2">
            <ReportFields r={myReport} played={myRole === "played"} idPrefix="rep" mates={mates} given={given}
              goalkeeper={!!attendance.find((a) => a.player_id === player.id)?.goalkeeper}
              concededDefault={attendance.filter((a) => a.goalkeeper).length === 1 ? m.goals_against : 0} />
            <button className="btn w-full">{myReport ? "Actualizar informe personal" : "Guardar informe personal"}</button>
          </ActionForm>
          )}
        </section>
      )}

      {liveData && liveData.state !== "final" && (
        <section className="card">
          <h2 className="mb-2 font-semibold">Resultados en vivo (provisionales)</h2>
          {liveData.state === "needs_vote" ? (
            <>
              <p className="text-sm text-muted">Vota para ver los resultados en vivo.</p>
              {mine && <Link href={`/partidos/${id}/votar`} className="btn mt-3 w-full">Votar</Link>}
            </>
          ) : liveData.state === "waiting" ? (
            <p className="text-sm text-muted">Aún no hay suficientes votos (mínimo 3).</p>
          ) : (
            <>
              <p className="mb-2 text-xs text-muted">Basado en {liveData.published_ballots} votos · se actualiza cada 3 votos</p>
              <ResultsList res={liveData.results ?? []} badges={badgeMap} reports={reports} assistTo={assistTo} live />
            </>
          )}
          {liveData.state !== "needs_vote" && <LiveRefresh />}
          <p className="mt-2 text-xs text-muted">Los resultados provisionales solo muestran conjuntos de al menos 3 votos y no permiten saber quién votó qué.</p>
        </section>
      )}

      <section className="card">
        <h2 className="mb-2 font-semibold">Resumen del partido</h2>
        <ResultsList res={res} badges={badgeMap} comments={commentsByName} reports={reports} assistTo={assistTo} />
        {!!res.length && (
          <Link href={`/partidos/${id}/resumen`} className="btn-ghost mt-3 w-full">Resumen para compartir</Link>
        )}
      </section>

    </>
  );
}
