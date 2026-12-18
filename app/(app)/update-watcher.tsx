"use client";

import { useEffect } from "react";

// La app instalada (PWA) carga siempre HTML nuevo al abrirse, pero si se queda en segundo plano
// puede seguir con la versión vieja. Al volver a primer plano compara la versión desplegada y,
// si cambió, recarga. No recarga mientras se vota ni con un campo en edición, para no perder datos.
export function UpdateWatcher() {
  useEffect(() => {
    const mine = process.env.NEXT_PUBLIC_BUILD_ID;
    async function check() {
      if (document.visibilityState !== "visible" || location.pathname.includes("/votar")) return;
      const tag = document.activeElement?.tagName;
      if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return;
      try {
        const res = await fetch("/api/version", { cache: "no-store", redirect: "manual" });
        if (!res.ok) return;
        const { id } = (await res.json()) as { id?: string };
        if (id && mine && id !== mine) location.reload();
      } catch {
        // sin red o sin sesión: se reintenta la próxima vez que vuelva a primer plano
      }
    }
    document.addEventListener("visibilitychange", check);
    return () => document.removeEventListener("visibilitychange", check);
  }, []);
  return null;
}
