import { test } from "node:test";
import assert from "node:assert/strict";
import { MONTH_AWARDS, fmtAwardValue } from "./monthly.ts";

test("catálogo v1: 23 premios sin claves repetidas", () => {
  assert.equal(MONTH_AWARDS.length, 23);
  assert.equal(new Set(MONTH_AWARDS.map((a) => a.key)).size, 23);
});

test("formato de valores", () => {
  assert.equal(fmtAwardValue(74.375, "pts"), "74,4");
  assert.equal(fmtAwardValue(66.666, "%"), "67 %");
  assert.equal(fmtAwardValue(-3, "€"), "-3,0 €");
  assert.equal(fmtAwardValue(0.5, "nota"), "+0,50");
  assert.equal(fmtAwardValue(2, "goles"), "2 goles");
});
