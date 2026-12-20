"use client";

import { useRouter } from "next/navigation";
import { useState, useSyncExternalStore } from "react";
import { signInWithUsername } from "@/lib/supabase/client";
import { ThemeToggle } from "../theme-toggle";

export function LoginForm() {
  const router = useRouter();
  const [error, setError] = useState("");
  // Llegan desde el alta (/login?alta=1): avisamos de que ya pueden entrar.
  const alta = useSyncExternalStore(
    () => () => {},
    () => new URLSearchParams(location.search).has("alta"),
    () => false,
  );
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
    <form onSubmit={onSubmit} className="card flex flex-col gap-4">
      <div>
        <div className="mb-1 flex items-center justify-between gap-2">
          <label htmlFor="username" className="label !mb-0">Usuario</label>
          <ThemeToggle compact />
        </div>
        <input id="username" name="username" required autoComplete="username" autoCapitalize="none" className="input" />
      </div>
      <div>
        <label htmlFor="password" className="label">Contraseña</label>
        <input id="password" name="password" type="password" required autoComplete="current-password" className="input" />
      </div>
      {alta && !error && <p role="status" className="text-sm font-semibold">Cuenta creada. Entra con tu usuario y contraseña.</p>}
      {error && <p role="alert" className="text-sm text-danger font-semibold">{error}</p>}
      <button className="btn" disabled={pending}>{pending ? "Entrando…" : "Entrar"}</button>
    </form>
  );
}
