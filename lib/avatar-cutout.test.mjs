import test from "node:test";
import assert from "node:assert/strict";
import { headCrop, cutoutPath } from "./avatar-cutout.ts";

test("el recorte centra la cara y deja sitio para pelo y hombros", () => {
  const face = { originX: 100, originY: 100, width: 50, height: 50 };
  const c = headCrop(face);
  assert.equal(c.x + c.side / 2, 125);
  assert.ok(c.y < face.originY - 30);
  assert.ok(c.y + c.side > face.originY + face.height + 30);
});

test("la ruta sigue el formato generado", () => {
  assert.match(cutoutPath("u", { type: "image/webp" }), /^u\/cutout2-\d+\.webp$/);
  assert.match(cutoutPath("u", { type: "image/png" }), /^u\/cutout2-\d+\.png$/);
});
