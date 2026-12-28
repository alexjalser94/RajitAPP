import test from "node:test";
import assert from "node:assert/strict";
import { stableHash, pick, headline, issueLabel, editionDate, sectionOf, COACH_QUESTION, frontPage } from "./press.ts";

const base = { id: "n", match_id: "m", revision: 1, status: "published", played_on: null, jornada: 8, reactions: { counts: {}, mine: null }, interviews: [] };

test("hash estable y determinista", () => {
  assert.equal(stableHash("portada:x"), stableHash("portada:x"));
  assert.equal(stableHash(""), 0x811c9dc5);
  assert.equal(pick("k", ["a"]), "a");
  assert.equal(pick("portada:abc", ["a", "b", "c"]), pick("portada:abc", ["a", "b", "c"]));
});

test("portada con goleada y premios", () => {
  const n = { ...base, event_key: "portada:1", kind: "portada", players: { p1: "Hneta" },
    params: { gf: 1, ga: 9, opponent: "Panchitos", jornada: 8, awards: { mvp: { id: "p1", avg: 6.29 } } } };
  const h = headline(n);
  assert.ok(["¡Que pare esto, que me bajo!", "Tarde de capucha y al bus", "Noche negra en el vestuario"].includes(h.title));
  assert.equal(h.body[0], "RajitAPP 1–9 Panchitos · Jornada 8.");
  assert.equal(h.body[1], "Hneta, MVP (6,29).");
});

test("mercado y reto", () => {
  const m = headline({ ...base, event_key: "mercado:1", kind: "mercado", players: { a: "Chipi" }, params: { up: null, down: { id: "a", delta: -8 } } });
  assert.deepEqual(m.body, ["Chipi cae 8 €."]);
  const r = headline({ ...base, event_key: "reto:1", kind: "reto", players: { a: "A", b: "B" },
    params: { modality: "egos", stake: 5, state: "win", winner: "b", a: "a", b: "b" } }, (k) => `[${k}]`);
  assert.deepEqual(r.body, ["B se impone a A ([egos]) y se embolsa 5 €."]);
});

test("contrato: prioridad del titular y aviso de humor", () => {
  const n = { ...base, event_key: "contrato:p:m", kind: "contrato", players: { p: "Chipi" }, params: { types: ["rol", "transferible", "balon_oro"], jornada: 8 } };
  const h = headline(n);
  assert.ok(["Chipi firma con el Balón de Oro bajo el brazo", "Contrato de oro para Chipi"].includes(h.title));
  assert.equal(h.body[1], "Documento humorístico sin efectos reales.");
  assert.ok(headline({ ...n, params: {} }).title.includes("Chipi"));
});

test("récord y forma", () => {
  const r = headline({ ...base, event_key: "record:goles_partido:4", kind: "record", players: { p: "Hneta" }, params: { key: "goles_partido", value: 4, prev: 3, dir: "max" } }, undefined, () => "Más goles en un partido");
  assert.deepEqual(r.body, ["Más goles en un partido: 4 (antes 3)."]);
  const f = headline({ ...base, event_key: "forma:p:m:hundido", kind: "forma", players: { p: "Chipi" }, params: { type: "hundido", form: 12 } });
  assert.ok(f.title.includes("Chipi"));
  assert.equal(f.body[0], "Chipi cae a 12 de forma en el Termómetro Rajitas.");
});

test("humo: titular por tipo y cuerpo sin citas", () => {
  const n = { ...base, event_key: "humo:m", kind: "humo", players: { p: "Chicharito" }, params: { type: "promesas", exp: 8.5, real: 3.2, d: -5.3, label: "promesas" } };
  const h = headline(n, undefined, undefined, () => "Promesas electorales");
  assert.equal(h.title, "El archivo se vuelve a presentar como prueba");
  assert.equal(h.body[0], "Chicharito esperaba conseguir un 8,50 y su nota fue 3,20 (diferencia −5,30) · Promesas electorales.");
  assert.ok(![...h.body.join("")].some((c) => "“”\"«»".includes(c)));
  assert.equal(headline({ ...n, params: { ...n.params, type: "humilde", d: 4 } }).title, "Ni él mismo confiaba en su talento");
  assert.equal(headline({ ...n, params: { ...n.params, type: "plan", d: 0 } }).title, "Todo salió según el plan");
});

