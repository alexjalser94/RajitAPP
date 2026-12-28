"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { modalityLabel } from "@/lib/challenges";

type Info = { rival?: string; modality?: string; stake?: number; status?: string };
type Notif = { id: string; kind: string; match_id: string; opponent: string; info: Info };

const RESULT: Record<string, string> = { won: "Has ganado", lost: "Has perdido", draw: "Empate en", void: "Anulado" };
const MISSION: Record<string, string> = { completed: "cumplida", failed: "fallida", void: "anulada" };

function text(n: Notif): [string, string] {
  const i = n.info;
  const duel = `${modalityLabel(i.modality ?? "")} (${i.stake} €)`;
  switch (n.kind) {
    case "reto_recibido": return [`${i.rival} te reta: ${duel} contra ${n.opponent}.`, "/retos"];
    case "reto_respondido": return [`${i.rival} ha ${i.status === "accepted" ? "aceptado" : "rechazado"} tu reto: ${duel}.`, "/retos"];
    case "reto_resultado": return [`${RESULT[i.status ?? ""] ?? "Resuelto"} el reto con ${i.rival}: ${duel}.`, "/retos"];
    case "mision_asignada": return [`Tienes una misión secreta para el partido contra ${n.opponent}.`, `/partidos/${n.match_id}`];
    default: return [`Misión contra ${n.opponent}: ${MISSION[i.status ?? ""] ?? "resuelta"}.`, `/partidos/${n.match_id}`];
  }
}

// Avisos breves de retos y misiones (my_notifications_v2). Mismo ciclo que RajadaAlert: consulta al montar,
// al cambiar de ruta (máx. 1/min) y al volver a la pestaña; cada aviso se marca leído al cerrarlo o abrir su enlace.
export function NotifToast() {
  const [queue, setQueue] = useState<Notif[]>([]);
  const pathname = usePathname();
  const last = useRef(0); // última consulta: al cambiar de ruta se repite como mucho una vez por minuto
  const open = useRef(false);
  const marking = useRef(false);
  useEffect(() => {
    open.current = queue.length > 0;
  }, [queue]);

  useEffect(() => {
    let alive = true;
    function check() {
      if (open.current || marking.current || document.visibilityState !== "visible") return;
      last.current = Date.now();
      createClient()
        .rpc("my_notifications_v2")
        .then(({ data, error }) => {
          if (error) console.error("my_notifications_v2:", error.message);
          else if (alive && !open.current && !marking.current) {
            setQueue((data ?? []) as Notif[]);
            window.dispatchEvent(new Event("rajit:notif"));
          }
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
    window.dispatchEvent(new Event("rajit:notif"));
    marking.current = false;
  }

  const [msg, href] = text(n);
  return (
    <div role="status" className="card fixed inset-x-4 bottom-20 z-40 mx-auto flex max-w-sm items-center gap-3 text-sm">
      <Link href={href} onClick={close} className="flex-1 break-words">{msg}</Link>
      <button type="button" onClick={close} aria-label="Cerrar aviso" className="text-muted">✕</button>
    </div>
  );
}
