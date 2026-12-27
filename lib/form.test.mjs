import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { formLevel, rustLabel, trendLabel, habitualLabel, activeStreaks, RANKINGS, STREAKS } from "./form.ts";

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
  assert.deepEqual(r.map((x) => x.key), ["lt5", "mvp"]); // la más larga primero
  assert.deepEqual(activeStreaks(null), []);
});

test("rachas y rankings: todas las claves salen de la migración 0170", () => {
  const dir = new URL("../supabase/migrations/", import.meta.url);
  const sql = readFileSync(new URL(readdirSync(dir).find((f) => f.endsWith("_forma_rachas.sql")), dir), "utf8");
  assert.equal(Object.keys(STREAKS).length, 24);
  assert.equal(Object.keys(RANKINGS).length, 10);
  for (const k of Object.keys(STREAKS)) assert.ok(sql.includes(`('${k}', `) || sql.includes(`'${k}', public.form_run(`), k);
  for (const k of Object.keys(RANKINGS)) assert.ok(sql.includes(`('${k}', `), k);
});

test("formato de los rankings", () => {
  assert.equal(RANKINGS.resucitados.fmt(9), "+9");
  assert.equal(RANKINGS.impostor.fmt(-1.2), "-1,20");
  assert.equal(RANKINGS.metronomo.fmt(0), "±0,00");
  assert.equal(RANKINGS.crisis.fmt(1), "1 partido");
});
