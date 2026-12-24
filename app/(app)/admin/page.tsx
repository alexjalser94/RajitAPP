import Link from "next/link";
import { Suspense } from "react";
import { CopyLink } from "./copy-link";
import { Suggestions } from "./suggestions";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, type Player } from "@/lib/session";
import { SIGNUP_ROLES, fmtDate, monthKey, todayMadrid, type SignupRole } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { ActionForm } from "../../ui";
import { Avatar, Count, Section } from "./admin-ui";
import { closeInvite, confirmAttendance, createInvite, grantHonorary, openMonthPoll, reviewSignup, revokeHonorary } from "./actions";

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
    supabase.from("players").select(`${PLAYER_COLS},pending`).order("display_name"),
    supabase.from("invites").select("code,expires_at,player_id,is_admin,reusable,redeemed_count").is("used_at", null).gt("expires_at", new Date().toISOString()),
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
      <header className="flex flex-col gap-3">
        <h1>Admin</h1>
        <dl className="grid grid-cols-[repeat(3,minmax(0,1fr))] gap-2 text-center">
          {[
            { k: "Pendientes", v: pend.length, hot: pend.length > 0 },
            { k: "Jugadores", v: ps.length, hot: false },
            { k: "Invitaciones", v: invites?.length ?? 0, hot: false },
          ].map((s) => (
            <div key={s.k} className={`rounded-xl border px-2 py-3 ${s.hot ? "border-brand bg-[var(--brand-tint)]" : "border-line bg-raised"}`}>
              <dd className="font-heading text-xl font-bold leading-none">{s.v}</dd>
              <dt className="mt-1 break-words text-xs text-muted">{s.k}</dt>
            </div>
          ))}
        </dl>
        <Link href="/admin/prensa" className="btn-ghost">📰 Moderar El Rajitas</Link>
        <Link href="/admin/temporadas" className="btn-ghost">📅 Temporadas</Link>
        <Link href="/admin/notificaciones" className="btn-ghost">🔔 Notificaciones</Link>
        <Link href="/admin/cartas" className="btn-ghost">🃏 Cartas</Link>
      </header>

      {!!pend.length && (
        <Section icon="inbox" title="Pendientes" desc="Solicitudes y asistencias por confirmar" badge={<Count n={pend.length} tone="danger" />}>
          <ul className="flex flex-col">
            {pend.map((s) => (
              <li key={`${s.match_id}:${s.player_id}`} className="border-b border-line py-3 first:pt-0 last:border-0 last:pb-0">
                <div className="flex items-start gap-3">
                  <Avatar name={s.players?.display_name ?? "?"} />
                  <div className="min-w-0 flex-1">
                    <p className="break-words text-sm">
                      {s.status === "pending"
                        ? `${s.players?.display_name} se apunta como ${SIGNUP_ROLES[s.signup_role]}`
                        : `¿Acudió ${s.players?.display_name} como ${SIGNUP_ROLES[s.signup_role]}?`}
                    </p>
                    <p className="mt-0.5 break-words text-xs text-muted">{s.matches && `${fmtDate(s.matches.played_on)} vs ${s.matches.opponent}`}</p>
                    {s.signup_role === "coach" && s.status === "approved" && (
                      <p className="mt-1 text-xs text-muted">Confirma el DT antes de publicar la votación.</p>
                    )}
                  </div>
                </div>
                <div className="mt-3 flex flex-wrap gap-2">
                  {s.status === "pending" ? (
                    <>
                      <ActionForm action={reviewSignup.bind(null, s.match_id, s.player_id, true)} className="min-w-28 flex-1">
                        <button className="btn w-full">Aprobar</button>
                      </ActionForm>
                      <ActionForm action={reviewSignup.bind(null, s.match_id, s.player_id, false)} className="min-w-28 flex-1">
                        <button className="btn-ghost btn-danger w-full">Rechazar</button>
                      </ActionForm>
                    </>
                  ) : (
                    <>
                      <ActionForm action={confirmAttendance.bind(null, s.match_id, s.player_id, "played")} className="min-w-28 flex-1">
                        <button className="btn w-full">{s.signup_role === "coach" ? "Confirmar DT" : s.signup_role === "spectator" ? "Asistió" : "Jugó"}</button>
                      </ActionForm>
                      {s.signup_role === "player" && (
                        <ActionForm action={confirmAttendance.bind(null, s.match_id, s.player_id, "injured_bench")} className="min-w-28 flex-1">
                          <button className="btn-ghost w-full">Lesionado/banquillo</button>
                        </ActionForm>
                      )}
                      <ActionForm action={confirmAttendance.bind(null, s.match_id, s.player_id, "absent")} className="min-w-28 flex-1">
                        <button className="btn-ghost btn-danger w-full">No vino</button>
                      </ActionForm>
                    </>
                  )}
                </div>
              </li>
            ))}
          </ul>
        </Section>
      )}

      <Section icon="vote" title="Jugador del mes" desc="Abre la votación mensual">
        <ActionForm action={openMonthPoll} className="flex flex-col gap-4">
          <div className="grid grid-cols-[minmax(0,3fr)_minmax(0,2fr)] gap-3">
            <div className="min-w-0">
              <label className="label" htmlFor="month">Mes</label>
              <input id="month" name="month" type="month" required pattern="\d{4}-(0[1-9]|1[0-2])" placeholder="AAAA-MM" defaultValue={monthKey()} className="input w-full min-w-0 !px-3 text-[15px]" />
            </div>
            <div className="min-w-0">
              <label className="label" htmlFor="month-hours">Abierta durante</label>
              <div className="relative">
                <input id="month-hours" name="hours" type="number" min={1} max={720} defaultValue={72} className="input w-full min-w-0 !pr-9" />
                <span aria-hidden className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-sm text-muted">h</span>
              </div>
            </div>
          </div>
          <p className="-mt-1 text-xs text-muted">La votación se cierra sola pasadas las horas indicadas.</p>
          <button className="btn w-full">Abrir votación del mes</button>
        </ActionForm>
      </Section>

      <Section fold icon="mail" title="Invitaciones" desc="Enlaces de alta para jugadores" badge={!!invites?.length && <Count n={invites.length} />}>
        <ActionForm action={createInvite} className="flex flex-col gap-4">
          <div className="grid grid-cols-[repeat(2,minmax(0,1fr))] gap-3">
            <div className="min-w-0">
              <label className="label" htmlFor="inv-player">Vincular a</label>
              <select id="inv-player" name="player" className="input">
                <option value="">Jugador nuevo</option>
                {ps.filter((p) => !p.user_id).map((p) => (
                  <option key={p.id} value={p.id}>{p.display_name}</option>
                ))}
              </select>
            </div>
            <div className="min-w-0">
              <label className="label" htmlFor="inv-role">Rol</label>
              <select id="inv-role" name="role" className="input">
                <option value="player">Jugador</option>
                <option value="admin">Admin</option>
              </select>
            </div>
          </div>
          <button className="btn w-full">Crear invitación</button>
        </ActionForm>
        {!!invites?.length && (
          <ul className="flex flex-col gap-2 text-xs text-muted">
            {invites.map((i) => (
              <li key={i.code} className="flex flex-col gap-1 rounded-xl border border-line bg-sunken p-3">
                <CopyLink path={`/invite/${i.code}`} />
                <span>{i.is_admin ? "admin" : "jugador"} · caduca {new Date(i.expires_at).toLocaleDateString("es-ES")}</span>
                {i.reusable && (
                  <div className="flex items-center gap-2">
                    <span className="chip whitespace-nowrap text-accent">Reutilizable</span>
                    <span>{i.redeemed_count} {i.redeemed_count === 1 ? "alta" : "altas"}</span>
                  </div>
                )}
                <ActionForm action={closeInvite.bind(null, i.code)}>
                  <button className="btn-ghost btn-danger w-full">Cerrar enlace</button>
                </ActionForm>
              </li>
            ))}
          </ul>
        )}
      </Section>

      <Section fold icon="users" title="Jugadores" desc="Plantilla registrada" badge={<Count n={ps.length} />}>
        <ul className="flex flex-col">
          {ps.map((p) => (
            <li key={p.id} className="flex min-h-14 items-center gap-3 border-b border-line py-2 first:pt-0 last:border-0 last:pb-0">
              <Avatar name={p.display_name} />
              <div className="min-w-0 flex-1">
                <p className="truncate font-medium">{p.display_name}</p>
                <p className="truncate text-xs text-muted">{p.pending ? "Creado desde la convocatoria" : positionsText(p.positions, " ")}</p>
              </div>
              {p.pending && <span className="chip shrink-0 whitespace-nowrap text-xs text-muted">Sin perfil</span>}
              {!p.active && <span className="chip shrink-0 whitespace-nowrap text-xs font-semibold text-danger">Inactivo</span>}
              {p.is_admin && <span className="chip shrink-0 whitespace-nowrap text-xs text-accent">Admin</span>}
            </li>
          ))}
        </ul>
      </Section>

      <Section fold icon="trophy" title="Trofeos honoríficos" desc="Concede o retira premios especiales" badge={!!honGranted?.length && <Count n={honGranted.length} />}>
        <ActionForm action={grantHonorary} className="flex flex-col gap-4">
          <div>
            <label className="label" htmlFor="hon-trophy">Trofeo</label>
            <select id="hon-trophy" name="trophy" required className="input">
              {(honTrophies ?? []).map((t) => <option key={t.key} value={t.key}>{t.emoji} {t.label}</option>)}
            </select>
          </div>
          <div className="grid grid-cols-[minmax(0,1fr)_6.5rem] gap-3">
            <div className="min-w-0">
              <label className="label" htmlFor="hon-player">Jugador</label>
              <select id="hon-player" name="player" required defaultValue="" className="input">
                <option value="" disabled>Elige jugador</option>
                {ps.map((p) => <option key={p.id} value={p.id}>{p.display_name}</option>)}
              </select>
            </div>
            <div className="min-w-0">
              <label className="label" htmlFor="hon-season">Temporada</label>
              <input id="hon-season" name="season" type="number" min={2000} max={2100} required defaultValue={Number(today.slice(0, 4))} className="input" />
            </div>
          </div>
          <div>
            <label className="label" htmlFor="hon-reason">Motivo (solo lo ven los admins)</label>
            <input id="hon-reason" name="reason" required minLength={1} maxLength={200} className="input" />
          </div>
          <button className="btn w-full">Conceder</button>
        </ActionForm>
        {!!honGranted?.length && (
          <ul className="flex flex-col">
            {honGranted.map((h) => (
              <li key={`${h.player_id}-${h.trophy_key}-${h.season}`} className="flex items-center justify-between gap-3 border-b border-line py-2 first:pt-0 last:border-0 last:pb-0">
                <span className="min-w-0 flex-1 break-words text-sm">
                  {honTrophies?.find((t) => t.key === h.trophy_key)?.emoji} {ps.find((p) => p.id === h.player_id)?.display_name ?? "?"} · {h.season}
                  <span className="block break-words text-xs text-muted">{h.reason}</span>
                </span>
                <ActionForm action={revokeHonorary.bind(null, h.player_id, h.trophy_key, h.season)} className="shrink-0">
                  <button className="btn-ghost btn-danger">Retirar</button>
                </ActionForm>
              </li>
            ))}
          </ul>
        )}
      </Section>
      <Suspense fallback={null}>
        <Suggestions supabase={supabase} />
      </Suspense>
    </>
  );
}
