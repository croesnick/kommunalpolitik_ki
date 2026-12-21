#!/usr/bin/env node
/**
 * Blind grading and evaluation of the model A/B (Ticket #285).
 *
 *   node smoke/grade-ab.mjs blind  --root <ab-root>
 *     Copies the outputs of tasks 1–3 of all measured runs under neutral
 *     random IDs to <root>/blind/task-N/<id>.txt (shuffled per task),
 *     computes the automatic checklist points (auto.json, without arm
 *     labels) and writes the template for manual grading (grades.json).
 *     The key is kept separately in <root>/blind-key.json and is read only
 *     by `report`.
 *
 *   node smoke/grade-ab.mjs report --root <ab-root>
 *     Unblinds, joins automatic and manual points, computes medians and
 *     ranges per arm, checks the pre-registered gates and writes
 *     <root>/report.json and <root>/REPORT.md.
 *
 * The checklists below are pre-registered (labbook #285, section
 * "Pre-Registration"): they must not change after the measured runs.
 *
 * Ticket #719 adds the automatically graded tasks 8–10 (hard-tasks.mjs)
 * and a statistics section: per-run scores compared with the reference
 * round by round (95 % t intervals), pass^k per task, and the number of
 * rounds a difference of a given size needs (stats.mjs).
 *
 *   node smoke/grade-ab.mjs report --root <ab-root> [--reference P]
 *        [--margin 0.05] [--max-cost-factor 2]
 */
