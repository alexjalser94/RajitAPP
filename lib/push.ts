// Despacho de Web Push. SOLO servidor: usa la service role y la clave VAPID privada; nunca importar desde "use client".
// Nunca lanza hacia quien lo llama y nunca registra endpoint, claves ni payload.
import { after } from "next/server";
import webpush from "web-push";
import { adminClient } from "@/lib/supabase/admin";
import { classifyPush, renderPush, type NotifRow } from "@/lib/notifications";

export type DispatchResult = { derived: number; sent: number; gone: number; retry: number; failed: number; ms: number };
type Item = NotifRow & { id: number; urgent?: boolean };
type Claim = { subscription_id: string; endpoint: string; p256dh: string; auth: string; ttl: number; items: Item[] };
type Report = { subscription_id: string; ids: number[]; status: "ok" | "gone" | "retry" | "fail"; code: string; retry_after?: number };

const SEND_TIMEOUT_MS = 10_000;
const BUDGET_MS = 20_000;
const HOSTS = /^https:\/\/(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)\//;

export function pushEnabled(): boolean {
  return (
    process.env.PUSH_ENABLED === "true" &&
    !!process.env.VAPID_PRIVATE_KEY &&
    !!process.env.VAPID_SUBJECT &&
    !!process.env.NEXT_PUBLIC_VAPID_PUBLIC_KEY &&
    process.env.VERCEL_ENV !== "preview"
  );
}

// Misma lista de hosts que push_subscribe (defensa en profundidad contra SSRF).
export const isAllowedEndpoint = (u: string) => u.length <= 1000 && HOSTS.test(u);

let vapidSet = false;
function setVapid() {
  if (vapidSet) return;
  webpush.setVapidDetails(process.env.VAPID_SUBJECT!, process.env.NEXT_PUBLIC_VAPID_PUBLIC_KEY!, process.env.VAPID_PRIVATE_KEY!);
  vapidSet = true;
}

type Sent = { status: Report["status"]; code: string; retry_after?: number; http: number };
async function send(sub: { endpoint: string; p256dh: string; auth: string }, payload: string, ttl: number, urgent: boolean): Promise<Sent> {
  if (!isAllowedEndpoint(sub.endpoint)) return { status: "fail", code: "endpoint", http: 0 };
  try {
    const r = await webpush.sendNotification({ endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } }, payload, {
      TTL: ttl,
      urgency: urgent ? "high" : "normal",
      timeout: SEND_TIMEOUT_MS,
    });
    return { status: "ok", code: String(r.statusCode), http: r.statusCode };
  } catch (e) {
    const err = e as { statusCode?: number; code?: string; headers?: Record<string, string> };
    const http = err.statusCode ?? 0;
    const ra = Number(err.headers?.["retry-after"]);
    return { status: classifyPush(http, err.code), code: http ? String(http) : (err.code ?? "net").slice(0, 30), http, retry_after: ra > 0 ? ra : undefined };
  }
}

