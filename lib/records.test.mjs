import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { RECORDS, NEG_RECORDS, SECTIONS, matchesFilter, recordDef, dangerText } from "./records.ts";

test("mismas claves, sección y polaridad que record_defs() (0143)", () => {
  const sql = readFileSync(new URL("../supabase/migrations/0143_records_catalogo_b.sql", import.meta.url), "utf8");
  const defs = sql.slice(sql.indexOf("function public.record_defs()"), sql.indexOf("select 'chapa:'"));
  const db = [...defs.matchAll(/\('(\w+)', -?1, (true|false), '(\w+)'/g)].map((m) => `${m[1]}:${m[3]}:${m[2]}`);
  assert.ok(db.length > 100);
  assert.deepEqual(RECORDS.map((r) => `${r.key}:${r.section}:${NEG_RECORDS.has(r.key)}`).sort(), db.sort());
  assert.ok(RECORDS.every((r) => SECTIONS.some((s) => s.key === r.section)));
});

test("filtros del libro", () => {
  assert.ok(matchesFilter({}, "equipo", true));
  assert.ok(matchesFilter({ ambito: "equipo", pol: "neg" }, "equipo", true));
  assert.ok(!matchesFilter({ ambito: "individual" }, "equipo", false));
  assert.ok(!matchesFilter({ pol: "pos" }, "partido", true));
  assert.ok(!matchesFilter({ sec: "dt" }, "partido", false));
});

test("chapas: nombre de la BD", () => {
  assert.equal(recordDef({ key: "chapa:x:total", label: "Muro", emoji: "🧱" }).label, "Muro en total");
});

test("récords en peligro: requisito exacto y aviso de pausa", () => {
  assert.match(dangerText({ distance: 1, paused: false }), /iguala/);
  assert.match(dangerText({ distance: 2, paused: false }), /2 para igualar y 3 para superarlo/);
  assert.match(dangerText({ distance: 0, paused: true }), /supera.*puede perder/);
});
