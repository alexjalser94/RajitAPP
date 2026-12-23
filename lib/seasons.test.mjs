import { test } from "node:test";
import assert from "node:assert/strict";
import { seasonLabelFor, SEASON_LABEL_RE } from "./seasons.ts";

test("etiqueta por fecha de inicio", () => {
  assert.equal(seasonLabelFor("2026-09-05"), "2026/27");
  assert.equal(seasonLabelFor("2027-03-01"), "2026/27");
  assert.equal(seasonLabelFor("2099-08-01"), "2099/00");
  assert.ok(SEASON_LABEL_RE.test("2026/27") && !SEASON_LABEL_RE.test("2026-27"));
});
