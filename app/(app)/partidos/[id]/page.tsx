import Link from "next/link";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, signAvatars, type Player } from "@/lib/session";
import { applyWhatsapp } from "../../admin/actions";
import { WhatsappDialog } from "./whatsapp-dialog";
import { ASSIST_COLS, assistMates, GoalsBalance, MATCH_COLS, assistLabels, type Assist, REPORT_COLS, ResultsList, SIGNUP_ROLES, Score, fmtDate, reportOpen, todayMadrid, votingMessage, votingStatus, type Match, type MatchReport, type Result, type SignupRole } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { ActionForm, TeamCrest } from "../../../ui";
import { saveReport, setMyAttendance, signupMatch } from "./actions";
import { Convocatoria } from "./convocatoria";
import { liveSignature } from "@/lib/live-signature";
import { LiveRefresh } from "./live-refresh";
import { Retos } from "./retos";
import { Humometro } from "./humometro";
import { MissionEnvelope } from "./mission-envelope";
import { Expedientes } from "./expedientes";
import type { Mission } from "@/lib/missions";
import { RefreshAtOpening } from "./refresh-at-opening";
import { ReportFields } from "./report-fields";
import type { CommentItem, Reactions } from "@/lib/reactions";


const SIGNUP_LABEL: Record<string, string> = {
  pending: "pendiente de aprobación",
  approved: "aprobada",
  rejected: "rechazada",
  attended: "asististe",
  absent: "no asististe",
};

type Signup = { signup_role: SignupRole; status: string; absence_reason?: string | null };
const REASONS: Record<string, string> = { viaje: "Viaje", lesion: "Lesión", familia: "Familia", trabajo: "Trabajo", otro: "Otro" };
type SignupEntry = Signup & { player_id: string; display_name: string };

