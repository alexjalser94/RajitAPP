import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { BANDS, CATS, LABELS, catsFor, clash, fmt2, contractNote, label, zoneOf } from "./humometro.ts";

test("nueve etiquetas", () => {
  assert.equal(Object.keys(LABELS).length, 9);
  assert.equal(label("promesas"), "Promesas electorales");
  assert.equal(label(null), "");
});
test("fmt2: 2 decimales y signo", () => {
  assert.equal(fmt2(-5.3), "−5,30");
  assert.equal(fmt2(4, true), "+4,00");
  assert.equal(fmt2(0, true), "0,00");
  assert.equal(fmt2(-0.001), "0,00");
});
test("catálogo: igual que humo_cats() de 0123", () => {
  const sql = readFileSync(new URL("../supabase/migrations/0123_humometro_v2.sql", import.meta.url), "utf8");
  const rows = [...sql.matchAll(/\('(\w+)', \d+, '(int|bool)', (null|\d+), (null|array\[[^\]]*\])\)/g)]
    .map(([, k, , top, pos]) => [k, top === "null" ? undefined : Number(top), pos === "null" ? undefined : pos.match(/[A-Z]{3}/g)]);
  assert.equal(rows.length, 14);
  assert.deepEqual(Object.entries(CATS).map(([k, c]) => [k, c.max, c.pos]), rows);
  assert.equal(catsFor("POR").length, 13);
  assert.equal(catsFor("DEL").length, 11);
});
test("tramos: importes de humo_delta", () => assert.deepEqual(BANDS.map((b) => b[1]), [2, 1, 0.5, 0, -0.5, -1, -2]));
test("combinaciones incompatibles", () => {
  assert.ok(clash({ encajados: 0, porteria_cero: true }));
  assert.ok(clash({ mvp: true, nvp: true }) && clash({ dandy: true, nvp: true }));
  assert.ok(!clash({ mvp: false, nvp: true }) && !clash({ mvp: true, dandy: true }));
});
test("medidor: fronteras de zona", () => {
  const z = (v) => zoneOf(v).label;
  assert.deepEqual([0, 19, 20, 39, 40, 60, 61, 79, 80, 100].map(z), ["Falso humilde", "Falso humilde", "Se infravalora", "Se infravalora",
    "Equilibrado", "Equilibrado", "Demasiado optimista", "Demasiado optimista", "Vendedor de humo", "Vendedor de humo"]);
});
test("contractNote: ramas y fronteras", () => {
  const c = (n, bias, mae) => contractNote({ n, bias, mae });
  assert.match(contractNote(null), /Aún no hay historial/);
  assert.match(c(4, 0, 0), /Aún no hay historial/);
  assert.equal(c(5, 0.5, 0.75), "Profesional de confianza");
  assert.equal(c(5, 2, 1), "Promesas deportivas por encima de resultados");
  assert.equal(c(5, -2, 1), "Se infravalora habitualmente");
  assert.equal(c(5, 0.4, 2.5), "Pronósticos imprevisibles");
  assert.equal(c(5, 1, 1.5), "Expectativas razonables o en revisión");
  assert.equal(c(5, 0.5, 0.76), "Expectativas razonables o en revisión");
});
