"use server";

import { requireMember } from "@/lib/session";
import { sendTest } from "@/lib/push";

// Prueba de push al dispositivo actual (necesita la clave VAPID privada, por eso es Server Action).
export async function sendTestPush(endpoint: string): Promise<{ ok?: string; error?: string }> {
  try {
    const { player } = await requireMember();
    if (typeof endpoint !== "string" || endpoint.length > 1000) return { error: "Dispositivo no válido." };
    const r = await sendTest(player.id, endpoint);
    if (r === "ok") return { ok: "Prueba enviada: en unos segundos debería llegarte." };
    if (r === "limit") return { error: "Espera unos minutos antes de enviar otra prueba." };
    if (r === "gone") return { error: "Este dispositivo ya no es válido. Desactiva y vuelve a activar las notificaciones." };
    if (r === "off") return { error: "Las notificaciones push no están activas en este entorno." };
    return { error: "No se pudo enviar la prueba." };
  } catch (e) {
    console.error("sendTestPush:", e instanceof Error ? e.message : e);
    return { error: "No se pudo enviar la prueba." };
  }
}
