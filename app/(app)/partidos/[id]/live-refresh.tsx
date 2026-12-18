"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { createClient } from "@/lib/supabase/client";

// Cada ~45 s (±5 s), con la pestaña visible, consulta el recuento publicado y solo refresca la página si cambió.
export function LiveRefresh({ matchId, published }: { matchId: string; published: number | null }) {
  const router = useRouter();

  useEffect(() => {
    let last = published;
    let timer: ReturnType<typeof setTimeout>;
    let active = true;
    const schedule = () => {
      timer = setTimeout(check, 40_000 + Math.random() * 10_000);
    };
    async function check() {
      if (document.visibilityState === "visible") {
        try {
          const { data, error } = await createClient().rpc("match_live_results", { p_match: matchId });
          const n = (data as { published_ballots?: number } | null)?.published_ballots ?? null;
          if (active && !error && n !== last) {
            last = n;
            router.refresh();
          }
        } catch {
          // Sin conexión: se reintenta en el siguiente ciclo.
        }
      }
      if (active) schedule();
    }
    schedule();
    return () => {
      active = false;
      clearTimeout(timer);
    };
  }, [router, matchId, published]);

  return (
    <button type="button" onClick={() => router.refresh()} className="btn-ghost mt-3 w-full">
      Actualizar
    </button>
  );
}
