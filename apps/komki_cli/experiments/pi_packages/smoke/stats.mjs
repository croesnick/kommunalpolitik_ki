/**
 * Statistics for the model A/B (Ticket #719).
 *
 * The unit of analysis is the measured run (round). All arms of a round run
 * back to back with the same seed, so a candidate is compared with the
 * reference round by round: d_r = x_candidate(r) − x_reference(r). The mean
 * of d gets a two-sided 95 % confidence interval from the t distribution
 * with n − 1 degrees of freedom. Speed metrics are compared as ratios on
 * the log scale (geometric mean of x_c / x_ref).
 *
 * Why not item-level statistics: items of one task share a document and a
 * transcript, so they are not independent (Miller 2024, "Adding Error Bars
 * to Evals", recommends clustering in that case). Averaging per run and
 * treating runs as independent is the clustered analysis for a design
 * with few tasks.
 *
 * pass^k (Yao et al. 2024, τ-bench) is the chance that k independent runs
 * of a task all succeed, estimated without bias as C(c, k) / C(n, k) from c
 * successes in n runs.
 */

// Two-sided 95 % and one-sided 80 % quantiles of Student's t, df 1–30;
// beyond that interpolated in 1/df towards the normal quantiles.
const T975 = [12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, 2.201, 2.179, 2.16, 2.145, 2.131, 2.12, 2.11, 2.101, 2.093, 2.086, 2.08, 2.074, 2.069, 2.064, 2.06, 2.056, 2.052, 2.048, 2.045, 2.042];
const T80 = [1.376, 1.061, 0.978, 0.941, 0.92, 0.906, 0.896, 0.889, 0.883, 0.879, 0.876, 0.873, 0.87, 0.868, 0.866, 0.865, 0.863, 0.862, 0.861, 0.86, 0.859, 0.858, 0.858, 0.857, 0.856, 0.856, 0.855, 0.855, 0.854, 0.854];
const Z975 = 1.959964;
const Z80 = 0.841621;

function tQuantile(table, z, df) {
  if (!(df >= 1)) return null;
  if (df <= 30) return table[Math.floor(df) - 1];
  const at30 = table[29];
  return z + (at30 - z) * (30 / df);
}

export const t975 = (df) => tQuantile(T975, Z975, df);
export const t80 = (df) => tQuantile(T80, Z80, df);

export function mean(values) {
  return values.length ? values.reduce((s, v) => s + v, 0) / values.length : null;
}

export function sd(values) {
  if (values.length < 2) return null;
  const m = mean(values);
  return Math.sqrt(values.reduce((s, v) => s + (v - m) ** 2, 0) / (values.length - 1));
}

/** Mean with 95 % t interval; ci is null below two values. */
export function meanCi(values) {
  const list = values.filter((v) => typeof v === "number" && Number.isFinite(v));
  const n = list.length;
  const m = mean(list);
  const s = sd(list);
  if (n < 2 || s === null) return { n, mean: m, sd: s, low: null, high: null };
  const half = t975(n - 1) * (s / Math.sqrt(n));
  return { n, mean: m, sd: s, low: m - half, high: m + half };
}

/**
 * Paired difference candidate − reference over rounds present in both.
 * `byRound` maps round → value per arm.
 */
export function pairedDiff(candidate, reference) {
  const rounds = Object.keys(candidate).filter((r) => Number.isFinite(candidate[r]) && Number.isFinite(reference[r]));
  return { rounds: rounds.map(Number), ...meanCi(rounds.map((r) => candidate[r] - reference[r])) };
}

/** Paired ratio candidate / reference as geometric mean with 95 % interval. */
export function pairedRatio(candidate, reference) {
  const rounds = Object.keys(candidate).filter((r) => candidate[r] > 0 && reference[r] > 0);
  const logs = meanCi(rounds.map((r) => Math.log(candidate[r] / reference[r])));
  const exp = (v) => (v === null ? null : Math.exp(v));
  return { rounds: rounds.map(Number), n: logs.n, ratio: exp(logs.mean), low: exp(logs.low), high: exp(logs.high) };
}

function binomial(n, k) {
  if (k < 0 || k > n) return 0;
  let result = 1;
  for (let i = 1; i <= k; i += 1) result = (result * (n - k + i)) / i;
  return result;
}

/** Unbiased pass^k from c successes in n runs (τ-bench). */
export function passHatK(successes, runs, k) {
  if (k > runs || runs === 0) return null;
  return binomial(successes, k) / binomial(runs, k);
}

/**
 * Rounds needed to detect a true difference `delta` with a two-sided 95 %
 * t test at 80 % power, given the standard deviation of the paired
 * difference: the smallest n with n ≥ ((t975(n − 1) + t80(n − 1)) · s / δ)².
 * The right side falls as n grows, so a fixed-point iteration can oscillate
 * (2 ↔ 31 for s / δ ≈ 0.4); counting up from 2 cannot.
 */
export function roundsNeeded(sdDiff, delta) {
  if (!(sdDiff > 0) || !(delta > 0)) return null;
  for (let n = 2; n <= 100_000; n += 1) {
    if (n >= ((t975(n - 1) + t80(n - 1)) * sdDiff / delta) ** 2) return n;
  }
  return null;
}

/**
 * Interval verdict against a non-inferiority margin (pre-registered per
 * study): better if the whole interval lies above 0, not worse if it lies
 * above −margin, worse if it lies below −margin, unclear otherwise.
 */
export function intervalVerdict(diff, margin) {
  if (diff.low === null || diff.high === null) return "zu wenige Läufe";
  if (diff.low > 0) return "besser";
  if (diff.low > -margin) return "nicht schlechter";
  if (diff.high < -margin) return "schlechter";
  return "unklar";
}
