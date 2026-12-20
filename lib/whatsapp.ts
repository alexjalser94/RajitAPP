// Interpreta la convocatoria pegada desde WhatsApp. Puro: sin imports, para poder
// probarlo con `node --test` (solo sintaxis TS que Node puede eliminar).

export type Section = "in" | "out" | "noreply";
export type Reason = "viaje" | "lesion" | "familia" | "trabajo" | "otro";
export type Header = { day: number | null; month: number | null; time: string | null; callTime: string | null; opponent: string | null; venue: string | null };
export type Line = { section: Section; raw: string; name: string; norm: string; note: string | null; reason: Reason | null };
export type Parsed = { header: Header; lines: Line[]; warnings: string[] };
export type PlayerRef = { id: string; display_name: string; username: string | null };
export type AliasRef = { alias: string; player_id: string };
export type Resolved = Line & { status: "ok" | "ambiguous" | "unknown"; playerId: string | null; candidates: string[] };

export const MAX_CHARS = 5000;
export const MAX_LINES = 80;

// Decoración que no forma parte de un nombre: emojis, banderas, FE0F, ZWJ, tonos de piel, keycap y *_~.
const DECOR = /[\p{Cf}\p{Extended_Pictographic}\u{1F1E6}-\u{1F1FF}️‍\u{1F3FB}-\u{1F3FF}⃣*_~]/gu;
const squash = (s: string) => s.replace(/\s+/g, " ").trim();
const clean = (s: string) => squash(s.replace(DECOR, ""));

export function normalizeName(s: string): string {
  return squash(s.normalize("NFKD").replace(/\p{M}/gu, "").replace(DECOR, "").toLowerCase());
}

// Motivo de ausencia por los emojis de la línea, por prioridad.
export function reasonOf(s: string): Reason | null {
  if (/[\u{1F915}\u{1FA79}\u{1F691}]/u.test(s)) return "lesion"; // 🤕 🩹 🚑
  if (/[✈\u{1F1E6}-\u{1F1FF}\u{1F3F3}\u{1F3F4}\u{1F6A9}\u{1F38C}]/u.test(s)) return "viaje"; // ✈ y banderas
  if (/\u{1F37C}/u.test(s)) return "familia"; // 🍼
  if (/\u{1F4BC}/u.test(s)) return "trabajo"; // 💼
  if (/\p{Extended_Pictographic}/u.test(s)) return "otro";
  return null;
}

const MONTHS = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"];
const RANK: Record<Section, number> = { in: 0, out: 1, noreply: 2 };
const LABEL: Record<Section, string> = { in: "apuntados", out: "no pueden", noreply: "sin respuesta" };

function sectionOf(line: string): Section | null {
  if (line.includes("✅")) return "in"; // ✅
  if (line.includes("❌")) return "out"; // ❌
  if (/\u{1F937}/u.test(line) || /^sin respuesta$/.test(normalizeName(line))) return "noreply"; // 🤷
  return null;
}

const hhmm = (h: string, m: string) => `${h.padStart(2, "0")}:${m}`;

