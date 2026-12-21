// node --test smoke/*.test.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import { intervalVerdict, meanCi, pairedDiff, pairedRatio, passHatK, roundsNeeded, t975 } from "./stats.mjs";

const close = (actual, expected, eps = 1e-3) => assert.ok(Math.abs(actual - expected) < eps, `${actual} ≉ ${expected}`);

test("meanCi uses the t quantile with n − 1 degrees of freedom", () => {
  const ci = meanCi([1, 2, 3, 4, 5]);
  close(ci.mean, 3);
  close(ci.sd, 1.5811);
  // half width 2.776 · 1.5811 / √5
  close(ci.low, 3 - 1.963);
  close(ci.high, 3 + 1.963);
});

test("meanCi has no interval below two values", () => {
  assert.deepEqual(meanCi([0.5]), { n: 1, mean: 0.5, sd: null, low: null, high: null });
});

test("t quantiles approach the normal quantile for large df", () => {
  close(t975(10), 2.228);
  assert.ok(t975(60) < t975(30) && t975(60) > 1.96);
});

test("pairedDiff pairs by round and ignores rounds missing in one arm", () => {
  const diff = pairedDiff({ 1: 0.8, 2: 0.9, 3: 0.7, 4: 0.6 }, { 1: 0.5, 2: 0.6, 3: 0.5 });
  assert.deepEqual(diff.rounds, [1, 2, 3]);
  close(diff.mean, (0.3 + 0.3 + 0.2) / 3);
});

test("pairedRatio is the geometric mean of the per-round ratios", () => {
  const ratio = pairedRatio({ 1: 200, 2: 400 }, { 1: 100, 2: 100 });
  close(ratio.ratio, Math.sqrt(2 * 4));
});

test("passHatK is C(c, k) / C(n, k)", () => {
  close(passHatK(3, 5, 1), 0.6);
  close(passHatK(3, 5, 2), 0.3);
  assert.equal(passHatK(5, 5, 5), 1);
  assert.equal(passHatK(4, 5, 5), 0);
  assert.equal(passHatK(2, 3, 4), null);
});

test("roundsNeeded grows with the noise and shrinks with the effect", () => {
  const n = roundsNeeded(0.2, 0.1);
  // normal approximation: (2.80 · 2)² ≈ 31.4; the t correction adds a little
  assert.ok(n >= 32 && n <= 36, String(n));
  assert.ok(roundsNeeded(0.1, 0.1) < n);
  assert.ok(roundsNeeded(0.2, 0.2) < n);
});

test("intervalVerdict reads the interval against the margin", () => {
  assert.equal(intervalVerdict({ low: 0.01, high: 0.2 }, 0.05), "besser");
  assert.equal(intervalVerdict({ low: -0.03, high: 0.1 }, 0.05), "nicht schlechter");
  assert.equal(intervalVerdict({ low: -0.3, high: -0.06 }, 0.05), "schlechter");
  assert.equal(intervalVerdict({ low: -0.2, high: 0.1 }, 0.05), "unklar");
  assert.equal(intervalVerdict({ low: null, high: null }, 0.05), "zu wenige Läufe");
});
