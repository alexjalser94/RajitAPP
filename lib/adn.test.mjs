import assert from "node:assert/strict";
import { test } from "node:test";
import { adnEvidence } from "./adn.ts";

test("las pruebas de ADN llevan denominador y nombre de chapa", () => {
  assert.deepEqual(adnEvidence({ m: "chapa:turra", v: 6, d: 9 }, { turra: "Turra" }), ["Partidos recibiendo Turra", "6 de 9"]);
  assert.deepEqual(adnEvidence({ m: "nota", v: 4.35, d: 8 }), ["Nota oficial media", "4,35 en 8 partidos"]);
  assert.deepEqual(adnEvidence({ m: "trofeos", v: 12, d: null }), ["Trofeos", "12"]);
});
