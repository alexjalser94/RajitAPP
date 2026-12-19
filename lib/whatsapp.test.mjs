import { test } from "node:test";
import assert from "node:assert/strict";
import { normalizeName, parseWhatsapp, reasonOf, resolve } from "./whatsapp.ts";

const REAL = `📅 *Domingo 13 de diciembre*
⏰ *19:00* *(18:45 convocatoria)*
⚽ *Maccabi*
📍 *Recinto Ferial NORTE F7*

✅ *Apuntados*
1. Arroyadito
2. Atrapasueños
3. Chipirón
4. Tacklearbol
5. Mariscal
6. Alfredo (llego justo)
7. Gothita
8. Chicharito
9. Cesc
10.

❌ *No pueden*
Halcon 🏃💃
Talismán 🍼
Hneta ✈️
Dario✈️
Rodrigo 🇨🇦

🤷‍♂️ *Sin respuesta*
Bronco
Mocho
Reinoso
`;

const by = (p, s) => p.lines.filter((l) => l.section === s);

test("mensaje real", () => {
  const p = parseWhatsapp(REAL);
  assert.deepEqual(p.header, { day: 13, month: 12, time: "19:00", callTime: "18:45", opponent: "Maccabi", venue: "Recinto Ferial NORTE F7" });
  assert.equal(by(p, "in").length, 9);
  assert.equal(by(p, "out").length, 5);
  assert.equal(by(p, "noreply").length, 3);
  const alfredo = by(p, "in").find((l) => l.norm === "alfredo");
  assert.equal(alfredo.note, "llego justo");
  assert.equal(alfredo.name, "Alfredo");
  assert.deepEqual(by(p, "out").map((l) => l.reason), ["otro", "familia", "viaje", "viaje", "viaje"]);
  assert.deepEqual(by(p, "out").map((l) => l.name), ["Halcon", "Talismán", "Hneta", "Dario", "Rodrigo"]);
  assert.deepEqual(p.warnings, []);
});

test("normalizeName: acentos, ñ, ZWJ, marcadores y espacios", () => {
  assert.equal(normalizeName("  *Atrapasueños*  "), "atrapasuenos");
  assert.equal(normalizeName("Chipirón 👍🏽"), "chipiron");
  assert.equal(normalizeName("Dario✈"), "dario");
  assert.equal(normalizeName("Pepe‍ 🤷‍♂️  Luis"), "pepe luis");
  assert.equal(normalizeName("1️⃣ _Ana_ ~x~"), "1 ana x");
});

test("reasonOf por prioridad", () => {
  assert.equal(reasonOf("Juan 🤕✈️"), "lesion");
  assert.equal(reasonOf("Juan 🇨🇦🍼"), "viaje");
  assert.equal(reasonOf("Juan 🍼💼"), "familia");
  assert.equal(reasonOf("Juan 💼"), "trabajo");
  assert.equal(reasonOf("Juan 🦄"), "otro");
  assert.equal(reasonOf("Juan"), null);
});

test("CRLF, huecos, sin número y secciones de texto", () => {
  const p = parseWhatsapp("✅ Apuntados\r\n1) Ana  \r\n2.\r\n3- Luis\r\nPepe\r\n\r\nSin respuesta\r\nMarta\r\n");
  assert.deepEqual(p.lines.map((l) => [l.section, l.name]), [["in", "Ana"], ["in", "Luis"], ["in", "Pepe"], ["noreply", "Marta"]]);
});

test("duplicados dentro y entre secciones", () => {
  const p = parseWhatsapp("✅\nAna\nana\n❌\nLuis 🍼\n🤷\nLuis\nÁna");
  assert.deepEqual(p.lines.map((l) => [l.section, l.norm]), [["in", "ana"], ["out", "luis"]]);
  assert.equal(p.warnings.length, 3);
  const q = parseWhatsapp("🤷\nLuis\n✅\nLuis");
  assert.deepEqual(q.lines.map((l) => l.section), ["in"]);
});

test("resolve: alias, nombre, username, primer token y ambigüedad", () => {
  const players = [
    { id: "1", display_name: "Álvaro Pérez", username: "alvarop" },
    { id: "2", display_name: "Álvaro Gil", username: "agil" },
    { id: "3", display_name: "Mocho", username: "mocho" },
  ];
  const p = parseWhatsapp("✅\nalvaro\nAgil\nMochito\nNadie\nmocho");
  const { entries, warnings } = resolve(p.lines, players, [{ alias: "mochito", player_id: "3" }]);
  assert.deepEqual(entries.map((e) => [e.status, e.playerId]), [["ambiguous", null], ["ok", "2"], ["ok", "3"], ["unknown", null], ["ok", "3"]]);
  assert.deepEqual(entries[0].candidates, ["1", "2"]);
  assert.equal(warnings.length, 1);
  const alias = resolve(parseWhatsapp("✅\nalvaro").lines, players, [{ alias: "alvaro", player_id: "1" }]);
  assert.equal(alias.entries[0].playerId, "1");
});

test("límites", () => {
  const p = parseWhatsapp("✅\n" + Array.from({ length: 100 }, (_, i) => `J${i}`).join("\n"));
  assert.equal(p.lines.length, 79);
  assert.ok(p.warnings.length >= 1);
  assert.ok(parseWhatsapp("x".repeat(6000)).warnings.some((w) => w.includes("5000")));
});

test("línea gigante sin ')' se procesa rápido", () => {
  const t0 = performance.now();
  parseWhatsapp(`⏰ ${"(".repeat(100000)}\n✅\n1. ${"(".repeat(100000)}`);
  assert.ok(performance.now() - t0 < 200);
});

test("cleanMote: limpia, colapsa espacios y recorta a 40", async () => {
  const { cleanMote } = await import("./whatsapp.ts");
  assert.equal(cleanMote("  *El   Chipi*  🦑 "), "El Chipi");
  assert.equal(cleanMote("🦑"), null);
  assert.equal(cleanMote("a".repeat(50)).length, 40);
});
