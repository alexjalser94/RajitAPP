"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { safePath } from "@/lib/notifications";

// Campana con contador de no leidas. Sin sondeo: se refresca al montar, al cambiar de ruta (máx. 1/min),
// al volver a la pestana y con el evento/mensaje «rajit:notif» (SW, NotifToast, bandeja).
export function NotifBell() {
  const [n, setN] = useState(0);
  const pathname = usePathname();
  const last = useRef(0); // última consulta: al cambiar de ruta se repite como mucho una vez por minuto
  const router = useRouter();

  useEffect(() => {
    let alive = true;
    const load = () => {
      if (document.visibilityState !== "visible") return;
      last.current = Date.now();
      createClient()
        .rpc("my_inbox_count")
        .then(({ data, error }) => {
          if (error) console.error("my_inbox_count:", error.message);
          else if (alive) setN(Number(data) || 0);
        });
    };
    const onMsg = (e: MessageEvent) => {
      if (e.data?.type === "rajit:notif") load();
      else if (e.data?.type === "rajit:go") router.push(safePath(e.data.path));
    };
    if (Date.now() - last.current > 60_000) load();
    document.addEventListener("visibilitychange", load);
    window.addEventListener("rajit:notif", load);
    navigator.serviceWorker?.addEventListener("message", onMsg);
    return () => {
      alive = false;
      document.removeEventListener("visibilitychange", load);
      window.removeEventListener("rajit:notif", load);
      navigator.serviceWorker?.removeEventListener("message", onMsg);
    };
  }, [pathname, router]);

  return (
    <Link href="/notificaciones" aria-label={`Notificaciones, ${n} sin leer`} className="relative inline-flex min-h-11 min-w-11 items-center justify-center text-muted hover:text-ink">
      <svg aria-hidden viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" width={22} height={22}>
        <path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.94 1.94 0 0 0 3.4 0" />
      </svg>
      {n > 0 && (
        <span aria-hidden className="absolute right-0.5 top-1 min-w-4 rounded-full bg-danger px-1 text-center text-[10px] font-bold leading-4 text-white">
          {n > 99 ? "99+" : n}
        </span>
      )}
    </Link>
  );
}
