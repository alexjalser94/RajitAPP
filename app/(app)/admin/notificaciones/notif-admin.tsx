"use client";

import { useActionState, useState, useTransition } from "react";
import { renderPush } from "@/lib/notifications";
import { announce, pushControl } from "../actions";
import { keepValues, type ActionState } from "../../../ui";

export type PushStats = {
  paused: boolean; admin_only: boolean; players: number; devices: number; today: number; cap: number;
  sent: number; failed: number; queued: number; removed: number;
};

export function NotifAdmin({ stats, players }: { stats: PushStats | null; players: { id: string; display_name: string }[] }) {
  const [ctl, setCtl] = useState<ActionState>(null);
  const [pending, start] = useTransition();
  const [state, formAction, sending] = useActionState(announce, null);
  const [title, setTitle] = useState("");
  const [body, setBody] = useState("");
  const [target, setTarget] = useState("all");

  const control = (paused: boolean | null, adminOnly: boolean | null) =>
    start(async () => setCtl(await pushControl(paused, adminOnly)));

  const preview = title.trim() || body.trim() ? renderPush([{ kind: "comunicado", match_id: null, ref_id: null, params: { title, body }, opponent: null, jornada: null }]) : null;

  return (
    <>
      <section className="card flex flex-col gap-2">
        <h2 className="font-semibold">Estado del push</h2>
        {stats ? (
          <dl className="grid grid-cols-3 gap-2 text-center">
            {([
              ["Jugadores", stats.players], ["Dispositivos", stats.devices], ["En cola", stats.queued],
              ["Enviados hoy", stats.sent], ["Fallidos hoy", stats.failed], ["Tope", `${stats.today}/${stats.cap}`],
            ] as const).map(([k, v]) => (
              <div key={k} className="rounded-xl border-line bg-raised px-2 py-3">
                <dd className="font-heading text-xl font-bold leading-none">{v}</dd>
                <dt className="mt-1 break-words text-xs text-muted">{k}</dt>
              </div>
            ))}
          </dl>
        ) : (
          <p className="text-sm text-muted">No se pudieron cargar las estadísticas.</p>
        )}
        {stats && (
          <div className="flex gap-2">
            <button type="button" disabled={pending} onClick={() => control(!stats.paused, null)} className="btn-ghost min-h-11 flex-1">
              {stats.paused ? "Reanudar push" : "Pausar push"}
            </button>
            <button type="button" disabled={pending} onClick={() => control(null, !stats.admin_only)} className="btn-ghost min-h-11 flex-1">
              Solo admins: {stats.admin_only ? "sí" : "no"}
            </button>
          </div>
        )}
        {ctl?.error && <p role="alert" className="text-sm font-semibold text-danger">{ctl.error}</p>}
      </section>

      <section className="card">
        <h2 className="mb-2 font-semibold">Enviar comunicado</h2>
        <form ref={keepValues} action={formAction} className="flex flex-col gap-2">
          <fieldset disabled={sending} className="contents">
            <input name="title" required maxLength={60} value={title} onChange={(e) => setTitle(e.target.value)} aria-label="Título" placeholder="Título (máx. 60)" className="input" />
            <textarea name="body" required maxLength={200} rows={3} value={body} onChange={(e) => setBody(e.target.value)} aria-label="Mensaje" placeholder="Mensaje (máx. 200)" className="input py-3" />
            <select name="target" value={target} onChange={(e) => setTarget(e.target.value)} aria-label="Destino" className="input min-h-11">
              <option value="all">Todos los jugadores</option>
              <option value="selection">Selección</option>
            </select>
            {target === "selection" && (
              <div className="flex max-h-56 flex-col overflow-y-auto rounded-xl border border-line px-3">
                {players.map((p) => (
                  <label key={p.id} className="flex min-h-11 items-center gap-3 text-sm">
                    <input type="checkbox" name="players" value={p.id} className="size-5" />
                    {p.display_name}
                  </label>
                ))}
              </div>
            )}
            {preview && (
              <p className="rounded-xl bg-raised p-3 text-sm">
                <b className="break-words">{preview.title}</b>
                <span className="block break-words text-muted">{preview.body}</span>
              </p>
            )}
            <div className="flex gap-2">
              <button name="dry" value="1" className="btn-ghost min-h-11 flex-1">Vista previa</button>
              <button
                name="dry"
                value="0"
                onClick={(e) => {
                  if (!confirm("¿Enviar el comunicado ahora?")) e.preventDefault();
                }}
                className="btn min-h-11 flex-1"
              >
                Confirmar envío
              </button>
            </div>
          </fieldset>
          {state?.error && <p role="alert" className="text-sm font-semibold text-danger">{state.error}</p>}
          {state?.ok && <p role="status" className="text-sm text-accent">{state.ok}</p>}
        </form>
      </section>
    </>
  );
}
