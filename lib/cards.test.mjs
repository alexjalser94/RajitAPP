import test from "node:test";
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import { rarityOf, cardAttrs, compareCards, EDITIONS, RARITIES, SPARE_BACKGROUNDS, rarityBackground, editionBackground } from "./cards.ts";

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
