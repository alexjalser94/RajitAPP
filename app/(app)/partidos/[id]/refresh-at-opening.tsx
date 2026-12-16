"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";

export function RefreshAtOpening({ opensAt }: { opensAt: string }) {
  const router = useRouter();

  useEffect(() => {
    const opens = Date.parse(opensAt);
    // Los temporizadores de navegador no admiten esperas mayores de unos 24 días.
    const maxDelay = 2 ** 31 - 1;
    let timer: ReturnType<typeof setTimeout>;
    function schedule() {
      const delay = Math.max(0, opens - Date.now() + 1000);
      timer = setTimeout(delay > maxDelay ? schedule : () => router.refresh(), Math.min(delay, maxDelay));
    }
    schedule();
    return () => clearTimeout(timer);
  }, [opensAt, router]);

  return null;
}
