"use client";

import Link from "next/link";
import Image from "next/image";
import { usePathname } from "next/navigation";
import { useActionState, useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { teamCrest } from "@/lib/team-crests";

export type ActionState = { error?: string; ok?: string } | null;

// Botón de envío que pide confirmación nativa antes de lanzar la acción.
export function ConfirmButton({ message, ...props }: React.ButtonHTMLAttributes<HTMLButtonElement> & { message: string }) {
  return <button {...props} onClick={(e) => { if (!confirm(message)) e.preventDefault(); }} />;
}

// React 19 hace form.reset() tras cada action, pero los <select> vuelven al valor INICIAL (no al guardado) y un
// segundo envío borraría datos. Se cancela salvo en los formularios de redactar (reset). Listener nativo: durante
// el commit React no despacha onReset.
export const keepValues = (form: HTMLFormElement | null) => {
  const stop = (e: Event) => e.preventDefault();
  form?.addEventListener("reset", stop);
  return () => form?.removeEventListener("reset", stop);
};

export function ActionForm({
  action,
  children,
  className,
  reset,
}: {
  action: (s: ActionState, f: FormData) => Promise<ActionState>;
  children: React.ReactNode;
  className?: string;
  reset?: boolean;
}) {
  const [state, formAction, pending] = useActionState(action, null);
  return (
    <form ref={reset ? undefined : keepValues} action={formAction} className={className}>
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
        const supabase = createClient();
        const [a, b] = await Promise.all([
          supabase.from("match_signups").select("match_id", { count: "exact", head: true }).eq("status", "pending"),
          supabase.from("suggestions").select("id", { count: "exact", head: true }).eq("done", false),
        ]);
        if (active && !a.error && !b.error) setCount((a.count ?? 0) + (b.count ?? 0));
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
      <span className="sr-only">, {count} {count === 1 ? "aviso pendiente" : "avisos pendientes"}</span>
      <span aria-hidden className="absolute -right-3 -top-1 inline-flex h-4 min-w-4 items-center justify-center rounded-full bg-danger px-1 text-xs font-bold leading-none text-white">
        {count > 99 ? "99+" : count}
      </span>
    </>
  );
}

const ICONS = {
  home: <path d="M3 11l9-8 9 8M5 10v10h14V10M10 20v-6h4v6" />,
  ball: <><circle cx="12" cy="12" r="9" /><path d="M12 8l4 3-1.5 4.5h-5L8 11z" /></>,
  chart: <path d="M4 20V10M10 20V4M16 20v-7M22 20H2" />,
  trophy: <path d="M8 4h8v6a4 4 0 01-8 0zM8 6H4v1a4 4 0 004 4M16 6h4v1a4 4 0 01-4 4M12 14v4M8 20h8" />,
  user: <><circle cx="12" cy="8" r="4" /><path d="M4 21a8 8 0 0116 0" /></>,
  gear: <><circle cx="12" cy="12" r="3" /><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2" /></>,
};

export function TabBar({ isAdmin, pendingSignups = 0 }: { isAdmin: boolean; pendingSignups?: number }) {
  const path = usePathname();
  const tabs = [
    { href: "/", label: "Inicio", icon: ICONS.home },
    { href: "/partidos", label: "Partidos", icon: ICONS.ball },
    { href: "/liga", label: "Liga", icon: ICONS.chart },
    { href: "/clasificacion", label: "Ranking", icon: ICONS.trophy },
    ...(isAdmin ? [{ href: "/admin", label: "Admin", icon: ICONS.gear }] : []),
  ];
  return (
    <nav
      aria-label="Principal"
      className="fixed inset-x-0 bottom-0 z-10 mx-auto flex max-w-xl border-t border-line tabbar pb-[env(safe-area-inset-bottom)]"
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
              <svg aria-hidden viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" className="tab-icon">{t.icon}</svg>
              {t.href === "/admin" && <AdminSignupBadge key={pendingSignups} initialCount={pendingSignups} path={path} />}
            </span>
            <span>{t.label}</span>
          </Link>
        );
      })}
    </nav>
  );
}

/** Acceso al perfil en la barra superior (junto a tema y música). */
export function ProfileLink() {
  const active = usePathname().startsWith("/perfil");
  return (
    <Link
      href="/perfil"
      aria-label="Perfil"
      aria-current={active ? "page" : undefined}
      className={`ml-2 flex size-10 shrink-0 items-center justify-center rounded-full border ${active ? "border-brand text-brand" : "border-line text-muted"}`}
    >
      <svg aria-hidden viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" width={20} height={20}>{ICONS.user}</svg>
    </Link>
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
      // La clave publica VAPID llega al SW por la URL (pushsubscriptionchange la necesita).
      navigator.serviceWorker.register(`/sw.js?k=${process.env.NEXT_PUBLIC_VAPID_PUBLIC_KEY ?? ""}`).catch(() => {});
    }
  }, []);
  return null;
}

export function Avatar({ url, name, size = 40, square = false }: { url?: string; name: string; size?: number; square?: boolean }) {
  return url ? (
    // eslint-disable-next-line @next/next/no-img-element -- URL firmada de Supabase
    <img src={url} alt="" width={size} height={size} className={`shrink-0 bg-raised object-cover ${square ? "rounded-[var(--me-radius)]" : "rounded-full"}`} style={{ width: size, height: size }} />
  ) : (
    <span
      aria-hidden
      className={`inline-flex shrink-0 items-center justify-center ${square ? "rounded-[var(--me-radius)]" : "rounded-full"} border border-brand bg-raised font-heading font-semibold text-accent`}
      style={{ width: size, height: size }}
    >
      {([...name.replace(/^[^\p{L}\p{N}]+/u, "")][0] ?? "?").toUpperCase()}
    </span>
  );
}

export function ShareButton({ title, text, className = "btn w-full", copiedMessage }: { title: string; text: string; className?: string; copiedMessage?: string }) {
  const [toast, setToast] = useState(false);
  useEffect(() => {
    if (!toast) return;
    const t = window.setTimeout(() => setToast(false), 2500);
    return () => window.clearTimeout(t);
  }, [toast]);
  async function share() {
    const url = location.href;
    if (navigator.share) {
      try {
        await navigator.share({ title, text, url });
        return;
      } catch (e) {
        if ((e as DOMException).name === "AbortError") return; // el usuario cerró el menú
      }
    }
    // Sin compartir nativo o si falla: se copia el texto.
    await navigator.clipboard?.writeText(`${text}\n${url}`).catch(() => {});
    setToast(true);
  }
  return (
    <>
      <button type="button" onClick={share} className={className}>
        Compartir
      </button>
      {copiedMessage && toast && <p role="status" className="text-center text-sm text-muted">{copiedMessage}</p>}
    </>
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
