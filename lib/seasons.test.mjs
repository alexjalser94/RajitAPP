import { test } from "node:test";
import assert from "node:assert/strict";
import { seasonAt, seasonLabelFor, SEASON_LABEL_RE } from "./seasons.ts";
import { votingCloses, votingClosePatch } from "./league.ts";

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

test("votingClosePatch actualiza solo el cierre automático y compara instantes", () => {
  const automatic = votingCloses("2026-10-18");
  assert.equal(votingClosePatch("2026-10-18", automatic, "2026-11-01", false, false, false), votingCloses("2026-11-01"));
  assert.equal(votingClosePatch("2026-10-18", automatic.replace("Z", "+00:00"), "2026-11-01", false, false, false), votingCloses("2026-11-01"));
  assert.equal(votingClosePatch("2026-10-18", "2026-10-25T12:00:00Z", "2026-11-01", false, false, false), undefined);
  assert.equal(votingClosePatch("2026-10-18", automatic, "2026-10-18", false, false, false), undefined);
  assert.equal(votingClosePatch("2026-10-18", automatic, "2026-11-01", true, false, false), undefined);
  assert.equal(votingClosePatch("2026-10-18", automatic, "2026-11-01", false, true, false), undefined);
  // Publicado y vencido: no se reabre.
  assert.equal(votingClosePatch("2026-10-18", automatic, "2099-11-01", false, false, true), undefined);
});
