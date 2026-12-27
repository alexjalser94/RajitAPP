import { readFileSync } from "node:fs";
import test from "node:test";
import assert from "node:assert/strict";
import { GRADES, THRESHOLDS, trophyGrade, prevThreshold } from "./trophy-grades.ts";

test("frontera de la escala frecuente", () => {
  const cases = [[0, "Bloqueado"], [1, "Madera"], [2, "Madera"], [3, "Bronce"], [5, "Plata"], [10, "Oro"], [20, "Platino"], [39, "Platino"], [40, "Diamante"], [41, "Diamante"]];
  for (const [n, label] of cases) assert.equal(GRADES[trophyGrade(n, "f")].label, label, String(n));
});

test("los umbrales coinciden con trophy_thresholds (0154)", () => {
  const sql = readFileSync(new URL("../supabase/migrations/0154_trofeos_rareza.sql", import.meta.url), "utf8");
  const found = Object.fromEntries([...sql.matchAll(/when '(\w+)' then array\[([\d, ]+)\]/g)].map(([, k, v]) => [k, v.split(",").map(Number)]));
  assert.deepEqual(found, THRESHOLDS);
});

test("el umbral anterior se deduce del grado, el siguiente y n", () => {
  for (const [k, s] of Object.entries(THRESHOLDS))
    for (let g = 1; g < s.length; g++)
      if (!(k === "c" && g === 3)) assert.equal(prevThreshold(g, s[g], s[g - 1]), s[g - 1], `${k} ${g}`);
  assert.equal(prevThreshold(3, 10, 4), 4); // c con n=4: no puede ser f (Oro desde 5)
});
