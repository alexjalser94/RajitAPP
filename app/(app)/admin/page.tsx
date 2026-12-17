import Link from "next/link";
import { CopyLink } from "./copy-link";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, type Player } from "@/lib/session";
import { MATCH_COLS, SIGNUP_ROLES, VOTING_STATUS_LABEL, fmtDate, monthKey, todayMadrid, votingStatus, type Match, type SignupRole } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { ActionForm } from "../../ui";
import { confirmAttendance, createInvite, createMatch, openMonthPoll, resetPassword, reviewSignup } from "./actions";

type Signup = {
  match_id: string;
  player_id: string;
  status: string;
  signup_role: SignupRole;
  players: { display_name: string } | null;
  matches: { played_on: string; opponent: string } | null;
};

export default async function AdminPage() {
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [{ data: matches }, { data: players }, { data: invites }, { data: signups }] = await Promise.all([
    supabase.from("matches").select(MATCH_COLS).order("played_on", { ascending: false }).limit(30),
    supabase.from("players").select(PLAYER_COLS).order("display_name"),
    supabase.from("invites").select("code,expires_at,player_id,is_admin").is("used_at", null).gt("expires_at", new Date().toISOString()),
    supabase
      .from("match_signups")
      .select("match_id,player_id,status,signup_role,players(display_name),matches(played_on,opponent)")
      .in("status", ["pending", "approved"])
      .order("created_at"),
  ]);
  const ps = (players ?? []) as Player[];
  const today = todayMadrid();
  const allMatches = (matches ?? []) as Match[];
  const upcoming = allMatches.filter((m) => !m.finished).sort((a, b) => `${a.played_on} ${a.kickoff ?? ""}`.localeCompare(`${b.played_on} ${b.kickoff ?? ""}`));
  const played = allMatches.filter((m) => m.finished); // ya vienen de más reciente a más antiguo
  const pend = ((signups ?? []) as unknown as Signup[]).filter(
    (s) => s.status === "pending" || (s.matches && s.matches.played_on <= today),
  );

  return (
    <>
      <h1>Admin</h1>

      {!!pend.length && (
        <section className="card">
          <h2 className="mb-2 font-semibold">Pendientes</h2>
          <ul className="flex flex-col gap-3">
            {pend.map((s) => (
              <li key={`${s.match_id}:${s.player_id}`} className="border-b border-line pb-3 last:border-0">
                <p className="text-sm">
                  {s.status === "pending"
                    ? `${s.players?.display_name} se apunta como ${SIGNUP_ROLES[s.signup_role]}`
                    : `¿Acudió ${s.players?.display_name} como ${SIGNUP_ROLES[s.signup_role]}?`}
                  <span className="text-muted"> · {s.matches && `${fmtDate(s.matches.played_on)} vs ${s.matches.opponent}`}</span>
                </p>
                {s.signup_role === "coach" && s.status === "approved" && (
                  <p className="mt-1 text-xs text-muted">Confirma el DT antes de publicar la votación.</p>
                )}
                <div className="mt-2 flex flex-wrap gap-2">
                  {s.status === "pending" ? (
                    <>
                      <ActionForm action={reviewSignup.bind(null, s.match_id, s.player_id, true)}>
                        <button className="btn">Aprobar</button>
                      </ActionForm>
                      <ActionForm action={reviewSignup.bind(null, s.match_id, s.player_id, false)}>
                        <button className="btn-ghost">Rechazar</button>
                      </ActionForm>
                    </>
                  ) : (
                    <>
                      <ActionForm action={confirmAttendance.bind(null, s.match_id, s.player_id, "played")}>
                        <button className="btn">{s.signup_role === "coach" ? "Confirmar DT" : s.signup_role === "spectator" ? "Asistió" : "Jugó"}</button>
                      </ActionForm>
                      {s.signup_role === "player" && (
                        <ActionForm action={confirmAttendance.bind(null, s.match_id, s.player_id, "injured_bench")}>
                          <button className="btn-ghost">Lesionado/banquillo</button>
                        </ActionForm>
                      )}
                      <ActionForm action={confirmAttendance.bind(null, s.match_id, s.player_id, "absent")}>
                        <button className="btn-ghost">No vino</button>
                      </ActionForm>
                    </>
                  )}
                </div>
              </li>
            ))}
          </ul>
        </section>
      )}

      <section className="card">
        <h2 className="mb-3 font-semibold">Nuevo partido</h2>
        <ActionForm action={createMatch} className="flex flex-col gap-3">
          <label className="label" htmlFor="played_on">Fecha</label>
          <input id="played_on" name="played_on" type="date" required className="input" />
          <label className="label" htmlFor="kickoff">Hora de inicio (Madrid)</label>
          <input id="kickoff" name="kickoff" type="time" required className="input" />
          <label className="label" htmlFor="opponent">Rival</label>
          <input id="opponent" name="opponent" required className="input" />
          <div className="flex gap-2">
            <div className="flex-1">
              <label className="label" htmlFor="goals_for">Goles a favor</label>
              <input id="goals_for" name="goals_for" type="number" min={0} max={99} defaultValue={0} className="input" />
            </div>
            <div className="flex-1">
              <label className="label" htmlFor="goals_against">Goles en contra</label>
              <input id="goals_against" name="goals_against" type="number" min={0} max={99} defaultValue={0} className="input" />
            </div>
          </div>
          <label className="label" htmlFor="hours">Votación abierta (horas desde ahora)</label>
          <input id="hours" name="hours" type="number" min={1} max={720} defaultValue={72} className="input" />
          <button className="btn">Crear partido (borrador)</button>
        </ActionForm>
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Partidos</h2>
        {[["Próximos", upcoming], ["Jugados", played]].map(([title, list]) =>
          (list as Match[]).length ? (
            <div key={title as string} className="mb-2 last:mb-0">
              <h3 className="mb-1 flex items-baseline gap-2 text-xs font-semibold uppercase tracking-wide text-muted">
                {title as string} <span className="font-mono">{(list as Match[]).length}</span>
              </h3>
              <ul className="flex flex-col">
                {(list as Match[]).map((m) => (
                  <li key={m.id}>
                    <Link href={`/admin/partidos/${m.id}`} className="flex min-h-11 items-center justify-between">
                      <span>{fmtDate(m.played_on)} · vs {m.opponent}</span>
                      <span className="text-xs text-muted">{VOTING_STATUS_LABEL[votingStatus(m)]}</span>
                    </Link>
                  </li>
                ))}
              </ul>
            </div>
          ) : null,
        )}
      </section>

      <section className="card">
        <h2 className="mb-3 font-semibold">Jugador del mes</h2>
        <ActionForm action={openMonthPoll} className="flex flex-col gap-3">
          <label className="label" htmlFor="month">Mes</label>
          <input id="month" name="month" type="month" required defaultValue={monthKey()} className="input" />
          <label className="label" htmlFor="month-hours">Votación abierta (horas desde ahora)</label>
          <input id="month-hours" name="hours" type="number" min={1} max={720} defaultValue={72} className="input" />
          <button className="btn-ghost">Abrir votación del mes</button>
        </ActionForm>
      </section>

      <section className="card">
        <h2 className="mb-3 font-semibold">Invitaciones</h2>
        <ActionForm action={createInvite} className="flex flex-col gap-3">
          <label className="label" htmlFor="inv-player">Vincular a jugador existente (opcional)</label>
          <select id="inv-player" name="player" className="input">
            <option value="">Jugador nuevo</option>
            {ps.filter((p) => !p.user_id).map((p) => (
              <option key={p.id} value={p.id}>{p.display_name}</option>
            ))}
          </select>
          <label className="label" htmlFor="inv-role">Rol</label>
          <select id="inv-role" name="role" className="input">
            <option value="player">Jugador</option>
            <option value="admin">Admin</option>
          </select>
          <button className="btn-ghost">Crear invitación</button>
        </ActionForm>
        {!!invites?.length && (
          <ul className="mt-3 flex flex-col gap-1 text-xs text-muted">
            {invites.map((i) => (
              <li key={i.code} className="flex flex-col gap-1">
                <CopyLink path={`/invite/${i.code}`} />
                <span>{i.is_admin ? "admin" : "jugador"} · caduca {new Date(i.expires_at).toLocaleDateString("es-ES")}</span>
              </li>
            ))}
          </ul>
        )}
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Jugadores ({ps.length})</h2>
        <ul className="flex flex-col gap-3">
          {ps.map((p) => (
            <li key={p.id} className="border-b border-line pb-3 last:border-0">
              <p>
                {p.display_name} <span className="text-xs text-muted">@{p.username} · {positionsText(p.positions, " ")}</span>
                {!p.active && <span className="text-xs text-danger font-semibold"> · inactivo</span>}
                {p.is_admin && <span className="text-xs text-accent"> · admin</span>}
              </p>
            </li>
          ))}
        </ul>
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Mi contraseña</h2>
        <ActionForm action={resetPassword} className="flex flex-col gap-2">
          <input name="password" type="password" minLength={8} required aria-label="Nueva contraseña" placeholder="Nueva contraseña" autoComplete="new-password" className="input" />
          <input name="password2" type="password" minLength={8} required aria-label="Repite la nueva contraseña" placeholder="Repite la contraseña" autoComplete="new-password" className="input" />
          <button className="btn-ghost">Guardar</button>
        </ActionForm>
      </section>
    </>
  );
}
