"use client";

import { useCallback, useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { CATEGORIES } from "@/lib/notifications";
import { usePush, type PushState } from "../../use-push";

type Device = { id: string; label: string | null; created_at: string; last_ok_at: string | null; current: boolean };

const TEXT: Record<PushState, string> = {
  loading: "Comprobando…",
  unsupported: "Este navegador no admite notificaciones push. La campana sigue funcionando.",
  install: "En iPhone hace falta instalar la app (Compartir > Añadir a pantalla de inicio) y abrirla desde ahí.",
  denied: "Has bloqueado las notificaciones; actívalas en los ajustes del sistema. La campana sigue funcionando.",
  off: "Las notificaciones push están desactivadas en este dispositivo.",
  on: "Notificaciones push activas en este dispositivo.",
  error: "No se pudieron activar las notificaciones.",
  session: "Vuelve a iniciar sesión para activarlas.",
  testing: "Enviando prueba…",
};

const fmt = (iso: string | null) => (iso ? new Date(iso).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" }) : "nunca");

export function PushSettings({ pushOff, quiet }: { pushOff: string[]; quiet: boolean }) {
  const { state, msg, enable, disable, test } = usePush();
  const [off, setOff] = useState(pushOff);
  const [q, setQ] = useState(quiet);
  const [devices, setDevices] = useState<Device[]>([]);
  const [err, setErr] = useState<string | null>(null);

  const loadDevices = useCallback(async () => {
    const reg = await navigator.serviceWorker?.getRegistration();
    const sub = await reg?.pushManager.getSubscription();
    const { data, error } = await createClient().rpc("my_push_devices", { p_endpoint: sub?.endpoint ?? null });
    if (error) console.error("my_push_devices:", error.message);
    else setDevices((data ?? []) as Device[]);
  }, []);

  useEffect(() => {
    // Recarga la lista al cambiar el estado del dispositivo (alta, baja, prueba).
    void loadDevices(); // eslint-disable-line react-hooks/set-state-in-effect
  }, [state, loadDevices]);

  async function savePrefs(nextOff: string[], nextQ: boolean) {
    setOff(nextOff);
    setQ(nextQ);
    setErr(null);
    const { error } = await createClient().rpc("set_notification_prefs", { p_push_off: nextOff, p_quiet: nextQ });
    if (error) {
      console.error("set_notification_prefs:", error.message);
      setOff(off);
      setQ(q);
      setErr("No se pudieron guardar las preferencias.");
    }
  }

  async function remove(id: string | null) {
    const { error } = await createClient().rpc("push_device_remove", { p_id: id });
    if (error) {
      console.error("push_device_remove:", error.message);
      return setErr("No se pudo quitar el dispositivo.");
    }
    if (id === null || devices.find((d) => d.id === id)?.current) {
      const reg = await navigator.serviceWorker?.getRegistration();
      await (await reg?.pushManager.getSubscription())?.unsubscribe().catch(() => {});
    }
    await loadDevices();
  }

  const busy = state === "loading" || state === "testing";
  return (
    <>
      <section className="card flex flex-col gap-2">
        <h2 className="font-semibold">Push en este dispositivo</h2>
        <p role="status" className="text-sm text-muted">{TEXT[state]}</p>
        {msg && <p role="status" className="text-sm text-accent">{msg}</p>}
        {(state === "off" || state === "error" || state === "session") && <button type="button" onClick={enable} className="btn min-h-11">Activar</button>}
        {(state === "on" || state === "testing") && (
          <div className="flex gap-2">
            <button type="button" disabled={busy} onClick={test} className="btn min-h-11 flex-1">Enviar prueba</button>
            <button type="button" disabled={busy} onClick={disable} className="btn-ghost min-h-11 flex-1">Desactivar aquí</button>
          </div>
        )}
      </section>

      <section className="card flex flex-col gap-1">
        <h2 className="font-semibold">Qué quieres recibir por push</h2>
        <p className="text-xs text-muted">La bandeja de la campana siempre guarda todo.</p>
        {CATEGORIES.filter((c) => c.key !== "logros").map((c) => (
          <label key={c.key} className="flex min-h-11 items-center justify-between gap-3">
            <span className="text-sm">{c.label}</span>
            <input type="checkbox" className="size-5" checked={!off.includes(c.key)} onChange={(e) => savePrefs(e.target.checked ? off.filter((k) => k !== c.key) : [...off, c.key], q)} />
          </label>
        ))}
        <label className="flex min-h-11 items-center justify-between gap-3 border-t border-line pt-2">
          <span className="text-sm">Horario tranquilo (sin avisos no urgentes de 23:00 a 09:00)</span>
          <input type="checkbox" className="size-5" checked={q} onChange={(e) => savePrefs(off, e.target.checked)} />
        </label>
        {err && <p role="alert" className="text-sm font-semibold text-danger">{err}</p>}
      </section>

      <section className="card flex flex-col gap-2">
        <h2 className="font-semibold">Mis dispositivos</h2>
        {!devices.length ? (
          <p className="text-sm text-muted">No hay dispositivos con push activado.</p>
        ) : (
          <ul className="flex flex-col">
            {devices.map((d) => (
              <li key={d.id} className="flex items-center gap-2 border-b border-line py-2 last:border-0">
                <div className="min-w-0 flex-1">
                  <p className="break-words text-sm font-semibold">{d.label ?? "Dispositivo"}{d.current && <span className="chip ml-2 text-xs">este</span>}</p>
                  <p className="text-xs text-muted">Alta {fmt(d.created_at)} · último envío correcto: {fmt(d.last_ok_at)}</p>
                </div>
                <button type="button" onClick={() => remove(d.id)} className="btn-ghost btn-danger min-h-11">Quitar</button>
              </li>
            ))}
          </ul>
        )}
        {devices.length > 1 && <button type="button" onClick={() => remove(null)} className="btn-ghost btn-danger min-h-11">Quitar todos</button>}
      </section>
    </>
  );
}
