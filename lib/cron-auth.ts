// Bearer CRON_SECRET de las rutas /api/cron/*. Solo servidor.
import { timingSafeEqual } from "node:crypto";

export function cronAuthorized(req: Request): boolean {
  const secret = process.env.CRON_SECRET;
  if (!secret) return false;
  const got = Buffer.from(req.headers.get("authorization") ?? "");
  const want = Buffer.from(`Bearer ${secret}`);
  // timingSafeEqual lanza si las longitudes difieren.
  return got.length === want.length && timingSafeEqual(got, want);
}
