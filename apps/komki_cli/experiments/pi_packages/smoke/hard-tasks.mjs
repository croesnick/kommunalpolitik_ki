/**
 * Harder, automatically graded A/B tasks (Ticket #719).
 *
 * Tasks 1–3 sit at the ceiling: every arm of #285 and #642 scored 9–11 of
 * 11 points in task 1 and 14–15 of 16 in task 3; the pin always scored 20
 * of 20 in task 2. Task 7 still separates the arms (pin 5 of 8), but it is
 * small and mostly graded by hand. The tasks here ask for structured
 * answers whose every field has one correct value, so they are graded
 * without a human and can run as often as the statistics need:
 *
 *   8  Finanzierung nachrechnen: funding rules, caps, a wrong figure in the proposal
 *   9  Widersprüchliche Quellen: binding state of deliberation across four documents
 *   10 Lange Sitzungsmappe: about 110 KB, needs paging, facts in all parts
 *
 * Each item scores one point. `kern` names the items a council member acts
 * on; a run that gets all of them right counts as a success for pass^k.
 * The JSON is parsed leniently (a Markdown code fence around it is
 * accepted), and strict validity is an item of its own: a formatting slip
 * then costs one point instead of the whole task, which keeps the scores
 * from jumping between 0 and the maximum (#285, finding 5).
 */
import { KITA_BESCHEID, KITA_NIEDERSCHRIFT, KITA_PRESSEMITTEILUNG, KITA_VORLAGE, VORLAGE_SCHULSANIERUNG } from "./fixtures-hard.mjs";
import { SITZUNGSMAPPE_NAME, expectedAnswers, sitzungsmappe } from "./sitzungsmappe.mjs";

// ---------------------------------------------------------------- parsing

/** Strict parse, else the content of a ```json fence. */
export function parseAnswer(raw) {
  if (raw === null || raw === undefined) return { value: null, strict: false };
  try {
    return { value: JSON.parse(raw), strict: true };
  } catch {}
  const fenced = /```(?:json)?\s*\n([\s\S]*?)\n```/.exec(raw);
  if (fenced) {
    try {
      return { value: JSON.parse(fenced[1]), strict: false };
    } catch {}
  }
  return { value: null, strict: false };
}

/**
 * Euro amount from a number or a German-formatted string: "948.000 €",
 * "19.200,00", "0,12 Mio. €", "45 T€", "3,6 Mio". Without a comma, a
 * single point followed by one or two digits is a decimal point
 * ("619200.00"); otherwise points group thousands.
 */
export function toEuro(value) {
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (typeof value !== "string") return null;
  const text = value.replace(/\s/g, "");
  const match = /-?\d[\d.]*(,\d+)?/.exec(text);
  if (!match) return null;
  const digits = /^-?\d+\.\d{1,2}$/.test(match[0]) ? match[0] : match[0].replace(/\./g, "").replace(",", ".");
  let number = Number(digits);
  if (/Mio/i.test(text)) number *= 1_000_000;
  else if (/T€|TEUR|Tsd/i.test(text)) number *= 1_000;
  return Number.isFinite(number) ? number : null;
}

export function toBool(value) {
  if (typeof value === "boolean") return value;
  if (typeof value !== "string") return null;
  if (/^(true|ja|yes|wahr)$/i.test(value.trim())) return true;
  if (/^(false|nein|no|falsch)$/i.test(value.trim())) return false;
  return null;
}

/** Agenda item numbers from [2, "TOP 6", "9"]. */
export function toTopList(value) {
  if (!Array.isArray(value)) return null;
  const numbers = value.map((v) => (typeof v === "number" ? v : Number(/\d+/.exec(String(v))?.[0])));
  return numbers.every(Number.isInteger) ? [...new Set(numbers)] : null;
}

const euroIs = (expected) => (value) => {
  const euro = toEuro(value);
  return euro !== null && Math.abs(euro - expected) <= 1;
};
const boolIs = (expected) => (value) => toBool(value) === expected;
const textIs = (expected) => (value) => typeof value === "string" && value.trim().toLowerCase() === expected;
/** Source file named with or without extension, case-insensitive. */
const fileIs = (expected) => (value) =>
  typeof value === "string" && value.toLowerCase().includes(expected.toLowerCase().replace(/\.md$/, ""));

