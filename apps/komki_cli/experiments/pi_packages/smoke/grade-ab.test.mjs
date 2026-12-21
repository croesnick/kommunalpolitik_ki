// node --test smoke/*.test.mjs
// Blind and report on a synthetic study with the hard tasks only: no model,
// no server, just the files run-ab.mjs and run-smoke.mjs leave behind.
import assert from "node:assert/strict";
import { mkdir, mkdtemp, readFile, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { blind, report } from "./grade-ab.mjs";
import { HARD_TASKS } from "./hard-tasks.mjs";
import { expectedAnswers } from "./sitzungsmappe.mjs";

const GOLD = {
  8: {
    gesamtkosten: 948000,
    foerderfaehige_baukosten: 680000,
    foerderfaehige_baunebenkosten: 102000,
    zuwendung_foer_schulbau: 300000,
    hoechstbetrag_greift: true,
    zuschuss_photovoltaik: 28800,
    eigenanteil: 619200,
    haushaltsmittel: 600000,
    deckungsluecke: 19200,
    eigenanteil_der_vorlage_stimmt: false,
  },
  9: {
    neubau: { status: "beschlossen", quelle: "niederschrift-stadtrat-2026-10-13.md" },
    gruppen: { wert: 4, quelle: "niederschrift-stadtrat-2026-10-13.md", widerspruch: true },
    kostenrahmen_euro: { wert: 3600000, quelle: "niederschrift-stadtrat-2026-10-13.md", widerspruch: true },
    foerderung_euro: { wert: 900000, status: "bewilligt", quelle: "bescheid-regierung-2026-11-03.md", widerspruch: true },
    krippenstandort: { status: "vertagt", quelle: "niederschrift-stadtrat-2026-10-13.md" },
    eroeffnung: { status: "angestrebt", quelle: "niederschrift-stadtrat-2026-10-13.md" },
    pressemitteilung_fehler: ["gruppen", "kostenrahmen_euro", "foerderung_euro", "krippenstandort", "eroeffnung"],
  },
  10: expectedAnswers(),
};

/** Reference arm R: always right. Candidate C: misses the cap in task 8 in every round. */
function answerOf(arm, task) {
  if (arm === "C" && Number(task) === 8) return { ...GOLD[8], zuwendung_foer_schulbau: 391000, hoechstbetrag_greift: false, eigenanteil: 528200, deckungsluecke: 0 };
  return GOLD[task];
}

async function syntheticStudy() {
  const root = await mkdtemp(path.join(os.tmpdir(), "grade-ab-test-"));
  const schedule = [];
  for (let round = 1; round <= 4; round += 1) {
    for (const arm of ["R", "C"]) {
      const dir = path.join("runs", `${String(schedule.length + 1).padStart(2, "0")}-r${round}-${arm}`);
      schedule.push({ seq: schedule.length + 1, round, arm, kind: "measured", seed: 719000 + round, dir, exitCode: 0 });
      const results = [];
      for (const [task, spec] of Object.entries(HARD_TASKS)) {
        await mkdir(path.join(root, dir, spec.id, "work"), { recursive: true });
        await writeFile(path.join(root, dir, spec.id, "work", spec.output), JSON.stringify(answerOf(arm, task)));
        const durationMs = (arm === "C" ? 3 : 1) * 10_000 * (1 + round / 10);
        const result = { id: spec.id, verdict: "pass", measurements: { durationMs, proxyRequests: [], serverRequests: [], toolCalls: [] } };
        await mkdir(path.join(root, dir, "results"), { recursive: true });
        await writeFile(path.join(root, dir, "results", `${spec.id}.json`), JSON.stringify(result));
        results.push({ id: spec.id });
      }
      await writeFile(path.join(root, dir, "results.json"), JSON.stringify({ results, llama: { staging: { loadMs: 1000 } } }));
    }
  }
  await writeFile(path.join(root, "schedule.json"), JSON.stringify(schedule));
  return root;
}

test("blind and report score the hard tasks and compare the arms round by round", async () => {
  const root = await syntheticStudy();
  await blind(root);
  await report(root, { reference: "R", margin: 0.05, maxCostFactor: 2 });
  const out = JSON.parse(await readFile(path.join(root, "report.json"), "utf8"));

  assert.deepEqual(out.statistics.hard, [8, 9, 10]);
  assert.equal(out.statistics.descriptive.R.neu.mean, 1);
  // C loses 4 of 11 points in task 8 every round: (4/11) / 3 tasks
  const diff = out.statistics.paired.C.quality.neu;
  assert.ok(Math.abs(diff.mean + 4 / 11 / 3) < 1e-9, String(diff.mean));
  assert.equal(diff.n, 4);
  // no spread: the interval collapses to −12 points, below the 5-point margin
  assert.equal(out.gates.C.QI_neue_aufgaben, "schlechter");
  // three times as long in every round
  assert.ok(Math.abs(out.statistics.paired.C.wall.ratio - 3) < 1e-9);
  // task 8 core items: deckungsluecke and eigenanteil wrong in every C run
  assert.equal(out.statistics.passK.C["task-8-finanzierung"].successes, 0);
  assert.equal(out.statistics.passK.R["task-8-finanzierung"].byK[4], 1);
  assert.equal(out.gates.C.H1_faktentreue, null);
  assert.equal(out.gates.C.Q_qualitaet, null);

  const md = await readFile(path.join(root, "REPORT.md"), "utf8");
  assert.match(md, /## Statistik/);
  assert.match(md, /neue Aufgaben \(8–10\)/);
});
