import { test } from "node:test";
import assert from "node:assert/strict";
import { cronAuthorized } from "./cron-auth.ts";

const req = (authorization) => new Request("http://x/api/cron/progreso", { headers: authorization === undefined ? {} : { authorization } });

test("cronAuthorized: solo el Bearer exacto", () => {
  process.env.CRON_SECRET = "s3creto";
  assert.equal(cronAuthorized(req("Bearer s3creto")), true);
  assert.equal(cronAuthorized(req("Bearer s3cretO")), false);
  assert.equal(cronAuthorized(req("Bearer s3creto-largo")), false);
  assert.equal(cronAuthorized(req("Bearer ñ3creto")), false);
  assert.equal(cronAuthorized(req("")), false);
  assert.equal(cronAuthorized(req(undefined)), false);
});

test("cronAuthorized: sin CRON_SECRET nunca autoriza", () => {
  delete process.env.CRON_SECRET;
  assert.equal(cronAuthorized(req("Bearer undefined")), false);
  assert.equal(cronAuthorized(req("Bearer ")), false);
});
