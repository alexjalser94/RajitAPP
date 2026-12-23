"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { createClient } from "@/lib/supabase/client";

// Gala en directo: cada ~5 s, con la pestaña visible, relee gala_state y refresca si cambió el último premio revelado.
export function GalaPoll({ signature }: { signature: string }) {
  const router = useRouter();
  useEffect(() => {
    let active = true;
    const timer = setInterval(async () => {
      if (document.visibilityState !== "visible") return;
      try {
        const { data, error } = await createClient().rpc("gala_state");
        const st = data as { current?: string | null; status?: string } | null;
        if (active && !error && (`${st?.current ?? ""}` !== signature || st?.status !== "live")) router.refresh();
      } catch {
        // Sin conexión: siguiente ciclo.
      }
    }, 5_000);
    return () => {
      active = false;
      clearInterval(timer);
    };
  }, [router, signature]);
  return null;
}
