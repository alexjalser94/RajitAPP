import { test } from "node:test";
import assert from "node:assert/strict";
import { moteScore, normalizeMote, rankByMote } from "./similarity.ts";

test("normaliza acentos, emojis, símbolos y espacios", () => {
  assert.equal(normalizeMote(" Chipirón 🦑 _El_ "), "chipironel");
});

test("exacto > contiene > Levenshtein", () => {
  assert.equal(moteScore("Chipirón", "chipiron 🦑"), 1);
  const contains = moteScore("chipi", "Chipirón");
  const lev = moteScore("chipiran", "Chipirón");
  assert.ok(contains >= 0.8 && contains < 1);
  assert.ok(lev < contains && lev >= 0.6);
  assert.equal(moteScore("", "x"), 0);
});

test("sugiere solo por encima del umbral", () => {
  const ps = [{ id: "1", display_name: "Gothita" }, { id: "2", display_name: "Arroyadito" }];
  const r = rankByMote(["arroyadito99"], ps);
  assert.equal(r.suggested?.id, "2");
  assert.equal(r.items[0].id, "2");
  assert.equal(rankByMote(["zzzz"], ps).suggested, null);
  assert.equal(rankByMote(["x"], []).suggested, null);
});
