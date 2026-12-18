"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { liveSignature } from "@/lib/live-signature";
import { createClient } from "@/lib/supabase/client";

// Cada ~45 s (±5 s), con la pestaña visible, consulta los resultados provisionales y solo refresca si cambió su firma.
export function LiveRefresh({ matchId, signature }: { matchId: string; signature: string }) {
  const router = useRouter();

  useEffect(() => {
    let last = signature;
    let timer: ReturnType<typeof setTimeout>;
    let active = true;
    const schedule = () => {
      timer = setTimeout(check, 40_000 + Math.random() * 10_000);
    };
    async function check() {
      let done = false;
      if (document.visibilityState === "visible") {
        try {
          const { data, error } = await createClient().rpc("match_live_results", { p_match: matchId });
          if (active && !error) {
            const live = data as { state?: string; results?: unknown } | null;
            const sig = liveSignature(live);
            if (sig !== last) {
              last = sig;
              router.refresh();
            }
            // Votación cerrada: un único refresco y se deja de sondear.
            done = !live || live.state === "final";
          }
        } catch {
          // Sin conexión: se reintenta en el siguiente ciclo.
        }
      }
      if (active && !done) schedule();
    }
    schedule();
    return () => {
      active = false;
      clearTimeout(timer);
    };
  }, [router, matchId, signature]);

  return (
    <button type="button" onClick={() => router.refresh()} className="btn-ghost mt-3 w-full">
      Actualizar
    </button>
  );
}
