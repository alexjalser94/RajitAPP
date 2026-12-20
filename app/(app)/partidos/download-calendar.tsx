"use client";

import { useState } from "react";

// Descarga el .ics. Responde al instante ("Descargando…") porque la petición pasa por el servidor.
export function DownloadCalendar() {
  const [busy, setBusy] = useState(false);
  return (
    <a
      href="/api/calendario"
      download
      onClick={() => {
        setBusy(true);
        setTimeout(() => setBusy(false), 4000);
      }}
      aria-busy={busy}
      className="inline-flex min-h-10 shrink-0 items-center gap-1.5 rounded-full border border-line px-3 text-sm font-semibold text-muted transition-colors hover:text-ink focus-visible:outline-2"
    >
      <svg aria-hidden viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" width={18} height={18}>
        {busy ? <path d="M12 4v10m0 0-4-4m4 4 4-4M5 20h14" /> : <><rect x="3" y="5" width="18" height="16" rx="2" /><path d="M16 3v4M8 3v4M3 10h18M12 14v4M10 16h4" /></>}
      </svg>
      {busy ? "Descargando…" : "Descargar calendario"}
    </a>
  );
}
