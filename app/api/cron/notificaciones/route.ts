import { dispatchNotifications } from "@/lib/push";
import { adminClient } from "@/lib/supabase/admin";

export const maxDuration = 60;

// Bearer CRON_SECRET como el resto de /api/cron/*. ?dry=1: solo bandeja, sin envio. ?reminders=0: sin recordatorios.
export async function GET(req: Request) {
  const secret = process.env.CRON_SECRET;
  if (!secret || req.headers.get("authorization") !== `Bearer ${secret}`) return Response.json({ error: "unauthorized" }, { status: 401 });
  // Genera y publica El Rajitas antes del barrido; si falla o tarda, los avisos salen igual. Limite propio: press_generate
  // captura el statement_timeout y sigue, y el despacho necesita sus 20 s dentro de maxDuration.
  try {
    const t0 = Date.now();
    const p = await adminClient()?.rpc("press_cron").abortSignal(AbortSignal.timeout(25_000));
    if (p?.error) console.error("[prensa] cron", p.error.message);
    else console.info("[prensa] cron", JSON.stringify({ ok: p?.data ?? false, ms: Date.now() - t0 }));
  } catch (e) {
    console.error("[prensa] cron", e instanceof Error ? e.message : e);
  }
  // Misiones de quien no ha abierto la app: antes del barrido para que mision_asignada salga hoy. 10 s > statement_timeout (8 s).
  try {
    const t0 = Date.now();
    const m = await adminClient()?.rpc("mission_cron").abortSignal(AbortSignal.timeout(10_000));
    if (m?.error) console.error("[misiones] cron", m.error.message);
    else console.info("[misiones] cron", JSON.stringify({ assigned: m?.data ?? 0, ms: Date.now() - t0 }));
  } catch (e) {
    console.error("[misiones] cron", e instanceof Error ? e.message : e);
  }
  const q = new URL(req.url).searchParams;
  const r = await dispatchNotifications({ dry: q.get("dry") === "1", reminders: q.get("reminders") !== "0" });
  return Response.json(r, { status: "error" in r ? 500 : 200 });
}
