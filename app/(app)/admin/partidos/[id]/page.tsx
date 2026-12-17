import Link from "next/link";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, type Player } from "@/lib/session";
import { ASSIST_COLS, GoalsBalance, type Assist, MATCH_COLS, REPORT_COLS, SIGNUP_ROLES, fmtDate, votingDeadlinePassed, votingMessage, votingStatus, type Match, type MatchReport } from "@/lib/matches";
import { ActionForm } from "../../../../ui";
import { ReportFields } from "../../../partidos/[id]/report-fields";
import { addSignup, applyWhatsapp, reviewBicycleGoals, saveReportAdmin, setAttendance, setVoting, updateMatch } from "../../actions";
import { WhatsappImport } from "./whatsapp-import";

export default async function AdminMatchPage({ params }: PageProps<"/admin/partidos/[id]">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [{ data: m }, { data: players }, { data: att }, { data: signups }, { data: reps }, { data: aliases }, { data: asts }] = await Promise.all([
    supabase.from("matches").select(MATCH_COLS).eq("id", id).maybeSingle<Match>(),
    supabase.from("players").select(PLAYER_COLS).eq("active", true).order("display_name"),
    supabase.from("attendance").select("player_id,role,starter,goalkeeper").eq("match_id", id),
    supabase.from("match_signups").select("player_id,status").eq("match_id", id),
    supabase.from("match_reports").select(REPORT_COLS).eq("match_id", id),
    supabase.from("player_aliases").select("alias,player_id"),
    supabase.from("match_assists").select(ASSIST_COLS).eq("match_id", id),
  ]);
  if (!m) notFound();
  const ps = (players ?? []) as Player[];
  const roles = Object.fromEntries((att ?? []).map((a) => [a.player_id, a.role]));
  const lineupFlags = Object.fromEntries((att ?? []).map((a) => [a.player_id, a as { starter: boolean; goalkeeper: boolean }]));
  const deadlinePassed = votingDeadlinePassed(m);
  // Los ausentes (p. ej. importados de WhatsApp) no cuentan como convocados.
  const signed = new Set((signups ?? []).filter((s) => s.status !== "rejected" && s.status !== "absent").map((s) => s.player_id));
  const locked = [...new Set([...Object.keys(roles), ...(signups ?? []).filter((s) => s.status === "attended").map((s) => s.player_id), ...(m?.coach_player_id ? [m.coach_player_id] : [])])];
  const reports = Object.fromEntries(((reps ?? []) as MatchReport[]).map((r) => [r.player_id, r]));
  const lineup = ps.filter((p) => roles[p.id]);
  const assists = (asts ?? []) as Assist[];
  const played = lineup.filter((p) => roles[p.id] === "played");
  const soleGk = (att ?? []).filter((a) => a.goalkeeper).length === 1;

  return (
    <>
      <Link href="/admin" className="inline-flex min-h-11 items-center text-sm text-muted">← Admin</Link>
      <h1 className="text-xl font-bold">{fmtDate(m.played_on)} · vs {m.opponent}</h1>
      <p className="text-sm text-muted">
        {votingMessage(m, votingStatus(m))}
      </p>
      {!m.kickoff && <p className="text-sm text-muted">Indica la hora de inicio en Datos para habilitar la votación.</p>}

      <div className="grid grid-cols-2 gap-2">
        <ActionForm action={setVoting.bind(null, id, m.published ? "unpublish" : "publish")}>
          <button className="btn w-full">{m.published ? "Despublicar" : "Publicar"}</button>
        </ActionForm>
        <ActionForm action={setVoting.bind(null, id, deadlinePassed ? "extend" : "close")}>
          <button className="btn-ghost w-full">{deadlinePassed ? "Reabrir 24h" : "Cerrar votación"}</button>
        </ActionForm>
      </div>

      <section className="card">
        <h2 className="mb-3 font-semibold">Datos</h2>
        <ActionForm action={updateMatch.bind(null, id)} className="flex flex-col gap-3">
          <label className="label" htmlFor="opponent">Rival</label>
          <input id="opponent" name="opponent" required defaultValue={m.opponent} className="input" />
          <label className="label" htmlFor="kickoff">Hora de inicio (Madrid)</label>
          <input id="kickoff" name="kickoff" type="time" step={1} defaultValue={m.kickoff ?? ""} className="input" />
          <div className="flex gap-2">
            <div className="flex-1">
              <label className="label" htmlFor="goals_for">A favor</label>
              <input id="goals_for" name="goals_for" type="number" min={0} max={99} defaultValue={m.goals_for} className="input" />
            </div>
            <div className="flex-1">
              <label className="label" htmlFor="goals_against">En contra</label>
              <input id="goals_against" name="goals_against" type="number" min={0} max={99} defaultValue={m.goals_against} className="input" />
            </div>
          </div>
          <label className="label" htmlFor="coach">DT (opcional)</label>
          <select id="coach" name="coach" defaultValue={m.coach_player_id ?? ""} className="input">
            <option value="">Sin DT</option>
            {ps.map((p) => (
              <option key={p.id} value={p.id}>{p.display_name}</option>
            ))}
          </select>
          <button className="btn-ghost">Guardar datos</button>
        </ActionForm>
      </section>

      <section className="card">
        <h2 className="mb-3 font-semibold">Asistencia</h2>
        <ActionForm action={setAttendance.bind(null, id)} className="flex flex-col gap-2">
          {ps.map((p) => (
            <div key={p.id} className="flex items-center justify-between gap-2">
              <label htmlFor={`r-${p.id}`} className="flex-1">{p.display_name}</label>
              <select id={`r-${p.id}`} name={`role:${p.id}`} defaultValue={roles[p.id] ?? ""} className="input w-40">
                <option value="">No vino</option>
                <option value="played">Jugó</option>
                <option value="injured_bench">Lesión/banquillo</option>
              </select>
              {/* Solo cuentan si "Jugó": el servidor los guarda en false en otro caso. */}
              <label className="flex items-center gap-1 text-xs" title="Titular">
                <input type="checkbox" name={`starter:${p.id}`} defaultChecked={lineupFlags[p.id]?.starter ?? false} />Titular
              </label>
              <label className="flex items-center gap-1 text-xs" title="Portero">
                <input type="checkbox" name={`gk:${p.id}`} defaultChecked={lineupFlags[p.id]?.goalkeeper ?? false} />🧤 Portero
              </label>
            </div>
          ))}
          <button className="btn-ghost mt-2">Guardar asistencia</button>
        </ActionForm>
        {m.finished && m.published && !!lineup.length && (
          <>
            <h3 className="mt-4 mb-2 font-semibold">Informes (goles y tarjetas)</h3>
            <ul className="flex flex-col gap-2">
              {lineup.map((p) => {
                const r = reports[p.id];
                return (
                  <li key={p.id} className="rounded-xl border border-line p-3">
                    <ActionForm action={saveReportAdmin.bind(null, id, p.id)}>
                      <p className="mb-2 font-medium">{p.display_name}</p>
                      <ReportFields r={r} played={roles[p.id] === "played"} idPrefix={`rep-${p.id}`}
                        goalkeeper={!!lineupFlags[p.id]?.goalkeeper} concededDefault={soleGk ? m.goals_against : 0}
                        mates={played.filter((q) => q.id !== p.id).map((q) => ({ id: q.id, name: q.display_name }))}
                        given={Object.fromEntries(assists.filter((a) => a.assister_id === p.id).map((a) => [a.scorer_id, a.n]))} />
                      <button className="btn-ghost mt-2">Guardar</button>
                    </ActionForm>
                    {!!r?.bicycle_pending && (
                      <ActionForm action={reviewBicycleGoals.bind(null, id, p.id, r.bicycle_revision)} className="mt-3 border-t border-line pt-3">
                        <p className="mb-2 text-sm">Chilenas pendientes: {r.bicycle_pending}</p>
                        <div className="flex flex-wrap gap-2">
                          <button type="submit" name="decision" value="approve" className="btn-ghost">Aprobar chilena</button>
                          <button type="submit" name="decision" value="reject" className="btn-ghost">Clasificar como gol normal</button>
                        </div>
                      </ActionForm>
                    )}
                  </li>
                );
              })}
            </ul>
            <GoalsBalance reports={Object.values(reports)} goalsFor={m.goals_for} />
          </>
        )}
      </section>

      <section className="card">
        <h2 className="mb-3 font-semibold">Convocatoria desde WhatsApp</h2>
        <WhatsappImport action={applyWhatsapp.bind(null, id)} players={ps} aliases={aliases ?? []}
          playedOn={m.played_on} opponent={m.opponent} locked={locked} />
      </section>

      <section className="card">
        <h2 className="mb-3 font-semibold">Añadir a la convocatoria</h2>
        <ActionForm action={addSignup.bind(null, id)} className="flex flex-col gap-2">
          <label className="label" htmlFor="add-player">Jugador</label>
          <select id="add-player" name="player" required defaultValue="" className="input">
            <option value="" disabled>Elige jugador</option>
            {ps.filter((p) => !signed.has(p.id) && !roles[p.id]).map((p) => <option key={p.id} value={p.id}>{p.display_name}</option>)}
          </select>
          <label className="label" htmlFor="add-role">Rol</label>
          <select id="add-role" name="signup_role" defaultValue="player" className="input">
            {Object.entries(SIGNUP_ROLES).map(([role, label]) => <option key={role} value={role}>{label}</option>)}
          </select>
          <button className="btn">Añadir</button>
        </ActionForm>
      </section>
    </>
  );
}
