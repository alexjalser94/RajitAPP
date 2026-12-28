import { cronAuthorized } from "@/lib/cron-auth";
import { adminClient } from "@/lib/supabase/admin";

export const maxDuration = 60;

const BUDGET_MS = 55_000; // margen hasta maxDuration para responder
const CALL_MS = 10_000; // mínimo para empezar otra vuelta
const MAX_CALL_MS = 30_000; // statement_timeout de progress_cron: el refresco de récords pasa de 10 s
const FINAL_RESERVE_MS = 15_000; // para rajadas, adn y xp

// Bearer CRON_SECRET como el resto de /api/cron/*. progress_cron hace UNA cosa por llamada y es reanudable: lo que no
// quepa en esta ejecución lo sigue la siguiente. Sin datos nuevos el paso de trofeos no calcula nada (0175).
export async function GET(req: Request) {
  if (!cronAuthorized(req)) return Response.json({ error: "unauthorized" }, { status: 401 });
  const db = adminClient();
  if (!db) {
    console.error("[progreso] cron: falta configuracion de Supabase");
    return Response.json({ error: "config" }, { status: 500 });
  }
  const t0 = Date.now();
  const left = () => BUDGET_MS - (Date.now() - t0);
  const errors: string[] = [];
  const skipped: string[] = [];
  const step = async (p_step: string, reserve = 0) => {
    try {
      const { data, error } = await db.rpc("progress_cron", { p_step }).abortSignal(AbortSignal.timeout(Math.min(MAX_CALL_MS, left() - reserve)));
      if (!error) return data === true;
      console.error("[progreso] cron", p_step, error.message);
    } catch (e) {
      console.error("[progreso] cron", p_step, e instanceof Error ? e.message : e);
    }
    errors.push(p_step);
    return false;
  };

  let calls = 0;
  let pending = true;
  // Solo empieza otra vuelta si cabe entera sin comerse la reserva.
  while (pending && left() >= FINAL_RESERVE_MS + CALL_MS) {
    pending = await step("trofeos", FINAL_RESERVE_MS);
    calls++;
  }
  for (const s of ["rajadas", "adn", "xp"]) {
    if (left() >= 1_000) await step(s);
    else {
      skipped.push(s);
      console.warn("[progreso] cron", s, "omitido por falta de tiempo; queda para la siguiente ejecución");
    }
  }
  const out = { calls, pending, errors, skipped, ms: Date.now() - t0 };
  console.info("[progreso] cron", JSON.stringify(out));
  return Response.json(out, { status: errors.length ? 500 : 200 });
}
