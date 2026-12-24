import test from "node:test";
import assert from "node:assert/strict";
import { LABELS, fmt2, contractNote, label } from "./humometro.ts";

test("nueve etiquetas", () => {
  assert.equal(Object.keys(LABELS).length, 9);
  assert.equal(label("promesas"), "Promesas electorales");
  assert.equal(label(null), "");
});
test("fmt2: 2 decimales y signo", () => {
  assert.equal(fmt2(-5.3), "−5,30");
  assert.equal(fmt2(4, true), "+4,00");
  assert.equal(fmt2(0, true), "0,00");
  assert.equal(fmt2(-0.001), "0,00");
});
test("contractNote: ramas y fronteras", () => {
  const c = (n, bias, mae) => contractNote({ n, bias, mae });
  assert.match(contractNote(null), /Aún no hay historial/);
  assert.match(c(4, 0, 0), /Aún no hay historial/);
  assert.equal(c(5, 0.5, 0.75), "Profesional de confianza");
  assert.equal(c(5, 2, 1), "Promesas deportivas por encima de resultados");
  assert.equal(c(5, -2, 1), "Se infravalora habitualmente");
  assert.equal(c(5, 0.4, 2.5), "Pronósticos imprevisibles");
  assert.equal(c(5, 1, 1.5), "Expectativas razonables o en revisión");
  assert.equal(c(5, 0.5, 0.76), "Expectativas razonables o en revisión");
});
