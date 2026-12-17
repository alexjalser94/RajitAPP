import { Suspense } from "react";
import { CopyLink } from "./copy-link";
import { Suggestions } from "./suggestions";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, type Player } from "@/lib/session";
import { SIGNUP_ROLES, fmtDate, monthKey, todayMadrid, type SignupRole } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { ActionForm } from "../../ui";
import { confirmAttendance, createInvite, grantHonorary, openMonthPoll, reviewSignup, revokeHonorary } from "./actions";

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
  const [{ data: players }, { data: invites }, { data: signups }, { data: honTrophies }, { data: honGranted }] = await Promise.all([
    supabase.from("players").select(PLAYER_COLS).order("display_name"),
    supabase.from("invites").select("code,expires_at,player_id,is_admin").is("used_at", null).gt("expires_at", new Date().toISOString()),
    supabase
      .from("match_signups")
      .select("match_id,player_id,status,signup_role,players(display_name),matches(played_on,opponent)")
      .in("status", ["pending", "approved"])
      .order("created_at"),
    supabase.from("trophies").select("key,label,emoji").eq("honorary", true).order("sort"),
    supabase.from("honorary_trophies").select("player_id,trophy_key,season,reason").order("season", { ascending: false }),
  ]);
  const ps = (players ?? []) as Player[];
  const today = todayMadrid();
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
        <h2 className="mb-2 font-semibold">Trofeos honoríficos</h2>
        <ActionForm action={grantHonorary} className="flex flex-col gap-2">
          <label className="label" htmlFor="hon-trophy">Trofeo</label>
          <select id="hon-trophy" name="trophy" required className="input">
            {(honTrophies ?? []).map((t) => <option key={t.key} value={t.key}>{t.emoji} {t.label}</option>)}
          </select>
          <label className="label" htmlFor="hon-player">Jugador</label>
          <select id="hon-player" name="player" required defaultValue="" className="input">
            <option value="" disabled>Elige jugador</option>
            {ps.map((p) => <option key={p.id} value={p.id}>{p.display_name}</option>)}
          </select>
          <label className="label" htmlFor="hon-season">Temporada</label>
          <input id="hon-season" name="season" type="number" min={2000} max={2100} required defaultValue={Number(today.slice(0, 4))} className="input" />
          <label className="label" htmlFor="hon-reason">Motivo (solo lo ven los admins)</label>
          <input id="hon-reason" name="reason" required minLength={1} maxLength={200} className="input" />
          <button className="btn">Conceder</button>
        </ActionForm>
        {!!honGranted?.length && (
          <ul className="mt-3 flex flex-col gap-2 text-sm">
            {honGranted.map((h) => (
              <li key={`${h.player_id}-${h.trophy_key}-${h.season}`} className="flex items-center justify-between gap-2">
                <span className="min-w-0">
                  {honTrophies?.find((t) => t.key === h.trophy_key)?.emoji} {ps.find((p) => p.id === h.player_id)?.display_name ?? "?"} · {h.season}
                  <span className="block text-xs text-muted">{h.reason}</span>
                </span>
                <ActionForm action={revokeHonorary.bind(null, h.player_id, h.trophy_key, h.season)}>
                  <button className="btn-ghost">Retirar</button>
                </ActionForm>
              </li>
            ))}
          </ul>
        )}
      </section>
      <Suspense fallback={null}>
        <Suggestions supabase={supabase} />
      </Suspense>
    </>
  );
}
