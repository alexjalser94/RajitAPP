import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { MONTH_AWARDS, fmtAwardValue } from "./monthly.ts";

test("catálogo v2: las mismas 40 claves y polaridad que month_params (0138)", () => {
  const sql = readFileSync(new URL("../supabase/migrations/0138_mensuales_v2.sql", import.meta.url), "utf8");
  const db = [...sql.matchAll(/"key":"(\w+)","neg":(true|false)/g)].map((m) => `${m[1]}:${m[2]}`);
  assert.equal(db.length, 40);
  assert.deepEqual(MONTH_AWARDS.map((a) => `${a.key}:${a.neg}`).sort(), db.sort());
  assert.deepEqual(["pos", "neg", "extra"].map((f) => MONTH_AWARDS.filter((a) => a.fam === f).length), [12, 14, 14]);
});

test("formato de valores", () => {
  assert.equal(fmtAwardValue(74.375, "pts"), "74,4");
  assert.equal(fmtAwardValue(66.666, "%"), "67 %");
  assert.equal(fmtAwardValue(-3, "€"), "-3,00 €");
  assert.equal(fmtAwardValue(0.5, "nota"), "+0,50");
  assert.equal(fmtAwardValue(2, "goles"), "2 goles");
  assert.equal(fmtAwardValue(1.25, "error"), "±1,25");
  assert.equal(fmtAwardValue(3, "OVR"), "+3 OVR");
});

test("concordancia de la unidad con 1", () => {
  assert.equal(fmtAwardValue(1, "partidos"), "1 partido");
  assert.equal(fmtAwardValue(1, "goles"), "1 gol");
  assert.equal(fmtAwardValue(2, "goles"), "2 goles");
});
