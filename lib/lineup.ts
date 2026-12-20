// Asignación de puestos para fútbol 7 (1-2-3-1). Módulo puro (sin DOM): testeable con node --test.
// No hay dato de puesto por partido: se deriva de titular/portero (attendance) y de la posición favorita (primera de `positions`).

export type LinePlayer = { id: string; name: string; starter?: boolean; goalkeeper?: boolean; positions: string[] };
export type Line = "POR" | "DFC" | "MC" | "DEL";

// Orden de los 7 puestos: portero, defensas izq/der, medios izq/centro/der, delantero.
export const SLOTS = ["gk", "defL", "defR", "midL", "midC", "midR", "fwd"] as const;
export type Slot = (typeof SLOTS)[number];
export type Lineup = { slots: Record<Slot, LinePlayer | null>; bench: LinePlayer[] };

const LINES: Line[] = ["POR", "DFC", "MC", "DEL"];
const CAP: Record<Line, number> = { POR: 1, DFC: 2, MC: 3, DEL: 1 };
const LEGACY: Record<string, Line> = { POR: "POR", DFC: "DFC", LD: "DFC", LI: "DFC", MC: "MC", MCD: "MC", MCO: "MC", MP: "MC", ED: "MC", EI: "MC", DEL: "DEL" };
const SLOTS_OF: Record<Line, Slot[]> = { POR: ["gk"], DFC: ["defL", "defR"], MC: ["midC", "midL", "midR"], DEL: ["fwd"] };

const byName = (a: LinePlayer, b: LinePlayer) => a.name.localeCompare(b.name, "es") || a.id.localeCompare(b.id);
const lineOf = (code: string) => LEGACY[code];

// Líneas por orden de preferencia: favorita, alternativas, y luego por cercanía a la favorita; portería solo como último recurso.
function prefs(p: LinePlayer): Line[] {
  const own = [...new Set((p.positions ?? []).map(lineOf).filter(Boolean))];
  const fav = own[0] ?? "MC";
  const near = LINES.slice(1).sort((a, b) => Math.abs(LINES.indexOf(a) - LINES.indexOf(fav)) - Math.abs(LINES.indexOf(b) - LINES.indexOf(fav)) || LINES.indexOf(a) - LINES.indexOf(b));
  return [...new Set([...own.filter((l) => l !== "POR"), ...near, ...own.filter((l) => l === "POR"), "POR" as Line])];
}

export function assignLineup(players: LinePlayer[]): Lineup {
  const sorted = [...players].sort((a, b) => Number(!!b.starter) - Number(!!a.starter) || byName(a, b));
  const slots = Object.fromEntries(SLOTS.map((s) => [s, null])) as Record<Slot, LinePlayer | null>;
  const used = Object.fromEntries(LINES.map((l) => [l, 0])) as Record<Line, number>;
  const place = (p: LinePlayer, l: Line) => { slots[SLOTS_OF[l][used[l]++]] = p; };

  // 1) Portero: el marcado, o el primero cuya favorita es POR.
  const gk = [...sorted].filter((p) => p.goalkeeper).sort(byName)[0] ?? sorted.find((p) => lineOf(p.positions?.[0]) === "POR");
  if (gk) place(gk, "POR");
  const rest = sorted.filter((p) => p !== gk);
  const room = 7 - used.POR;
  const field = rest.slice(0, room);
  const bench = rest.slice(room);

  // 2) Favorita (titulares primero) y 3) lo que sobra, por alternativas y cercanía.
  const left: LinePlayer[] = [];
  for (const p of field) {
    const l = prefs(p)[0];
    if (l !== "POR" && used[l] < CAP[l]) place(p, l);
    else left.push(p);
  }
  for (const p of left) place(p, prefs(p).find((l) => used[l] < CAP[l])!);
  return { slots, bench };
}

// Coordenadas por defecto (% del campo, x izq→der, y arriba→abajo; portería propia abajo).
export const SLOT_XY: Record<Slot, [number, number]> = {
  gk: [50, 88], defL: [27, 68], defR: [73, 68], midL: [16, 44], midC: [50, 48], midR: [84, 44], fwd: [50, 18],
};
export type XY = { x: number; y: number };
export type Placed = { player: LinePlayer; x: number; y: number };

const LINE_Y: Record<Line, number> = { POR: 88, DFC: 68, MC: 44, DEL: 18 };
const PER_ROW = 4; // más de 4 avatares de 72 px en una fila se solapan a 360 px

// Modo automático (sin alineación marcada): todos al campo por su línea favorita (portero marcado a POR, sin posición a MC),
// cada línea en filas horizontales repartidas; con más de 4 se parte en filas escalonadas (±10 en y). Sin banquillo ni límite.
export function autoField(players: LinePlayer[]): Placed[] {
  const lines = Object.fromEntries(LINES.map((l) => [l, [] as LinePlayer[]])) as Record<Line, LinePlayer[]>;
  for (const p of [...players].sort(byName)) lines[p.goalkeeper ? "POR" : lineOf(p.positions?.[0]) ?? "MC"].push(p);
  return LINES.flatMap((l) => {
    const ps = lines[l];
    const rows = Math.ceil(ps.length / PER_ROW);
    return Array.from({ length: rows }, (_, r) => {
      const row = ps.slice(Math.round((r * ps.length) / rows), Math.round(((r + 1) * ps.length) / rows));
      const y = Math.min(96, Math.max(4, LINE_Y[l] + (r - (rows - 1) / 2) * 10));
      return row.map((p, i) => ({ player: p, x: Math.round(((i + 1) / (row.length + 1)) * 100), y }));
    }).flat();
  });
}

// Titulares = marcados `starter` o con posición guardada (máx. 7, resto al banquillo; la posición guardada manda).
// Sin ninguno: modo automático (autoField). Con `forEdit` (editar alineación) sin titulares: los 7 de assignLineup.
export function placeLineup(players: LinePlayer[], saved: Record<string, XY> = {}, forEdit = false): { field: Placed[]; bench: LinePlayer[] } {
  players = players.map((p) => (saved[p.id] && !p.starter ? { ...p, starter: true } : p));
  const marked = players.some((p) => p.starter);
  if (!marked && !forEdit) return { field: autoField(players), bench: [] };
  const { slots, bench } = assignLineup(marked ? players.filter((p) => p.starter) : players);
  const field = SLOTS.flatMap((s) => {
    const p = slots[s];
    if (!p) return [];
    const [x, y] = SLOT_XY[s];
    return [{ player: p, ...(saved[p.id] ?? { x, y }) }];
  });
  return { field, bench: [...bench, ...(marked ? players.filter((p) => !p.starter) : [])].sort(byName) };
}