export default async function PartidoPage({ params }: PageProps<"/partidos/[id]">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  const { data: m } = await supabase.from("matches").select(MATCH_COLS).eq("id", id).maybeSingle<Match>();
  // La RLS deja ver borradores solo si son próximos (para apuntarse) o al admin.
  if (!m) notFound();
  const status = votingStatus(m);

  const [{ data: att }, { data: ballot }, { data: results }, { data: comments }, { data: badges }, { data: signup }, { data: roster, error: rosterError }, { data: reps }, { data: asts }, { data: live }, { data: editOpen }, { data: rivalRows }, { data: posRows }, { data: teamRows }, { data: voteRows }, { data: allScores }, { data: missionData }, { data: summaryIds }, { data: adminPlayers }, { data: aliases }, { data: adminSignups }] = await Promise.all([
    supabase.from("attendance").select("player_id,role,starter,goalkeeper,players(display_name,avatar_path,positions)").eq("match_id", id),
    supabase.from("ballots").select("match_id").eq("match_id", id).eq("voter_id", player.id).maybeSingle(),
    supabase.rpc("match_results", { p_match: id }),
    supabase.rpc("match_comments", { p_match: id }),
    supabase.from("badges").select("key,emoji,label,kind"),
    supabase.from("match_signups").select("status,signup_role,absence_reason").eq("match_id", id).eq("player_id", player.id).maybeSingle<Signup>(),
    supabase.rpc("match_signup_roster", { p_match: id }),
    supabase.from("match_reports").select(REPORT_COLS).eq("match_id", id),
    supabase.from("match_assists").select(ASSIST_COLS).eq("match_id", id),
    // Solo se muestra con la votación abierta.
    status === "open" ? supabase.rpc("match_live_results", { p_match: id }) : { data: null },
    supabase.rpc("report_edit_open", { p_match: id }),
    supabase.rpc("match_rival", { p_match: id }),
    supabase.from("match_lineup_positions").select("player_id,x,y").eq("match_id", id),
    supabase.rpc("match_team", { p_match: id }),
    // Solo admin (42501 si no): recuento sin nombres.
    player.is_admin && m.published ? supabase.rpc("match_vote_status", { p_match: id }) : Promise.resolve({ data: null }),
    // Notas de cada objetivo (0085: solo final, k >= 3, sin autor ni orden de llegada).
    supabase.rpc("match_all_ratings", { p_match: id }),
    // Misión secreta (0095): solo la propia; la RPC la asigna dentro de la ventana previa y nunca devuelve la de otro.
    m.published && !m.cancelled ? supabase.rpc("my_mission", { p_match: id }) : { data: null },
    supabase.rpc("matches_with_summary"),
    // Solo admin: datos del importador de WhatsApp y ausentes confirmados ("No juegan", sin motivo).
    ...(player.is_admin
      ? [
          supabase.from("players").select(PLAYER_COLS).eq("active", true).order("display_name"),
          supabase.from("player_aliases").select("alias,player_id"),
          supabase.from("match_signups").select("player_id,status").eq("match_id", id),
        ] as const
      : [{ data: null }, { data: null }, { data: null }] as const),
  ]);
  // Posiciones guardadas en el campo (0059). Si la tabla aún no existe, error → sin posiciones (1-2-3-1 por defecto).
  const saved = Object.fromEntries(((posRows ?? []) as { player_id: string; x: number; y: number }[]).map((p) => [p.player_id, { x: p.x, y: p.y }]));
  const rival = ((rivalRows ?? []) as { avg_score: number; tier: string }[])[0];
  const team = ((teamRows ?? []) as { avg_score: number | null; comments: string[] | null }[])[0];
  const votes = ((voteRows ?? []) as { voted: number; total: number; reports_missing?: number }[])[0];
  type Att = { player_id: string; role: string; starter: boolean; goalkeeper: boolean; players: { display_name: string; avatar_path: string | null; positions: string[] } | null };
  const attendance = (att ?? []) as unknown as Att[];
  const mine = attendance.some((a) => a.player_id === player.id);
  const mission = missionData as Mission | null;
  const res = (results ?? []) as Result[];
  // Resumen en directo (0069): con >= 3 votos y habiendo votado, aunque la votación siga abierta.
  const liveSummary = ((summaryIds ?? []) as string[]).includes(id);
  const listed = new Set(attendance.map((a) => a.player_id));
  const reports = Object.fromEntries(((reps ?? []) as MatchReport[]).map((r) => [r.player_id, r]));
  const commentsByName: Record<string, CommentItem[]> = {};
  for (const c of (comments ?? []) as { target: string; comment: string; key?: string; reactions?: Reactions }[])
    (commentsByName[c.target] ??= []).push({ key: c.key, text: c.comment, reactions: c.reactions });
  const myReport = reports[player.id];
  const myRole = attendance.find((a) => a.player_id === player.id)?.role;
  const assists = (asts ?? []) as Assist[];
  const names = Object.fromEntries(attendance.map((a) => [a.player_id, a.players?.display_name ?? "?"]));
  const assistTo = assistLabels(assists, names);
  const mates = assistMates(attendance.filter((a) => a.role === "played").map((a) => ({ id: a.player_id, name: names[a.player_id] })), reports, assists, player.id);
  const given = Object.fromEntries(assists.filter((a) => a.assister_id === player.id).map((a) => [a.scorer_id, a.n]));
  const givenCounted = Object.fromEntries(assists.filter((a) => a.assister_id === player.id).map((a) => [a.scorer_id, a.counted]));
  // Resultados en vivo (provisionales): solo con la votación abierta; null si no aplica.
  type Live = { state: "needs_vote" | "final" | "waiting" | "live"; results?: Result[] };
  const liveData = status === "open" ? (live as Live | null) : null;
  const badgeMap = Object.fromEntries((badges ?? []).map((b) => [b.key, { emoji: b.emoji, label: b.label, kind: b.kind }]));
  const applicants = ((roster ?? []) as SignupEntry[]).filter((entry) => !listed.has(entry.player_id));

  // Fotos de los inscritos sin alineación: el RPC solo devuelve id y nombre; el avatar sale de players.
  const [{ data: appPlayers }, urls, left] = await Promise.all([
    applicants.length
      ? supabase.from("players").select("id,avatar_path,positions").in("id", applicants.map((e) => e.player_id))
      : { data: [] as { id: string; avatar_path: string | null; positions: string[] | null }[] },
    signAvatars(supabase, attendance.map((a) => a.players?.avatar_path)),
    editOpen === false
      ? supabase.from("matches").select("id", { count: "exact", head: true }).eq("finished", false).eq("cancelled", false)
      : null,
  ]);
  // Informe cerrado con partidos aún por terminar: lo cierra el plazo de un reto, no la temporada.
  const seasonLeft = !!left?.count;
  const appPaths = Object.fromEntries((appPlayers ?? []).map((p) => [p.id, p.avatar_path]));
  const appPos = Object.fromEntries((appPlayers ?? []).map((p) => [p.id, (p.positions ?? []) as string[]]));
  const going = signup && ["approved", "attended"].includes(signup.status);
  const notGoing = signup && ["absent", "rejected"].includes(signup.status);

  const ps = (adminPlayers ?? []) as Player[];
  const signups = (adminSignups ?? []) as { player_id: string; status: string }[];
  const locked = [...new Set([...listed, ...signups.filter((s) => s.status === "attended").map((s) => s.player_id), ...(m.coach_player_id ? [m.coach_player_id] : [])])];
  const absentIds = new Set(signups.filter((s) => s.status === "absent" && !listed.has(s.player_id)).map((s) => s.player_id));
  const absent = ps.filter((p) => absentIds.has(p.id));
  const [appUrls, absUrls] = await Promise.all([
    signAvatars(supabase, Object.values(appPaths)),
    signAvatars(supabase, absent.map((p) => p.avatar_path)),
  ]);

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
        {m.cancelled && <p className="mt-2 font-semibold text-danger">Partido cancelado</p>}
        <p className="mt-2 text-sm text-muted">
          {votingMessage(m, status)}
        </p>
        {status === "scheduled" && mine && !ballot && m.voting_opens_at && <RefreshAtOpening opensAt={m.voting_opens_at} />}
        {status === "open" && !m.cancelled && mine && !ballot && (
          <Link href={`/partidos/${id}/votar`} className="btn mt-3 w-full">Votar</Link>
        )}
        {ballot && <p className="mt-2 text-sm text-accent">Ya has votado ✓</p>}
        {ballot && myRole === "played" && !myReport && reportOpen(m) && editOpen !== false && (
          <Link href="#informe" className="btn mt-3 w-full">Rellena tu informe</Link>
        )}
        {votes && (
          <p className="mt-2 text-sm text-muted">
            Han votado {votes.voted} de {votes.total} · Faltan {Math.max(votes.total - votes.voted, 0)} votos y {votes.reports_missing ?? 0} informes
          </p>
        )}

        {!mine && !m.finished && !m.cancelled && m.played_on >= todayMadrid() && (signup ? (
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
        {!mine && !m.finished && !m.cancelled && m.played_on >= todayMadrid() && (
          <div className="mt-3 text-left">
            <p className="mb-2 text-sm font-semibold">
              ¿Vas al partido?{" "}
              <span className="font-normal text-muted">
                {going ? "Vas ✅" : notGoing ? `No vas ❌${signup?.absence_reason ? ` (${REASONS[signup.absence_reason] ?? "otro"})` : ""}` : signup ? "Pendiente" : "Sin responder"}
              </span>
            </p>
            <div className="grid grid-cols-2 gap-2">
              <ActionForm action={setMyAttendance.bind(null, id, true)}>
                <button className={`${going ? "btn" : "btn-ghost"} min-h-11 w-full`} aria-pressed={!!going}>✅ Voy</button>
              </ActionForm>
              <details className="group">
                <summary className={`${notGoing ? "btn" : "btn-ghost"} min-h-11 w-full cursor-pointer list-none whitespace-nowrap !px-2`} aria-pressed={!!notGoing}>❌ No puedo ir</summary>
                <ActionForm action={setMyAttendance.bind(null, id, false)} className="mt-2 flex flex-col gap-2">
                  <label htmlFor="absence-reason" className="label">Motivo (opcional)</label>
                  <select id="absence-reason" name="reason" defaultValue={signup?.absence_reason ?? ""} className="input">
                    <option value="">Prefiero no decirlo</option>
                    {Object.entries(REASONS).map(([k, label]) => <option key={k} value={k}>{label}</option>)}
                  </select>
                  <button className="btn min-h-11 w-full">Confirmar</button>
                </ActionForm>
              </details>
            </div>
          </div>
        )}
      </section>

      {mission?.state === "pending" && !m.cancelled && <MissionEnvelope mission={mission} />}
      {m.published && m.finished && <Expedientes supabase={supabase} matchId={id} />}
      {m.published && <Retos supabase={supabase} matchId={id} cancelled={m.cancelled} />}
      {m.published && !m.cancelled && <Humometro supabase={supabase} matchId={id} names={names} />}

      <Convocatoria
        matchId={id}
        saved={saved}
        canEdit={player.is_admin && m.published}
        out={absent.map((p) => ({ id: p.id, name: p.display_name, avatar: absUrls[p.avatar_path ?? ""] }))}
        tools={player.is_admin && (
          <WhatsappDialog action={applyWhatsapp.bind(null, id)} players={ps} aliases={aliases ?? []}
            playedOn={m.played_on} opponent={m.opponent} locked={locked} />
        )}
        error={!!rosterError}
        empty={!attendance.length && !applicants.length}
        rows={attendance.map((a) => {
          const r = reports[a.player_id];
          return {
            id: a.player_id,
            name: a.players?.display_name ?? "?",
            avatar: urls[a.players?.avatar_path ?? ""],
            played: a.role === "played",
            coach: a.player_id === m.coach_player_id,
            starter: a.starter,
            goalkeeper: a.goalkeeper,
            positions: a.players?.positions ?? [],
            goals: r?.goals ?? 0,
            assists: r?.assists ?? 0,
            tag: r ? `${"⚽".repeat(r.goals)}${assistTo[a.player_id] ? ` ${assistTo[a.player_id]} ` : "👟".repeat(r.assists ?? 0)}${"🟨".repeat(r.yellow_cards)}${r.yellow_talk ? " (hablar)" : ""}${r.red_card ? "🟥" : ""}` : "",
            right: a.player_id === m.coach_player_id ? "DT" : a.role === "played" ? (a.players ? positionsText(a.players.positions) : "") : "Lesionado o banquillo",
          };
        })}
        applicants={applicants.map((e) => ({ id: e.player_id, name: e.display_name, avatar: appUrls[appPaths[e.player_id] ?? ""], role: SIGNUP_ROLES[e.signup_role], status: e.status,
          positions: appPos[e.player_id] ?? [], candidate: e.signup_role === "player" && (e.status === "approved" || e.status === "attended") }))}
      >
        {m.finished && <GoalsBalance reports={Object.values(reports)} goalsFor={m.goals_for} />}
      </Convocatoria>

      {mine && reportOpen(m) && (
        <section id="informe" className="card">
          <h2 className="mb-1 font-semibold">Tu informe personal</h2>
          <p className="mb-3 text-sm text-muted">Rellena solo lo que hiciste en el partido.</p>
          {editOpen === false ? (
            <p className="text-sm text-muted">{seasonLeft
              ? "El plazo de los retos de este partido ha terminado; pide a un administrador que corrija tu informe."
              : "Informe personal cerrado: la temporada ha terminado."}</p>
          ) : (
          <ActionForm action={saveReport.bind(null, id)} className="flex flex-col gap-4">
            <ReportFields r={myReport} played={myRole === "played"} idPrefix="rep" mates={mates} given={given} counted={givenCounted}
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
              {mine && !m.cancelled && <Link href={`/partidos/${id}/votar`} className="btn mt-3 w-full">Votar</Link>}
            </>
          ) : liveData.state === "waiting" || !liveData.results?.length ? (
            // "waiting" solo llega con el RPC antiguo durante el despliegue.
            <p className="text-sm text-muted">Aún no hay resultados provisionales.</p>
          ) : (
            <>
              <p className="mb-2 text-xs text-muted">Resultados provisionales · se actualizan con cada voto</p>
              <ResultsList res={liveData.results} badges={badgeMap} reports={reports} assistTo={assistTo} live />
            </>
          )}
          {liveData.state !== "needs_vote" && <LiveRefresh matchId={id} signature={liveSignature(liveData)} />}
          <p className="mt-2 text-xs text-muted">Los resultados provisionales se muestran desde el primer voto; los definitivos y los comentarios solo se publican al cerrar la votación con al menos 3 votos.</p>
        </section>
      )}

      <section className="card">
        <h2 className="mb-2 font-semibold">Resumen del partido</h2>
        {!res.length && liveSummary ? (
          <>
            <p className="text-sm text-muted">Ya hay al menos 3 votos: el resumen se ve en directo y se actualiza con cada voto.</p>
            <Link href={`/partidos/${id}/resumen`} className="btn mt-3 w-full">Ver el resumen en directo</Link>
          </>
        ) : (
          <ResultsList res={res} badges={badgeMap} comments={commentsByName} reports={reports} assistTo={assistTo} scores={(allScores ?? {}) as Record<string, number[]>} />
        )}
        {res.some((r) => r.n_ratings >= 5) && <p className="mt-2 text-xs text-muted">Las notas muy alejadas del resto pesan menos en la media.</p>}
        {rival && (
          <p className="mt-3 flex items-center justify-between gap-3 rounded-xl border border-[var(--me-border)] p-3 text-sm">
            <span>Nota al rival ({m.opponent})<span className="block text-xs text-muted">{rival.tier}</span></span>
            <strong className="text-2xl font-extrabold text-accent">{Number(rival.avg_score).toFixed(1).replace(".", ",")}</strong>
          </p>
        )}
        {team && team.avg_score !== null && (
          <div className="mt-3 rounded-xl border border-[var(--me-border)] p-3 text-sm">
            <p className="flex items-center justify-between gap-3">
              <span>Nuestro equipo</span>
              <strong className="text-2xl font-extrabold text-accent">{Number(team.avg_score).toFixed(1).replace(".", ",")}</strong>
            </p>
            {!!team.comments?.length && (
              <ul className="mt-2 flex flex-col gap-1 text-muted">
                {team.comments.map((c, i) => <li key={i} className="break-words">“{c}”</li>)}
              </ul>
            )}
          </div>
        )}
        {!!res.length && (
          <Link href={`/partidos/${id}/resumen`} className="btn-ghost mt-3 w-full">Resumen para compartir</Link>
        )}
      </section>

    </>
  );
}
