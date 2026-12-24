import test from "node:test";
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import { rarityOf, cardAttrs, voteReady, editionFamily, editionInfo, CARD_WEIGHTS, compareCards, EDITIONS, RARITIES, SPARE_BACKGROUNDS, rarityBackground, editionBackground } from "./cards.ts";

test("rareza en los límites (= card_params)", () => {
  assert.equal(rarityOf(0), "carton");
  assert.equal(rarityOf(39.9), "carton");
  assert.equal(rarityOf(40), "madera");
  assert.equal(rarityOf(50), "bronce");
  assert.equal(rarityOf(60), "plata");
  assert.equal(rarityOf(75), "oro");
  assert.equal(rarityOf(85), "oro_elite");
  assert.equal(rarityOf(99), "galactico");
});

test("atributos: orden fijo y 60 sin datos", () => {
  assert.deepEqual(cardAttrs({ gk: false, attrs: { TIR: 70.4 } }).map((a) => a.value), [60, 70, 60, 60, 60, 60]);
  assert.equal(cardAttrs({ gk: true, attrs: null })[0].key, "EST");
});

test("comparador no mezcla portero y campo", () => {
  assert.equal(compareCards({ gk: true, attrs: null }, { gk: false, attrs: null }), null);
  assert.equal(compareCards({ gk: false, attrs: { RIT: 70 } }, { gk: false, attrs: null })[0].diff, 10);
});

test("ediciones sin claves repetidas", () => {
  assert.equal(new Set(EDITIONS.map((e) => e.key)).size, EDITIONS.length);
});

test("cada rareza, edición y fondo de reserva tiene su WebP en public/cartas", () => {
  const files = [...RARITIES.map((r) => rarityBackground(r.key)), ...EDITIONS.map((e) => editionBackground(e.key)), ...SPARE_BACKGROUNDS];
  for (const f of files) assert.ok(existsSync(new URL(`../public${f}`, import.meta.url)), f);
  assert.equal(new Set(files).size, files.length);
  assert.equal(files.length, 40);
});

test("v2: atributos sin datos son null, nunca 60", () => {
  assert.deepEqual(cardAttrs({ gk: false, version: 2, attrs: { TIR: 70.4, PAS: null } }).map((a) => a.value), [null, 70, null, null, null, null]);
  assert.equal(compareCards({ gk: false, version: 2, attrs: { RIT: 70 } }, { gk: false, version: 2, attrs: null })[0].diff, null);
});

test("los pesos de cada posición suman 100", () => {
  for (const w of Object.values(CARD_WEIGHTS)) assert.equal(Object.values(w).reduce((a, b) => a + b, 0), 100);
});

test("voteReady: sin preselección no está lista y 0 es distinto de «no sé»", () => {
  assert.equal(voteReady({}, "field"), false);
  const full = { RIT: 0, TIR: null, PAS: 50, REG: 99, DEF: 1, FIS: 70 };
  assert.equal(voteReady(full, "field"), true);
  assert.equal(voteReady({ ...full, FIS: undefined }, "field"), false);
  assert.equal(voteReady({ ...full, FIS: 100 }, "field"), false);
  assert.equal(voteReady({ ...full, FIS: 7.5 }, "field"), false);
  assert.equal(voteReady(full, "gk"), false);
  assert.equal(voteReady({ EST: 1, PAR: 2, SAQ: 3, REF: null, VEL: 5, POS: 6 }, "gk"), true);
});

test("familias de edición y etiqueta TOTW", () => {
  assert.equal(editionFamily("mvp"), "fifa");
  assert.equal(editionFamily("moments"), "fifa");
  assert.equal(editionFamily("dandy"), "originals");
  assert.match(editionInfo("mvp").label, /^TOTW/);
});

test("rareza con la media redondeada (74,5 -> 75 -> oro)", () => {
  assert.equal(rarityOf(Math.round(74.5)), "oro");
});
