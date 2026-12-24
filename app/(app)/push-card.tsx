"use client";

import Link from "next/link";
import { useState } from "react";
import { detectInstallEnv, installSteps } from "@/lib/browser";
import { usePush } from "./use-push";

const LATER = "rajit-push-later";
const DAYS14 = 14 * 86_400_000;

// Tarjeta de activacion en la home: solo si hay algo que ofrecer y sin «Más tarde» reciente. Nunca pide permiso al cargar.
export function PushCard() {
  const { state, msg, enable } = usePush();
  const [hidden, setHidden] = useState(() => {
    try {
      return Date.now() - Number(localStorage.getItem(LATER) ?? 0) < DAYS14;
    } catch {
      return false;
    }
  });
  if (hidden || (state !== "off" && state !== "install" && state !== "error" && state !== "session")) return null;

  const later = () => {
    try {
      localStorage.setItem(LATER, String(Date.now()));
    } catch {}
    setHidden(true);
  };
  const guide = state === "install" ? installSteps(detectInstallEnv(navigator.userAgent, { maxTouchPoints: navigator.maxTouchPoints })) : null;

  return (
    <section className="card flex flex-col gap-2 border-brand">
      <h2 className="font-semibold">🔔 No te pierdas nada de Zarrapas</h2>
      {state === "install" ? (
        <>
          <p className="text-sm text-muted">En iPhone los avisos solo funcionan con la app instalada. Instálala y vuelve aquí.</p>
          {guide && (
            <ol className="list-decimal pl-5 text-sm text-muted">
              {guide.steps.map((s) => <li key={s}>{s}</li>)}
            </ol>
          )}
        </>
      ) : (
        <>
          <p className="text-sm text-muted">Te avisamos de partidos, votaciones, retos y comunicados, aunque tengas la app cerrada. Puedes elegir qué recibir.</p>
          {state === "session" && <p role="alert" className="text-sm font-semibold text-danger">Vuelve a iniciar sesión para activarlas.</p>}
          {state === "error" && <p role="alert" className="text-sm font-semibold text-danger">{msg ?? "No se pudieron activar las notificaciones."}</p>}
          <button type="button" onClick={enable} className="btn min-h-11 w-full">Activar notificaciones</button>
        </>
      )}
      <div className="flex gap-2">
        <button type="button" onClick={later} className="btn-ghost min-h-11 flex-1">Más tarde</button>
        <Link href="/perfil/notificaciones" className="btn-ghost flex min-h-11 flex-1 items-center justify-center">Ajustes</Link>
      </div>
    </section>
  );
}
