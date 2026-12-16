"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { Brand } from "../ui";
import { ThemeToggle } from "../theme-toggle";
import { signInWithUsername } from "@/lib/supabase/client";

export default function LoginPage() {
  const router = useRouter();
  const [error, setError] = useState("");
  const [pending, setPending] = useState(false);

  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const f = new FormData(e.currentTarget);
    setPending(true);
    setError("");
    const { error } = await signInWithUsername(String(f.get("username")), String(f.get("password")));
    setPending(false);
    if (error) return setError("Usuario o contraseña incorrectos.");
    router.replace("/");
    router.refresh();
  }

  return (
    <main className="flex flex-1 flex-col justify-center gap-6 p-6">
      <h1 className="flex flex-col items-center gap-3 text-center">
        <Brand size={64} className="flex-col" />
      </h1>
      <form onSubmit={onSubmit} className="card flex flex-col gap-4">
        <div>
          <label htmlFor="username" className="label">Usuario</label>
          <input id="username" name="username" required autoComplete="username" autoCapitalize="none" className="input" />
        </div>
        <div>
          <label htmlFor="password" className="label">Contraseña</label>
          <input id="password" name="password" type="password" required autoComplete="current-password" className="input" />
        </div>
        {error && <p role="alert" className="text-sm text-danger font-semibold">{error}</p>}
        <button className="btn" disabled={pending}>{pending ? "Entrando…" : "Entrar"}</button>
      </form>
      <p className="text-center text-sm text-muted">¿Sin cuenta? Pide una invitación al admin.</p>
      <Link href="/demo" className="btn-ghost">Probar la demo</Link>
      <ThemeToggle />
    </main>
  );
}
