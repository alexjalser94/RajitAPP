import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { AWARDS, GALA_FINALE, GALA_KEYS, LEGENDS, MOMENTS, RANKINGS, fmtMetric, matchesAward } from "./museum.ts";

const sql = (f) => readFileSync(new URL(`../supabase/migrations/${f}`, import.meta.url), "utf8");
const arr = (src, name) => JSON.parse(src.match(new RegExp(`"${name}":(\\[[^\\]]*\\])`))[1].replace(/\s+/g, ""));

test("claves del museo = museum_params (fame + shame + legends)", () => {
  const m = sql("0147_museo_catalogo_b.sql");
  const auto = [...arr(m, "fame"), ...arr(m, "shame")];
  assert.equal(auto.length, 79);
  for (const k of auto) assert.ok(AWARDS[k], k);
  assert.deepEqual(arr(m, "sort").slice().sort(), auto.slice().sort());
  assert.ok(!auto.includes("turista_ano") && !AWARDS.turista_ano);
  assert.equal(arr(m, "sort").at(-1), "balon_oro");
  const legends = Object.keys(JSON.parse(m.match(/"legends":(\{[^}]*\})/)[1].replace(/\s+/g, "")));
  const special = ["doble_nacionalidad", "ave_fenix_balones", "caida_imperio", "fundador"]; // legend_special_rows (0152)
  for (const k of special) assert.ok(sql("0152_museo_vitrina.sql").includes(`'${k}'`), k);
  assert.deepEqual([...legends, ...special].sort(), Object.keys(LEGENDS).sort());
});

test("museum_pay = lista blanca con signo", () => {
  const m = sql("0147_museo_catalogo_b.sql");
  const pay = JSON.parse(sql("0148_museo_economia.sql").match(/select '(\{[^']*\})'::jsonb/)[1]);
  assert.equal(Object.keys(pay).length, 42);
  for (const [k, v] of Object.entries(pay)) assert.ok(arr(m, v > 0 ? "fame" : "shame").includes(k), k);
  for (const k of [...GALA_KEYS, "pizarra_oro", "pizarra_carton", "fair_play", "campeon_retos", "agente_ano"]) assert.ok(!(k in pay), k);
});

test("claves de la gala = gala_params y CHECK de gala_votes", () => {
  const g = sql("0149_gala_21.sql");
  assert.deepEqual(arr(g, "keys"), [...GALA_KEYS]);
  const check = [...g.match(/award_key in \(([^)]*)\)/)[1].matchAll(/'([a-z_]+)'/g)].map((x) => x[1]);
  assert.deepEqual(check, [...GALA_KEYS]);
  assert.equal(GALA_KEYS.length, 21);
  assert.equal(arr(g, "shame").length, 13);
  for (const k of arr(g, "shame")) assert.ok(GALA_KEYS.includes(k), k);
  for (const k of GALA_KEYS) assert.ok(AWARDS[k]?.question, k);
  assert.deepEqual(arr(sql("0147_museo_catalogo_b.sql"), "finale"), GALA_FINALE);
});

test("momentos = museum_moment_params y CHECK de museum_moments", () => {
  const s = sql("0153_museo_momentos.sql");
  assert.deepEqual(arr(s, "keys"), Object.keys(MOMENTS));
  const check = [...s.match(/category in \(([^)]*)\)/)[1].matchAll(/'([a-z_]+)'/g)].map((x) => x[1]);
  assert.deepEqual(check, Object.keys(MOMENTS));
});

test("formato de métrica", () => {
  assert.equal(fmtMetric("bota_oro", 12), "12 goles");
  assert.equal(fmtMetric("el_diamante", 150.5), "150,5 €");
  assert.equal(fmtMetric("los_7_magnificos", undefined), "");
});

test("rankings = palmares_rankings", () => {
  const list = sql("0152_museo_vitrina.sql").match(/unnest\(array\[('laureados'[^\]]*)\]/)[1];
  assert.deepEqual([...list.matchAll(/'([a-z_]+)'/g)].map((x) => x[1]), Object.keys(RANKINGS));
});

test("buscador: temporada, premio o ganador, sin tildes y solo revelados", () => {
  const item = { key: "balon_oro", source: "auto", sort: 1, shame: false, revealed: true, winners: [{ player_id: "1", display_name: "@José", avatar_path: null }] };
  assert.ok(matchesAward(item, "2026/27", "balon jose"));
  assert.ok(matchesAward(item, "2026/27", "2026/27"));
  assert.ok(!matchesAward(item, "2026/27", "plomo"));
  assert.ok(!matchesAward({ ...item, revealed: false }, "2026/27", "balon"));
});