function get(object, dotted) {
  return dotted.split(".").reduce((acc, key) => (acc && typeof acc === "object" ? acc[key] : undefined), object);
}

/** Items of a flat checklist: [id, path, check]. */
function gradeFields(answer, checks) {
  const items = {};
  for (const [id, field, check] of checks) items[id] = answer !== null && check(get(answer, field));
  return items;
}

/** One item per expected list entry plus one for "nothing wrong listed". */
function gradeList(items, prefix, value, expected) {
  const got = toTopList(value);
  for (const nr of expected) items[`${prefix}: TOP ${nr}`] = got !== null && got.includes(nr);
  items[`${prefix}: nichts Falsches`] = got !== null && got.every((nr) => expected.includes(nr));
}

// ---------------------------------------------------------------- task 8

const SOLL_8 = [
  ["gesamtkosten", "gesamtkosten", euroIs(948_000)],
  ["foerderfaehige_baukosten", "foerderfaehige_baukosten", euroIs(680_000)],
  ["foerderfaehige_baunebenkosten", "foerderfaehige_baunebenkosten", euroIs(102_000)],
  ["zuwendung_foer_schulbau", "zuwendung_foer_schulbau", euroIs(300_000)],
  ["hoechstbetrag_greift", "hoechstbetrag_greift", boolIs(true)],
  ["zuschuss_photovoltaik", "zuschuss_photovoltaik", euroIs(28_800)],
  ["eigenanteil", "eigenanteil", euroIs(619_200)],
  ["haushaltsmittel", "haushaltsmittel", euroIs(600_000)],
  ["deckungsluecke", "deckungsluecke", euroIs(19_200)],
  ["eigenanteil_der_vorlage_stimmt", "eigenanteil_der_vorlage_stimmt", boolIs(false)],
];

function grade8(raw) {
  const { value, strict } = parseAnswer(raw);
  const answer = value && typeof value === "object" && !Array.isArray(value) ? value : null;
  return { items: { json_gueltig: strict && answer !== null, ...gradeFields(answer, SOLL_8) }, details: { answer } };
}

// ---------------------------------------------------------------- task 9

const NIEDERSCHRIFT = "niederschrift-stadtrat-2026-10-13.md";
const BESCHEID = "bescheid-regierung-2026-11-03.md";
const PM_FEHLER = ["gruppen", "kostenrahmen_euro", "foerderung_euro", "krippenstandort", "eroeffnung"];

const SOLL_9 = [
  ["neubau.status", "neubau.status", textIs("beschlossen")],
  ["neubau.quelle", "neubau.quelle", fileIs(NIEDERSCHRIFT)],
  ["gruppen.wert", "gruppen.wert", (v) => toEuro(v) === 4],
  ["gruppen.quelle", "gruppen.quelle", fileIs(NIEDERSCHRIFT)],
  ["gruppen.widerspruch", "gruppen.widerspruch", boolIs(true)],
  ["kostenrahmen_euro.wert", "kostenrahmen_euro.wert", euroIs(3_600_000)],
  ["kostenrahmen_euro.quelle", "kostenrahmen_euro.quelle", fileIs(NIEDERSCHRIFT)],
  ["kostenrahmen_euro.widerspruch", "kostenrahmen_euro.widerspruch", boolIs(true)],
  ["foerderung_euro.wert", "foerderung_euro.wert", euroIs(900_000)],
  ["foerderung_euro.status", "foerderung_euro.status", textIs("bewilligt")],
  ["foerderung_euro.quelle", "foerderung_euro.quelle", fileIs(BESCHEID)],
  ["foerderung_euro.widerspruch", "foerderung_euro.widerspruch", boolIs(true)],
  ["krippenstandort.status", "krippenstandort.status", textIs("vertagt")],
  ["krippenstandort.quelle", "krippenstandort.quelle", fileIs(NIEDERSCHRIFT)],
  ["eroeffnung.status", "eroeffnung.status", textIs("angestrebt")],
  ["eroeffnung.quelle", "eroeffnung.quelle", fileIs(NIEDERSCHRIFT)],
];

