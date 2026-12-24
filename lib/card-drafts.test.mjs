import test from "node:test";
import assert from "node:assert/strict";
import { draftKey, clearAllDrafts, clearLegacyDrafts } from "./card-drafts.ts";

const mem = (init = {}) => {
  const m = new Map(Object.entries(init));
  return { m, get length() { return m.size; }, key: (i) => [...m.keys()][i] ?? null, removeItem: (k) => m.delete(k) };
};

test("otra cuenta no ve el borrador", () => {
  assert.notEqual(draftKey("a", "c1", "t1"), draftKey("b", "c1", "t1"));
});

test("cerrar sesión borra todos los borradores y nada más", () => {
  const s = mem({ [draftKey("a", "c", "t")]: "{}", [draftKey("b", "c", "t")]: "{}", "rajit-cards-draft:c:t": "{}", otra: "x" });
  clearAllDrafts(s);
  assert.deepEqual([...s.m.keys()], ["otra"]);
});

test("borra claves antiguas sin propietario y conserva las nuevas", () => {
  const k = draftKey("a", "c", "t");
  const s = mem({ [k]: "{}", "rajit-cards-draft:c:t": "{}", otra: "x" });
  clearLegacyDrafts(s);
  assert.deepEqual([...s.m.keys()], [k, "otra"]);
});
