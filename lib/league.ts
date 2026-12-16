import { cacheLife } from "next/cache";

// Calendario y clasificacion de FF Videosistemas (juegosmunicipales.lasrozas.es). Solo servidor.
export const TEAM_URL = "https://juegosmunicipales.lasrozas.es/es/team/view/9491";
export const COMPETITION_URL = "https://juegosmunicipales.lasrozas.es/es/competition/view/129540-futbol-7-senior-primera-division-2627/results";
const COMPETITION_AJAX = "https://juegosmunicipales.lasrozas.es/es/competition/refreshMatchesListAjax/129540";
const TEAM = "FF VIDEOSISTEMAS";
const MONTHS: Record<string, number> = { ene: 1, feb: 2, mar: 3, abr: 4, may: 5, jun: 6, jul: 7, ago: 8, sep: 9, set: 9, oct: 10, nov: 11, dic: 12 };

export type WebMatch = {
  jornada: number;
  played_on: string; // YYYY-MM-DD
  kickoff: string; // HH:MM
  is_home: boolean;
  opponent: string;
  goals_for: number;
  goals_against: number;
  finished: boolean;
  venue?: string;
};
export type StandingRow = { pos: number; name: string; pj: number; g: number; e: number; p: number; gf: number; gc: number; dg: number; pts: number; isUs: boolean };
export type Parsed<T> = { ok: true; data: T } | { ok: false; error: string };

