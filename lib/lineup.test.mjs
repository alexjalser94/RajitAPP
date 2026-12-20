import { test } from "node:test";
import assert from "node:assert/strict";
import { assignLineup, autoField, placeLineup, SLOT_XY, SLOTS } from "./lineup.ts";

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

test("placeLineup: sin marcados = modo automático, todos al campo", () => {
  const ps = ["A", "B", "C", "D", "E", "F", "G", "H"].map((n) => P(n, "MC"));
  const r = placeLineup(ps);
  assert.equal(r.field.length, 8);
  assert.equal(r.bench.length, 0);
});

test("placeLineup forEdit sin marcados: máx. 7 y resto al banquillo", () => {
  const ps = ["A", "B", "C", "D", "E", "F", "G", "H", "I"].map((n) => P(n, "MC"));
  const r = placeLineup(ps, {}, true);
  assert.equal(r.field.length, 7);
  assert.deepEqual(r.bench.map((p) => p.name), ["H", "I"]);
});

test("placeLineup: posición guardada cuenta como titular", () => {
  const r = placeLineup([P("A", "MC"), P("B", "MC")], { A: { x: 30, y: 30 } });
  assert.deepEqual(r.field.map((f) => [f.player.name, f.x, f.y]), [["A", 30, 30]]);
  assert.deepEqual(r.bench.map((p) => p.name), ["B"]);
});

test("autoField: varios en la misma línea, repartidos en la misma fila", () => {
  const f = autoField([P("B", "DFC"), P("A", "LD"), P("C", "DEL")]);
  const at = Object.fromEntries(f.map((p) => [p.player.name, [p.x, p.y]]));
  assert.deepEqual(at.A, [33, 68]);
  assert.deepEqual(at.B, [67, 68]);
  assert.deepEqual(at.C, [50, 18]);
});

test("autoField: portero marcado a POR y sin posición a MC", () => {
  const g = P("G", "DEL");
  g.goalkeeper = true;
  const f = autoField([g, P("X")]);
  const at = Object.fromEntries(f.map((p) => [p.player.name, p.y]));
  assert.equal(at.G, 88);
  assert.equal(at.X, 44);
});

test("autoField: más de 4 en una línea se parte en filas sin solaparse", () => {
  const f = autoField(["A", "B", "C", "D", "E", "F"].map((n) => P(n, "MC")));
  const ys = [...new Set(f.map((p) => p.y))].sort();
  assert.deepEqual(ys, [39, 49]);
  for (const y of ys) assert.ok(f.filter((p) => p.y === y).length <= 4);
  const keys = new Set(f.map((p) => `${p.x},${p.y}`));
  assert.equal(keys.size, 6);
});

test("placeLineup: posición guardada manda; sin guardar, la por defecto", () => {
  const r = placeLineup([{ ...P("A", "POR"), starter: true }, P("B", "DEL")], { B: { x: 10, y: 90 } });
  const at = Object.fromEntries(r.field.map((f) => [f.player.name, [f.x, f.y]]));
  assert.deepEqual(at.B, [10, 90]);
  assert.deepEqual(at.A, SLOT_XY.gk);
});
