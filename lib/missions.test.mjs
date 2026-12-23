import test from "node:test";
import assert from "node:assert/strict";
import { xpRank, rewardText } from "./missions.ts";

test("rangos de XP en los límites", () => {
  assert.equal(xpRank(0).label, "Becario CIA");
  assert.deepEqual(xpRank(0).next, { label: "Agente en prácticas", missing: 50 });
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
