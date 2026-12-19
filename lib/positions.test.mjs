import { test } from "node:test";
import assert from "node:assert/strict";
import { normalizePositions, setFavorite, togglePosition } from "./positions.ts";

test("normaliza códigos antiguos sin repetir y con máximo 3", () => {
  assert.deepEqual(normalizePositions(["LD", "DFC", "MCO", "DEL", "POR"]), ["DFC", "MC", "DEL"]);
  assert.deepEqual(normalizePositions(null), []);
});

test("toque: añade secundaria, quita, nunca la última, máximo 3", () => {
  assert.deepEqual(togglePosition(["POR"], "DEL").positions, ["POR", "DEL"]);
  assert.deepEqual(togglePosition(["POR", "DEL"], "POR").positions, ["DEL"]);
  assert.ok(togglePosition(["POR"], "POR").error);
  const full = togglePosition(["POR", "DFC", "MC"], "DEL");
  assert.ok(full.error);
  assert.deepEqual(full.positions, ["POR", "DFC", "MC"]);
});

test("favorita: pasa a primera y la anterior queda secundaria", () => {
  assert.deepEqual(setFavorite(["POR", "DEL"], "DEL").positions, ["DEL", "POR"]);
  assert.deepEqual(setFavorite(["POR"], "MC").positions, ["MC", "POR"]);
  assert.ok(setFavorite(["POR", "DFC", "MC"], "DEL").error);
});
