import test from "node:test";
import assert from "node:assert/strict";
import { PRESTIGES, RANKS, prestigeLabel, rankLabel, xpConcept } from "./xp.ts";

test("14 rangos y sus bordes", () => {
  assert.equal(RANKS.length, 14);
  assert.equal(rankLabel(1), "Becario");
  assert.equal(rankLabel(89), "Inmortal");
  assert.equal(rankLabel(90), "Semidiós de las rajadas");
  assert.equal(rankLabel(99), "Semidiós de las rajadas");
  assert.equal(rankLabel(100), "Dios de RajitAPP");
});
test("10 prestigios", () => {
  assert.equal(PRESTIGES.length, 11);
  assert.equal(prestigeLabel(0), "");
  assert.equal(prestigeLabel(1), "Prestigio Bronce");
  assert.equal(prestigeLabel(10), "Prestigio Maestro Rajitas");
});
test("conceptos del historial", () => {
  assert.equal(xpConcept({ rule: "xp_play" }), "Partido jugado");
  assert.equal(xpConcept({ rule: "xp_trophy", grade: 2, label: "Pichichi", emoji: "⚽" }), "Trofeo Bronce: ⚽ Pichichi");
  assert.equal(xpConcept({ rule: "xp_card_special", ref: "de_oro" }), "Carta especial: de oro");
  assert.equal(xpConcept({ rule: "xp_nueva" }), "Experiencia");
});
