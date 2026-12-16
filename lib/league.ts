// Calendario y clasificacion de FF Videosistemas (juegosmunicipales.lasrozas.es). Solo servidor.
export const TEAM_URL = "https://juegosmunicipales.lasrozas.es/es/team/view/9491";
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

// La web solo trae una ventana de posiciones alrededor del equipo (sin enlace a la clasificacion completa en el HTML).
export function parseStandings(html: string): Parsed<StandingRow[]> {
  const table = html.match(/<table class="standings-table">([\s\S]*?)<\/table>/)?.[1];
  if (!table) return { ok: false, error: "no hay tabla standings-table" };
  const rows: StandingRow[] = [];
  for (const tr of table.split("<tr>").slice(1)) {
    const pos = +(tr.match(/position-number"[^>]*>\s*<span>(\d+)<\/span>/)?.[1] ?? 0);
    const name = tr.match(/<a\s+href='[^']*'\s+title='([^']+)'/)?.[1];
    const n = [...tr.matchAll(/<td>\s*(?:<strong>\s*)?(-?\d+)\s*(?:<\/strong>\s*)?<\/td>/g)].map((m) => +m[1]);
    if (!pos || !name || n.length !== 8) continue; // cabecera u otra fila
    const [pj, g, e, p, gf, gc, dg, pts] = n;
    rows.push({ pos, name: clean(name), pj, g, e, p, gf, gc, dg, pts, isUs: norm(name) === TEAM });
  }
  if (!rows.some((r) => r.isUs)) return { ok: false, error: `no aparece ${TEAM} en la clasificacion` };
  return { ok: true, data: rows };
}

// revalidate: segundos de cache de Next (paginas); 0 = sin cache (sync). Por defecto 3 intentos, 20 s de timeout.
export async function fetchTeamHtml(revalidate = 3600, attempts = 3, timeoutMs = 20000): Promise<Parsed<string>> {
  let err = "";
  for (let i = 1; i <= attempts; i++) {
    try {
      const r = await fetch(TEAM_URL, { signal: AbortSignal.timeout(timeoutMs), ...(revalidate ? { next: { revalidate } } : { cache: "no-store" as const }) });
      if (r.ok) return { ok: true, data: await r.text() };
      err = `HTTP ${r.status}`;
      if (r.status < 500) break;
    } catch (e) {
      err = e instanceof Error ? e.message : String(e);
    }
    if (i < attempts) await new Promise((r) => setTimeout(r, 1000 * i));
  }
  console.error(`[league] fetch ${TEAM_URL}: ${err}`);
  return { ok: false, error: `no se pudo leer la web de la liga: ${err}` };
}

export async function getStandings(): Promise<StandingRow[] | null> {
  const h = await fetchTeamHtml(3600, 1, 5000); // ruta de usuario: no bloquear la pagina
  if (!h.ok) return null;
  const s = parseStandings(h.data);
  if (!s.ok) console.error(`[league] standings: ${s.error}`);
  return s.ok ? s.data : null;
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
