// Sincroniza public.matches con la web de la liga. Solo servidor (usa la service role key).
import { createClient } from "@supabase/supabase-js";
import { cronAuthorized } from "@/lib/cron-auth";
import { dispatchNotifications } from "@/lib/push";
import { fetchCompetitionHtml, parseCompetitionCalendar, fetchStandingsNow, votingCloses, votingClosePatch, type WebMatch } from "@/lib/league";
import { seasonAt, type SeasonWindow } from "@/lib/seasons";

const FIELDS = ["played_on", "kickoff", "is_home", "opponent", "goals_for", "goals_against", "finished", "venue"] as const;
type Row = Record<string, unknown> & { id: string; jornada: number; played_on: string; finished: boolean; cancelled: boolean };
export type SyncResult = { ok: boolean; status: number; error?: string; dry: boolean; changes: string[] };

const fmt = (m: WebMatch) =>
  `J${m.jornada} ${m.played_on} ${m.kickoff} ${m.is_home ? "L" : "V"} ${m.opponent} ` + (m.finished ? `${m.goals_for}-${m.goals_against}` : "sin jugar");

// Las rutas de sincronización tienen maxDuration=60. La web pagina (una petición por página), así que acotar cada petición no basta:
// tope global para la lectura y el resto queda para BD y avisos.
const FETCH_BUDGET_MS = 18_000;

async function fetchWithBudget(): ReturnType<typeof fetchCompetitionHtml> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const limit = new Promise<{ ok: false; error: string }>((resolve) => {
    timer = setTimeout(() => {
      const error = `no se pudo leer la web de la liga: más de ${FETCH_BUDGET_MS / 1000} s`;
      console.error(`[sync-calendario] ${error}`);
      resolve({ ok: false, error });
    }, FETCH_BUDGET_MS);
  });
  try {
    return await Promise.race([fetchCompetitionHtml(2, 6_000), limit]);
  } finally {
    clearTimeout(timer);
  }
}

const madridDate = (offsetDays = 0) => new Date(Date.now() + offsetDays * 86_400_000).toLocaleDateString("en-CA", { timeZone: "Europe/Madrid" });

