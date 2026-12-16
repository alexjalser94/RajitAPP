import Link from "next/link";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, type Player } from "@/lib/session";
import { MATCH_COLS, fmtDate, votingDeadlinePassed, votingMessage, votingStatus, type Match } from "@/lib/matches";
import { ActionForm } from "../../../../ui";
import { setAttendance, setVoting, updateMatch } from "../../actions";

export default async function AdminMatchPage({ params }: PageProps<"/admin/partidos/[id]">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [{ data: m }, { data: players }, { data: att }] = await Promise.all([
    supabase.from("matches").select(MATCH_COLS).eq("id", id).maybeSingle<Match>(),
    supabase.from("players").select(PLAYER_COLS).eq("active", true).order("display_name"),
    supabase.from("attendance").select("player_id,role").eq("match_id", id),
  ]);
  if (!m) notFound();
  const ps = (players ?? []) as Player[];
  const roles = Object.fromEntries((att ?? []).map((a) => [a.player_id, a.role]));
  const deadlinePassed = votingDeadlinePassed(m);

  return (
    <>
      <Link href="/admin" className="text-sm text-muted">← Admin</Link>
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
            </div>
          ))}
          <button className="btn-ghost mt-2">Guardar asistencia</button>
        </ActionForm>
      </section>
    </>
  );
}
