import { createBrowserClient } from "@supabase/ssr";

export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
  );
}

// Login usuario+contrasena: Supabase Auth exige email, usamos uno sintetico.
// Requisito: confirmacion de email DESACTIVADA en Supabase Auth. Un signup abierto
// no da acceso a nada sin fila en players (redeem_invite + RLS is_member()).
// Debe coincidir con public.synthetic_domain() (migracion 0006). Supabase rechaza .invalid.
export const SYNTHETIC_EMAIL_DOMAIN = "rajitapp.vercel.app";
export const syntheticEmail = (username: string) =>
  `${username.trim().toLowerCase()}@${SYNTHETIC_EMAIL_DOMAIN}`;

export function signInWithUsername(username: string, password: string) {
  return createClient().auth.signInWithPassword({
    email: syntheticEmail(username),
    password,
  });
}
