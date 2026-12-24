import { dispatchNotifications } from "@/lib/push";

export const maxDuration = 60;

// Bearer CRON_SECRET como el resto de /api/cron/*. ?dry=1: solo bandeja, sin envio. ?reminders=0: sin recordatorios.
export async function GET(req: Request) {
  const secret = process.env.CRON_SECRET;
  if (!secret || req.headers.get("authorization") !== `Bearer ${secret}`) return Response.json({ error: "unauthorized" }, { status: 401 });
  const q = new URL(req.url).searchParams;
  const r = await dispatchNotifications({ dry: q.get("dry") === "1", reminders: q.get("reminders") !== "0" });
  return Response.json(r, { status: "error" in r ? 500 : 200 });
}