const clean = (s: string) => s.replace(/&amp;/g, "&").replace(/&#0?39;/g, "'").replace(/\s+/g, " ").trim();
const norm = (s: string) => clean(s).toUpperCase();

export function parseCalendar(html: string): Parsed<WebMatch[]> {
  const cards = html.split(/<div class="matches-card[ "]/).slice(1).filter((c) => c.includes("matches-card-subtitle"));
  if (cards.length < 5) return { ok: false, error: `solo ${cards.length} tarjetas de partido (minimo 5); la web ha cambiado?` };
  const out: WebMatch[] = [];
  for (const [i, c] of cards.entries()) {
    const jornada = +(c.match(/matches-card-subtitle">\s*Jornada\s+(\d+)/i)?.[1] ?? 0);
    const teams = [...c.matchAll(/matches-card-header-teams-info-text">\s*<span>([^<]+)<\/span>/g)].map((m) => clean(m[1]));
    const d = c.match(/fa-calendar"><\/i>\s*<span>[^,<]*,\s*(\d{1,2})\s+(\p{L}+)\.?\s+(\d{4}),\s*(\d{1,2}:\d{2})\s*<\/span>/u);
    const month = d ? MONTHS[d[2].slice(0, 3).toLowerCase()] : undefined;
    if (!jornada || teams.length !== 2 || !d || !month) return { ok: false, error: `tarjeta ${i + 1} incompleta (jornada/equipos/fecha)` };
    const [home, away] = teams;
    const isHome = norm(home) === TEAM;
    if (!isHome && norm(away) !== TEAM) return { ok: false, error: `tarjeta ${i + 1} (J${jornada}): no aparece ${TEAM}` };
    const sb = c.match(/matches-card-header-scoreboard">([\s\S]*?)<\/div>/)?.[1] ?? "";
    const sc = [...sb.matchAll(/<span>\s*(\d+)\s*<\/span>/g)].map((m) => +m[1]);
    const finished = sc.length === 2;
    const venue = c.match(/fa-building"><\/i>\s*<span>([^<]+)<\/span>/)?.[1];
    out.push({
      jornada,
      played_on: `${d[3]}-${String(month).padStart(2, "0")}-${d[1].padStart(2, "0")}`,
      kickoff: d[4].padStart(5, "0"),
      is_home: isHome,
      opponent: isHome ? away : home,
      goals_for: finished ? sc[isHome ? 0 : 1] : 0,
      goals_against: finished ? sc[isHome ? 1 : 0] : 0,
      finished,
      venue: venue ? clean(venue) : undefined,
    });
  }
  return { ok: true, data: out };
}

// La pagina de la competicion lista TODAS las jornadas de todos los equipos (tarjetas `match-round`); se queda con las de TEAM.
// Sin marcador (3 spans en scoreboard: gol, separador vacio, gol) = no finalizado. Fecha "18 Oct 26, 14:00".
export function parseCompetitionCalendar(html: string): Parsed<WebMatch[]> {
  const cards = html.split(/<div class="match-round(?: inactive)?">/).slice(1);
  if (cards.length < 5) return { ok: false, error: `solo ${cards.length} tarjetas de partido (minimo 5); la web ha cambiado?` };
  const out = new Map<number, WebMatch>();
  for (const [i, c] of cards.entries()) {
    const names = [...c.matchAll(/match-round-team-name">\s*<span>([^<]+)<\/span>/g)].map((m) => clean(m[1]));
    if (!names.some((n) => norm(n) === TEAM)) continue;
    const jornada = +(c.match(/match-round-matchday[^>]*>\s*Jornada\s+(\d+)/i)?.[1] ?? 0);
    const d = c.match(/info-date">\s*(\d{1,2})\s+(\p{L}+)\.?\s+(\d{2,4}),\s*(\d{1,2}:\d{2})\s*</u);
    const month = d ? MONTHS[d[2].slice(0, 3).toLowerCase()] : undefined;
    if (!jornada || names.length !== 2 || !d || !month) return { ok: false, error: `tarjeta ${i + 1} de ${TEAM} incompleta (jornada/equipos/fecha)` };
    if (out.has(jornada)) return { ok: false, error: `J${jornada}: ${TEAM} aparece en mas de un partido` };
    const [home, away] = names;
    const isHome = norm(home) === TEAM;
    const sb = c.match(/match-round-scoreboard">([\s\S]*?)<\/div>/)?.[1] ?? "";
    const sc = [...sb.matchAll(/<span[^>]*>\s*(\d*)\s*<\/span>/g)].map((m) => m[1]);
    const finished = sc.length === 3 && sc[0] !== "" && sc[2] !== "";
    const venue = c.match(/match-round-venue">([^<]+)</)?.[1];
    out.set(jornada, {
      jornada,
      played_on: `${d[3].length === 2 ? "20" + d[3] : d[3]}-${String(month).padStart(2, "0")}-${d[1].padStart(2, "0")}`,
      kickoff: d[4].padStart(5, "0"),
      is_home: isHome,
      opponent: isHome ? away : home,
      goals_for: finished ? +sc[isHome ? 0 : 2] : 0,
      goals_against: finished ? +sc[isHome ? 2 : 0] : 0,
      finished,
      venue: venue ? clean(venue) : undefined,
    });
  }
  if (!out.size) return { ok: false, error: `no aparece ${TEAM} en la competicion` };
  return { ok: true, data: [...out.values()].sort((a, b) => a.jornada - b.jornada) };
}

// La web solo trae una ventana de posiciones alrededor del equipo (sin enlace a la clasificacion completa en el HTML).
export function parseStandings(html: string): Parsed<StandingRow[]> {
  const table = html.match(/<table class="standings-table">([\s\S]*?)<\/table>/)?.[1];
  if (!table) return { ok: false, error: "no hay tabla standings-table" };
  const rows: StandingRow[] = [];
  for (const tr of table.split("<tr>").slice(1)) {
    const pos = +(tr.match(/position-number[^\"]*\"[^>]*>\s*<span>(\d+)<\/span>/)?.[1] ?? 0);
    const name = tr.match(/<a\s+href='[^']*'\s+title='([^']+)'/)?.[1];
    const n = [...tr.matchAll(/<td>\s*(?:<strong>\s*)?(-?\d+)\s*(?:<\/strong>\s*)?<\/td>/g)].map((m) => +m[1]);
    if (!pos || !name || n.length !== 8) continue; // cabecera u otra fila
    const [pj, g, e, p, gf, gc, dg, pts] = n;
    rows.push({ pos, name: clean(name), pj, g, e, p, gf, gc, dg, pts, isUs: norm(name) === TEAM });
  }
  if (rows.length !== 14 || rows.some((row, i) => row.pos !== i + 1)) {
    return { ok: false, error: `clasificacion incompleta: ${rows.length} equipos con posiciones no consecutivas de 1 a 14` };
  }
  if (!rows.some((r) => r.isUs)) return { ok: false, error: `no aparece ${TEAM} en la clasificacion` };
  return { ok: true, data: rows };
}

// Fetch con reintentos (reintenta timeouts, errores de red y 5xx).
async function fetchRetry(url: string, init: RequestInit, attempts: number, timeoutMs: number): Promise<Parsed<Response>> {
  let err = "";
  for (let i = 1; i <= attempts; i++) {
    try {
      const r = await fetch(url, { ...init, signal: AbortSignal.timeout(timeoutMs) });
      if (r.ok) return { ok: true, data: r };
      err = `HTTP ${r.status}`;
      if (r.status < 500) break;
    } catch (e) {
      err = e instanceof Error ? e.message : String(e);
    }
    if (i < attempts) await new Promise((r) => setTimeout(r, 1000 * i));
  }
  console.error(`[league] fetch ${url}: ${err}`);
  return { ok: false, error: `no se pudo leer la web de la liga: ${err}` };
}

// revalidate: segundos de cache de Next (paginas); 0 = sin cache (sync). Por defecto 3 intentos, 20 s de timeout.
export async function fetchTeamHtml(revalidate = 3600, attempts = 3, timeoutMs = 20000): Promise<Parsed<string>> {
  const r = await fetchRetry(TEAM_URL, revalidate ? { next: { revalidate } } : { cache: "no-store" }, attempts, timeoutMs);
  return r.ok ? { ok: true, data: await r.data.text() } : r;
}

// Pagina de la competicion completa, sin cache: la web pagina de 25 en 25 por AJAX (POST con token CSRF + cookie de la 1a respuesta).
export async function fetchCompetitionHtml(attempts = 3, timeoutMs = 20000): Promise<Parsed<string>> {
  const first = await fetchRetry(COMPETITION_URL, { cache: "no-store" }, attempts, timeoutMs);
  if (!first.ok) return first;
  let html = await first.data.text();
  const tokenName = html.match(/'tokenName':\s*'([^']+)'/)?.[1];
  const tokenHash = html.match(/'tokenHash':\s*'([^']+)'/)?.[1];
  const pages = Math.max(1, ...[...html.matchAll(/goToCompetitionMatchesPage\((\d+)\)/g)].map((m) => +m[1]));
  if (pages === 1) return { ok: true, data: html };
  if (!tokenName || !tokenHash) return { ok: false, error: "la web de la liga ha cambiado: no hay token CSRF para paginar" };
  const cookie = first.data.headers.getSetCookie().map((c) => c.split(";")[0]).join("; ");
  for (let p = 2; p <= pages; p++) {
    const body = new URLSearchParams({ [tokenName]: tokenHash, groupsFilter: "", roundsFilter: "-1", matchDaysFilter: "0", orderFilter: "0", dateFilter: "", statusFilter: "", venueFilter: "", page: String(p) });
    const r = await fetchRetry(COMPETITION_AJAX, { method: "POST", body, cache: "no-store", headers: { cookie, "x-requested-with": "XMLHttpRequest" } }, attempts, timeoutMs);
    if (!r.ok) return r;
    const j = (await r.data.json().catch(() => null)) as { matchesContent?: string } | null;
    if (!j?.matchesContent) return { ok: false, error: `pagina ${p} de la competicion sin contenido; la web ha cambiado?` };
    html += j.matchesContent;
  }
  return { ok: true, data: html };
}

async function fetchCompleteStandings(): Promise<StandingRow[]> {
  "use cache";
  cacheLife("minutes");
  // La página del equipo limita la tabla a tres puestos. La competición carga la clasificación completa
  // bajo demanda mediante este POST público, usando el CSRF y la cookie efímeros de su propia página.
  const first = await fetchRetry(COMPETITION_URL, { cache: "no-store" }, 1, 8000);
  if (!first.ok) throw new Error(first.error);
  const html = await first.data.text();
  const tokenName = html.match(/'tokenName':\s*'([^']+)'/)?.[1];
  const tokenHash = html.match(/'tokenHash':\s*'([^']+)'/)?.[1];
  if (!tokenName || !tokenHash) {
    throw new Error("la web oficial no proporcionó el token para la clasificación completa");
  }
  const body = new URLSearchParams({ [tokenName]: tokenHash, matchday: "0", group: "0" });
  const cookie = first.data.headers.getSetCookie().map((value) => value.split(";")[0]).join("; ");
  const response = await fetchRetry("https://juegosmunicipales.lasrozas.es/es/competition/loadPublicTables/129540", {
    method: "POST",
    body,
    cache: "no-store",
    headers: { cookie, "x-requested-with": "XMLHttpRequest" },
  }, 1, 8000);
  if (!response.ok) throw new Error(response.error);
  const payload = (await response.data.json().catch(() => null)) as { page?: string } | null;
  if (!payload?.page) {
    throw new Error("la web oficial no devolvió la clasificación completa");
  }
  const s = parseStandings(payload.page);
  if (!s.ok) throw new Error(s.error);
  return s.data;
}

export async function getStandings(): Promise<StandingRow[] | null> {
  try {
    return await fetchCompleteStandings();
  } catch (error) {
    console.error(`[league] clasificación completa: ${error instanceof Error ? error.message : String(error)}`);
    return null;
  }
}

// 00:00 Europe/Madrid de (fecha + 4 dias) como ISO UTC.
export function votingCloses(playedOn: string): string {
  const d = new Date(`${playedOn}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + 4);
  const day = d.toISOString().slice(0, 10);
  for (const off of [1, 2]) {
    const t = new Date(d.getTime() - off * 3600e3);
    if (t.toLocaleString("sv-SE", { timeZone: "Europe/Madrid" }) === `${day} 00:00:00`) return t.toISOString();
  }
  throw new Error(`no se pudo calcular voting_closes_at para ${playedOn}`);
}
