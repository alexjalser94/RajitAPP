"use client";

import Link from "next/link";
import Image from "next/image";
import { usePathname } from "next/navigation";
import { useActionState, useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { teamCrest } from "@/lib/team-crests";

export type ActionState = { error?: string; ok?: string } | null;

export function ActionForm({
  action,
  children,
  className,
}: {
  action: (s: ActionState, f: FormData) => Promise<ActionState>;
  children: React.ReactNode;
  className?: string;
}) {
  const [state, formAction, pending] = useActionState(action, null);
  return (
    <form action={formAction} className={className}>
      <fieldset disabled={pending} className="contents">
        {children}
      </fieldset>
      {state?.error && (
        <p role="alert" className="text-sm font-semibold text-danger">
          {state.error}
        </p>
      )}
      {state?.ok && (
        <p role="status" className="break-all text-sm text-accent">
          {state.ok}
        </p>
      )}
    </form>
  );
}

function AdminSignupBadge({ initialCount, path }: { initialCount: number; path: string }) {
  const [count, setCount] = useState(initialCount);
  useEffect(() => {
    let active = true;
    let checking = false;
    async function check() {
      if (checking || document.visibilityState !== "visible") return;
      checking = true;
      try {
        const { count, error } = await createClient()
          .from("match_signups").select("match_id", { count: "exact", head: true }).eq("status", "pending");
        if (active && !error) setCount(count ?? 0);
      } catch {
        // Conserva el último contador si falla la conexión.
      } finally {
        checking = false;
      }
    }
    void check();
    const timer = window.setInterval(check, 30_000);
    document.addEventListener("visibilitychange", check);
    return () => {
      active = false;
      window.clearInterval(timer);
      document.removeEventListener("visibilitychange", check);
    };
  }, [path]);

  if (!count) return null;
  return (
    <>
      <span className="sr-only">, {count} {count === 1 ? "solicitud pendiente" : "solicitudes pendientes"}</span>
      <span aria-hidden className="absolute -right-3 -top-1 inline-flex h-4 min-w-4 items-center justify-center rounded-full bg-[#c92724] px-1 text-[10px] font-bold leading-none text-white">
        {count > 99 ? "99+" : count}
      </span>
    </>
  );
}

export function TabBar({ isAdmin, pendingSignups = 0 }: { isAdmin: boolean; pendingSignups?: number }) {
  const path = usePathname();
  const tabs = [
    { href: "/", label: "Inicio", icon: "🏠" },
    { href: "/partidos", label: "Partidos", icon: "⚽" },
    { href: "/liga", label: "Liga", icon: "📊" },
    { href: "/clasificacion", label: "Ranking", icon: "🏆" },
    { href: "/perfil", label: "Perfil", icon: "👤" },
    ...(isAdmin ? [{ href: "/admin", label: "Admin", icon: "⚙️" }] : []),
  ];
  return (
    <nav
      aria-label="Principal"
      className="fixed inset-x-0 bottom-0 z-10 mx-auto flex max-w-md border-t border-line tabbar pb-[env(safe-area-inset-bottom)]"
    >
      {tabs.map((t) => {
        const active = t.href === "/" ? path === "/" : path.startsWith(t.href);
        return (
          <Link
            key={t.href}
            href={t.href}
            aria-current={active ? "page" : undefined}
            className="tab"
          >
            <span className="relative">
              <span aria-hidden className="tab-icon inline-block">{t.icon}</span>
              {t.href === "/admin" && <AdminSignupBadge key={pendingSignups} initialCount={pendingSignups} path={path} />}
            </span>
            <span>{t.label}</span>
          </Link>
        );
      })}
    </nav>
  );
}

export function TeamCrest({ name, size = 28 }: { name: string; size?: number }) {
  const src = teamCrest(name);
  if (!src) return null;
  return <Image src={src} alt="" width={size} height={size} unoptimized className="shrink-0 rounded-full object-contain" />;
}

export function SwRegister() {
  useEffect(() => {
    if (process.env.NODE_ENV === "production" && "serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js").catch(() => {});
    }
  }, []);
  return null;
}

export function Avatar({ url, name, size = 40, square = false }: { url?: string; name: string; size?: number; square?: boolean }) {
  return url ? (
    // eslint-disable-next-line @next/next/no-img-element -- URL firmada de Supabase
    <img src={url} alt="" width={size} height={size} className={`shrink-0 object-cover ${square ? "rounded-[var(--me-radius)]" : "rounded-full"}`} style={{ width: size, height: size }} />
  ) : (
    <span
      aria-hidden
      className={`inline-flex shrink-0 items-center justify-center ${square ? "rounded-[var(--me-radius)]" : "rounded-full"} border border-brand bg-raised font-heading font-semibold text-accent`}
      style={{ width: size, height: size }}
    >
      {name.slice(0, 1).toUpperCase()}
    </span>
  );
}

export function ShareButton({ title, text, className = "btn w-full" }: { title: string; text: string; className?: string }) {
  async function share() {
    const url = location.href;
    if (navigator.share) {
      await navigator.share({ title, text, url }).catch(() => {});
    } else {
      await navigator.clipboard?.writeText(`${text}\n${url}`).catch(() => {});
      alert("Copiado al portapapeles.");
    }
  }
  return (
    <button type="button" onClick={share} className={className}>
      Compartir
    </button>
  );
}

/** Balón de RajitAPP (public/rajit-logo.svg) + wordmark de texto. */
export function Brand({ size = 32, className = "" }: { size?: number; className?: string }) {
  return (
    <span className={`inline-flex items-center gap-3 ${className}`}>
      {/* eslint-disable-next-line @next/next/no-img-element -- SVG estático de public/ */}
      <img src="/rajit-logo.svg" alt="" width={size} height={size} />
      <span className="font-heading font-bold leading-none" style={{ fontSize: Math.max(20, size * 0.4) }}>
        Rajit<span className="font-light">APP</span>
      </span>
    </span>
  );
}
