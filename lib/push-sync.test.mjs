import test from "node:test";
import assert from "node:assert/strict";
import { pushSyncAction } from "./push-sync.ts";

test("error de RPC: no se toca nada", () => {
  assert.equal(pushSyncAction(true, null), "skip");
  assert.equal(pushSyncAction(true, [{ current: true }]), "skip");
  assert.equal(pushSyncAction(false, null), "skip");
});

test("dispositivo ausente: se da de baja", () => {
  assert.equal(pushSyncAction(false, []), "drop");
  assert.equal(pushSyncAction(false, [{ current: false }]), "drop");
});

test("dispositivo presente: se mantiene", () => {
  assert.equal(pushSyncAction(false, [{ current: false }, { current: true }]), "keep");
});
