import { cache } from "react";
import { redirect } from "next/navigation";
import { connection } from "next/server";
import { createClient } from "@/lib/supabase/server";

export type Player = {
  id: string;
  user_id: string | null;
  username: string;
  display_name: string;
  positions: string[];
  avatar_path: string | null;
  profile_completed: boolean;
  is_admin: boolean;
  active: boolean;
  pending?: boolean; // perfil creado desde WhatsApp sin cuenta (0060); no está en PLAYER_COLS
};

export const PLAYER_COLS =
  "id,user_id,username,display_name,positions,avatar_path,profile_completed,is_admin,active";


// Una sola consulta por request (React cache).
export const getSession = cache(async () => {
  // auth-js lee Date.now() (caducidad del token) antes de su primera petición: sin esto Next avisa
  // de "unstable value Date.now()" al prerenderizar. connection() marca la lectura como de petición.
  await connection();
  const supabase = await createClient();
  // Igual que el proxy: se verifica la firma y la caducidad del JWT con la clave pública (getClaims recurre a getUser si la
  // clave es simétrica). Una sesión revocada vive hasta que caduque el JWT; la RLS y la consulta de players siguen aplicando.
  const { data: auth } = await supabase.auth.getClaims();
  const user = auth ? { id: auth.claims.sub } : null;
  if (!user) return { supabase, user: null, player: null };
  const { data: player } = await supabase
    .from("players")
    .select(PLAYER_COLS)
    .eq("user_id", user.id)
    .maybeSingle<Player>();
  return { supabase, user, player };
});

export async function requireMember() {
  const s = await getSession();
  if (!s.user) redirect("/login");
  if (!s.player || !s.player.active || !s.player.profile_completed) redirect("/perfil/completar");
  return { supabase: s.supabase, user: s.user, player: s.player };
}

// Bucket privado: URLs firmadas de 1h, memoizadas por proceso ~50 min para que el navegador
// reutilice la misma URL (y su caché). unstable_cache no admite cookies dentro de la función y
// firmar sin la sesión del usuario exigiría service role, así que se firma con su cliente y se guarda aquí.
// Solo se devuelven a miembros autenticados (todas las llamadas vienen de rutas con sesión).
const AVATAR_TTL_MS = 50 * 60_000;
const AVATAR_MAX = 500;
const avatarUrls = new Map<string, { url: string; expires: number }>();

export async function signAvatars(
  supabase: Awaited<ReturnType<typeof createClient>>,
  paths: (string | null | undefined)[],
): Promise<Record<string, string>> {
  const p = [...new Set(paths.filter((x): x is string => !!x))];
  if (!p.length) return {};
  const now = Date.now();
  const out: Record<string, string> = {};
  const missing: string[] = [];
  for (const path of p) {
    const hit = avatarUrls.get(path);
    if (hit && hit.expires > now) out[path] = hit.url;
    else missing.push(path);
  }
  if (!missing.length) return out;
  const { data } = await supabase.storage.from("avatars").createSignedUrls(missing, 3600);
  for (const d of data ?? []) {
    if (!d.path || !d.signedUrl) continue;
    out[d.path] = d.signedUrl;
    avatarUrls.delete(d.path);
    avatarUrls.set(d.path, { url: d.signedUrl, expires: now + AVATAR_TTL_MS });
  }
  // Acota el tamaño: descarta las entradas más antiguas (orden de inserción).
  for (const k of avatarUrls.keys()) {
    if (avatarUrls.size <= AVATAR_MAX) break;
    avatarUrls.delete(k);
  }
  return out;
}

const GENERIC_ERROR = "No se pudo completar la acción. Inténtalo de nuevo.";
const TECHNICAL = /\b(violates|constraint|relation|column|duplicate key|null value|permission denied|function|syntax|invalid input)\b/i;
// Pasa los mensajes de negocio (texto con espacios); oculta errores técnicos de Postgres.
export function safeMessage(msg: string) {
  if (/\p{L}+\s+\p{L}+/u.test(msg) && !TECHNICAL.test(msg)) return msg;
  console.error("[rpc]", msg);
  return GENERIC_ERROR;
}

// Códigos transitorios de Postgres: deadlock, fallo de serialización y timeout de sentencia.
export const TRANSIENT_CODES = ["40P01", "40001", "57014"];
export const BUSY_MESSAGE = "Hay mucha gente votando a la vez. Inténtalo de nuevo en unos segundos.";

export function rpcErrorMessage(msg: string) {
  if (msg.includes("alineación cerrada")) return "La alineación está cerrada: ya hay votos.";
  if (msg.includes("ya estás en la alineación")) return "Ya estás en la alineación de este partido.";
  if (msg.includes("inscripción no")) return "La inscripción no está en el estado esperado.";
  if (msg.includes("aún no se ha jugado")) return "El partido aún no se ha jugado.";
  if (msg.includes("sin permiso")) return "No tienes permiso.";
  if (msg.includes("ya votaste")) return "Ya has votado este partido.";
  if (msg.includes("cerrada")) return "La votación está cerrada.";
  if (msg.includes("partido del mes")) return "Solo vota quien jugó algún partido del mes.";
  if (msg.includes("match_reports") && msg.includes("check")) return "Valores fuera de rango: goles y asistencias 0-30, en propia 0-10, amarillas 0-2.";
  if (msg.includes("match_signups_one_coach")) return "El partido ya tiene un DT asignado.";
  if (msg.includes("no asististe")) return "No estás convocado en este partido.";
  return safeMessage(msg);
}
