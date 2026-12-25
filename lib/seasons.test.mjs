import { test } from "node:test";
import assert from "node:assert/strict";
import { seasonAt, seasonLabelFor, SEASON_LABEL_RE } from "./seasons.ts";

test("etiqueta por fecha de inicio", () => {
  assert.equal(seasonLabelFor("2026-09-05"), "2026/27");
  assert.equal(seasonLabelFor("2027-03-01"), "2026/27");
  assert.equal(seasonLabelFor("2099-08-01"), "2099/00");
  assert.ok(SEASON_LABEL_RE.test("2026/27") && !SEASON_LABEL_RE.test("2026-27"));
});

test("seasonAt: ventanas [lo, hi) con extremos infinitos de PostgREST", () => {
  const w = [{ id: 1, lo: "-infinity", hi: "2027-08-01" }, { id: 2, lo: "2027-08-01", hi: "infinity" }];
  assert.equal(seasonAt(w, "2026-10-18").id, 1);
  assert.equal(seasonAt(w, "2027-07-31").id, 1);
  assert.equal(seasonAt(w, "2027-08-01").id, 2);
  assert.equal(seasonAt([], "2027-08-01"), undefined);
});