export function parseWhatsapp(text: string): Parsed {
  const warnings: string[] = [];
  const header: Header = { day: null, month: null, time: null, callTime: null, opponent: null, venue: null };
  if (text.length > MAX_CHARS) {
    warnings.push(`El mensaje supera ${MAX_CHARS} caracteres; se ha recortado.`);
    text = text.slice(0, MAX_CHARS);
  }
  let rows = text.split(/\r?\n/).map((l) => l.slice(0, 500).trimEnd());
  if (rows.length > MAX_LINES) {
    warnings.push(`El mensaje supera ${MAX_LINES} líneas; se ignoran las siguientes.`);
    rows = rows.slice(0, MAX_LINES);
  }
  const lines: Line[] = [];
  let section: Section | null = null;
  for (const raw of rows) {
    if (!raw.trim()) continue;
    const sec = sectionOf(raw);
    if (sec) { section = sec; continue; }
    if (!section) {
      const plain = clean(raw);
      if (raw.includes("\u{1F4C5}")) { // 📅
        const m = normalizeName(raw).match(/(\d{1,2})\s+de\s+([a-z]+)/);
        if (m) {
          header.day = Number(m[1]);
          const i = MONTHS.indexOf(m[2] === "setiembre" ? "septiembre" : m[2]);
          header.month = i >= 0 ? i + 1 : null;
        }
      } else if (raw.includes("⏰")) { // ⏰
        const call = plain.match(/\((\d{1,2})[:.](\d{2})[^)]*convocatoria[^)]*\)/i);
        if (call) header.callTime = hhmm(call[1], call[2]);
        const t = plain.replace(/\([^)]*\)/g, "").match(/(\d{1,2})[:.](\d{2})/);
        if (t) header.time = hhmm(t[1], t[2]);
      } else if (raw.includes("⚽")) header.opponent = plain || null; // ⚽
      else if (raw.includes("\u{1F4CD}")) header.venue = plain || null; // 📍
      continue;
    }
    let rest = raw.trim().replace(/^\d+[.)-]?\s*/, "");
    let note: string | null = null;
    rest = rest.replace(/\(([^)]*)\)/g, (_, n: string) => {
      const c = clean(n);
      if (c) note = note ? `${note}; ${c}` : c;
      return " ";
    });
    const name = clean(rest);
    const norm = normalizeName(name);
    if (!norm) continue; // huecos tipo "10."
    lines.push({ section, raw, name, norm, note, reason: section === "out" ? reasonOf(rest) : null });
  }
  if (!lines.length && !section) warnings.push("No se reconocen las secciones ✅ / ❌ / 🤷.");

  // Duplicados: dentro de sección se quita el repetido; entre secciones gana ✅ > ❌ > 🤷.
  const out: Line[] = [];
  const seen = new Map<string, number>();
  for (const l of lines) {
    const i = seen.get(l.norm);
    if (i === undefined) { seen.set(l.norm, out.push(l) - 1); continue; }
    const prev = out[i];
    if (prev.section === l.section) warnings.push(`"${l.name}" aparece repetido en ${LABEL[l.section]}.`);
    else {
      const keep = RANK[l.section] < RANK[prev.section] ? l : prev;
      warnings.push(`"${l.name}" aparece en ${LABEL[prev.section]} y en ${LABEL[l.section]}; se queda en ${LABEL[keep.section]}.`);
      out[i] = keep;
    }
  }
  return { header, lines: out, warnings };
}

// Alias exacto; si no, display_name o username; si no, primer token del display_name.
export function resolve(lines: Line[], players: PlayerRef[], aliases: AliasRef[]): { entries: Resolved[]; warnings: string[] } {
  const known = new Set(players.map((p) => p.id));
  const byAlias = new Map(aliases.filter((a) => known.has(a.player_id)).map((a) => [normalizeName(a.alias), a.player_id]));
  const norms = players.map((p) => ({ id: p.id, dn: normalizeName(p.display_name), un: normalizeName(p.username ?? "") }));
  const entries = lines.map((l): Resolved => {
    const alias = byAlias.get(l.norm);
    if (alias) return { ...l, status: "ok", playerId: alias, candidates: [alias] };
    let c = norms.filter((p) => p.dn === l.norm || p.un === l.norm).map((p) => p.id);
    if (!c.length) c = norms.filter((p) => p.dn.split(" ")[0] === l.norm).map((p) => p.id);
    c = [...new Set(c)];
    if (c.length === 1) return { ...l, status: "ok", playerId: c[0], candidates: c };
    return { ...l, status: c.length ? "ambiguous" : "unknown", playerId: null, candidates: c };
  });
  const warnings: string[] = [];
  const firstName = new Map<string, string>();
  for (const e of entries) {
    if (!e.playerId) continue;
    const prev = firstName.get(e.playerId);
    if (prev) warnings.push(`"${prev}" y "${e.name}" apuntan al mismo jugador.`);
    else firstName.set(e.playerId, e.name);
  }
  return { entries, warnings };
}

// Mote para un perfil pendiente: sin decoración, sin espacios dobles, máximo 40 caracteres (null si queda vacío).
export function cleanMote(s: string): string | null {
  const m = [...clean(s)].slice(0, 40).join("").trim();
  return m || null;
}