export async function dispatchNotifications(o: { reminders?: boolean; dry?: boolean } = {}): Promise<DispatchResult | { error: string }> {
  const t0 = Date.now();
  try {
    const sb = adminClient();
    if (!sb) return { error: "falta SUPABASE_SERVICE_ROLE_KEY o NEXT_PUBLIC_SUPABASE_URL" };
    const res: DispatchResult = { derived: 0, sent: 0, gone: 0, retry: 0, failed: 0, ms: 0 };
    const sw = await sb.rpc("notif_sweep", { p_reminders: !!o.reminders });
    if (sw.error) return { error: sw.error.message };
    const row = (Array.isArray(sw.data) ? sw.data[0] : sw.data) as { derived?: number; sent_today?: number; cap?: number } | null;
    res.derived = row?.derived ?? 0;
    if (row?.cap && row.sent_today !== undefined) {
      const ratio = row.sent_today / row.cap;
      if (ratio >= 0.7) console.warn(`[push] tope diario al ${Math.round(ratio * 100)}% (${row.sent_today}/${row.cap})`);
    }
    if (!o.dry && pushEnabled()) {
      setVapid();
      let abort = false;
      while (!abort && Date.now() - t0 < BUDGET_MS) {
        const cl = await sb.rpc("push_claim", { p_limit: 50 });
        if (cl.error) return { error: cl.error.message };
        const claims = (cl.data ?? []) as Claim[];
        if (!claims.length) break;
        const reports: Report[] = [];
        for (let i = 0; i < claims.length; i += 5) {
          const chunk = claims.slice(i, i + 5);
          if (abort) {
            for (const c of chunk) reports.push({ subscription_id: c.subscription_id, ids: c.items.map((x) => x.id), status: "retry", code: "abort" });
            continue;
          }
          const out = await Promise.allSettled(chunk.map((c) => send(c, JSON.stringify(renderPush(c.items)), c.ttl, c.items.some((x) => x.urgent))));
          out.forEach((r, k) => {
            const c = chunk[k];
            const s: Sent = r.status === "fulfilled" ? r.value : { status: "retry", code: "net", http: 0 };
            if (s.http === 401 || s.http === 403) {
              abort = true;
              console.error("[push] VAPID rechazado", s.http);
            }
            if (s.status === "ok") res.sent++;
            else if (s.status === "gone") res.gone++;
            else if (s.status === "retry") res.retry++;
            else res.failed++;
            reports.push({ subscription_id: c.subscription_id, ids: c.items.map((x) => x.id), status: s.status, code: s.code, retry_after: s.retry_after });
          });
        }
        // Si el report falla, el lock de 2 min caduca y se reintenta (posible duplicado que el tag colapsa).
        const rp = await sb.rpc("push_report", { p_results: reports });
        if (rp.error) {
          console.error("[push] push_report", rp.error.message);
          break;
        }
      }
    }
    res.ms = Date.now() - t0;
    console.info("[push]", JSON.stringify(res));
    return res;
  } catch (e) {
    return { error: e instanceof Error ? e.message : "error inesperado" };
  }
}

const log = (r: DispatchResult | { error: string }) => "error" in r && console.error("[push]", r.error);

// Despacho best-effort tras responder (after no reintenta: el outbox en BD y la cron recogen lo que se pierda).
export function notifyLater(): void {
  try {
    after(() => dispatchNotifications().then(log, (e: Error) => console.error("[push]", e.message)));
  } catch (e) {
    console.error("[push] after", e instanceof Error ? e.message : e);
  }
}

let lastLazy = 0; // por instancia, como lazyResultSync
export function lazyNotify(): void {
  if (Date.now() - lastLazy < 300_000) return;
  lastLazy = Date.now();
  notifyLater();
}

export async function sendTest(player: string, endpoint: string): Promise<"ok" | "limit" | "gone" | "off" | "error"> {
  try {
    if (!pushEnabled()) return "off";
    const sb = adminClient();
    if (!sb) return "error";
    const { data, error } = await sb.rpc("push_test_claim", { p_player: player, p_endpoint: endpoint });
    if (error) {
      console.error("[push] test_claim", error.message);
      return "error";
    }
    const sub = (data as { endpoint: string; p256dh: string; auth: string }[] | null)?.[0];
    if (!sub) return "limit";
    setVapid();
    const payload = JSON.stringify({ title: "🔔 Prueba de RajitAPP", body: "Si ves esto, las notificaciones funcionan.", path: "/perfil/notificaciones", tag: "prueba" });
    const s = await send(sub, payload, 60, false);
    if (s.status === "ok") return "ok";
    if (s.status === "gone") {
      // push_test_claim no devuelve el id de la suscripcion: se borra por endpoint (solo la del propio jugador).
      const del = await sb.from("push_subscriptions").delete().eq("endpoint", sub.endpoint).eq("player_id", player);
      if (del.error) console.error("[push] delete gone", del.error.message);
      return "gone";
    }
    console.error("[push] test", s.code);
    return "error";
  } catch (e) {
    console.error("[push] test", e instanceof Error ? e.message : e);
    return "error";
  }
}
