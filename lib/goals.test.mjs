import test from "node:test";
import assert from "node:assert/strict";
import { commitPenalty, goalName, goalPct, goalTarget, fmtReward, DIFFICULTY, ALL_FIVE_BONUS } from "./goals.ts";

test("penalización del compromiso = -50 % hacia arriba (= goal_settle)", () => {
  assert.deepEqual(["facil", "media", "dificil", "legendaria"].map(commitPenalty), [-2, -3, -5, -8]);
});

test("recompensas y máximo teórico (3+5+10+15 + compromiso 15 + 10)", () => {
  const sum = Object.values(DIFFICULTY).reduce((a, d) => a + d.reward, 0);
  assert.equal(sum + 15 + ALL_FIVE_BONUS, 58);
});

test("nombres por umbral", () => {
  assert.equal(goalName("goles", 5), "Descubrir la portería");
  assert.equal(goalName("goles", 8), "Pichichi en prácticas");
  assert.equal(goalName("goles", 11), "Nuevo Ronaldo");
  assert.equal(goalName("valor", 150), "Premium");
  assert.equal(goalName("chapa_turra", 0.1), "Descubrir el silencio");
  assert.equal(goalName("desconocida", 1), "desconocida");
});

test("barra solo en metas acumulativas", () => {
  assert.equal(goalPct({ key: "goles", t: 10, cmp: ">=", value: 5 }), 50);
  assert.equal(goalPct({ key: "goles", t: 10, cmp: ">=", value: 15 }), 100);
  assert.equal(goalPct({ key: "nota_media", t: 7, cmp: ">=", value: 6 }), null);
  assert.equal(goalPct({ key: "chapa_turra", t: 0.1, cmp: "<=", value: 0.2 }), null);
  assert.equal(goalPct({ key: "goles", t: 10, cmp: ">=", value: null }), null);
});

test("textos", () => {
  assert.equal(goalTarget("chapa_turra", 0.2), "Que te pongan esa chapa como mucho 1 de cada 5 notas");
  assert.equal(fmtReward(-3), "-3 €");
  assert.equal(fmtReward(10), "+10 €");
});
