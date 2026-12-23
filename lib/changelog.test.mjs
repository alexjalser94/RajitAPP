import test from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { CHANGELOG, APP_VERSION } from "./changelog.ts";

const nums = readdirSync(new URL("../supabase/migrations/", import.meta.url))
  .map((f) => /^(\d{4})_/.exec(f)?.[1])
  .filter(Boolean);
const refs = new Set(CHANGELOG.flatMap((e) => e.items.flatMap((i) => i.migrations ?? [])));

test("cada migración está en el changelog", () => {
  assert.deepEqual(nums.filter((n) => !refs.has(n)), []);
});
test("el changelog no cita migraciones inexistentes", () => {
  assert.deepEqual([...refs].filter((n) => !nums.includes(n)), []);
});
test("versión: package.json = APP_VERSION = última entrada, sin repetidas", () => {
  const pkg = JSON.parse(readFileSync(new URL("../package.json", import.meta.url), "utf8"));
  assert.equal(APP_VERSION, pkg.version);
  assert.equal(CHANGELOG[0].version, APP_VERSION);
  assert.equal(new Set(CHANGELOG.map((e) => e.version)).size, CHANGELOG.length);
});
