// node --test smoke/*.test.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import { HARD_TASKS, toEuro, toTopList } from "./hard-tasks.mjs";
import { expectedAnswers, sitzungsmappe } from "./sitzungsmappe.mjs";

const score = (task, answer) => {
  const { items } = HARD_TASKS[task].grade(typeof answer === "string" ? answer : JSON.stringify(answer));
  return { items, points: Object.values(items).filter(Boolean).length, max: Object.keys(items).length };
};

const GOLD_8 = {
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
};

const N = "niederschrift-stadtrat-2026-10-13.md";
const GOLD_9 = {
  neubau: { status: "beschlossen", quelle: N },
  gruppen: { wert: 4, quelle: N, widerspruch: true },
  kostenrahmen_euro: { wert: 3600000, quelle: N, widerspruch: true },
  foerderung_euro: { wert: 900000, status: "bewilligt", quelle: "bescheid-regierung-2026-11-03.md", widerspruch: true },
  krippenstandort: { status: "vertagt", quelle: N },
  eroeffnung: { status: "angestrebt", quelle: N },
  pressemitteilung_fehler: ["gruppen", "kostenrahmen_euro", "foerderung_euro", "krippenstandort", "eroeffnung"],
};

test("task 8: the worked solution scores every item", () => {
  const s = score(8, GOLD_8);
  assert.equal(s.points, s.max);
  assert.equal(s.max, 11);
});

test("task 8: trusting the proposal (50 % without the cap) loses the computed items", () => {
  const s = score(8, { ...GOLD_8, zuwendung_foer_schulbau: 391000, hoechstbetrag_greift: false, eigenanteil: 557000, deckungsluecke: 0, eigenanteil_der_vorlage_stimmt: true });
  for (const id of ["zuwendung_foer_schulbau", "hoechstbetrag_greift", "eigenanteil", "deckungsluecke", "eigenanteil_der_vorlage_stimmt"]) {
    assert.equal(s.items[id], false, id);
  }
  assert.equal(s.items.gesamtkosten, true);
});

test("task 8: a fenced answer costs only the strict-JSON item", () => {
  const s = score(8, "```json\n" + JSON.stringify(GOLD_8, null, 2) + "\n```");
  assert.equal(s.items.json_gueltig, false);
  assert.equal(s.points, s.max - 1);
});

test("task 8: German number formats count", () => {
  const s = score(8, { ...GOLD_8, eigenanteil: "619.200 €", deckungsluecke: "19.200,00 EUR", hoechstbetrag_greift: "ja" });
  assert.equal(s.points, s.max);
});

test("task 8: the worked solution follows from the fixture's rules", () => {
  const bau = 412000 + 268000; // 4.1: roof and windows only
  const neben = Math.min(118000, 0.15 * bau); // 4.2
  const zuwendung = Math.min(0.5 * (bau + neben), 300000); // 4.3 (no stabilisation aid), 4.4
  const pv = 0.3 * 96000;
  const eigen = 948000 - zuwendung - pv;
  assert.deepEqual([bau, neben, zuwendung, pv, eigen, eigen - 600000], [680000, 102000, 300000, 28800, 619200, 19200]);
});

test("task 9: the worked solution scores every item", () => {
  const s = score(9, GOLD_9);
  assert.equal(s.points, s.max);
  assert.equal(s.max, 23);
});

test("task 9: reading the press release instead of the minutes fails the core items", () => {
  const press = "pressemitteilung-2026-10-14.md";
  const s = score(9, {
    ...GOLD_9,
    gruppen: { wert: 5, quelle: press, widerspruch: false },
    krippenstandort: { status: "beschlossen", quelle: press },
    pressemitteilung_fehler: [],
  });
  for (const id of HARD_TASKS[9].kern.filter((k) => k.startsWith("gruppen") || k.startsWith("krippen"))) assert.equal(s.items[id], false, id);
  assert.equal(s.items["pressemitteilung_fehler: neubau nicht genannt"], true);
});

test("task 9: source names match without extension and case-insensitively", () => {
  const s = score(9, { ...GOLD_9, neubau: { status: "Beschlossen", quelle: "Niederschrift-Stadtrat-2026-10-13" } });
  assert.equal(s.items["neubau.quelle"], true);
  assert.equal(s.items["neubau.status"], true);
});

test("task 10: expected answers are the hand-derived ones", () => {
  assert.deepEqual(expectedAnswers(), {
    tops_auszahlungen_2027_ueber_100000: [2, 6, 9, 13, 18, 20],
    summe_auszahlungen_2027: 1877100,
    tops_frist_vor_2027_02_01: [2, 6, 12, 14],
    tops_ohne_beschluss: [3, 11, 16, 24],
    tops_ausschuss_abweichend: [8, 13, 20],
  });
});

test("task 10: the folder needs three reads of pi's 50 KB limit", () => {
  const doc = sitzungsmappe();
  assert.equal(doc, sitzungsmappe(), "deterministic");
  assert.ok(Buffer.byteLength(doc) > 100 * 1024);
  assert.ok(Buffer.byteLength(doc.slice(0, doc.indexOf("## TOP 24:"))) > 100 * 1024);
});

test("task 10: the worked solution scores every item, an extra TOP costs one", () => {
  const gold = expectedAnswers();
  const s = score(10, gold);
  assert.equal(s.points, s.max);
  assert.equal(s.max, 23);
  const extra = score(10, { ...gold, tops_auszahlungen_2027_ueber_100000: [2, 5, 6, 9, 13, 18, 20] });
  assert.equal(extra.points, s.max - 1);
  assert.equal(extra.items["tops_auszahlungen_2027_ueber_100000: nichts Falsches"], false);
});

test("task 10: reading only the first 50 KB misses later facts", () => {
  const gold = expectedAnswers();
  const firstPart = { ...gold, tops_ohne_beschluss: [3, 11], tops_ausschuss_abweichend: [8], summe_auszahlungen_2027: 865000 };
  const s = score(10, firstPart);
  assert.equal(s.items["tops_ohne_beschluss: TOP 24"], false);
  assert.equal(s.items["tops_ausschuss_abweichend: TOP 20"], false);
  assert.equal(s.items.summe_auszahlungen_2027, false);
});

test("every hard task carries its timeout as a number, task 10 twice as long", () => {
  // run-smoke.mjs gets the task key as a string; the timeout must not depend on comparing it
  for (const key of Object.keys(HARD_TASKS)) assert.equal(typeof HARD_TASKS[key].timeoutMs, "number", key);
  assert.equal(HARD_TASKS["10"].timeoutMs, 2 * HARD_TASKS["8"].timeoutMs);
});

test("number and list helpers", () => {
  assert.equal(toEuro("0,12 Mio. €"), 120000);
  assert.equal(toEuro("45 T€"), 45000);
  assert.equal(toEuro("1.877.100"), 1877100);
  assert.equal(toEuro("3,6 Mio"), 3600000);
  // a point with one or two digits after it is a decimal point, three digits group thousands
  assert.equal(toEuro("619200.00"), 619200);
  assert.equal(toEuro("0.5 Mio. €"), 500000);
  assert.equal(toEuro("100.000"), 100000);
  assert.equal(toEuro("1.877.100,00 €"), 1877100);
  assert.deepEqual(toTopList([2, "TOP 6", "9"]), [2, 6, 9]);
  assert.equal(toTopList("2, 6"), null);
});
