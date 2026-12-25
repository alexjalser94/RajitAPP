import test from "node:test";
import assert from "node:assert/strict";
import { FAMILY_V2, commitPenalty, goalName, goalPct, goalTarget, fmtReward, DIFFICULTY, ALL_FIVE_BONUS } from "./goals.ts";

test("penalización del compromiso = -50 % hacia arriba (= goal_settle)", () => {
  assert.deepEqual(["facil", "media", "dificil", "legendaria"].map(commitPenalty), [-2, -3, -5, -8]);
});

test("recompensas y máximo teórico (3+5+10+15 + compromiso 15 + 10)", () => {
  const sum = ["facil", "media", "dificil", "legendaria"].reduce((a, d) => a + DIFFICULTY[d].reward, 0);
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

test("familias v2: nombres, textos y barra", () => {
  assert.equal(goalName("v2_porterias_cero", 2), "Porterías a cero");
  assert.equal(goalTarget("v2_goles", 1), "Marcar al menos 1 gol");
  assert.equal(goalTarget("v2_rojas", 0), "Ni una roja");
  assert.equal(goalTarget("v2_propia", 0), "Ni un gol en propia");
  assert.equal(goalTarget("v2_amarillas", 4), "Como mucho 4 amarillas");
  assert.equal(goalTarget("v2_regularidad", 65, 6), "Sacar 6 o más en el 65 % de los partidos jugados");
  for (const f of Object.keys(FAMILY_V2)) assert.notEqual(goalTarget(`v2_${f}`, 3, 5), "3", f);
  assert.equal(goalPct({ key: "v2_goles", t: 4, cmp: ">=", value: 1 }), 25);
  assert.equal(goalPct({ key: "v2_asistencia", t: 50, cmp: ">=", value: 25 }), null);
  assert.equal(DIFFICULTY.trivial.label, "Trivial");
});
