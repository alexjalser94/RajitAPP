"use client";

import { useSyncExternalStore } from "react";

type Mode = "system" | "dark" | "light";
const OPTIONS: { value: Mode; label: string }[] = [
  { value: "system", label: "Sistema" },
  { value: "dark", label: "Oscuro" },
  { value: "light", label: "Claro" },
];

function read(): Mode {
  try {
    const v = localStorage.getItem("rajit-theme");
    return v === "dark" || v === "light" ? v : "system";
  } catch {
    return "system";
  }
}

function subscribe(cb: () => void) {
  window.addEventListener("rajit-theme", cb);
  window.addEventListener("storage", cb);
  return () => {
    window.removeEventListener("rajit-theme", cb);
    window.removeEventListener("storage", cb);
  };
}

export function ThemeToggle() {
  // Servidor y primer render: "system"; el cliente lee localStorage sin desajuste de hidratación.
  const mode = useSyncExternalStore(subscribe, read, () => "system" as Mode);

  function choose(v: Mode) {
    try {
      localStorage.setItem("rajit-theme", v);
    } catch {
      // Almacenamiento no disponible: el tema se aplica solo esta sesión.
    }
    (window as unknown as { __rajitTheme?: () => void }).__rajitTheme?.();
    window.dispatchEvent(new Event("rajit-theme"));
  }

  return (
    <div role="group" aria-label="Tema" className="flex gap-1 rounded-[var(--me-radius)] border border-line p-1">
      {OPTIONS.map((o) => (
        <button
          key={o.value}
          type="button"
          aria-pressed={mode === o.value}
          onClick={() => choose(o.value)}
          className={`min-h-11 flex-1 rounded-[var(--me-radius-sm)] px-3 text-sm font-semibold ${
            mode === o.value ? "bg-brand text-on-brand" : "text-muted"
          }`}
        >
          {o.label}
        </button>
      ))}
    </div>
  );
}
