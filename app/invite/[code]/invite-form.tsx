"use client";

import { useRouter } from "next/navigation";
import { ThemeToggle } from "../../theme-toggle";
import { useState } from "react";
import { createClient, syntheticEmail } from "@/lib/supabase/client";

export function InviteForm({ code }: { code: string }) {
  const router = useRouter();
  const [error, setError] = useState("");
  const [pending, setPending] = useState(false);

  async function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const f = new FormData(e.currentTarget);
    const username = String(f.get("username")).trim().toLowerCase();
    const name = String(f.get("name")).trim();
    const password = String(f.get("password"));
    if (username.length < 3 || username.length > 20 || !/^[a-z0-9_]+(\.[a-z0-9_]+)*$/.test(username)) return setError("Usuario: 3-20 caracteres: letras, números, _ o . (sin punto al principio, al final ni dos seguidos).");
    if (!name || name.length > 40) return setError("Nombre real: 1-40 caracteres.");
    if (password.length < 8) return setError("La contraseña debe tener al menos 8 caracteres.");
    if (password !== f.get("password2")) return setError("Las contraseñas no coinciden.");

    setPending(true);
    setError("");
    const supabase = createClient();
    const email = syntheticEmail(username);
    let { data, error } = await supabase.auth.signUp({ email, password });
    // Reintento tras un canje fallido: la cuenta ya existe, entramos con ella.
    if (error?.code === "user_already_exists") {
      ({ data, error } = await supabase.auth.signInWithPassword({ email, password }));
      if (error) {
        setPending(false);
        return setError("Ese usuario ya existe.");
      }
    }
    if (error || !data.session) {
      setPending(false);
      return setError(error?.message ?? "No se pudo crear la sesión (¿confirmación de email activa?).");
    }
    const { error: rpcError } = await supabase.rpc("redeem_invite", { p_code: code, p_display_name: name });
    setPending(false);
    // "ya tienes jugador": el canje anterior sí llegó a hacerse (reintento tras un corte): seguimos como éxito.
    if (rpcError && !/ya tienes jugador/.test(rpcError.message)) {
      return setError(
        rpcError.code === "23505" ? "Ese nombre de usuario ya existe."
        : /invitacion invalida/.test(rpcError.message) ? "Esta invitación no es válida o ha caducado. Pide otra a un admin."
        : /jugador ya vinculado/.test(rpcError.message) ? "Este perfil ya está vinculado a otra cuenta."
        : "No se pudo completar el alta. Inténtalo de nuevo.",
      );
    }
    // Cuenta creada: cerramos la sesión y pasamos al login (el perfil se completa al entrar).
    await supabase.auth.signOut();
    router.replace("/login?alta=1");
    router.refresh();
  }

  return (
    <main className="flex flex-1 flex-col justify-center gap-6 p-6 pt-16">
      <h1>Únete al equipo</h1>
      <form onSubmit={onSubmit} className="card flex flex-col gap-4">
        <div className="-mb-2 flex justify-end"><ThemeToggle compact /></div>
        <div>
          <label htmlFor="name" className="label">Nombre real (no se muestra ni se puede cambiar)</label>
          <input id="name" name="name" required maxLength={40} autoComplete="name" className="input" />
        </div>
        <div>
          <label htmlFor="username" className="label">Usuario (será tu mote en la app y no se podrá cambiar)</label>
          <input id="username" name="username" required autoComplete="username" autoCapitalize="none" pattern="[A-Za-z0-9_.]{3,20}" title="3-20 caracteres: letras, números, _ o ." className="input" />
        </div>
        <div>
          <label htmlFor="password" className="label">Contraseña</label>
          <input id="password" name="password" type="password" required minLength={8} autoComplete="new-password" className="input" />
        </div>
        <div>
          <label htmlFor="password2" className="label">Repite la contraseña</label>
          <input id="password2" name="password2" type="password" required minLength={8} autoComplete="new-password" className="input" />
        </div>
        <p className="text-xs text-muted">Tus votos son anónimos dentro de la app; consulta «Privacidad» en tu perfil.</p>
        {error && <p role="alert" className="text-sm text-danger font-semibold">{error}</p>}
        <button className="btn" disabled={pending}>{pending ? "Creando…" : "Crear cuenta"}</button>
      </form>
    </main>
  );
}
