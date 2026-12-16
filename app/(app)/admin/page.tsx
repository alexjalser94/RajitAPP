import Link from "next/link";
import { notFound } from "next/navigation";
import { PLAYER_COLS, requireMember, type Player } from "@/lib/session";
import { MATCH_COLS, fmtDate, isOpen, monthKey, type Match } from "@/lib/matches";
import { positionsText } from "@/lib/positions";
import { ActionForm } from "../../ui";
import { createInvite, createMatch, openMonthPoll, resetPassword } from "./actions";

export default async function AdminPage() {
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [{ data: matches }, { data: players }, { data: invites }] = await Promise.all([
    supabase.from("matches").select(MATCH_COLS).order("played_on", { ascending: false }).limit(30),
    supabase.from("players").select(PLAYER_COLS).order("display_name"),
    supabase.from("invites").select("code,expires_at,player_id").is("used_at", null).gt("expires_at", new Date().toISOString()),
  ]);
  const ps = (players ?? []) as Player[];

  return (
    <>
      <h1>Admin</h1>

      <section className="card">
        <h2 className="mb-3 font-semibold">Nuevo partido</h2>
        <ActionForm action={createMatch} className="flex flex-col gap-3">
          <label className="label" htmlFor="played_on">Fecha</label>
          <input id="played_on" name="played_on" type="date" required className="input" />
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
        <ul className="flex flex-col">
          {((matches ?? []) as Match[]).map((m) => (
            <li key={m.id}>
              <Link href={`/admin/partidos/${m.id}`} className="flex min-h-11 items-center justify-between">
                <span>{fmtDate(m.played_on)} · vs {m.opponent}</span>
                <span className="text-xs text-muted">{!m.published ? "borrador" : isOpen(m) ? "abierta" : "cerrada"}</span>
              </Link>
            </li>
          ))}
        </ul>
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
          <button className="btn-ghost">Crear invitación</button>
        </ActionForm>
        {!!invites?.length && (
          <ul className="mt-3 flex flex-col gap-1 text-xs text-muted">
            {invites.map((i) => (
              <li key={i.code} className="break-all">/invite/{i.code} · caduca {new Date(i.expires_at).toLocaleDateString("es-ES")}</li>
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
              {p.user_id && (
                <details className="mt-1">
                  <summary className="min-h-11 cursor-pointer content-center text-sm text-muted">Restablecer contraseña</summary>
                  <ActionForm action={resetPassword} className="flex gap-2">
                    <input type="hidden" name="player" value={p.id} />
                    <input name="password" type="text" minLength={8} required aria-label={`Nueva contraseña para ${p.display_name}`} placeholder="Nueva contraseña" autoComplete="off" className="input" />
                    <button className="btn-ghost">Guardar</button>
                  </ActionForm>
                </details>
              )}
            </li>
          ))}
        </ul>
      </section>
    </>
  );
}
