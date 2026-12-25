import test from "node:test";
import assert from "node:assert/strict";
import { xpRank, rewardText, lastTen, rankBy } from "./missions.ts";

test("rangos de XP en los límites", () => {
  assert.equal(xpRank(0).label, "Becario CIA");
  assert.deepEqual(xpRank(0).next, { label: "Agente en prácticas", missing: 50, progress: 0 });
  assert.equal(xpRank(150).next.progress, 50);
  assert.equal(xpRank(49).label, "Becario CIA");
  assert.equal(xpRank(50).label, "Agente en prácticas");
  assert.equal(xpRank(380).label, "Agente especial");
  assert.equal(xpRank(999).label, "Misión imposible");
  assert.equal(xpRank(1000).label, "James Bond municipal");
  assert.equal(xpRank(1500).label, "Leyenda del espionaje");
  assert.equal(xpRank(1500).next, null);
});

test("texto de recompensa", () => {
  assert.equal(rewardText(3, 30), "+3 € · 30 XP");
});

test("últimas 10: solo válidas, las más recientes", () => {
  const h = (state, n) => Array.from({ length: n }, () => ({ state }));
  assert.deepEqual(lastTen([...h("void", 2), ...h("completed", 3), ...h("failed", 7), ...h("completed", 5)]), { completed: 3, valid: 10, pct: 30 });
  assert.deepEqual(lastTen([]), { completed: 0, valid: 0, pct: 0 });
});

test("ranking: orden y empates comparten puesto", () => {
  assert.deepEqual(rankBy([1, 3, 2, 3], (x) => x).map((r) => [r.pos, r.value]), [[1, 3], [1, 3], [3, 2], [4, 1]]);
});
