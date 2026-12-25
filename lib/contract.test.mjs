import test from "node:test";
import assert from "node:assert/strict";
import { jornadaLabel, clause, report, offerReasons, OFFER, ROLE, STATUS, EVENT } from "./contract.ts";

test("cláusula: multiplicador, suelo en 0 y 2 decimales", () => {
  assert.equal(clause(42.5, 2), 85);
  assert.equal(clause(-10, 2), 0);
  assert.equal(clause(0, 2), 0);
  assert.equal(clause(33.333, 2), 66.67);
});
test("etiquetas completas y nota del club", () => {
  assert.equal(Object.keys(ROLE).length, 11);
  assert.equal(Object.keys(STATUS).length, 11);
  assert.equal(Object.keys(EVENT).length, 10);
  for (const s of Object.keys(STATUS)) assert.ok(report(s, null).length > 0);
  assert.match(report("vigente", "transferible"), /ofertas/);
});
test("jornadaLabel: nulo, jornada, fecha y fecha ausente", () => {
  assert.equal(jornadaLabel(null, "Pendiente"), "Pendiente");
  assert.equal(jornadaLabel({ jornada: 7, played_on: "2026-03-14" }, "x"), "J7");
  assert.equal(jornadaLabel({ jornada: null, played_on: "2026-03-14" }, "x"), "03-14");
  assert.equal(jornadaLabel({ jornada: null, played_on: null }, "x"), "x");
});

test("oferta: 9 tipos y motivos con datos no evaluables", () => {
  assert.equal(Object.keys(OFFER).length, 9);
  const lines = offerReasons({ r: 77.5, components: { s: null, o: null, f: 70, a: 90, o_done: null, o_valid: null, reduced: true, awards: ["balon_oro"] } });
  assert.equal(lines[0], "Puntuación anual R: 78");
  assert.match(lines[1], /Rendimiento: no evaluable · Forma: 70/);
  assert.equal(lines[2], "Objetivos: no evaluables");
  assert.match(lines[3], /Muestra reducida/);
  assert.equal(lines[4], "Premios: Balón de Oro");
});
