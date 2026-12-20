"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { dataSignature } from "@/lib/live-signature";
import { createClient } from "@/lib/supabase/client";


// Cada ~15-20 s, con la pestaña visible, repite la RPC y refresca la página solo si cambió la firma.
// Mismo patrón que LiveRefresh (resultados en vivo de 0041/0056).
export function LivePoll({ rpc, args, signature, keys }: { rpc: string; args: Record<string, unknown>; signature: string; keys?: string[] }) {
  const router = useRouter();
  const argsKey = JSON.stringify(args);
  const keysKey = JSON.stringify(keys ?? null);

  useEffect(() => {
    let last = signature;
    let timer: ReturnType<typeof setTimeout>;
    let active = true;
    const schedule = () => {
      timer = setTimeout(check, 15_000 + Math.random() * 5_000);
    };
    let busy = false;
    async function check() {
      // Una sola consulta a la vez: la en curso reprograma al terminar.
      if (busy) return;
      busy = true;
      if (document.visibilityState === "visible") {
        try {
          const { data, error } = await createClient().rpc(rpc, JSON.parse(argsKey));
          if (active && !error) {
            const sig = dataSignature(data, JSON.parse(keysKey) ?? undefined);
            if (sig !== last) {
              last = sig;
              router.refresh();
            }
          }
        } catch {
          // Sin conexión: se reintenta en el siguiente ciclo.
        }
      }
      busy = false;
      if (active) schedule();
    }
    const onVisible = () => {
      if (document.visibilityState === "visible") {
        clearTimeout(timer);
        check();
      }
    };
    document.addEventListener("visibilitychange", onVisible);
    schedule();
    return () => {
      active = false;
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", onVisible);
    };
  }, [router, rpc, argsKey, keysKey, signature]);

  return <p className="text-center text-xs text-muted">🔴 En directo · se actualiza solo</p>;
}
