"use client";

import { useState } from "react";

export function CopyLink({ path }: { path: string }) {
  const [copied, setCopied] = useState(false);
  const [origin] = useState(() => (typeof window === "undefined" ? "" : window.location.origin));
  const url = origin + path;

  async function copy() {
    try {
      await navigator.clipboard.writeText(url);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      // sin permiso de portapapeles: el enlace sigue visible para copiarlo a mano
    }
  }

  return (
    <span className="flex flex-wrap items-center gap-2">
      <span className="break-all" suppressHydrationWarning>{url}</span>
      <button type="button" className="btn-ghost min-h-11" onClick={copy}>Copiar</button>
      <span aria-live="polite" className="text-accent">{copied ? "Copiado" : ""}</span>
    </span>
  );
}
