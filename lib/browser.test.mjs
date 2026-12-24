import { test } from "node:test";
import assert from "node:assert/strict";
import { detectInstallEnv as d, installSteps, pushSupport } from "./browser.ts";

const IOS = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)";
const AND = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko)";
const cases = [
  ["safari iOS", `${IOS} Version/17.4 Mobile/15E148 Safari/604.1`, "ios", "safari"],
  ["chrome iOS", `${IOS} CriOS/124.0.0.0 Mobile/15E148 Safari/604.1`, "ios", "chrome"],
  ["firefox iOS", `${IOS} FxiOS/125.0 Mobile/15E148 Safari/605.1.15`, "ios", "firefox"],
  ["edge iOS", `${IOS} EdgiOS/124.0 Version/17.0 Mobile/15E148 Safari/605.1.15`, "ios", "edge"],
  ["opera iOS", `${IOS} OPiOS/16.0 Version/17.0 Mobile/15E148 Safari/9537.53`, "ios", "opera"],
  ["chrome Android", `${AND} Chrome/124.0.0.0 Mobile Safari/537.36`, "android", "chrome"],
  ["firefox Android", "Mozilla/5.0 (Android 14; Mobile; rv:125.0) Gecko/125.0 Firefox/125.0", "android", "firefox"],
  ["edge Android", `${AND} Chrome/124.0.0.0 Mobile Safari/537.36 EdgA/124.0.0.0`, "android", "edge"],
  ["samsung", `${AND} SamsungBrowser/24.0 Chrome/117.0.0.0 Mobile Safari/537.36`, "android", "samsung"],
  ["opera Android", `${AND} Chrome/124.0.0.0 Mobile Safari/537.36 OPR/80.0.0.0`, "android", "opera"],
  ["instagram iOS", `${IOS} Mobile/15E148 Instagram 330.0.0.0`, "ios", "inapp", "Instagram"],
  ["facebook Android", `${AND.replace("Pixel 8", "Pixel 8; wv")} Chrome/124.0.0.0 Mobile Safari/537.36 [FB_IAB/FB4A;FBAV/450.0]`, "android", "inapp", "Facebook"],
  ["tiktok Android", `${AND} Chrome/124.0.0.0 Mobile Safari/537.36 musical_ly_30.0.0 BytedanceWebview/d8a21c6`, "android", "inapp", "TikTok"],
  ["webview Android", "Mozilla/5.0 (Linux; Android 13; SM-S908B; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/124.0.0.0 Mobile Safari/537.36", "android", "inapp", "app"],
  ["webview iOS sin Safari/", `${IOS} Mobile/15E148`, "ios", "inapp", "app"],
  ["whatsapp iOS", `${IOS} Mobile/15E148 WhatsApp/24.5`, "ios", "inapp", "WhatsApp"],
  ["escritorio", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/124.0.0.0 Safari/537.36", "other", "other"],
];
for (const [name, ua, os, browser, inApp] of cases)
  test(name, () => {
    const e = d(ua);
    assert.equal(e.os, os);
    assert.equal(e.browser, browser);
    assert.equal(e.inApp, inApp ?? null);
  });

test("iPadOS como Mac", () => {
  const ua = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15";
  assert.equal(d(ua, { maxTouchPoints: 5 }).os, "ios");
  assert.equal(d(ua, { maxTouchPoints: 0 }).os, "other");
});

test("pasos", () => {
  assert.equal(installSteps(d("Mozilla/5.0 (Windows NT 10.0) Chrome/124")), null);
  assert.equal(installSteps(d(`${IOS} Mobile/15E148 Instagram 1`))?.copyLink, true);
  assert.equal(installSteps(d(`${IOS} Version/17 Mobile/15E148 Safari/604.1`))?.steps.length, 3);
  assert.equal(installSteps(d(`${IOS} CriOS/1 Mobile/15E148 Safari/604.1`))?.steps.length, 4);
  assert.equal(installSteps(d(`${AND} Chrome/124 Mobile Safari/537.36`), true)?.native, true);
  assert.equal(installSteps(d(`${AND} Chrome/124 Mobile Safari/537.36`), false)?.native, false);
});

test("pushSupport", () => {
  const all = { sw: true, push: true, notification: true, standalone: false };
  const ios = d(`${IOS} Version/17.4 Mobile/15E148 Safari/604.1`);
  const and = d(`${AND} Chrome/124.0.0.0 Mobile Safari/537.36`);
  assert.equal(pushSupport(ios, all), "install");
  assert.equal(pushSupport(ios, { ...all, standalone: true }), "ok");
  assert.equal(pushSupport(and, all), "ok");
  assert.equal(pushSupport(and, { ...all, push: false }), "unsupported");
  assert.equal(pushSupport(ios, { ...all, standalone: true, push: false }), "unsupported");
});
