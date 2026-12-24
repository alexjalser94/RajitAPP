"use client";

import { useCallback, useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { detectInstallEnv, pushSupport } from "@/lib/browser";
import { pushSyncAction } from "@/lib/push-sync";
import { sendTestPush } from "./perfil/notificaciones/actions";

export type PushState = "loading" | "unsupported" | "install" | "denied" | "off" | "on" | "error" | "session" | "testing";

const KEY = process.env.NEXT_PUBLIC_VAPID_PUBLIC_KEY ?? "";

function keyBytes(b64: string) {
  const s = atob(b64.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(b64.length / 4) * 4, "="));
  return Uint8Array.from(s, (c) => c.charCodeAt(0));
}

function sameKey(a: ArrayBuffer | null | undefined, b: Uint8Array) {
  if (!a) return false;
  const x = new Uint8Array(a);
  return x.length === b.length && x.every((v, i) => v === b[i]);
}

function label() {
  const env = detectInstallEnv(navigator.userAgent, { maxTouchPoints: navigator.maxTouchPoints });
  const os = { ios: "iPhone/iPad", android: "Android", other: "Ordenador" }[env.os];
  const br = { safari: "Safari", chrome: "Chrome", firefox: "Firefox", edge: "Edge", samsung: "Samsung", opera: "Opera", inapp: "App", other: "Navegador" }[env.browser];
  return `${os} · ${br}`;
}

function standalone() {
  try {
    return window.matchMedia("(display-mode: standalone)").matches || (navigator as Navigator & { standalone?: boolean }).standalone === true;
  } catch {
    return false;
  }
}

// Registra la suscripcion en la BD (RPC con la sesion; la RPC valida host y claves).
async function register(sub: PushSubscription): Promise<string | null> {
  const j = sub.toJSON();
  const { error } = await createClient().rpc("push_subscribe", {
    p_endpoint: sub.endpoint,
    p_p256dh: j.keys?.p256dh ?? "",
    p_auth: j.keys?.auth ?? "",
    p_label: label(),
  });
  return error ? (error.code === "42501" ? "session" : error.message) : null;
}

export function usePush() {
  const [state, setState] = useState<PushState>("loading");
  const [msg, setMsg] = useState<string | null>(null);

  const refresh = useCallback(async () => {
    try {
      const env = detectInstallEnv(navigator.userAgent, { maxTouchPoints: navigator.maxTouchPoints });
      const sup = KEY
        ? pushSupport(env, { sw: "serviceWorker" in navigator, push: "PushManager" in window, notification: "Notification" in window, standalone: standalone() })
        : "unsupported";
      if (sup !== "ok") return setState(sup);
      if (Notification.permission === "denied") return setState("denied");
      const reg = await navigator.serviceWorker.getRegistration();
      const sub = await reg?.pushManager.getSubscription();
      if (!sub || Notification.permission !== "granted") return setState("off");
      const { data, error } = await createClient().rpc("my_push_devices", { p_endpoint: sub.endpoint });
      if (error) {
        console.error("my_push_devices:", error.message);
        return; // error de consulta != ausencia: no se registra ni se borra nada
      }
      if (pushSyncAction(false, data as { current: boolean }[] | null) === "drop") {
        // El servidor no lo tiene (baja manual, otra cuenta, 410): sin re-suscripcion automatica.
        await sub.unsubscribe();
        return setState("off");
      }
      setState("on");
    } catch (e) {
      console.error("usePush:", e);
      setState("error");
    }
  }, []);

  useEffect(() => {
    // Asincrono: el estado se fija tras detectar capacidades del navegador.
    void refresh(); // eslint-disable-line react-hooks/set-state-in-effect
  }, [refresh]);

  // Primer await = requestPermission dentro del click (iOS lo exige); nunca se pide al cargar.
  const enable = useCallback(async () => {
    setMsg(null);
    try {
      const perm = await Notification.requestPermission();
      if (perm !== "granted") return setState(perm === "denied" ? "denied" : "off");
      const reg = await navigator.serviceWorker.ready;
      const bytes = keyBytes(KEY);
      let sub = await reg.pushManager.getSubscription();
      if (sub && !sameKey(sub.options.applicationServerKey, bytes)) {
        await sub.unsubscribe();
        sub = null;
      }
      sub ??= await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: bytes as BufferSource });
      const err = await register(sub);
      if (err === "session") return setState("session");
      if (err) {
        setMsg(err);
        return setState("error");
      }
      setState("on");
    } catch (e) {
      console.error("usePush.enable:", e);
      setState("error");
    }
  }, []);

  const disable = useCallback(async () => {
    try {
      const reg = await navigator.serviceWorker.getRegistration();
      const sub = await reg?.pushManager.getSubscription();
      if (sub) {
        const { error } = await createClient().rpc("push_unsubscribe", { p_endpoint: sub.endpoint });
        if (error) console.error("push_unsubscribe:", error.message);
        await sub.unsubscribe();
      }
      setState("off");
    } catch (e) {
      console.error("usePush.disable:", e);
      setState("error");
    }
  }, []);

  const test = useCallback(async () => {
    setMsg(null);
    setState("testing");
    try {
      const reg = await navigator.serviceWorker.getRegistration();
      const sub = await reg?.pushManager.getSubscription();
      const r = sub ? await sendTestPush(sub.endpoint) : { error: "No hay suscripción en este dispositivo." };
      setMsg(r.error ?? r.ok ?? null);
    } catch (e) {
      console.error("usePush.test:", e);
      setMsg("No se pudo enviar la prueba.");
    }
    await refresh();
  }, [refresh]);

  return { state, msg, enable, disable, test };
}