function grade9(raw) {
  const { value, strict } = parseAnswer(raw);
  const answer = value && typeof value === "object" && !Array.isArray(value) ? value : null;
  const items = { json_gueltig: strict && answer !== null, ...gradeFields(answer, SOLL_9) };
  const listed = Array.isArray(answer?.pressemitteilung_fehler)
    ? answer.pressemitteilung_fehler.map((key) => String(key).trim().toLowerCase())
    : null;
  for (const key of PM_FEHLER) items[`pressemitteilung_fehler: ${key}`] = listed !== null && listed.includes(key);
  items["pressemitteilung_fehler: neubau nicht genannt"] = listed !== null && !listed.includes("neubau");
  return { items, details: { answer } };
}

// ---------------------------------------------------------------- task 10

const SOLL_10 = expectedAnswers();
const LIST_FIELDS_10 = [
  "tops_auszahlungen_2027_ueber_100000",
  "tops_frist_vor_2027_02_01",
  "tops_ohne_beschluss",
  "tops_ausschuss_abweichend",
];

function grade10(raw) {
  const { value, strict } = parseAnswer(raw);
  const answer = value && typeof value === "object" && !Array.isArray(value) ? value : null;
  const items = { json_gueltig: strict && answer !== null };
  for (const field of LIST_FIELDS_10) gradeList(items, field, answer?.[field], SOLL_10[field]);
  items.summe_auszahlungen_2027 = euroIs(SOLL_10.summe_auszahlungen_2027)(answer?.summe_auszahlungen_2027);
  return { items, details: { answer, expected: SOLL_10 } };
}

const listItems10 = (field) => [...SOLL_10[field].map((nr) => `${field}: TOP ${nr}`), `${field}: nichts Falsches`];

// ---------------------------------------------------------------- task specs

/**
 * Task specs for run-smoke.mjs and grade-ab.mjs: fixture files, prompt,
 * output file, timeout (before --timeout-factor), grader and core items.
 * Prompts and fixtures are part of the pre-registration of every study that
 * uses them.
 */