test("issueLabel: ordinaria, extra y archivo", () => {
  assert.equal(issueLabel({ issue_type: "ordinaria", serial: 8, season_label: "26/27" }), "Temp. 26/27 · N.º 008");
  assert.equal(issueLabel({ issue_type: "extra", serial: 1, season_label: null }), "EX-001");
  assert.equal(issueLabel({ issue_type: "ordinaria", serial: null, season_label: "26/27" }), "Archivo");
});

test("editionDate y sectionOf", () => {
  assert.equal(editionDate({ nominal_monday: "2026-12-21" }), "Lunes 21 de diciembre");
  assert.equal(editionDate({ nominal_monday: null }), "");
  assert.equal(sectionOf({ kind: "humo", params: { type: "promesas" } }), "El VAR de la vergüenza");
  assert.equal(sectionOf({ kind: "humo", params: { type: "plan" } }), "El oasis");
  assert.equal(sectionOf({ kind: "portada", params: {} }), "La autopsia");
});

test("preguntas del DT: 3 por tono", () => {
  for (const t of ["win", "draw", "loss"]) assert.equal(COACH_QUESTION[t].length, 3);
});

test("adn, xp, trofeo y rajada", () => {
  const adn = headline({ ...base, event_key: "adn:1", kind: "adn", players: { a: "Chipi", b: "Hneta" },
    params: { changes: [{ id: "a", from: "Muro", to: "Cono", emoji: "🚧" }, { id: "b", from: "Cono", to: "Muro", emoji: "🧱" }] } });
  assert.deepEqual(adn.body, ["Chipi: de Muro a 🚧 Cono.", "Hneta: de Cono a 🧱 Muro."]);
  const xp = { ...base, event_key: "xp:1", kind: "xp", players: { a: "Chipi" } };
  assert.deepEqual(headline({ ...xp, params: { prestige: 0, level: 30, up: false } }).body, ["Chipi alcanza el rango General del vestuario."]);
  assert.deepEqual(headline({ ...xp, params: { prestige: 1, level: 1, up: true } }).body, ["Chipi ya es Prestigio Bronce. Rango actual: Becario."]);
  assert.match(headline({ ...base, event_key: "d:1", kind: "trofeo", players: { a: "Chipi" }, params: { label: "Puskás", emoji: "🚀" } }).body[0], /«Puskás» 🚀 al grado Diamante/);
  assert.deepEqual(headline({ ...base, event_key: "r:1", kind: "rajada", players: { a: "Chipi", b: "Hneta" }, params: { n: 7 } }).body,
    ["Chipi y Hneta protagonizan la rajada con más reacciones del partido: 7."]);
});

test("portadas predeterminadas: precedencia por marcador y plantilla de sección", () => {
  const id = (gf, ga) => frontPage({ kind: "portada", params: { gf, ga } }).id;
  assert.deepEqual(
    [id(4, 0), id(12, 2), id(1, 5), id(3, 0), id(6, 4), id(6, 5), id(2, 1), id(1, 2), id(4, 2), id(2, 4), id(0, 0), id(5, 5)],
    ["goleada-favor", "goleada-favor", "goleada-contra", "porteria-cero", "festival", "festival", "minima-victoria", "minima-derrota", "victoria", "derrota", "empate", "festival"],
  );
  assert.equal(frontPage({ kind: "portada", params: {} }).id, "seccion");
  assert.equal(frontPage({ kind: "mercado", params: {} }).banner, "Wallapop FC");
});
