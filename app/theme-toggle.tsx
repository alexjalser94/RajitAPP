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

const ICONS: Record<Mode, React.ReactNode> = {
  system: <path d="M4 5h16v11H4zM9 20h6M12 16v4" />,
  dark: <path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z" />,
  light: (
    <>
      <circle cx="12" cy="12" r="4" />
      <path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M19 5l-1.5 1.5M6.5 17.5L5 19" />
    </>
  ),
};

export function ThemeToggle({ compact = false }: { compact?: boolean }) {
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

  if (compact) {
    const next = OPTIONS[(OPTIONS.findIndex((o) => o.value === mode) + 1) % OPTIONS.length];
    const current = OPTIONS.find((o) => o.value === mode)!;
    return (
      <button
        type="button"
        onClick={() => choose(next.value)}
        aria-label={`Tema: ${current.label}. Cambiar a ${next.label}`}
        title={`Tema: ${current.label}`}
        className="flex size-10 shrink-0 items-center justify-center rounded-full border border-line text-muted"
      >
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          {ICONS[mode]}
        </svg>
      </button>
    );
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
