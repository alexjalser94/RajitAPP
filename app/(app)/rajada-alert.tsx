"use client";

import { useEffect, useRef, useState } from "react";
import { usePathname } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

type Notif = { id: string; kind: string; match_id: string; opponent: string; played_on: string };

// Aviso in-app: si tu media en un partido (con todos los votos) fue negativa, "Menuda rajada".
export function RajadaAlert() {
  const [queue, setQueue] = useState<Notif[]>([]);

  const pathname = usePathname();
  const last = useRef(0); // última consulta: al cambiar de ruta se repite como mucho una vez por minuto
  const open = useRef(false);
  const marking = useRef(false); // marcando como leida: no consultar (devolveria la misma)
  useEffect(() => {
    open.current = queue.length > 0;
  }, [queue]);

  // Consulta al montar, al cambiar de ruta (máx. 1/min) y al recuperar visibilidad (sin polling).
  // Con el modal abierto no se vuelve a consultar: evita duplicados.
  useEffect(() => {
    let alive = true;
    function check() {
      if (open.current || marking.current || document.visibilityState !== "visible") return;
      last.current = Date.now();
      createClient()
        .rpc("my_notifications")
        .then(({ data, error }) => {
          if (error) console.error("my_notifications:", error.message);
          else if (alive && !open.current && !marking.current) setQueue(((data ?? []) as Notif[]).filter((n) => n.kind === "rajada"));
        });
    }
    if (Date.now() - last.current > 60_000) check();
    document.addEventListener("visibilitychange", check);
    return () => {
      alive = false;
      document.removeEventListener("visibilitychange", check);
    };
  }, [pathname]);

  const n = queue[0];
  if (!n) return null;

  async function close() {
    marking.current = true;
    setQueue((q) => q.slice(1));
    const { error } = await createClient().rpc("mark_notification_read", { p_id: n.id });
    if (error) console.error("mark_notification_read:", error.message);
    marking.current = false;
  }

  return (
    <div role="alertdialog" aria-modal="true" aria-labelledby="rajada-t" className="fixed inset-0 z-50 flex overflow-y-auto bg-black/80 p-4">
      <style>{`
        @keyframes rj-stab { 0% { transform: translate(70px,-40px) rotate(30deg); opacity: 0 } 55% { opacity: 1 } 75% { transform: translate(-6px,3px) rotate(30deg) } 100% { transform: translate(0,0) rotate(30deg) } }
        @keyframes rj-shake { 0%,100% { transform: translateX(0) } 25% { transform: translateX(-4px) } 75% { transform: translateX(4px) } }
        @keyframes rj-drop { to { transform: translateY(26px); opacity: 0 } }
        .rj-body { animation: rj-shake .25s .55s 3 }
        .rj-knife { transform-box: fill-box; animation: rj-stab .7s ease-in both }
        .rj-blood { animation: rj-drop 1.4s 1s ease-in both }
        @media (prefers-reduced-motion: reduce) { .rj-body, .rj-knife, .rj-blood { animation: none } }
      `}</style>
      <div className="card m-auto flex w-full max-w-xs flex-col items-center gap-3 text-center">
        <svg viewBox="0 0 160 170" width="160" height="170" className="max-h-[35dvh] w-auto max-w-full" aria-hidden="true">
          <g className="rj-body">
            <circle cx="80" cy="30" r="20" fill="#c9a27e" />
            <path d="M42 62 Q80 48 118 62 L126 140 H34 Z" fill="#b3261e" />
            <path d="M34 140 H66 V168 H34 Z M94 140 H126 V168 H94 Z" fill="#33363b" />
            <text x="80" y="108" textAnchor="middle" fontSize="30" fontWeight="800" fill="#fff">10</text>
          </g>
          <g className="rj-knife">
            <rect x="76" y="76" width="8" height="26" rx="2" fill="#4a3220" />
            <path d="M72 76 H88 L80 36 Z" fill="#d7dbe0" stroke="#8b9097" />
          </g>
          <circle className="rj-blood" cx="80" cy="82" r="4" fill="#8b0000" />
        </svg>
        <h2 id="rajada-t" className="text-2xl font-extrabold text-danger">Menuda rajada</h2>
        <p className="break-words text-sm text-muted">
          Te han clavado un puñal por la espalda: tu media contra {n.opponent} fue negativa y ya han votado todos.
        </p>
        <button type="button" className="btn w-full" onClick={close} autoFocus>Cerrar</button>
      </div>
    </div>
  );
}
