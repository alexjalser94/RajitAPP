import test from "node:test";
import assert from "node:assert/strict";
import { formLevel, rustLabel, trendLabel, habitualLabel, activeStreaks } from "./form.ts";

test("niveles en los límites", () => {
  assert.equal(formLevel(null), null);
  assert.equal(formLevel(100), "Balón de Oro en potencia");
  assert.equal(formLevel(94), "Modo Dios 🔥");
  assert.equal(formLevel(54), "Ni fu ni fa");
  assert.equal(formLevel(4), "Retirada inminente");
  assert.equal(formLevel(0), "Retirada inminente");
});

test("rodaje por ausencias seguidas", () => {
  const at = (m, p) => rustLabel(m, p);
  assert.equal(at(0, 0), "Activo");
  assert.equal(at(1, 2), "Activo");
  assert.equal(at(2, 4), "Sin ritmo");
  assert.equal(at(3, 7), "Falta de rodaje");
  assert.equal(at(5, 13), "Oxidado");
  assert.equal(at(8, 22), "Telarañas");
  assert.equal(at(9, 25), "Pieza de museo");
  assert.equal(at(0, 11), "Recuperando rodaje");
  assert.equal(at(1, 13), "Recuperando rodaje");
});

test("tendencia", () => {
  assert.equal(trendLabel(null), null);
  assert.equal(trendLabel(15), "Como un cohete");
  assert.equal(trendLabel(8), "En ascenso");
  assert.equal(trendLabel(3), "Mejorando");
  assert.equal(trendLabel(2), "Estable");
  assert.equal(trendLabel(-2), "Estable");
  assert.equal(trendLabel(-3), "Empeorando");
  assert.equal(trendLabel(-8), "En descenso");
  assert.equal(trendLabel(-15), "Sin paracaídas");
});

test("diagnóstico habitual", () => {
  assert.equal(habitualLabel(5, null), null);
  assert.equal(habitualLabel(7, 5), "El milagro");
  assert.equal(habitualLabel(6.5, 5.2), "Por encima de sus posibilidades");
  assert.equal(habitualLabel(5.5, 5), "Mejor versión");
  assert.equal(habitualLabel(5.2, 5), "Siendo él mismo");
  assert.equal(habitualLabel(4.5, 5), "Algo le pasa");
  assert.equal(habitualLabel(3.5, 5.21), "No es ni su sombra");
  assert.equal(habitualLabel(3, 5), "Se busca al futbolista original");
});

test("rachas: mínimo 3, 2 en MVP/ÑVP", () => {
  const r = activeStreaks({ ge8: 2, mvp: 2, vaya: 1, lt5: 3 });
  assert.deepEqual(r.map((x) => x.key), ["mvp", "lt5"]);
  assert.deepEqual(activeStreaks(null), []);
});
