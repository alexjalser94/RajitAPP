import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { MATCH_COLS, ResultsList, SIGNUP_ROLES, Score, fmtDate, todayMadrid, votingMessage, votingStatus, type Match, type MatchReport, type Result, type SignupRole } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { ActionForm, Avatar, TeamCrest } from "../../../ui";
import { saveReport, signupMatch } from "./actions";
import { RefreshAtOpening } from "./refresh-at-opening";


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

  const [{ data: att }, { data: ballot }, { data: results }, { data: comments }, { data: badges }, { data: signup }, { data: roster, error: rosterError }, { data: reps }] = await Promise.all([
    supabase.from("attendance").select("player_id,role,players(display_name,avatar_path,positions)").eq("match_id", id),
    supabase.from("ballots").select("match_id").eq("match_id", id).eq("voter_id", player.id).maybeSingle(),
    supabase.rpc("match_results", { p_match: id }),
    supabase.rpc("match_comments", { p_match: id }),
    supabase.from("badges").select("key,emoji,label"),
    supabase.from("match_signups").select("status,signup_role").eq("match_id", id).eq("player_id", player.id).maybeSingle<Signup>(),
    supabase.rpc("match_signup_roster", { p_match: id }),
    supabase.from("match_reports").select("player_id,goals,yellow_cards,red_card").eq("match_id", id),
  ]);
  type Att = { player_id: string; role: string; players: { display_name: string; avatar_path: string | null; positions: string[] } | null };
  const attendance = (att ?? []) as unknown as Att[];
  const urls = await signAvatars(supabase, attendance.map((a) => a.players?.avatar_path));
  const mine = attendance.some((a) => a.player_id === player.id);
  const status = votingStatus(m);
  const res = (results ?? []) as Result[];
  const listed = new Set(attendance.map((a) => a.player_id));
  const reports = Object.fromEntries(((reps ?? []) as MatchReport[]).map((r) => [r.player_id, r]));
  const myReport = reports[player.id];
  const myRole = attendance.find((a) => a.player_id === player.id)?.role;
  const reportedGoals = Object.values(reports).reduce((n, r) => n + r.goals, 0);
  const applicants = ((roster ?? []) as SignupEntry[]).filter((entry) => !listed.has(entry.player_id));

  return (
    <>
      <div className="flex items-center justify-between">
        <Link href="/partidos" className="text-sm text-muted">← Partidos</Link>
        {player.is_admin && <Link href={`/admin/partidos/${id}`} className="chip">Gestionar partido</Link>}
      </div>
      <section className="card text-center">
        <p className="text-sm text-muted">{fmtDate(m.played_on)}</p>
        <p className="my-1 inline-flex items-center justify-center gap-2 text-lg font-semibold">vs <TeamCrest name={m.opponent} size={30} />{m.opponent}</p>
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
                {reports[a.player_id] && (
                  <span className="ml-2 text-sm">
                    {"⚽".repeat(reports[a.player_id].goals)}{"🟨".repeat(reports[a.player_id].yellow_cards)}{reports[a.player_id].red_card && "🟥"}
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
        {m.finished && !!Object.keys(reports).length && reportedGoals !== m.goals_for && (
          <p className="mt-2 text-xs text-muted">Los goles informados ({reportedGoals}) no suman los del marcador ({m.goals_for}).</p>
        )}
      </section>

      {mine && m.finished && m.published && (
        <section id="informe" className="card">
          <h2 className="mb-2 font-semibold">Tu informe</h2>
          <ActionForm action={saveReport.bind(null, id)} className="flex flex-col gap-2">
            {myRole === "played" && (
              <>
                <label htmlFor="rep-goals" className="label">Goles</label>
                <input id="rep-goals" name="goals" type="number" min={0} max={30} defaultValue={myReport?.goals ?? 0} className="input" />
              </>
            )}
            <label htmlFor="rep-yellow" className="label">Tarjetas amarillas</label>
            <input id="rep-yellow" name="yellow" type="number" min={0} max={2} defaultValue={myReport?.yellow_cards ?? 0} className="input" />
            <label className="flex items-center gap-2 text-sm">
              <input name="red" type="checkbox" defaultChecked={myReport?.red_card ?? false} /> Tarjeta roja
            </label>
            <button className="btn w-full">{myReport ? "Actualizar informe" : "Guardar informe"}</button>
          </ActionForm>
        </section>
      )}

      <section className="card">
        <h2 className="mb-2 font-semibold">Resultados</h2>
        <ResultsList res={res} badgeEmoji={Object.fromEntries((badges ?? []).map((b) => [b.key, b.emoji]))} />
        {!!res.length && (
          <Link href={`/partidos/${id}/resumen`} className="btn-ghost mt-3 w-full">Resumen para compartir</Link>
        )}
      </section>

      {!!comments?.length && (
        <section className="card">
          <h2 className="mb-2 font-semibold">Comentarios</h2>
          <ul className="flex flex-col gap-2 text-sm">
            {(comments as { target: string; comment: string }[]).map((c, i) => (
              <li key={i}>
                <span className="text-muted">{c.target}:</span> {c.comment}
              </li>
            ))}
          </ul>
        </section>
      )}
    </>
  );
}
