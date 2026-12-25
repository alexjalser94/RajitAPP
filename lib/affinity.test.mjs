import test from "node:test";
import assert from "node:assert/strict";
import { affinityLabel, affinityColor } from "./affinity.ts";

test("7 bandas en los límites", () => {
  assert.equal(affinityLabel(null), null);
  const cases = [
    [0, "Enemigos irreconciliables", "#DC2626"], [5, "Enemigos irreconciliables", "#DC2626"],
    [10, "Guerra abierta", "#F97316"], [20, "Guerra abierta", "#F97316"],
    [25, "Tensión en el vestuario", "#F59E0B"], [35, "Tensión en el vestuario", "#F59E0B"],
    [40, "Compañeros de trabajo", "#9CA3AF"], [55, "Compañeros de trabajo", "#9CA3AF"],
    [60, "Buen rollito", "#84CC16"], [70, "Buen rollito", "#84CC16"],
    [75, "Hermanos de otra madre", "#22C55E"], [85, "Hermanos de otra madre", "#22C55E"],
    [90, "Matrimonio futbolístico", "#15803D"], [100, "Matrimonio futbolístico", "#15803D"],
  ];
  for (const [i, label, color] of cases) {
    assert.equal(affinityLabel(i), label, String(i));
    assert.equal(affinityColor(i), color, String(i));
  }
});
