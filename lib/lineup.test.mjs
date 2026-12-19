import { test } from "node:test";
import assert from "node:assert/strict";
import { assignLineup, placeLineup, SLOT_XY, SLOTS } from "./lineup.ts";

const P = (name, ...positions) => ({ id: name, name, positions });
const names = (r) => SLOTS.map((s) => r.slots[s]?.name ?? null);

test("7 jugadores con favoritas perfectas", () => {
  const r = assignLineup([P("A", "POR"), P("B", "DFC"), P("C", "DFC"), P("D", "MC"), P("E", "MC"), P("F", "MC"), P("G", "DEL")]);
  assert.deepEqual(names(r), ["A", "B", "C", "E", "D", "F", "G"]);
  assert.equal(r.bench.length, 0);
});

test("demasiados defensas: el sobrante se desplaza al medio", () => {
  const r = assignLineup([P("A", "POR"), P("B", "DFC"), P("C", "DFC"), P("D", "DFC"), P("E", "MC"), P("F", "MC"), P("G", "DEL")]);
  assert.equal(r.slots.defL.name, "B");
  assert.equal(r.slots.defR.name, "C");
  assert.equal(r.slots.midR.name, "D");
});

test("alternativas primero al desplazar", () => {
  const r = assignLineup([P("A", "POR"), P("B", "DFC"), P("C", "DFC"), P("D", "DFC", "DEL"), P("E", "MC"), P("F", "MC"), P("G", "MC")]);
  assert.equal(r.slots.fwd.name, "D");
});

test("sin portero marcado: primero con POR; marcado manda", () => {
  const base = [P("A", "DFC"), P("B", "POR"), P("C", "DFC"), P("D", "MC"), P("E", "MC"), P("F", "MC"), P("G", "DEL")];
  assert.equal(assignLineup(base).slots.gk.name, "B");
  base[0].goalkeeper = true;
  assert.equal(assignLineup(base).slots.gk.name, "A");
});

test("menos de 7: puestos vacíos", () => {
  const r = assignLineup([P("A", "POR"), P("B", "DEL")]);
  assert.equal(names(r).filter(Boolean).length, 2);
  assert.equal(r.slots.fwd.name, "B");
  assert.equal(r.slots.midC, null);
});

test("más de 7: titulares dentro, sobrantes al banquillo", () => {
  const ps = ["A", "B", "C", "D", "E", "F", "G", "H"].map((n) => P(n, "MC"));
  ps[7].starter = true;
  const r = assignLineup(ps);
  assert.equal(r.bench.length, 1);
  assert.ok(names(r).includes("H"));
  assert.equal(r.bench[0].name, "G");
});

test("posiciones legacy agrupadas", () => {
  const r = assignLineup([P("A", "POR"), P("B", "LD"), P("C", "LI"), P("D", "MCD"), P("E", "MCO"), P("F", "MP"), P("G", "ED")]);
  assert.equal(r.slots.defL.name, "B");
  assert.equal(r.slots.defR.name, "C");
  assert.deepEqual([r.slots.midL.name, r.slots.midC.name, r.slots.midR.name].sort(), ["D", "E", "F"]);
  assert.equal(r.slots.fwd.name, "G");
});

test("determinista: el orden de entrada no importa", () => {
  const ps = [P("A", "POR"), P("B", "DFC"), P("C", "DFC"), P("D", "MC"), P("E", "MC"), P("F", "MC"), P("G", "DEL")];
  assert.deepEqual(names(assignLineup(ps)), names(assignLineup([...ps].reverse())));
});

test("placeLineup: titulares marcados al campo, resto al banquillo", () => {
  const ps = ["A", "B", "C"].map((n) => P(n, "MC"));
  ps[1].starter = true;
  const r = placeLineup(ps);
  assert.deepEqual(r.field.map((f) => f.player.name), ["B"]);
  assert.deepEqual(r.bench.map((p) => p.name), ["A", "C"]);
});

test("placeLineup: sin marcados = comportamiento por defecto", () => {
  const ps = ["A", "B", "C", "D", "E", "F", "G", "H"].map((n) => P(n, "MC"));
  const r = placeLineup(ps);
  assert.equal(r.field.length, 7);
  assert.deepEqual(r.bench.map((p) => p.name), ["H"]);
});

test("placeLineup: posición guardada manda; sin guardar, la por defecto", () => {
  const r = placeLineup([P("A", "POR"), P("B", "DEL")], { B: { x: 10, y: 90 } });
  const at = Object.fromEntries(r.field.map((f) => [f.player.name, [f.x, f.y]]));
  assert.deepEqual(at.B, [10, 90]);
  assert.deepEqual(at.A, SLOT_XY.gk);
});
