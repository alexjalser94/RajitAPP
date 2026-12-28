import Link from "next/link";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, type Player } from "@/lib/session";
import { ASSIST_COLS, assistMates, GoalsBalance, type Assist, MATCH_COLS, REPORT_COLS, SIGNUP_ROLES, fmtDate, reportOpen, votingDeadlinePassed, votingMessage, votingStatus, type Match, type MatchReport } from "@/lib/matches";
import { ActionForm, ConfirmButton } from "../../../../ui";
import { ReportFields } from "../../../partidos/[id]/report-fields";
import { addSignup, applyWhatsapp, reviewBicycleGoals, saveReportAdmin, setAttendance, setCancelled, setVoting, updateMatch } from "../../actions";
import { WhatsappImport } from "./whatsapp-import";
import { Section } from "../../admin-ui";

export default async function AdminMatchPage({ params }: PageProps<"/admin/partidos/[id]">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [{ data: m }, { data: players }, { data: att }, { data: signups }, { data: reps }, { data: aliases }, { data: asts }] = await Promise.all([
    supabase.from("matches").select(MATCH_COLS).eq("id", id).maybeSingle<Match>(),
    supabase.from("players").select(PLAYER_COLS).order("display_name"),
    supabase.from("attendance").select("player_id,role,starter,goalkeeper").eq("match_id", id),
    supabase.from("match_signups").select("player_id,status").eq("match_id", id),
    supabase.from("match_reports").select(REPORT_COLS).eq("match_id", id),
    supabase.from("player_aliases").select("alias,player_id"),
    supabase.from("match_assists").select(ASSIST_COLS).eq("match_id", id),
  ]);
  if (!m) notFound();
  const roles = Object.fromEntries((att ?? []).map((a) => [a.player_id, a.role]));
  const lineupFlags = Object.fromEntries((att ?? []).map((a) => [a.player_id, a as { starter: boolean; goalkeeper: boolean }]));
  // Los desactivados solo salen si ya constan en el partido: si faltan del formulario, guardar borra su asistencia o el DT.
  const ps = ((players ?? []) as Player[]).filter((p) => p.active || roles[p.id] || p.id === m.coach_player_id);
  const activePs = ps.filter((p) => p.active);
  const deadlinePassed = votingDeadlinePassed(m);
  // Los ausentes (p. ej. importados de WhatsApp) no cuentan como convocados.
  const signed = new Set((signups ?? []).filter((s) => s.status !== "rejected" && s.status !== "absent").map((s) => s.player_id));
  const locked = [...new Set([...Object.keys(roles), ...(signups ?? []).filter((s) => s.status === "attended").map((s) => s.player_id), ...(m?.coach_player_id ? [m.coach_player_id] : [])])];
  const reports = Object.fromEntries(((reps ?? []) as MatchReport[]).map((r) => [r.player_id, r]));
  const lineup = ps.filter((p) => roles[p.id]);
  const assists = (asts ?? []) as Assist[];
  const played = lineup.filter((p) => roles[p.id] === "played");
  const hasDefaultGk = played.some((p) => p.positions[0] === "POR");
  const soleGk = (att ?? []).filter((a) => a.goalkeeper).length === 1;

  return (
    <>
      <Link href="/admin" className="inline-flex min-h-11 items-center gap-1 text-sm text-muted transition-colors hover:text-ink">← Admin</Link>
      <h1 className="text-2xl">{fmtDate(m.played_on)} · vs {m.opponent}</h1>
      <p className="text-sm text-muted">
        {votingMessage(m, votingStatus(m))}
      </p>
      {!m.kickoff && <p className="text-sm text-muted">Indica la hora de inicio en Datos para habilitar la votación.</p>}

      <div className="grid grid-cols-2 gap-3">
        <ActionForm action={setVoting.bind(null, id, m.published ? "unpublish" : "publish")}>
          <button className="btn w-full">{m.published ? "Despublicar" : "Publicar"}</button>
        </ActionForm>
        <ActionForm action={setVoting.bind(null, id, deadlinePassed ? "extend" : "close")}>
          <button className="btn-ghost w-full">{deadlinePassed ? "Reabrir 24h" : "Cerrar votación"}</button>
        </ActionForm>
      </div>

      <ActionForm action={setCancelled.bind(null, id, !m.cancelled)}>
        {m.cancelled
          ? <button className="btn-ghost w-full">Reabrir partido cancelado</button>
          : <ConfirmButton className="btn-ghost w-full" message="¿Cancelar este partido? No se podrá votar ni inscribirse.">Cancelar partido</ConfirmButton>}
      </ActionForm>

      <Section icon="calendar" title="Datos" desc="Rival, hora, marcador y DT">
        <ActionForm action={updateMatch.bind(null, id)} className="flex flex-col gap-3">
          <label className="label" htmlFor="opponent">Rival</label>
          <input id="opponent" name="opponent" required defaultValue={m.opponent} className="input" />
          <label className="label" htmlFor="kickoff">Hora de inicio (Madrid)</label>
          <input id="kickoff" name="kickoff" type="time" defaultValue={m.kickoff?.slice(0, 5) ?? ""} className="input" />
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="label" htmlFor="goals_for">A favor</label>
              <input id="goals_for" name="goals_for" type="number" min={0} max={99} defaultValue={m.goals_for} className="input" />
            </div>
            <div>
              <label className="label" htmlFor="goals_against">En contra</label>
              <input id="goals_against" name="goals_against" type="number" min={0} max={99} defaultValue={m.goals_against} className="input" />
            </div>
          </div>
          <label className="label" htmlFor="coach">DT (opcional)</label>
          <select key={m.coach_player_id} id="coach" name="coach" defaultValue={m.coach_player_id ?? ""} className="input">
            <option value="">Sin DT</option>
            {ps.map((p) => (
              <option key={p.id} value={p.id}>{p.display_name}</option>
            ))}
          </select>
          <button className="btn w-full">Guardar datos</button>
        </ActionForm>
      </Section>

      <Section icon="list" title="Asistencia" desc="Alineación e informes personales del partido">
        <ActionForm action={setAttendance.bind(null, id)} className="flex flex-col gap-2">
          {ps.map((p) => {
            const fl = lineupFlags[p.id];
            const isGk = p.positions[0] === "POR";
            return (
              <div key={p.id} className="group/row flex flex-col gap-2 border-b border-line py-3 last:border-0">
                <label htmlFor={`r-${p.id}`} className="min-w-0 break-words font-medium">{p.display_name}</label>
                <select key={roles[p.id]} id={`r-${p.id}`} name={`role:${p.id}`} defaultValue={roles[p.id] ?? ""} className="input w-full">
                  <option value="">No vino</option>
                  <option value="played">Jugó</option>
                  <option value="injured_bench">Lesión/banquillo</option>
                </select>
                {/* Titular ya no se edita aquí: se conserva el valor guardado. Solo cuentan si "Jugó" (la acción los pone a false en otro caso). */}
                {fl?.starter && <input type="hidden" name={`starter:${p.id}`} value="on" />}
                {/* Portero por defecto (favorita POR): siempre portero; si no hay ninguno, casilla manual en las filas "Jugó". */}
                {hasDefaultGk ? (
                  isGk && <input type="hidden" name={`gk:${p.id}`} value="on" />
                ) : (
                  <label className="hidden min-h-11 items-center gap-2 text-sm group-has-[option[value=played]:checked]/row:flex" title="Portero">
                    <input type="checkbox" name={`gk:${p.id}`} defaultChecked={fl?.goalkeeper ?? false} />🧤 Portero
                  </label>
                )}
              </div>
            );
          })}
          <button className="btn w-full mt-2">Guardar asistencia</button>
        </ActionForm>
        {reportOpen(m) && !!lineup.length && (
          <>
            <h3 className="font-heading font-semibold">Informes personales (goles y tarjetas)</h3>
            <ul className="flex flex-col gap-2">
              {lineup.map((p) => {
                const r = reports[p.id];
                return (
                  <li key={p.id} className="rounded-xl border border-line bg-sunken p-3">
                    <ActionForm action={saveReportAdmin.bind(null, id, p.id)}>
                      <p className="mb-2 font-medium">{p.display_name}</p>
                      <ReportFields r={r} played={roles[p.id] === "played"} idPrefix={`rep-${p.id}`}
                        goalkeeper={!!lineupFlags[p.id]?.goalkeeper} concededDefault={soleGk ? m.goals_against : 0}
                        mates={assistMates(played.map((q) => ({ id: q.id, name: q.display_name })), reports, assists, p.id)}
                        given={Object.fromEntries(assists.filter((a) => a.assister_id === p.id).map((a) => [a.scorer_id, a.n]))}
                        counted={Object.fromEntries(assists.filter((a) => a.assister_id === p.id).map((a) => [a.scorer_id, a.counted]))} />
                      <button className="btn-ghost mt-3 w-full">Guardar informe personal</button>
                    </ActionForm>
                    {!!r?.bicycle_pending && (
                      <ActionForm action={reviewBicycleGoals.bind(null, id, p.id, r.bicycle_revision)} className="mt-3 border-t border-line pt-3">
                        <p className="mb-2 text-sm">Chilenas pendientes: {r.bicycle_pending}</p>
                        <div className="flex flex-wrap gap-2">
                          <button type="submit" name="decision" value="approve" className="btn">Aprobar chilena</button>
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
      </Section>

      <Section fold icon="chat" title="Convocatoria desde WhatsApp" desc="Pega el mensaje del grupo">
        <WhatsappImport action={applyWhatsapp.bind(null, id)} players={activePs} aliases={aliases ?? []}
          playedOn={m.played_on} opponent={m.opponent} locked={locked} />
      </Section>

      <Section fold icon="plus" title="Añadir a la convocatoria" desc="Inscribir a un jugador a mano">
        <ActionForm reset action={addSignup.bind(null, id)} className="flex flex-col gap-2">
          <label className="label" htmlFor="add-player">Jugador</label>
          <select id="add-player" name="player" required defaultValue="" className="input">
            <option value="" disabled>Elige jugador</option>
            {activePs.filter((p) => !signed.has(p.id) && !roles[p.id]).map((p) => <option key={p.id} value={p.id}>{p.display_name}</option>)}
          </select>
          <label className="label" htmlFor="add-role">Rol</label>
          <select id="add-role" name="signup_role" defaultValue="player" className="input">
            {Object.entries(SIGNUP_ROLES).map(([role, label]) => <option key={role} value={role}>{label}</option>)}
          </select>
          <button className="btn w-full">Añadir</button>
        </ActionForm>
      </Section>
    </>
  );
}
