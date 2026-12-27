import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import { rankLabel } from "./xp.ts";
import { KINDS, CATEGORIES, renderInbox, renderPush, safePath, classifyPush } from "./notifications.ts";

// Misma lista literal que notificaciones_push_test.sql (catalogo en dos sitios).
const KIND_LIST = "adn_cambio alineacion asistencia_pendiente cartas_campana comunicado humometro humometro_pendiente mes_cerrado mision_asignada mision_resultado partido_cambio partido_cancelado partido_nuevo prensa_edicion prensa_entrevista rajada record_batido record_perdido resultados reto_cancelado reto_recibido reto_respondido reto_resultado trofeo_grado votacion_abierta xp_rango";
const base = { match_id: "11111111-1111-1111-1111-111111111111", ref_id: "22222222-2222-2222-2222-222222222222", opponent: "Rival FC", jornada: 7 };
const SECRET = { rival: "ZZRIVAL", estado: "ZZGANADO", title: "ZZT", body: "ZZB", clave: "ZZCLAVE", nota: "ZZNOTA" };

test("KINDS coincide con la lista literal", () => {
  assert.equal(Object.keys(KINDS).sort().join(" "), KIND_LIST);
  for (const k of Object.values(KINDS)) assert.ok(CATEGORIES.some((c) => c.key === k.cat));
});

test("todos los kinds renderizan titulo, cuerpo y ruta segura", () => {
  for (const kind of Object.keys(KINDS)) {
    for (const r of [renderInbox({ kind, params: { title: "T", body: "B" }, ...base }), renderPush([{ kind, params: { title: "T", body: "B" }, ...base }])]) {
      assert.ok(r.title && r.body !== undefined && r.path.startsWith("/"), kind);
      assert.equal(safePath(r.path), r.path, kind);
    }
  }
});

test("push de kinds sensibles no filtra params ni palabras de resultado", () => {
  for (const kind of ["mision_asignada", "mision_resultado", "resultados", "reto_resultado", "humometro", "humometro_pendiente", "cartas_campana", "prensa_edicion", "prensa_entrevista"]) {
    const p = renderPush([{ kind, params: SECRET, ...base }]);
    const txt = `${p.title} ${p.body}`;
    assert.ok(!/ZZ/.test(txt), kind);
    assert.ok(!/ganado|perdido|nota|cumplida/i.test(txt), kind);
  }
});

test("recordatorios: variantes y enlaces", () => {
  const r = (kind, params = {}) => renderInbox({ kind, params, ...base });
  assert.match(r("cartas_campana", { fase: "ultimas" }).body, /Última llamada/);
  assert.doesNotMatch(r("cartas_campana", { fase: "abierta" }).body, /Última llamada/);
  assert.match(r("prensa_entrevista", { dt: true }).body, /banquillo/);
  assert.equal(r("prensa_edicion").path, `/prensa?n=${base.ref_id}`);
  assert.equal(r("humometro_pendiente").path, `/partidos/${base.match_id}`);
});

test("reto cancelado: dice quién y lleva al partido", () => {
  const p = renderPush([{ kind: "reto_cancelado", params: { rival: "masi" }, ...base }]);
  assert.match(p.body, /@masi ya tiene otro reto/);
  assert.equal(p.path, `/partidos/${base.match_id}`);
});

test("agrupado", () => {
  const p = renderPush([{ kind: "reto_recibido", params: {}, ...base }, { kind: "reto_respondido", params: {}, ...base }, { kind: "partido_nuevo", params: {}, ...base }]);
  assert.equal(p.path, "/notificaciones");
  assert.equal(p.tag, "grupo");
  assert.equal(p.body, "2 de retos y 1 de partidos");
});

test("safePath", () => {
  for (const bad of ["//evil", "https://x", "javascript:alert(1)", "/\\x", "/%2F%2Fx", "", null, 5, "/a//b"]) assert.equal(safePath(bad), "/notificaciones", String(bad));
  assert.equal(safePath("/partidos/abc-1/votar"), "/partidos/abc-1/votar");
});

test("el regex de safePath es identico en public/sw.js", () => {
  const re = (f) => readFileSync(f, "utf8").match(/const SAFE_PATH = (\/.*\/);/)?.[1];
  assert.ok(re("lib/notifications.ts"));
  assert.equal(re("public/sw.js"), re("lib/notifications.ts"));
});

test("classifyPush", () => {
  assert.deepEqual([201, 404, 410, 429, 503, 400, 401, 403, 413].map((s) => classifyPush(s)), ["ok", "gone", "gone", "retry", "retry", "fail", "fail", "fail", "fail"]);
  assert.equal(classifyPush(0, "ETIMEDOUT"), "retry");
  assert.equal(classifyPush(0, "X"), "fail");
});

test("ningun componente cliente importa lib/push", () => {
  const walk = (d) => readdirSync(d).flatMap((f) => (f === "node_modules" || f === ".next" ? [] : statSync(join(d, f)).isDirectory() ? walk(join(d, f)) : /\.tsx?$/.test(f) ? [join(d, f)] : []));
  for (const f of [...walk("app"), ...walk("lib")]) {
    const s = readFileSync(f, "utf8");
    if (/^\s*["']use client["']/.test(s)) assert.ok(!/from\s+["'](@\/lib\/push|(\.\.?\/)+push|\.\/push)["']/.test(s), f);
  }
});

test("récords: push genérico, detalle solo en la bandeja", () => {
  const row = { kind: "record_perdido", match_id: "11111111-1111-1111-1111-111111111111", ref_id: null, params: { keys: ["goles_partido"] }, opponent: "FC", jornada: 7 };
  assert.doesNotMatch(renderPush([row]).body, /gol/i);
  assert.match(renderInbox(row).body, /Más goles en un partido/);
  assert.equal(renderInbox(row).path, "/records/goles_partido");
});

test("progreso: el push no nombra trofeo, ADN ni nivel; la bandeja sí", () => {
  const row = (kind, params) => ({ kind, match_id: null, ref_id: base.ref_id, params, opponent: null, jornada: null });
  const rows = [
    [row("xp_rango", { no: 1030, prestige: 1, level: 30 }), /General del vestuario · Prestigio Bronce/],
    [row("trofeo_grado", { items: [{ key: "a", label: "Puskás", grade: 2 }, { key: "b", label: "Muro", grade: 6 }] }), /Puskás: Bronce, Muro: Diamante\./],
    [row("adn_cambio", { name: "Pirómano", emoji: "🔥", first: false }), /Has mutado.*Pirómano/],
    [row("adn_cambio", { name: "Pirómano", emoji: "🔥", first: true }), /Ya tienes ADN: 🔥 Pirómano/],
  ];
  for (const [r, inbox] of rows) {
    const p = renderPush([r]);
    assert.equal(`${p.title} ${p.body}`, "✨ Novedades en tu perfil Entra en RajitAPP para verlas.");
    assert.match(renderInbox(r).body, inbox);
  }
  assert.deepEqual([1, 4, 5, 39, 100].map(rankLabel), ["Becario", "Becario", "Recogepelotas", "General del vestuario", "Dios de RajitAPP"]);
});
