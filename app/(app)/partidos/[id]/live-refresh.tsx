"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";

// Refresca los resultados en vivo cada 30 s mientras la pestaña está visible.
export function LiveRefresh() {
  const router = useRouter();

  useEffect(() => {
    const timer = setInterval(() => {
      if (document.visibilityState === "visible") router.refresh();
    }, 30_000);
    return () => clearInterval(timer);
  }, [router]);

  return (
    <button type="button" onClick={() => router.refresh()} className="btn-ghost mt-3 w-full">
      Actualizar
    </button>
  );
}
