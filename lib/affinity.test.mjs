import test from "node:test";
import assert from "node:assert/strict";
import { affinityLabel, affinityColor } from "./affinity.ts";

test("bandas en los límites", () => {
  assert.equal(affinityLabel(null), null);
  assert.equal(affinityLabel(0), "Enemigos irreconciliables");
  assert.equal(affinityLabel(10), "Enemigos irreconciliables");
  assert.equal(affinityLabel(15), "Guerra abierta");
  assert.equal(affinityLabel(45), "Tensión en el vestuario");
  assert.equal(affinityLabel(50), "Relación neutral");
  assert.equal(affinityLabel(55), "Compañeros de trabajo");
  assert.equal(affinityLabel(70), "Buen rollito");
  assert.equal(affinityLabel(90), "Hermanos de otra madre");
  assert.equal(affinityLabel(95), "Pareja de hecho");
  assert.equal(affinityLabel(100), "Matrimonio futbolístico");
});

test("colores", () => {
  assert.equal(affinityColor(65), "#22c55e");
  assert.equal(affinityColor(35), "#ef4444");
  assert.equal(affinityColor(50), "#888888");
});