// Reglas: INSERT de jornadas nuevas con published=false; PATCH solo de campos de calendario/resultado; nunca DELETE.
// today=true: solo actua si hay partido de HOY o AYER (Madrid) no finished en BD y la web ya trae marcador.
export async function syncCalendar({ today = false, dry = false } = {}): Promise<SyncResult> {
  const fail = (status: number, error: string): SyncResult => ({ ok: false, status, error, dry, changes: [] });
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) return fail(500, "falta SUPABASE_SERVICE_ROLE_KEY o NEXT_PUBLIC_SUPABASE_URL en el servidor; no se ha tocado nada");

  try {
    const html = await fetchWithBudget();
    if (!html.ok) return fail(502, html.error);
    const cal = parseCompetitionCalendar(html.data);
    if (!cal.ok) return fail(502, cal.error);

    const sb = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: dbRows, error: e1 } = await sb.from("matches").select("*").not("jornada", "is", null);
    if (e1) return fail(500, `leer matches: ${e1.message}`);
    // La jornada solo es única dentro de su temporada (0135): se empareja por (temporada de played_on, jornada).
    const { data: windows, error: e2 } = await sb.rpc("season_windows");
    if (e2) return fail(500, `leer temporadas: ${e2.message}`);
    const season = (date: string) => seasonAt(windows as SeasonWindow[], date);
    const slot = (date: string, jornada: number) => `${season(date)?.id}:${jornada}`;
    const rows = new Map((dbRows as Row[]).map((r) => [slot(r.played_on, r.jornada), r]));

    const todayMad = madridDate();
    const yesterdayMad = madridDate(-1);
    let adminId: string | undefined;
    const changes: string[] = [];
    for (const m of cal.data) {
      const row = rows.get(slot(m.played_on, m.jornada));
      if (today && !((m.played_on === todayMad || m.played_on === yesterdayMad) && m.finished && row && !row.finished)) continue;
      if (!row) {
        if (!dry) {
          adminId ??= (await sb.from("players").select("id").eq("is_admin", true).limit(1)).data?.[0]?.id;
          if (!adminId) return fail(500, "no hay ningun player con is_admin=true para created_by");
          const { error } = await sb.from("matches").insert({ ...m, venue: m.venue ?? null, published: false, voting_closes_at: votingCloses(m.played_on), created_by: adminId });
          if (error) return { ...fail(500, `INSERT J${m.jornada}: ${error.message}`), changes };
        }
        changes.push(`INSERT ${fmt(m)}`);
        continue;
      }
      // La web ya trae la temporada siguiente y el admin no la ha creado: no se pisa el partido ya jugado.
      const s = season(row.played_on);
      if (s && (row.finished || row.cancelled) && row.played_on <= s.ends_on && m.played_on > s.ends_on)
        return { ...fail(409, `J${m.jornada} del ${m.played_on} es posterior al fin de la temporada ${s.label}: crea la temporada nueva en Admin antes de sincronizar`), changes };
      const patch: Record<string, unknown> = {};
      for (const k of FIELDS) {
        // Sin resultado en la web (league.ts pone 0-0): no se pisa el marcador del admin ni se baja finished.
        // Un partido cancelado (0088) no puede estar terminado (CHECK): no se toca su resultado.
        if ((!m.finished || row.cancelled) && (k === "finished" || k === "goals_for" || k === "goals_against")) continue;
        const dbv = k === "kickoff" ? (row.kickoff as string | null)?.slice(0, 5) : row[k];
        // El rival se compara sin distinguir mayusculas: la web lo escribe en MAYUSCULAS y la BD guarda "Hangover 69".
        const same = k === "opponent" ? String(m[k]).toLowerCase() === String(dbv).toLowerCase() : m[k] === dbv;
        if (m[k] !== undefined && !same) patch[k] = m[k];
      }
      if (patch.played_on !== undefined) {
        const close = votingClosePatch(row.played_on, row.voting_closes_at as string | null | undefined, m.played_on, row.finished, row.cancelled, !!row.published);
        if (close) patch.voting_closes_at = close;
      }
      if (!Object.keys(patch).length) continue;
      if (!dry) {
        let update = sb.from("matches").update(patch).eq("id", row.id);
        // Si recalcula el cierre, solo escribe si sigue siendo el leído: el admin puede haberlo cerrado o ampliado entretanto.
        if (patch.voting_closes_at !== undefined) update = update.eq("voting_closes_at", row.voting_closes_at as string);
        const { data: updated, error } = await update.select("id");
        if (error) return { ...fail(500, `UPDATE J${m.jornada}: ${error.message}`), changes };
        if (!updated?.length) {
          console.warn(`[sync-calendario] J${m.jornada}: no se actualizó ninguna fila (el cierre cambió durante la sincronización); se reintenta en el próximo cron`);
          continue;
        }
      }
      changes.push(`UPDATE ${fmt(m)} [${Object.keys(patch).join(",")}]`);
    }
    if (changes.length && !dry) console.log(`[sync-calendario] ${changes.length} cambios: ${changes.join(" | ")}`);
    // Snapshot de clasificación para Misiones v2 (0115). Va al final: ni un fallo ni una web lenta frenan los partidos.
    if (!dry) {
      try {
        // La página del calendario solo trae los puestos cercanos al nuestro: hay que pedir la tabla completa aparte.
        const st = await fetchStandingsNow();
        const { error } = await sb.rpc("league_standings_save", { p_rows: st.map((r) => ({ pos: r.pos, name: r.name, pj: r.pj, isUs: r.isUs })) });
        if (error) console.error("[sync-calendario] league_standings_save:", error.message);
      } catch (e) {
        console.error("[sync-calendario] clasificación:", e instanceof Error ? e.message : e);
      }
    }

    return { ok: true, status: 200, dry, changes };
  } catch (e) {
    console.error("[sync-calendario]", e instanceof Error ? e.message : e);
    return fail(500, e instanceof Error ? e.message : "error inesperado");
  }
}

// Handler comun de las rutas /api/cron/*: Bearer CRON_SECRET obligatorio.
export async function cronResponse(req: Request, today: boolean): Promise<Response> {
  if (!cronAuthorized(req)) return Response.json({ error: "unauthorized" }, { status: 401 });
  const dry = new URL(req.url).searchParams.get("dry") === "1";
  const r = await syncCalendar({ today, dry });
  // Despacho de notificaciones (bandeja + push); un fallo aqui nunca cambia la respuesta del sync.
  if (!dry) {
    try {
      const p = await dispatchNotifications();
      if ("error" in p) console.error("[push]", p.error);
    } catch (e) {
      console.error("[push]", e instanceof Error ? e.message : e);
    }
  }
  return Response.json(r, { status: r.status });
}
