import { adminClient } from "@/lib/supabase/admin";

export const maxDuration = 60;

// Bearer CRON_SECRET como el resto de /api/cron/*. progress_cron hace UNA cosa por llamada (bajo los 8 s de la API) y
// es reanudable: lo que no quepa en esta ejecución lo sigue la siguiente.
export async function GET(req: Request) {
  const secret = process.env.CRON_SECRET;
  if (!secret || req.headers.get("authorization") !== `Bearer ${secret}`) return Response.json({ error: "unauthorized" }, { status: 401 });
  const db = adminClient();
  if (!db) {
    console.error("[progreso] cron: falta configuracion de Supabase");
    return Response.json({ error: "config" }, { status: 500 });
  }
  const errors: string[] = [];
  const step = async (p_step: string) => {
    try {
      const { data, error } = await db.rpc("progress_cron", { p_step }).abortSignal(AbortSignal.timeout(10_000));
      if (!error) return data === true;
      console.error("[progreso] cron", p_step, error.message);
    } catch (e) {
      console.error("[progreso] cron", p_step, e instanceof Error ? e.message : e);
    }
    errors.push(p_step);
    return false;
  };

  const t0 = Date.now();
  let calls = 0;
  let pending = true;
  while (pending && Date.now() - t0 < 40_000) {
    pending = await step("trofeos");
    calls++;
  }
  for (const s of ["rajadas", "adn", "xp"]) await step(s);
  const out = { calls, pending, errors, ms: Date.now() - t0 };
  console.info("[progreso] cron", JSON.stringify(out));
  return Response.json(out, { status: errors.length ? 500 : 200 });
}