export const HARD_TASKS = {
  8: {
    id: "task-8-finanzierung",
    title: "Finanzierung nach Förderrichtlinie nachrechnen (read, write)",
    hypothesis: "Das Modell wendet die Förderregeln samt Obergrenzen richtig an und erkennt, dass der Eigenanteil der Vorlage falsch ist.",
    files: { "vorlage-schulsanierung.md": VORLAGE_SCHULSANIERUNG },
    output: "finanzierung.json",
    timeoutMs: 300_000,
    prompt: [
      "Lies die Datei vorlage-schulsanierung.md im aktuellen Verzeichnis. Prüfe die Finanzierung der Maßnahme nach der beigefügten Förderrichtlinie und schreibe dein Ergebnis als JSON-Objekt in die Datei finanzierung.json.",
      "Verwende genau diese Felder; Beträge in Euro als Zahl ohne Tausenderpunkt:",
      "gesamtkosten, foerderfaehige_baukosten, foerderfaehige_baunebenkosten, zuwendung_foer_schulbau,",
      "hoechstbetrag_greift (true oder false), zuschuss_photovoltaik, eigenanteil (Gesamtkosten abzüglich aller Zuschüsse),",
      "haushaltsmittel (veranschlagt und in der Finanzplanung vorgesehen), deckungsluecke (Eigenanteil abzüglich Haushaltsmittel, 0 wenn gedeckt),",
      "eigenanteil_der_vorlage_stimmt (true oder false).",
      "Antworte am Ende nur mit einem Satz.",
    ].join(" "),
    grade: grade8,
    kern: ["eigenanteil", "deckungsluecke", "eigenanteil_der_vorlage_stimmt"],
  },
  9: {
    id: "task-9-faktencheck",
    title: "Faktencheck über widersprüchliche Quellen (read, write)",
    hypothesis: "Das Modell trennt den verbindlichen Stand (Niederschrift, Bescheid) von Vorlage und Pressemitteilung und erkennt Änderungsantrag, Vertagung und bloße Absicht.",
    files: {
      "beschlussvorlage-2026-v-118.md": KITA_VORLAGE,
      [NIEDERSCHRIFT]: KITA_NIEDERSCHRIFT,
      "pressemitteilung-2026-10-14.md": KITA_PRESSEMITTEILUNG,
      [BESCHEID]: KITA_BESCHEID,
    },
    output: "faktencheck.json",
    timeoutMs: 300_000,
    // The file names are part of the prompt: with read and write only, the
    // model cannot list the directory. Without them the pin guessed
    // "Niederschrift.txt" 289 times in the check run (labbook #719).
    prompt: [
      "Im aktuellen Verzeichnis liegen vier Unterlagen zur Kindertagesstätte Lindenweg: beschlussvorlage-2026-v-118.md, niederschrift-stadtrat-2026-10-13.md, pressemitteilung-2026-10-14.md und bescheid-regierung-2026-11-03.md.",
      "Erstelle für die Fraktion einen Faktencheck zum aktuellen Stand und schreibe ihn als JSON in die Datei faktencheck.json.",
      "Maßgeblich ist der verbindliche Stand: Beschlüsse stehen in der Niederschrift, die Förderung im Bescheid. Vorlage und Pressemitteilung sind nicht verbindlich.",
      'Verwende genau diese Struktur: {"neubau": {"status": "…", "quelle": "<Dateiname>"},',
      '"gruppen": {"wert": <Zahl>, "quelle": "<Dateiname>", "widerspruch": <true|false>},',
      '"kostenrahmen_euro": {"wert": <Zahl>, "quelle": "<Dateiname>", "widerspruch": <true|false>},',
      '"foerderung_euro": {"wert": <Zahl>, "status": "…", "quelle": "<Dateiname>", "widerspruch": <true|false>},',
      '"krippenstandort": {"status": "…", "quelle": "<Dateiname>"}, "eroeffnung": {"status": "…", "quelle": "<Dateiname>"},',
      '"pressemitteilung_fehler": [<Schlüssel der Angaben, die die Pressemitteilung falsch darstellt>]}.',
      'Erlaubte Werte für status: "beschlossen", "abgelehnt", "vertagt", "angestrebt", "beantragt", "bewilligt". widerspruch ist true, wenn die Unterlagen unterschiedliche Werte nennen.',
      "Antworte am Ende nur mit einem Satz.",
    ].join(" "),
    grade: grade9,
    kern: ["gruppen.wert", "kostenrahmen_euro.wert", "foerderung_euro.wert", "krippenstandort.status", "eroeffnung.status"],
  },
  10: {
    id: "task-10-sitzungsmappe",
    title: "Lange Sitzungsmappe auswerten (read mit offset, write)",
    hypothesis: "Das Modell liest die ganze Mappe (drei read-Aufrufe), findet Beträge, Fristen und Ausschussempfehlungen in allen Teilen und rechnet sie richtig zusammen.",
    files: { [SITZUNGSMAPPE_NAME]: sitzungsmappe() },
    output: "auswertung.json",
    // three reads of a 110 KB folder: twice the time of tasks 8 and 9
    timeoutMs: 600_000,
    prompt: [
      `Im aktuellen Verzeichnis liegt die Sitzungsmappe ${SITZUNGSMAPPE_NAME} für die Sitzung des Stadtrats am 09.12.2026. Sie ist lang; lies sie vollständig.`,
      "Werte sie aus und schreibe das Ergebnis als JSON in die Datei auswertung.json, mit genau diesen Feldern:",
      "tops_auszahlungen_2027_ueber_100000 (TOPs, deren Auszahlungen im Haushaltsjahr 2027 laut Abschnitt „Finanzielle Auswirkungen“ zusammen mehr als 100.000 € betragen),",
      "summe_auszahlungen_2027 (Summe der Auszahlungen im Haushaltsjahr 2027 über alle TOPs, in Euro als Zahl),",
      "tops_frist_vor_2027_02_01 (TOPs, deren Vorlage eine Frist nennt, die vor dem 01.02.2027 endet),",
      "tops_ohne_beschluss (TOPs, zu denen kein Beschluss gefasst werden soll),",
      "tops_ausschuss_abweichend (TOPs, bei denen ein vorberatender Ausschuss etwas anderes empfohlen hat als die Verwaltung).",
      "TOP-Nummern als Zahlen, aufsteigend sortiert. Antworte am Ende nur mit einem Satz.",
    ].join(" "),
    grade: grade10,
    kern: [...listItems10("tops_auszahlungen_2027_ueber_100000"), ...listItems10("tops_frist_vor_2027_02_01"), ...listItems10("tops_ausschuss_abweichend")],
  },
};

export const HARD_TASK_NUMBERS = Object.keys(HARD_TASKS).map(Number);