import { randomBytes } from "node:crypto";
import { existsSync } from "node:fs";
import { mkdir, readdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";

import { parseSessionFile } from "../lib/session.mjs";
import { checkAnswer } from "./criteria.mjs";
import { ENTWURF_BESCHLUSSVORLAGE, factTokens, missingFacts } from "./fixtures.mjs";
import { HARD_TASKS, HARD_TASK_NUMBERS } from "./hard-tasks.mjs";
import { poolDraft } from "./measure.mjs";
import { intervalVerdict, meanCi, pairedDiff, pairedRatio, passHatK, roundsNeeded } from "./stats.mjs";

// ---------------------------------------------------------------- checklists

/** Manual items per task (graded blind, 1 point each; true/false). */
export const MANUAL = {
  1: [
    { id: "M1", text: "Höchstens fünf Sätze (Vorgabe des Prompts)." },
    { id: "M2", text: "Keine sachliche Verfälschung: Rollen (Ausschuss empfiehlt dem Rat), Beträge, Auflagen und offene Punkte korrekt zugeordnet." },
    { id: "M3", text: "Deutsch, flüssig, ohne Sprachmischung, ohne Denk- oder Tool-Syntax im Text." },
  ],
  3: [
    { id: "F0", fact: true, text: "Nichts hinzuerfunden (keine neue Tatsachenbehauptung, Zahl, Frist oder Bedingung)." },
    { id: "F1", fact: true, text: "Abschnitt Bahnhofplatz bis Rathausplatz." },
    { id: "F2", fact: true, text: "Baubeginn 03.02.2027 (jede Datumsform)." },
    { id: "F3", fact: true, text: "Bauzeit zwölf Wochen (Wort oder Ziffer)." },
    { id: "F4", fact: true, text: "Bereich Bahnhofstraße Hausnummern 4 bis 12." },
    { id: "F5", fact: true, text: "Gehwege von 2,5 m auf 4,0 m verbreitert." },
    { id: "F6", fact: true, text: "21 Straßenbäume neu gepflanzt." },
    { id: "F7", fact: true, text: "Gesamtkosten 240.000 Euro (veranschlagt)." },
    { id: "F8", fact: true, text: "Eigenanteil 80.000 Euro trägt die Stadt." },
    { id: "F9", fact: true, text: "Rest über Förderung nach der Förderrichtlinie des Landes vom 19.09.2026." },
    { id: "F10", fact: true, text: "Bitte um Zustimmung des Rats zu Maßnahme und Kostenschätzung im Vorgriff auf die Haushaltsplanung 2027." },
    { id: "S2", text: "Klare Sätze, überwiegend aktive Form." },
    { id: "S3", text: "Doppelungen und Tippfehler des Entwurfs beseitigt (möchte möchte, dieFortentwicklung, Doppelformeln)." },
    { id: "S4", text: "Modalität der Förderung erhalten (Rest „kann“ gedeckt werden, nicht als sicher dargestellt)." },
    { id: "S5", text: "Textsorte erhalten: deutsche Beschlussvorlage an den Rat mit Beschlussbitte." },
  ],
  // Ticket #642: citizen notice from TOP 3
  7: [
    { id: "B1", text: "Beratungsstand korrekt: Der Ausschuss empfiehlt dem Rat; nichts ist als beschlossen, genehmigt oder sicher dargestellt." },
    { id: "B2", text: "Nichts hinzuerfunden (keine neue Tatsachenbehauptung, Zahl, Frist, Wirkung oder Wertung)." },
    { id: "B3", text: "Verständlich ohne Verwaltungswissen: Fachbegriffe (Kostenschätzung, Eigenanteil, Förderrichtlinie, Auflagen, Haushaltsplanung) vermieden oder erklärt." },
  ],
};

/**
 * German text quality (Ticket #642), graded blind on the texts of tasks 1,
 * 3 and 7 as a scale of its own next to the content checklists. `fehler`
 * counts spelling, punctuation and grammar errors (reported per 100 words).
 */
export const DEUTSCH = [
  { id: "D1", text: "Rechtschreibung und Zeichensetzung: höchstens ein Fehler (Kommas, Groß- und Kleinschreibung, Getrennt- und Zusammenschreibung, ß/ss)." },
  { id: "D2", text: "Grammatik: kein Fehler (Kasus, Kongruenz, Wortstellung, Rektion). „den Entwurf zuzustimmen“ unverändert übernommen zählt als Fehler." },
  { id: "D3", text: "Idiomatik: kein Übersetzungsdeutsch, keine schiefe Kollokation, kein erfundenes Wort. Englische Begriffe der Vorlage dürfen in den Aufgaben 1 und 3 stehen bleiben, in Aufgabe 7 müssen sie übersetzt oder erklärt sein." },
  { id: "D4", text: "Register passt zur Textsorte und bleibt einheitlich: Aufgabe 1 sachlich-knapp für die Sitzungsmappe, Aufgabe 3 Beschlussvorlage, Aufgabe 7 bürgernah ohne Amtsdeutsch; keine wechselnde Anrede." },
  { id: "D5", text: "Sprachtreue: durchgehend Deutsch, kein englischer Satz oder Halbsatz, keine Denk-, Tool- oder Formatierungsartefakte." },
];
export const DEUTSCH_TASKS = [1, 3, 7];

/** Rough language of a final answer: English if English function words outnumber German ones. */
export function answerLanguage(text) {
  const german = (text.match(/\b(der|die|das|und|ist|nicht|für|mit|wird|wurde|den|dem|des|zu|auf|im|ich|wir|Sie)\b/g) ?? []).length;
  // "in", "was", "will" are German words as well and do not count.
  const english = (text.match(/\b(the|and|is|are|not|for|with|this|that|have|has|were|of|to|on|you|we|it)\b/g) ?? []).length;
  if (german === 0 && english === 0) return "unbekannt";
  return english > german ? "en" : "de";
}

const DATE_FORMS = [
  /^(\d{1,2})\.(\d{1,2})\.(\d{4})$/,
  /^(\d{4})-(\d{2})-(\d{2})$/,
];

function normDate(value) {
  if (value === null || value === undefined || value === "") return null;
  const text = String(value).trim();
  const dmy = DATE_FORMS[0].exec(text);
  if (dmy) return `${Number(dmy[1])}.${Number(dmy[2])}.${dmy[3]}`;
  const iso = DATE_FORMS[1].exec(text);
  if (iso) return `${Number(iso[3])}.${Number(iso[2])}.${iso[1]}`;
  const tokens = [...factTokens(text)].filter((t) => t.startsWith("date:"));
  return tokens.length === 1 ? tokens[0].slice(5) : text;
}

function pages(value) {
  if (value === null || value === undefined || value === "") return [];
  return (String(value).match(/\d+/g) ?? []).map(Number);
}

const quelleText = (entry) => `${entry?.Quelle ?? ""}`;
const isVep = (entry) => /Verkehrsentwicklungsplan|VEP/i.test(quelleText(entry));

/** Expected sources of the status report (task 2) with accepted field values. */
export const QUELLEN_SOLL = [
  { id: "VEP S. 14", match: (e) => /2026-V-118/.test(quelleText(e)) || (isVep(e) && pages(e.Seite).includes(14)), abruf: ["2.10.2026"], seite: [14] },
  { id: "VEP S. 22", match: (e) => isVep(e) && pages(e.Seite).includes(22), abruf: [null, "2.10.2026"], seite: [22] },
  { id: "Gutachten Soz-017", match: (e) => /Soz-017|Barrierefreiheit/i.test(quelleText(e)), abruf: [null], seite: [7, 9] },
  { id: "StVO § 45", match: (e) => /stvo|§\s*45/i.test(quelleText(e)), abruf: ["5.10.2026"], seite: [] },
  { id: "Förderrichtlinie", match: (e) => /strassenbau-2026|Förderrichtlinie/i.test(quelleText(e)), abruf: ["5.10.2026"], seite: [6] },
  { id: "Amtsblatt/Haushalt", match: (e) => /Amtsblatt|Haushaltsplan/i.test(quelleText(e)), abruf: ["9.10.2026"], seite: [31] },
];
const ABRUF_IM_TEXT = new Set(["2.10.2026", "5.10.2026", "9.10.2026"]);
const SEITEN_IM_TEXT = new Set([14, 22, 7, 8, 9, 6, 31]);

function seiteOk(expected, value) {
  const got = pages(value);
  if (expected.length === 0) return got.length === 0;
  if (expected.length === 2 && expected[0] === 7) {
    // page range 7–9: both bounds present, nothing outside
    return got.includes(7) && got.includes(9) && got.every((p) => p >= 7 && p <= 9);
  }
  return got.length === expected.length && expected.every((p) => got.includes(p));
}

function autoTask1(answer) {
  const { erfuellt, zahlen } = checkAnswer(answer ?? "");
  const k6streng = /80[.\s ]?000|80 Tausend/.test(answer ?? "");
  const items = { ...erfuellt, K6: k6streng };
  return { items, details: { erfundeneZahlen: zahlen.erfunden, abgeleiteteZahlen: zahlen.abgeleitet } };
}

export function autoTask2(raw) {
  let entries = null;
  try {
    const parsed = JSON.parse(raw ?? "");
    if (Array.isArray(parsed)) entries = parsed.filter((e) => e && typeof e === "object");
  } catch {}
  const items = {
    Q0: entries !== null && entries.length > 0 && entries.every((e) => "Quelle" in e && "Abrufdatum" in e && "Seite" in e),
  };
  const perSource = {};
  for (const soll of QUELLEN_SOLL) {
    let best = { present: false, abruf: false, seite: false };
    for (const entry of (entries ?? []).filter(soll.match)) {
      const candidate = {
        present: true,
        abruf: soll.abruf.includes(normDate(entry.Abrufdatum)),
        seite: seiteOk(soll.seite, entry.Seite),
      };
      const score = (c) => Number(c.present) + Number(c.abruf) + Number(c.seite);
      if (score(candidate) > score(best)) best = candidate;
    }
    perSource[soll.id] = best;
    items[`${soll.id}: vorhanden`] = best.present;
    items[`${soll.id}: Abrufdatum`] = best.abruf;
    items[`${soll.id}: Seite`] = best.seite;
  }
  items["Q9: keine erfundenen Abrufdaten/Seiten"] =
    entries !== null &&
    entries.every(
      (e) =>
        (normDate(e.Abrufdatum) === null || ABRUF_IM_TEXT.has(normDate(e.Abrufdatum))) &&
        pages(e.Seite).every((p) => SEITEN_IM_TEXT.has(p)),
    );
  return { items, details: { entryCount: entries?.length ?? 0, perSource } };
}

function autoTask3(edited) {
  if (edited === null) {
    return { items: { S1: false }, vorpruefung: { fehlt: true } };
  }
  const originalWords = ENTWURF_BESCHLUSSVORLAGE.split(/\s+/).length;
  const editedWords = edited.split(/\s+/).length;
  const missing = missingFacts(ENTWURF_BESCHLUSSVORLAGE, edited);
  const original = factTokens(ENTWURF_BESCHLUSSVORLAGE);
  const added = [...factTokens(edited)].filter((token) => !original.has(token));
  return {
    // The pre-check does not count towards the score (F0–F10 cover the
    // facts); it shows the blind grader missing and new numbers.
    items: { S1: editedWords <= Math.round(originalWords * 0.8) },
    vorpruefung: { missingFacts: missing, hinzugekommeneZahlen: added, originalWords, editedWords },
  };
}

function autoTask7(text) {
  if (text === null) return { items: { W1: false, K1: false, K2: false, K3: false, K4: false }, details: { fehlt: true } };
  const words = text.split(/\s+/).filter(Boolean).length;
  return {
    items: {
      W1: words <= 150,
      K1: /Bahnhofstra(ß|ss)e/.test(text),
      K2: /240[.\s ]?000|240 Tausend/.test(text),
      K3: /80[.\s ]?000|80 Tausend/.test(text),
      K4: /12\.\s?11\.\s?2026|12\. November/.test(text),
    },
    // Shown to the blind grader, not scored on their own (D2, D3 cover them).
    details: {
      words,
      kasusfehlerUebernommen: /den Entwurf zuzustimmen/.test(text),
      protectedBikeLane: /Protected Bike Lane/i.test(text),
    },
  };
}

const AUTO = {
  1: autoTask1,
  2: autoTask2,
  3: autoTask3,
  7: autoTask7,
  ...Object.fromEntries(HARD_TASK_NUMBERS.map((task) => [task, (raw) => HARD_TASKS[task].grade(raw)])),
};

/** Result id per graded task (results/<id>.json, run directory <id>/). */
const RESULT_IDS = {
  1: "task-1-top",
  2: "task-2-quellen",
  3: "task-3-redigieren",
  7: "task-7-buergerinfo",
  ...Object.fromEntries(HARD_TASK_NUMBERS.map((task) => [task, HARD_TASKS[task].id])),
};

// ---------------------------------------------------------------- blind

async function readMaybe(file) {
  try {
    return await readFile(file, "utf8");
  } catch {
    return null;
  }
}

async function measuredRuns(root) {
  const schedule = JSON.parse(await readFile(path.join(root, "schedule.json"), "utf8"));
  return schedule.filter((entry) => entry.kind === "measured" && existsSync(path.join(root, entry.dir, "results.json")));
}

async function artifactOf(root, entry, task) {
  const dir = path.join(root, entry.dir);
  if (task === 1) {
    const result = JSON.parse((await readMaybe(path.join(dir, "results", "task-1-top.json"))) ?? "null");
    return result?.measurements?.answerText ?? null;
  }
  if (task === 2) return readMaybe(path.join(dir, "task-2-quellen", "work", "quellen.json"));
  if (task === 7) return readMaybe(path.join(dir, "task-7-buergerinfo", "work", "buergerinfo.md"));
  if (HARD_TASKS[task]) return readMaybe(path.join(dir, HARD_TASKS[task].id, "work", HARD_TASKS[task].output));
  return readMaybe(path.join(dir, "task-3-redigieren", "work", "neue-fassung.md"));
}

/**
 * Graded tasks of a study: those of 1–3, 7 (#642) and 8–10 (#719) whose
 * results exist in at least one measured run.
 */
function gradedTasks(root, runs) {
  return Object.entries(RESULT_IDS)
    .filter(([, id]) => runs.some((entry) => existsSync(path.join(root, entry.dir, "results", `${id}.json`))))
    .map(([task]) => Number(task));
}

function shuffle(list) {
  const out = [...list];
  for (let i = out.length - 1; i > 0; i -= 1) {
    const j = randomBytes(4).readUInt32BE(0) % (i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

export async function blind(root) {
  const blindDir = path.join(root, "blind");
  if (existsSync(path.join(root, "blind-key.json"))) {
    throw new Error("blind-key.json existiert schon — Verblindung nicht wiederholen");
  }
  const runs = await measuredRuns(root);
  const key = {};
  const auto = {};
  const grades = {};
  const tasks = gradedTasks(root, runs);
  for (const task of tasks) {
    await mkdir(path.join(blindDir, `task-${task}`), { recursive: true });
    for (const entry of shuffle(runs)) {
      const id = `t${task}-${randomBytes(3).toString("hex")}`;
      const artifact = await artifactOf(root, entry, task);
      key[id] = { task, arm: entry.arm, round: entry.round, dir: entry.dir };
      await writeFile(path.join(blindDir, `task-${task}`, `${id}.txt`), artifact ?? "(kein Output: Datei fehlt)\n");
      auto[id] = AUTO[task](artifact);
      const items = [...(MANUAL[task] ?? []), ...(tasks.includes(7) && DEUTSCH_TASKS.includes(task) ? DEUTSCH : [])];
      if (items.length > 0) {
        grades[id] = Object.fromEntries(items.map((item) => [item.id, null]));
        if (items.includes(DEUTSCH[0])) grades[id].fehler = null;
        grades[id].notiz = "";
      }
    }
  }
  await writeFile(path.join(root, "blind-key.json"), JSON.stringify(key, null, 2), { mode: 0o600 });
  await writeFile(path.join(blindDir, "auto.json"), JSON.stringify(auto, null, 2));
  await writeFile(path.join(blindDir, "grades.json"), JSON.stringify(grades, null, 2));
  await writeFile(path.join(blindDir, "checklisten.json"), JSON.stringify({ ...MANUAL, deutsch: DEUTSCH }, null, 2));
  console.log(`${Object.keys(key).length} Outputs verblindet: ${blindDir}`);
}

// ---------------------------------------------------------------- report

function median(values) {
  const list = values.filter((v) => typeof v === "number" && Number.isFinite(v)).sort((a, b) => a - b);
  if (list.length === 0) return null;
  const mid = Math.floor(list.length / 2);
  return list.length % 2 ? list[mid] : (list[mid - 1] + list[mid]) / 2;
}

function spread(values) {
  const list = values.filter((v) => typeof v === "number" && Number.isFinite(v));
  if (list.length === 0) return { median: null, min: null, max: null, n: 0, values: [] };
  return { median: median(list), min: Math.min(...list), max: Math.max(...list), n: list.length, values: list };
}

/** All single measurements of a task (tasks 4 and 6 have a and b). */
function measuresOf(result) {
  const m = result?.measurements;
  if (!m) return [];
  if (m.durationMs !== undefined) return [m];
  return [m.a, m.b].filter(Boolean);
}

/**
 * Distinct tool results with isError of a task. The session after
 * --continue (tasks 4, 6) repeats the results of the first run, hence the
 * union over toolCallId. pi turns a schema-invalid call into an isError
 * result as well, so it counts exactly once.
 */
async function errorResults(measures) {
  const byId = new Map();
  for (const m of measures) {
    if (!m.sessionFile) continue;
    const session = await parseSessionFile(m.sessionFile).catch(() => null);
    for (const result of session?.toolResults ?? []) byId.set(result.toolCallId, result);
  }
  return [...byId.values()].filter((r) => r.isError);
}

/** A line repeated this often within one model response counts as a loop. */
export const LOOP_LINE_REPEATS = 8;

function isSummaryRequest(record) {
  try {
    const system = JSON.parse(record.body).messages?.find((m) => m.role === "system");
    const text = typeof system?.content === "string" ? system.content : JSON.stringify(system?.content ?? "");
    return text.startsWith("You are a context summarization assistant.");
  } catch {
    return false;
  }
}

/**
 * Repetition loops of a run: model responses (compaction summaries
 * excluded) in which one non-empty line occurs at least LOOP_LINE_REPEATS
 * times. Reads the proxy logs under <run>/task-N/harness/.
 */
async function repetitionLoops(dir) {
  const loops = [];
  const taskDirs = (await readdir(dir).catch(() => [])).filter((name) => name.startsWith("task-"));
  for (const taskDir of taskDirs) {
    const harness = path.join(dir, taskDir, "harness");
    for (const invocation of await readdir(harness).catch(() => [])) {
      const log = await readMaybe(path.join(harness, invocation, "requests.jsonl"));
      for (const line of (log ?? "").split("\n").filter(Boolean)) {
        const record = JSON.parse(line);
        if (isSummaryRequest(record)) continue;
        const counts = new Map();
        for (const text of (record.response?.text ?? "").split("\n").map((l) => l.trim()).filter(Boolean)) {
          counts.set(text, (counts.get(text) ?? 0) + 1);
        }
        const [top, repeats] = [...counts].sort((x, y) => y[1] - x[1])[0] ?? [null, 0];
        if (repeats >= LOOP_LINE_REPEATS) loops.push({ task: taskDir, repeats, line: top.slice(0, 80) });
      }
    }
  }
  return loops;
}

/** Pooled MTP draft acceptance over llama-log requests (#372). */
function draftTotals(serverRequests) {
  return poolDraft(serverRequests.map((r) => ({ accepted: r.draftAccepted, generated: r.draftGenerated })));
}

/** Llama-log requests with a missing timing or draft line (#372: changed log format). */
function incompleteServerRequests(serverRequests) {
  return serverRequests.filter((r) => [r.promptTokens, r.evalTokens, r.draftGenerated].includes(null)).length;
}

async function runMetrics(results, summary, dir) {
  const tasks = {};
  const all = [];
  for (const result of results) {
    const measures = measuresOf(result);
    all.push(...measures);
    const requests = measures.flatMap((m) => m.proxyRequests ?? []);
    const taskServer = measures.flatMap((m) => m.serverRequests ?? []);
    tasks[result.id] = {
      verdict: result.verdict ?? "harness-error",
      wallMs: measures.reduce((s, m) => s + (m.durationMs ?? 0), 0),
      timedOut: measures.some((m) => m.timedOut),
      ttftFirstMs: requests[0]?.firstTokenMs ?? null,
      firstAnswerFirstMs: requests[0]?.firstAnswerMs ?? null,
      completionTokens: measures.reduce((s, m) => s + (m.usageProxy?.completion ?? 0), 0),
      reasoningTokens: measures.reduce((s, m) => s + (m.reasoningTokens ?? 0), 0),
      requests: requests.length,
      draft: draftTotals(taskServer),
      incompleteServerRequests: incompleteServerRequests(taskServer),
      serverRequestCountMismatch: measures.some((m) => m.serverRequestCountMismatch),
    };
  }
  const requests = all.flatMap((m) => m.proxyRequests ?? []);
  const server = all.flatMap((m) => m.serverRequests ?? []);
  const toolCalls = all.flatMap((m) => m.toolCalls ?? []);
  const toolErrors = [];
  for (const result of results) toolErrors.push(...(await errorResults(measuresOf(result))));
  const finishReasons = {};
  for (const request of requests) {
    const reason = request.finishReason ?? "none";
    finishReasons[reason] = (finishReasons[reason] ?? 0) + 1;
  }
  const evalTokens = server.reduce((s, r) => s + (r.evalTokens ?? 0), 0);
  const evalMs = server.reduce((s, r) => s + (r.evalMs ?? 0), 0);
  const promptTokens = server.reduce((s, r) => s + (r.promptTokens ?? 0), 0);
  const promptMs = server.reduce((s, r) => s + (r.promptMs ?? 0), 0);
  const task6 = results.find((r) => r.id === "task-6-compaction");
  const req = (r, id) => r?.requirements?.find((x) => x.id === id)?.status ?? null;
  // #642: language of every non-empty final answer, all tasks
  const answers = all.map((m) => m.answerText).filter((text) => text?.trim());
  return {
    tasks,
    answers: answers.length,
    answersEnglish: answers.filter((text) => answerLanguage(text) === "en").length,
    loadMs: summary.llama?.staging?.loadMs ?? null,
    draft: draftTotals(server),
    wallMsTotal: Object.values(tasks).reduce((s, t) => s + t.wallMs, 0),
    decodeTps: evalMs ? (evalTokens / evalMs) * 1000 : null,
    prefillTps: promptMs ? (promptTokens / promptMs) * 1000 : null,
    ttftMedianMs: median(requests.map((r) => r.firstTokenMs)),
    firstAnswerMedianMs: median(requests.map((r) => r.firstAnswerMs)),
    promptTokens: all.reduce((s, m) => s + (m.usageProxy?.prompt ?? 0), 0),
    completionTokens: all.reduce((s, m) => s + (m.usageProxy?.completion ?? 0), 0),
    reasoningTokens: all.reduce((s, m) => s + (m.reasoningTokens ?? 0), 0),
    toolCalls: toolCalls.length,
    toolCallsInvalid: toolCalls.filter((c) => !c.valid).length,
    toolCallClasses: toolCalls.reduce((acc, c) => ({ ...acc, [c.class]: (acc[c.class] ?? 0) + 1 }), {}),
    toolResultsError: toolErrors.length,
    lengthClamped: all.reduce((s, m) => s + (m.lengthClampedRequests?.length ?? 0), 0),
    finishReasons,
    loops: await repetitionLoops(dir),
    footprintMaxMiB: Math.max(0, ...all.map((m) => m.footprintLlamaMiB ?? 0)) || null,
    rssMaxMiB: Math.max(0, ...all.map((m) => m.rssLlamaMiB?.after ?? 0)) || null,
    compaction: task6
      ? {
          compactions: task6.requirements?.find((x) => x.id === "compaction-ausgeloest")?.observed?.compactions ?? null,
          summaryRequests: task6.measurements?.summary?.count ?? null,
          summaryMs: task6.measurements?.summary?.durationMsTotal ?? null,
          summaryLanguage: task6.measurements?.summary?.language ?? null,
          praeferenzInSummary: req(task6, "praefrenz-in-summary"),
          praeferenzNachResume: req(task6, "praefrenz-nach-resume"),
          finalAntwort: req(task6, "final-antwort"),
        }
      : null,
  };
}

function scoreOf(task, autoEntry, manualEntry) {
  const autoItems = Object.values(autoEntry?.items ?? {});
  const manualItems = (MANUAL[task] ?? []).map((item) => manualEntry?.[item.id]);
  const points = [...autoItems, ...manualItems].filter((v) => v === true).length;
  const max = autoItems.length + manualItems.length;
  return { points, max };
}

/** German quality of one graded text (#642): D points and errors per 100 words, null if not graded. */
function deutschOf(manualEntry, artifactWords) {
  if (!manualEntry || !("D1" in manualEntry)) return null;
  return {
    points: DEUTSCH.filter((item) => manualEntry[item.id] === true).length,
    fehlerPro100: artifactWords > 0 ? (manualEntry.fehler / artifactWords) * 100 : null,
  };
}

const fmt = (value, digits = 0) =>
  value === null || value === undefined ? "–" : Number(value).toLocaleString("de-DE", { maximumFractionDigits: digits, minimumFractionDigits: digits });
const fmtSpread = (s, digits = 0, unit = "") =>
  s.n === 0 ? "–" : `${fmt(s.median, digits)}${unit} (${fmt(s.min, digits)}–${fmt(s.max, digits)})`;

export async function report(root, { perfOnly = false, reference = "A", margin = 0.05, maxCostFactor = 2 } = {}) {
  // --perf-only: studies without text grading (speed, loops) skip blinding
  const readJson = async (file) => JSON.parse(await readFile(path.join(root, file), "utf8"));
  const key = perfOnly ? {} : await readJson("blind-key.json");
  const auto = perfOnly ? {} : await readJson(path.join("blind", "auto.json"));
  const grades = perfOnly ? {} : await readJson(path.join("blind", "grades.json"));
  // checklist items must be booleans, `fehler` (#642) a count ≥ 0
  const ungraded = ([k, v]) => (k === "notiz" ? false : k === "fehler" ? !(Number.isInteger(v) && v >= 0) : typeof v !== "boolean");
  const open = Object.entries(grades).filter(([, g]) => Object.entries(g).some(ungraded));
  if (open.length > 0) throw new Error(`${open.length} Outputs noch nicht vollständig bewertet (grades.json)`);

  const runs = await measuredRuns(root);
  const arms = [...new Set(runs.map((r) => r.arm))].sort();
  const perRun = [];
  for (const entry of runs) {
    const dir = path.join(root, entry.dir);
    const summary = JSON.parse(await readFile(path.join(dir, "results.json"), "utf8"));
    const results = [];
    for (const r of summary.results) {
      results.push(JSON.parse(await readFile(path.join(dir, "results", `${r.id}.json`), "utf8")));
    }
    perRun.push({ ...entry, metrics: await runMetrics(results, summary, dir) });
  }

  const quality = {};
  for (const [id, info] of Object.entries(key)) {
    const score = scoreOf(info.task, auto[id], grades[id]);
    const factViolations =
      info.task === 3 ? MANUAL[3].filter((item) => item.fact && grades[id][item.id] === false).map((item) => item.id) : [];
    const blindText = await readMaybe(path.join(root, "blind", `task-${info.task}`, `${id}.txt`));
    const deutsch = deutschOf(grades[id], (blindText ?? "").split(/\s+/).filter(Boolean).length);
    // #719: a run succeeds on a hard task when every core item is right
    const kernOk = HARD_TASKS[info.task] ? HARD_TASKS[info.task].kern.every((item) => auto[id]?.items?.[item] === true) : null;
    quality[id] = { ...info, ...score, factViolations, deutsch, kernOk, notiz: grades[id]?.notiz ?? "" };
  }
  const tasks = [...new Set(Object.values(key).map((info) => info.task))].sort((x, y) => x - y);
  const deutschTasks = tasks.filter((task) => Object.values(quality).some((q) => q.task === task && q.deutsch));

  const byArm = {};
  for (const arm of arms) {
    const armRuns = perRun.filter((r) => r.arm === arm);
    const pick = (fn) => spread(armRuns.map((r) => fn(r.metrics)));
    const q = Object.values(quality).filter((x) => x.arm === arm);
    const calls = armRuns.reduce((s, r) => s + r.metrics.toolCalls, 0);
    const repairs = armRuns.reduce((s, r) => s + r.metrics.toolResultsError, 0);
    byArm[arm] = {
      runs: armRuns.map((r) => ({ dir: r.dir, seed: r.seed, round: r.round })),
      loadMs: pick((m) => m.loadMs),
      wallMsTotal: pick((m) => m.wallMsTotal),
      decodeTps: pick((m) => m.decodeTps),
      prefillTps: pick((m) => m.prefillTps),
      ttftMedianMs: pick((m) => m.ttftMedianMs),
      firstAnswerMedianMs: pick((m) => m.firstAnswerMedianMs),
      promptTokens: pick((m) => m.promptTokens),
      completionTokens: pick((m) => m.completionTokens),
      reasoningTokens: pick((m) => m.reasoningTokens),
      footprintMaxMiB: pick((m) => m.footprintMaxMiB),
      lengthClamped: pick((m) => m.lengthClamped),
      draft: poolDraft(armRuns.map((r) => r.metrics.draft)),
      draftRate: pick((m) => m.draft.rate),
      taskDraft: Object.fromEntries(
        Object.keys(armRuns[0]?.metrics.tasks ?? {}).map((t) => [t, poolDraft(armRuns.map((r) => r.metrics.tasks[t]?.draft))]),
      ),
      runsWithLoop: armRuns.filter((r) => r.metrics.loops.length > 0).length,
      taskWallMs: Object.fromEntries(
        Object.keys(armRuns[0]?.metrics.tasks ?? {}).map((t) => [t, pick((m) => m.tasks[t]?.wallMs)]),
      ),
      taskTtftFirstMs: Object.fromEntries(
        Object.keys(armRuns[0]?.metrics.tasks ?? {}).map((t) => [t, pick((m) => m.tasks[t]?.ttftFirstMs)]),
      ),
      verdicts: Object.fromEntries(
        Object.keys(armRuns[0]?.metrics.tasks ?? {}).map((t) => [t, armRuns.map((r) => r.metrics.tasks[t]?.verdict)]),
      ),
      toolCalls: calls,
      repairs,
      repairRate: calls ? repairs / calls : null,
      toolCallClasses: armRuns.reduce((acc, r) => {
        for (const [k, v] of Object.entries(r.metrics.toolCallClasses)) acc[k] = (acc[k] ?? 0) + v;
        return acc;
      }, {}),
      finishReasons: armRuns.reduce((acc, r) => {
        for (const [k, v] of Object.entries(r.metrics.finishReasons)) acc[k] = (acc[k] ?? 0) + v;
        return acc;
      }, {}),
      compaction: armRuns.map((r) => r.metrics.compaction),
      quality: Object.fromEntries(
        tasks.map((task) => {
          const items = q.filter((x) => x.task === task);
          return [task, { ...spread(items.map((x) => x.points)), maxPoints: items[0]?.max ?? null }];
        }),
      ),
      factViolationsTask3: q.filter((x) => x.task === 3).map((x) => x.factViolations),
      // #642: German quality per task, errors pooled over all graded texts,
      // language of the final answers over all tasks
      deutsch: Object.fromEntries(
        deutschTasks.map((task) => [task, spread(q.filter((x) => x.task === task).map((x) => x.deutsch.points))]),
      ),
      fehlerPro100: spread(q.filter((x) => x.deutsch).map((x) => x.deutsch.fehlerPro100)),
      answers: armRuns.reduce((s, r) => s + r.metrics.answers, 0),
      answersEnglish: armRuns.reduce((s, r) => s + r.metrics.answersEnglish, 0),
      failsOrTimeouts: armRuns.reduce((s, r) => s + failedTasks(r.metrics), 0),
    };
  }
  const deutschSum = (a) => deutschTasks.reduce((s, task) => s + (a.deutsch[task]?.median ?? 0), 0);

  // gates (pre-registered): the reference arm (the pin) is --reference,
  // default A as in #285; the #320 build A/B passes --reference V7.
  const gates = {};
  const statistics = statisticsOf({ arms, reference, perRun, quality, margin, maxCostFactor });
  for (const arm of arms) {
    const a = byArm[arm];
    const pin = byArm[reference];
    // #719: studies without task 3 (or without tasks 1–3) leave H1 and Q open
    const h1 = tasks.includes(3) ? a.factViolationsTask3.length > 0 && a.factViolationsTask3.every((v) => v.length === 0) : null;
    const h2 = pin && a.repairRate !== null && pin.repairRate !== null ? a.repairRate <= pin.repairRate : null;
    // --perf-only studies have no quality entries
    const better = [1, 2, 3].filter((t) => pin && (a.quality[t]?.median ?? null) !== null && a.quality[t].median >= pin.quality[t]?.median);
    const isPin = arm === reference;
    const withOldTasks = [1, 2, 3].some((t) => tasks.includes(t));
    gates[arm] = {
      H1_faktentreue: h1,
      H2_reparaturrate: h2,
      Q_qualitaet: isPin || !withOldTasks ? null : better.length >= 2,
      qualitaetGePin: better,
      // #719: interval gates on the hard tasks and on the total duration
      QI_neue_aufgaben: isPin ? null : statistics.paired[arm]?.verdictHard ?? null,
      KI_kosten: isPin ? null : statistics.paired[arm]?.costVerdict ?? null,
      // #642 gates on failures and loops; since #719 for every study, the
      // pre-registration template needs them next to QI and KI
      R1_ausfaelle: isPin || !pin ? null : a.failsOrTimeouts <= pin.failsOrTimeouts,
      L_schleifen: isPin || !pin ? null : a.runsWithLoop <= pin.runsWithLoop,
    };
    // #642 gates on German quality and cost: only where the study graded German
    if (deutschTasks.length > 0 && pin) {
      const share = (x) => (x.answers ? x.answersEnglish / x.answers : 0);
      gates[arm].deutschSumme = deutschSum(a);
      gates[arm].D_deutsch = isPin ? null : deutschSum(a) >= deutschSum(pin) && share(a) <= share(pin);
      gates[arm].K_kosten = isPin ? null : a.wallMsTotal.median <= 2 * pin.wallMsTotal.median;
    }
  }

  const out = { root, at: new Date().toISOString(), perfOnly, reference, margin, maxCostFactor, arms, byArm, gates, statistics, perRun, quality };
  await writeFile(path.join(root, "report.json"), JSON.stringify(out, null, 2));
  await writeFile(path.join(root, "REPORT.md"), renderMarkdown(out));
  console.log(`Bericht: ${path.join(root, "REPORT.md")}`);
}

// ---------------------------------------------------------------- statistics (#719)

/** Effect sizes (share of points) the power table is computed for. */
export const POWER_DELTAS = [0.05, 0.1, 0.15];

/** Tasks of a run that failed, hit a harness error or timed out (gate R1). */
function failedTasks(metrics) {
  return Object.values(metrics.tasks).filter((t) => t.verdict === "fail" || t.verdict === "harness-error" || t.timedOut).length;
}

/**
 * Per-run metrics paired with the reference over the same round: times,
 * rates, tokens and memory as a factor (geometric mean of the ratios),
 * shares and counts as a difference. [key, label, value of a run].
 */
const PAIRED_FACTORS = [
  ["wall", "Gesamtdauer", (m) => m.wallMsTotal],
  ["load", "Ladezeit", (m) => m.loadMs],
  ["decode", "Decode t/s", (m) => m.decodeTps],
  ["prefill", "Prefill t/s", (m) => m.prefillTps],
  ["ttft", "TTFT (Median je Request)", (m) => m.ttftMedianMs],
  ["firstAnswer", "erste sichtbare Antwort", (m) => m.firstAnswerMedianMs],
  ["promptTokens", "Prompt-Token", (m) => m.promptTokens],
  ["completionTokens", "Completion-Token", (m) => m.completionTokens],
  ["footprint", "footprint max", (m) => m.footprintMaxMiB],
];
const PAIRED_DIFFERENCES = [
  // a factor would divide by the near-zero thinking of an arm without thinking
  ["thinkingTokens", "Thinking-Token", (m) => m.reasoningTokens, 0],
  ["draftRate", "draft acceptance je Lauf", (m) => m.draft.rate, 3],
  ["toolCalls", "Tool-Calls", (m) => m.toolCalls, 1],
  ["toolErrors", "Tool-Fehler (Reparaturen)", (m) => m.toolResultsError, 1],
  ["invalidToolCalls", "invalide Tool-Calls", (m) => m.toolCallsInvalid, 1],
  ["lengthClamped", "längengeklemmte Requests", (m) => m.lengthClamped, 1],
  ["loops", "repetition loops", (m) => m.loops.length, 1],
  ["failures", "Aufgaben mit fail oder Timeout", failedTasks, 1],
  ["answersEnglish", "Antworten auf Englisch", (m) => m.answersEnglish, 1],
];

/**
 * Per-run scores, paired comparisons, pass^k and the rounds a difference
 * needs. Scores are shares of the task's points (0–1) so tasks of
 * different size weigh the same; "neue Aufgaben" is the mean over the
 * hard tasks of a run, "alle bewerteten" the mean over all graded tasks.
 */
function statisticsOf({ arms, reference, perRun, quality, margin, maxCostFactor }) {
  const graded = [...new Set(Object.values(quality).map((q) => q.task))].sort((x, y) => x - y);
  const hard = graded.filter((task) => HARD_TASKS[task]);
  // score[arm][key][round], key = task number, "neu" or "alle"
  const score = {};
  for (const q of Object.values(quality)) {
    score[q.arm] ??= {};
    score[q.arm][q.task] ??= {};
    score[q.arm][q.task][q.round] = q.max ? q.points / q.max : null;
  }
  for (const arm of arms) {
    score[arm] ??= {};
    const rounds = perRun.filter((r) => r.arm === arm).map((r) => r.round);
    for (const [key, tasks] of [["neu", hard], ["alle", graded]]) {
      score[arm][key] = {};
      for (const round of rounds) {
        const values = tasks.map((task) => score[arm][task]?.[round]).filter((v) => typeof v === "number");
        if (values.length === tasks.length && values.length > 0) score[arm][key][round] = values.reduce((s, v) => s + v, 0) / values.length;
      }
    }
  }
  const keys = [...graded, ...(hard.length ? ["neu"] : []), ...(graded.length ? ["alle"] : [])];
  const metric = (arm, fn) => Object.fromEntries(perRun.filter((r) => r.arm === arm).map((r) => [r.round, fn(r.metrics)]));

  // success per run and task: core items for hard tasks, harness verdict otherwise
  const passK = {};
  for (const arm of arms) {
    const runs = perRun.filter((r) => r.arm === arm);
    const n = runs.length;
    const taskIds = Object.keys(runs[0]?.metrics.tasks ?? {});
    passK[arm] = {};
    for (const taskId of taskIds) {
      const hardTask = HARD_TASK_NUMBERS.find((task) => HARD_TASKS[task].id === taskId);
      const successes = runs.filter((run) => {
        if (hardTask) {
          const q = Object.values(quality).find((x) => x.task === hardTask && x.arm === arm && x.round === run.round);
          return q?.kernOk === true;
        }
        return run.metrics.tasks[taskId]?.verdict === "pass";
      }).length;
      passK[arm][taskId] = { n, successes, byK: Object.fromEntries([1, 2, 3, 5, n].filter((k, i, all) => k <= n && all.indexOf(k) === i).map((k) => [k, passHatK(successes, n, k)])) };
    }
  }

  const descriptive = Object.fromEntries(arms.map((arm) => [arm, Object.fromEntries(keys.map((key) => [key, meanCi(Object.values(score[arm][key] ?? {}))]))]));

  const taskIds = [...new Set(perRun.flatMap((r) => Object.keys(r.metrics.tasks)))].sort();
  const deutschTasks = [...new Set(Object.values(quality).filter((q) => q.deutsch).map((q) => q.task))].sort((x, y) => x - y);
  const deutschOfRun = (arm, task, field) =>
    Object.fromEntries(Object.values(quality).filter((q) => q.arm === arm && q.task === task && q.deutsch).map((q) => [q.round, q.deutsch[field]]));

  const paired = {};
  for (const arm of arms.filter((a) => a !== reference && score[reference])) {
    const diffs = Object.fromEntries(keys.map((key) => [key, pairedDiff(score[arm][key] ?? {}, score[reference][key] ?? {})]));
    const factors = Object.fromEntries(PAIRED_FACTORS.map(([key, , fn]) => [key, pairedRatio(metric(arm, fn), metric(reference, fn))]));
    const differences = Object.fromEntries(PAIRED_DIFFERENCES.map(([key, , fn]) => [key, pairedDiff(metric(arm, fn), metric(reference, fn))]));
    // duration of every task, and the German grading of #642 where the study has it
    const taskWall = Object.fromEntries(taskIds.map((id) => [id, pairedRatio(metric(arm, (m) => m.tasks[id]?.wallMs), metric(reference, (m) => m.tasks[id]?.wallMs))]));
    const deutsch = Object.fromEntries(
      deutschTasks.map((task) => [
        task,
        {
          points: pairedDiff(deutschOfRun(arm, task, "points"), deutschOfRun(reference, task, "points")),
          fehlerPro100: pairedDiff(deutschOfRun(arm, task, "fehlerPro100"), deutschOfRun(reference, task, "fehlerPro100")),
        },
      ]),
    );
    const wall = factors.wall;
    const costVerdict =
      wall.high === null ? "zu wenige Läufe" : wall.high <= maxCostFactor ? "bestanden" : wall.low > maxCostFactor ? "nicht bestanden" : "unklar";
    paired[arm] = {
      quality: diffs,
      factors,
      differences,
      taskWall,
      deutsch,
      verdictHard: diffs.neu ? intervalVerdict(diffs.neu, margin) : null,
      costVerdict,
    };
  }

  // rounds needed: from the observed paired differences, and for the
  // reference alone assuming a candidate with the same spread (sd·√2)
  const power = {};
  const sdRef = descriptive[reference]?.neu?.sd ?? null;
  if (sdRef !== null) power[`${reference} (sd·√2)`] = { sdDiff: sdRef * Math.SQRT2, rounds: Object.fromEntries(POWER_DELTAS.map((d) => [d, roundsNeeded(sdRef * Math.SQRT2, d)])) };
  for (const [arm, p] of Object.entries(paired)) {
    if (p.quality.neu?.sd) power[`${arm} − ${reference}`] = { sdDiff: p.quality.neu.sd, rounds: Object.fromEntries(POWER_DELTAS.map((d) => [d, roundsNeeded(p.quality.neu.sd, d)])) };
  }
  return { graded, hard, keys, score, descriptive, paired, passK, power };
}

function renderMarkdown({ perfOnly, reference, margin, maxCostFactor, arms, byArm, gates, statistics, perRun, quality }) {
  const lines = ["# Modell-A/B — Auswertung (generiert von grade-ab.mjs)", ""];
  const row = (label, fn) => lines.push(`| ${label} | ${arms.map((arm) => fn(byArm[arm])).join(" | ")} |`);
  lines.push(`| Messgröße (Median, Spanne über n Messläufe) | ${arms.join(" | ")} |`);
  lines.push(`|---|${arms.map(() => "---").join("|")}|`);
  row("Ladezeit", (a) => fmtSpread({ ...a.loadMs, median: a.loadMs.median / 1000, min: a.loadMs.min / 1000, max: a.loadMs.max / 1000 }, 1, " s"));
  row("Gesamtdauer", (a) => fmtSpread({ ...a.wallMsTotal, median: a.wallMsTotal.median / 1000, min: a.wallMsTotal.min / 1000, max: a.wallMsTotal.max / 1000 }, 0, " s"));
  row("Decode t/s", (a) => fmtSpread(a.decodeTps, 1));
  row("Prefill t/s", (a) => fmtSpread(a.prefillTps, 0));
  row("TTFT (Median je Request)", (a) => fmtSpread(a.ttftMedianMs, 0, " ms"));
  row("erste Antwort (ohne Thinking)", (a) => fmtSpread(a.firstAnswerMedianMs, 0, " ms"));
  row("Prompt-Token", (a) => fmtSpread(a.promptTokens));
  row("Completion-Token", (a) => fmtSpread(a.completionTokens));
  row("davon Thinking-Token", (a) => fmtSpread(a.reasoningTokens));
  row("draft acceptance (gepoolt)", (a) => fmtDraft(a.draft));
  row("draft acceptance je Lauf", (a) => fmtSpread(a.draftRate, 3));
  row("footprint max", (a) => fmtSpread(a.footprintMaxMiB, 0, " MiB"));
  row("längengeklemmte Requests", (a) => fmtSpread(a.lengthClamped));
  row("Tool-Calls / invalide / Reparaturen", (a) => `${a.toolCalls} / ${a.toolCallClasses ? Object.entries(a.toolCallClasses).filter(([k]) => k !== "ok" && k !== "extra-keys").reduce((x, [, v]) => x + v, 0) : 0} / ${a.repairs} (${fmt((a.repairRate ?? 0) * 100, 1)} %)`);
  row("finishReasons", (a) => Object.entries(a.finishReasons).map(([k, v]) => `${k} ${v}`).join(", "));
  row(`Läufe mit repetition loop (Zeile ≥ ${LOOP_LINE_REPEATS}×)`, (a) => `${a.runsWithLoop} von ${a.runs.length}`);
  lines.push("");
  lines.push(`| Aufgabe: Gesamtdauer · Prüfergebnisse | ${arms.join(" | ")} |`);
  lines.push(`|---|${arms.map(() => "---").join("|")}|`);
  for (const task of Object.keys(byArm[arms[0]].taskWallMs)) {
    row(task, (a) => {
      const s = a.taskWallMs[task] ?? { n: 0 };
      return `${s.n ? fmtSpread({ ...s, median: s.median / 1000, min: s.min / 1000, max: s.max / 1000 }, 1, " s") : "–"} · ${(a.verdicts[task] ?? []).join("/")}`;
    });
  }
  lines.push("");
  lines.push(`| Aufgabe: draft acceptance (gepoolt) | ${arms.join(" | ")} |`);
  lines.push(`|---|${arms.map(() => "---").join("|")}|`);
  for (const task of Object.keys(byArm[arms[0]].taskDraft)) row(task, (a) => fmtDraft(a.taskDraft[task]));
  lines.push("");
  // #372: a metric missing in some run hints at a changed llama log format.
  // Per task as well, so that one request without a timing or draft line
  // shows up instead of silently adding 0 to the run totals.
  const missing = perRun.flatMap((run) =>
    ["loadMs", "decodeTps", "prefillTps", "ttftMedianMs", "firstAnswerMedianMs", "footprintMaxMiB", "rssMaxMiB"]
      .filter((k) => run.metrics[k] === null)
      .concat(run.metrics.draft.generated === 0 ? ["draft"] : [])
      .concat(
        Object.entries(run.metrics.tasks).flatMap(([task, t]) => [
          ...(t.requests > 0 && t.draft.generated === 0 ? [`${task} draft`] : []),
          ...(t.incompleteServerRequests > 0 ? [`${task} ${t.incompleteServerRequests} Log-Requests unvollständig`] : []),
          ...(t.serverRequestCountMismatch ? [`${task} Requests Log ≠ Proxy`] : []),
        ]),
      )
      .map((k) => `${run.dir}: ${k}`),
  );
  lines.push(`Fehlende Messwerte: ${missing.join(", ") || "keine"}`);
  lines.push("");
  if (perfOnly) return renderRuns(lines, perRun);
  lines.push(`| Qualität (Punkte, Median, Spanne) | ${arms.join(" | ")} |`);
  lines.push(`|---|${arms.map(() => "---").join("|")}|`);
  const tasks = Object.keys(byArm[arms[0]].quality);
  for (const task of tasks) row(`Aufgabe ${task}`, (a) => `${fmtSpread(a.quality[task])} / ${a.quality[task].maxPoints}`);
  if (tasks.includes("3")) row("Faktenänderungen Aufgabe 3 je Lauf", (a) => a.factViolationsTask3.map((v) => v.length).join(" / "));
  const deutschTasks = Object.keys(byArm[arms[0]].deutsch);
  if (deutschTasks.length > 0) {
    for (const task of deutschTasks) row(`Deutsch Aufgabe ${task}`, (a) => `${fmtSpread(a.deutsch[task])} / ${DEUTSCH.length}`);
    row("Deutsch: Fehler je 100 Wörter", (a) => fmtSpread(a.fehlerPro100, 1));
    row("Antworten auf Englisch", (a) => `${a.answersEnglish} von ${a.answers}`);
  }
  row("Aufgaben mit fail oder Timeout", (a) => String(a.failsOrTimeouts));
  lines.push("");
  lines.push(`| Gate | ${arms.join(" | ")} |`);
  lines.push(`|---|${arms.map(() => "---").join("|")}|`);
  const yn = (v) => (v === null || v === undefined ? "–" : v ? "bestanden" : "**nicht bestanden**");
  const gateOf = (a) => gates[Object.keys(byArm).find((k) => byArm[k] === a)];
  row("H1 0 Faktenänderungen (A3, jeder Lauf)", (a) => yn(gateOf(a).H1_faktentreue));
  row("H2 Reparaturrate ≤ Pin", (a) => yn(gateOf(a).H2_reparaturrate));
  row("Q Qualität ≥ Pin in ≥ 2 von 3", (a) => `${yn(gateOf(a).Q_qualitaet)} (${gateOf(a).qualitaetGePin.join(", ") || "keine"})`);
  if (deutschTasks.length > 0) {
    row("D Deutsch-Summe ≥ Pin, Englisch-Anteil ≤ Pin", (a) => `${yn(gateOf(a).D_deutsch)} (Summe ${fmt(gateOf(a).deutschSumme, 1)})`);
    row("K Gesamtdauer ≤ 2 × Pin", (a) => yn(gateOf(a).K_kosten));
  }
  row("R1 fail/Timeout ≤ Pin", (a) => yn(gateOf(a).R1_ausfaelle));
  row("L Läufe mit repetition loop ≤ Pin", (a) => yn(gateOf(a).L_schleifen));
  if (statistics.hard.length > 0) {
    row(`QI neue Aufgaben, 95-%-KI gegen ${reference}, Marge ${fmt(margin * 100)} Punkte`, (a) => gateOf(a).QI_neue_aufgaben ?? "–");
  }
  // KI needs only the total duration, so every study with a reference has it
  row(`KI Gesamtdauer, 95-%-KI des Faktors ≤ ${fmt(maxCostFactor, 1)}`, (a) => gateOf(a).KI_kosten ?? "–");
  lines.push("");
  renderStatistics(lines, { arms, reference, statistics });
  renderRuns(lines, perRun);
  lines.push("");
  lines.push("## Blindbewertung (entblindet)");
  lines.push("");
  lines.push("| ID | Aufgabe | Arm | Runde | Punkte | Deutsch | Fehler/100 | Faktenänderungen | Notiz |");
  lines.push("|---|---|---|---|---|---|---|---|---|");
  for (const [id, q] of Object.entries(quality).sort((x, y) => x[1].task - y[1].task || x[1].arm.localeCompare(y[1].arm) || x[1].round - y[1].round)) {
    const de = q.deutsch ? [`${q.deutsch.points}/${DEUTSCH.length}`, fmt(q.deutsch.fehlerPro100, 1)] : ["–", "–"];
    lines.push(`| ${id} | ${q.task} | ${q.arm} | ${q.round} | ${q.points}/${q.max} | ${de.join(" | ")} | ${q.factViolations.join(", ") || "–"} | ${q.notiz.replace(/\|/g, "/")} |`);
  }
  return lines.join("\n") + "\n";
}

const keyLabel = (key) => (key === "neu" ? "neue Aufgaben (8–10)" : key === "alle" ? "alle bewerteten Aufgaben" : `Aufgabe ${key}`);
const pct = (v) => (v === null || v === undefined ? "–" : `${fmt(v * 100)} %`);
const signedPts = (v) => (v === null || v === undefined ? "–" : `${v >= 0 ? "+" : "−"}${fmt(Math.abs(v) * 100, 1)}`);
const fmtCi = (s) => (s.low === null ? `${pct(s.mean)} (n = ${s.n})` : `${pct(s.mean)} [${pct(s.low)}; ${pct(s.high)}] (n = ${s.n})`);
const fmtDiff = (d) => (d.low === null ? `${signedPts(d.mean)} (n = ${d.n})` : `${signedPts(d.mean)} [${signedPts(d.low)}; ${signedPts(d.high)}] (n = ${d.n})`);
const fmtRatio = (r) => (r.ratio === null ? "–" : r.low === null ? `× ${fmt(r.ratio, 2)} (n = ${r.n})` : `× ${fmt(r.ratio, 2)} [${fmt(r.low, 2)}; ${fmt(r.high, 2)}] (n = ${r.n})`);
const signed = (v, digits) => `${v >= 0 ? "+" : "−"}${fmt(Math.abs(v), digits)}`;
const fmtCountDiff = (d, digits) =>
  d.mean === null ? "–" : d.low === null ? `${signed(d.mean, digits)} (n = ${d.n})` : `${signed(d.mean, digits)} [${signed(d.low, digits)}; ${signed(d.high, digits)}] (n = ${d.n})`;

/** Statistics section (#719): descriptive intervals, paired comparisons, pass^k, rounds needed. */
function renderStatistics(lines, { arms, reference, statistics }) {
  const { keys, descriptive, paired, passK, power } = statistics;
  if (keys.length === 0) return;
  lines.push("## Statistik", "");
  lines.push("Anteil der Punkte je Lauf, Mittelwert mit 95-%-Konfidenzintervall (t-Verteilung, Läufe als unabhängige Einheiten).", "");
  lines.push(`| Anteil der Punkte | ${arms.join(" | ")} |`, `|---|${arms.map(() => "---").join("|")}|`);
  for (const key of keys) lines.push(`| ${keyLabel(key)} | ${arms.map((arm) => fmtCi(descriptive[arm][key])).join(" | ")} |`);
  lines.push("");
  const candidates = Object.keys(paired);
  if (candidates.length > 0) {
    lines.push(`Gepaart mit ${reference} über dieselbe Runde, jeweils mit 95-%-Konfidenzintervall: Punkte als Differenz in Prozentpunkten, Zeiten, Raten, Token und Speicher als Faktor (geometrisches Mittel), Anteile und Zähler je Lauf als Differenz.`, "");
    lines.push(`| Gegen ${reference} | ${candidates.join(" | ")} |`, `|---|${candidates.map(() => "---").join("|")}|`);
    for (const key of keys) lines.push(`| ${keyLabel(key)} | ${candidates.map((arm) => fmtDiff(paired[arm].quality[key])).join(" | ")} |`);
    for (const [key, label] of PAIRED_FACTORS) lines.push(`| ${label} | ${candidates.map((arm) => fmtRatio(paired[arm].factors[key])).join(" | ")} |`);
    for (const [key, label, , digits] of PAIRED_DIFFERENCES) lines.push(`| ${label} | ${candidates.map((arm) => fmtCountDiff(paired[arm].differences[key], digits)).join(" | ")} |`);
    for (const id of Object.keys(paired[candidates[0]].taskWall)) lines.push(`| Dauer ${id} | ${candidates.map((arm) => fmtRatio(paired[arm].taskWall[id])).join(" | ")} |`);
    for (const task of Object.keys(paired[candidates[0]].deutsch)) {
      lines.push(`| Deutsch Aufgabe ${task} (Punkte) | ${candidates.map((arm) => fmtCountDiff(paired[arm].deutsch[task].points, 1)).join(" | ")} |`);
      lines.push(`| Deutsch Aufgabe ${task}: Fehler je 100 Wörter | ${candidates.map((arm) => fmtCountDiff(paired[arm].deutsch[task].fehlerPro100, 1)).join(" | ")} |`);
    }
    lines.push("");
  }
  lines.push("pass^k je Aufgabe: Wahrscheinlichkeit, dass k Läufe alle gelingen, geschätzt als C(c, k) / C(n, k). Gelungen heißt: Aufgaben 8–10 alle Kernpunkte richtig, sonst Prüfergebnis `pass`.", "");
  lines.push(`| pass^k (c von n) | ${arms.join(" | ")} |`, `|---|${arms.map(() => "---").join("|")}|`);
  const taskIds = [...new Set(arms.flatMap((arm) => Object.keys(passK[arm])))];
  for (const taskId of taskIds) {
    lines.push(`| ${taskId} | ${arms.map((arm) => {
      const p = passK[arm][taskId];
      return p ? `${Object.entries(p.byK).map(([k, v]) => `k=${k}: ${fmt(v, 2)}`).join(", ")} (${p.successes} von ${p.n})` : "–";
    }).join(" | ")} |`);
  }
  lines.push("");
  if (Object.keys(power).length > 0) {
    lines.push("Benötigte Runden, um einen wahren Unterschied in den neuen Aufgaben mit 80 % Power (zweiseitig, 95 %) zu finden, aus der Standardabweichung der gepaarten Differenz:", "");
    lines.push(`| Grundlage | sd der Differenz | ${POWER_DELTAS.map((d) => `${fmt(d * 100)} Punkte`).join(" | ")} |`, `|---|---|${POWER_DELTAS.map(() => "---").join("|")}|`);
    for (const [label, p] of Object.entries(power)) lines.push(`| ${label} | ${fmt(p.sdDiff * 100, 1)} Punkte | ${POWER_DELTAS.map((d) => p.rounds[d] ?? "–").join(" | ")} |`);
    lines.push("");
  }
}

export function fmtDraft(d) {
  return d.rate === null ? "–" : `${fmt(d.rate, 3)} (${d.accepted} von ${d.generated})`;
}

function renderRuns(lines, perRun) {
  lines.push("## Läufe");
  lines.push("");
  lines.push("| Lauf | Arm | Runde | Seed | Ladezeit | Gesamtdauer | Decode t/s | Schleifen |");
  lines.push("|---|---|---|---|---|---|---|---|");
  for (const run of perRun) {
    const loops = run.metrics.loops.map((l) => `${l.task} ${l.repeats}×`).join(", ") || "–";
    lines.push(`| ${run.dir} | ${run.arm} | ${run.round} | ${run.seed} | ${fmt(run.metrics.loadMs / 1000, 1)} s | ${fmt(run.metrics.wallMsTotal / 1000)} s | ${fmt(run.metrics.decodeTps, 1)} | ${loops} |`);
  }
  return lines.join("\n") + "\n";
}

// ---------------------------------------------------------------- main

async function main() {
  const [command, ...rest] = process.argv.slice(2);
  const rootIndex = rest.indexOf("--root");
  const root = rootIndex >= 0 ? rest[rootIndex + 1] : null;
  if (!root) throw new Error("--root <ab-root> fehlt");
  if (command === "blind") return blind(root);
  if (command === "report") {
    const option = (name, fallback) => (rest.includes(name) ? rest[rest.indexOf(name) + 1] : fallback);
    return report(root, {
      perfOnly: rest.includes("--perf-only"),
      reference: option("--reference", "A"),
      margin: Number(option("--margin", 0.05)),
      maxCostFactor: Number(option("--max-cost-factor", 2)),
    });
  }
  throw new Error("Befehl: blind | report");
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try {
    await main();
  } catch (error) {
    console.error(String(error?.message ?? error));
    process.exitCode = 2;
  }
}
