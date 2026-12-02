// Page of the PR triage (#695), in the manner of a mail client working towards
// an empty inbox: a list of groups on the left, grouped by verdict; the
// selected group on the right with one sentence, one prominent next step and
// the places to read as a short checklist. Details open on demand. After a
// merge, a close or "done" the page moves on to the next open group.
//
// Renders /api/board, re-reads it whenever the server announces a change
// (server-sent events), and sends clicks with the start token. No framework.
"use strict";

const TOKEN = document.querySelector('meta[name="triage-token"]').content;
const $ = (id) => document.getElementById(id);

let board = null;
let selected = decodeURIComponent(location.hash.slice(1)) || null;
const open = new Set(); // keys of expanded <details>
const expanded = new Set(); // keys of expanded points
const snippets = new Map(); // point key -> snippet or {error}
const busy = new Set(); // action keys waiting for the server

// Per-viewer conveniences in the browser: which points were read, whether
// done groups are hidden. Losing them costs nothing.
const store = {
  get(key, fallback) {
    try {
      const v = localStorage.getItem("pr-triage:" + key);
      return v == null ? fallback : JSON.parse(v);
    } catch (_) {
      return fallback;
    }
  },
  set(key, value) {
    try {
      localStorage.setItem("pr-triage:" + key, JSON.stringify(value));
    } catch (_) {}
  },
};
const read = new Set(store.get("read", []));

// -- text helpers ---------------------------------------------------------------

const esc = (s) =>
  String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);

// Backticks become code, #123 a link to the issue or PR (outside code only).
function md(s) {
  const repo = board?.repo ? `https://github.com/${board.repo}` : "";
  return esc(s)
    .split(/(`[^`]+`)/)
    .map((part) =>
      part.startsWith("`") && part.endsWith("`") && part.length > 1
        ? `<code>${part.slice(1, -1)}</code>`
        : // (?<![&\w]): not the "#39" of an escaped apostrophe (&#39;).
          part.replace(/(?<![&\w])#(\d{1,5})\b/g, `<a href="${repo}/issues/$1" target="_blank" rel="noopener">#$1</a>`)
    )
    .join("");
}

const short = (sha) => (sha || "").slice(0, 7);
const time = (iso) => (iso ? new Date(iso).toLocaleTimeString("de-DE", { hour: "2-digit", minute: "2-digit" }) : "");
const when = (iso) => (iso ? new Date(iso).toLocaleString("de-DE", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }) : "");
const verdictOf = (key) => board.verdicts.find((v) => v.key === key);
const cardById = (id) => board?.cards.find((c) => c.id === id);
const cardByRoot = (n) => board?.cards.find((c) => c.root === n);
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;
const usd = (x) => (x == null ? "" : x.toLocaleString("de-DE", { style: "currency", currency: "USD" }));
const titleOf = (c) => (c.stack ? c.stack[0].title : c.title);

// The short line of a point. Assessments from before the `title` field get
// the start of the first sentence of `why` (as core.exs `title_of/2` does).
function pointTitle(p) {
  if (p.title) return p.title;
  const first = (p.why || "").split(/(?<=[.!?])\s/)[0].trim();
  let title = first.length <= 80 ? first.replace(/\.$/, "") : first.slice(0, 80).replace(/\s+\S*$/, "") + " …";
  // A cut inside a code span leaves one backtick; drop it.
  if ((title.match(/`/g) || []).length % 2) title = title.replace(/`(?=[^`]*$)/, "");
  return title;
}
const fileName = (path) => path.split("/").pop();

// -- server ---------------------------------------------------------------------

function toast(text, bad = false) {
  const el = document.createElement("div");
  el.className = "toast" + (bad ? " bad" : "");
  el.textContent = text;
  $("toasts").append(el);
  setTimeout(() => el.remove(), bad ? 8000 : 3500);
}

async function post(path, body = {}) {
  try {
    const res = await fetch(path, {
      method: "POST",
      headers: { "content-type": "application/json", "x-triage-token": TOKEN },
      body: JSON.stringify(body),
    });
    return await res.json().catch(() => ({ ok: false, error: `HTTP ${res.status}` }));
  } catch (e) {
    return { ok: false, error: "Server nicht erreichbar: " + e.message };
  }
}

// `advance`: move on to the next open group once the action went through.
async function act(key, path, body, okText, advance = false) {
  const next = advance ? nextOpenId(selected) : null;
  busy.add(key);
  render();
  const data = await post(path, body);
  busy.delete(key);
  if (data.ok === false) toast(data.error || "Abgelehnt", true);
  else toast(data.message || okText);
  await load();
  if (data.ok !== false && next) select(next);
}

// A failed request and a failed rendering are different problems; the
// banner says which one it is.
async function load() {
  let next;
  try {
    const res = await fetch("/api/board");
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    next = await res.json();
  } catch (e) {
    showProblem(`Server nicht erreichbar (${e.message}). Läuft scripts/pr_triage.exs noch?`);
    return;
  }
  board = next;
  try {
    render();
  } catch (e) {
    showProblem("Die Seite konnte den Stand nicht darstellen: " + e.message);
    console.error(e);
  }
}

function showProblem(text) {
  $("error").hidden = false;
  $("error").textContent = text;
}

function listen() {
  const events = new EventSource("/api/events");
  events.addEventListener("board", () => load());
  events.onerror = () => setTimeout(load, 3000);
}

// -- what a group needs next ----------------------------------------------------

// A failed job is over: it blocks nothing, and its step is offered again.
const running = (c) => !!(c.job && !c.job.error);

// The one step the detail puts first. Everything else stays quiet.
function primaryStep(c) {
  const a = c.actions;
  const mergeable = a.merge.blockers.length === 0;
  const fresh = c.assessment && !c.assessment.stale;
  if (c.done) return { kind: "done", label: "Wieder öffnen" };
  if (c.verdict === "drop") return { kind: "close", label: c.stack ? `#${c.root} schließen` : "Schließen" };
  if (mergeable && ["go", "read", "ask"].includes(c.verdict)) return { kind: "merge", label: c.stack ? `#${c.root} mergen` : "Mergen" };
  if (!fresh && !running(c) && !c.automation)
    return { kind: "assess", label: c.job?.kind === "assess" ? "Nochmal bewerten" : c.assessment ? "Neu bewerten" : "Bewerten lassen" };
  if (a.update) return { kind: "update", label: "Auf main aktualisieren" };
  if (a.rerun) return { kind: "rerun", label: "CI neu starten" };
  return { kind: "open", label: "Auf GitHub öffnen" };
}

function run(kind, c) {
  if (!c) return;
  if (kind === "merge") return merge(c.root);
  if (kind === "close") return closePr(c.root);
  if (kind === "assess" && !running(c)) return act("assess:" + c.id, `/api/assess/${encodeURIComponent(c.id)}`, {}, "Bewertung gestartet");
  if (kind === "update" && c.actions.update) return act("update:" + c.root, `/api/pr/${c.root}/update`, {}, "Auf main aktualisiert");
  if (kind === "rerun" && c.actions.rerun) return act("rerun:" + c.root, `/api/pr/${c.root}/rerun`, {}, "CI neu gestartet");
  if (kind === "open") return window.open(c.url, "_blank", "noopener");
  if (kind === "compare-pick") return pickAndCompare(c);
  if (kind === "done") return act("done:" + c.id, `/api/done/${encodeURIComponent(c.id)}`, {}, c.done ? "Wieder offen" : "Erledigt", !c.done);
}

// Rows in the order the list shows them.
const orderedIds = () => [...document.querySelectorAll(".row[data-select]")].map((el) => el.dataset.select);

function nextOpenId(from) {
  const ids = orderedIds();
  const i = ids.indexOf(from);
  const after = [...ids.slice(i + 1), ...ids.slice(0, Math.max(i, 0))];
  return after.find((id) => !cardById(id)?.done) || null;
}

// -- read marks -----------------------------------------------------------------

// A mark belongs to one assessment: a new assessment starts unread.
const readKey = (c, i) => `${c.id}@${c.assessment?.at}:${i}`;
const readCount = (c) => (c.assessment ? c.assessment.points.filter((_, i) => read.has(readKey(c, i))).length : 0);

const toggleRead = (c, i) => toggleMark(readKey(c, i));

function toggleMark(key) {
  if (read.has(key)) read.delete(key);
  else read.add(key);
  store.set("read", [...read].slice(-2000));
  render();
}

// -- rendering --------------------------------------------------------------------

function render() {
  if (!board) return;
  const cards = board.cards || [];

  $("repo").textContent = board.repo || "";
  $("freshness").textContent = board.refreshing ? "Wird abgerufen …" : board.fetched_at ? `Stand ${time(board.fetched_at)} Uhr` : "";
  $("dry-run").hidden = !board.dry_run;
  $("refresh").classList.toggle("busy", !!board.refreshing);
  $("refresh").disabled = !!board.refreshing;

  const problems = [board.error, ...(board.errors || []).map((e) => "Fakten nicht lesbar: " + e)].filter(Boolean);
  $("error").hidden = problems.length === 0;
  $("error").textContent = problems.join(" · ");

  const hide = $("hide-done").checked;
  const shown = cards.filter((c) => !(hide && c.done && c.id !== selected));
  if (!cardById(selected)) selected = shown.find((c) => !c.done)?.id || shown[0]?.id || null;

  renderList(shown);
  renderDetail(cardById(selected));

  const done = cards.filter((c) => c.done).length;
  $("progress-bar").style.setProperty("--done", cards.length ? done / cards.length : 0);
  $("progress").textContent = cards.length ? (done === cards.length ? "Alles durchgesehen" : `${done} von ${cards.length} erledigt`) : "";
  const todo = cards.filter(needsAssessment).length;
  $("assess-all").hidden = todo === 0;
  $("assess-all").textContent = `${plural(todo, "unbewerteten Vorgang", "unbewertete Vorgänge")} bewerten …`;
}

const needsAssessment = (c) => (!c.assessment || c.assessment.stale) && !running(c) && !["go", "drop"].includes(c.verdict) && !c.done && !c.automation;

function renderList(cards) {
  if (!cards.length) {
    $("list").innerHTML = `<p class="list-hint">${board.refreshing ? "Die offenen Pull Requests werden abgerufen. Das dauert etwa 15 Sekunden." : "Keine offenen Pull Requests."}</p>`;
    return;
  }
  $("list").innerHTML = board.verdicts
    .map((v) => {
      const own = cards.filter((c) => c.verdict === v.key);
      if (!own.length) return "";
      const left = own.filter((c) => !c.done).length;
      return `<section class="group" aria-label="${esc(v.label)}">
        <div class="group-head"><span class="dot ${v.key}"></span><span>${esc(v.label)}</span><span class="count">${left || "✓"}</span></div>
        ${own.map(rowHtml).join("")}
      </section>`;
    })
    .join("");
}

function rowHtml(c) {
  const nr = c.stack ? `#${c.root}–${c.tip}` : `#${c.root}`;
  return `<button type="button" class="row${c.done ? " done" : ""}" data-select="${esc(c.id)}" aria-current="${c.id === selected}">
    <span class="row-main"><span class="row-title">${esc(titleOf(c))}</span>
      <span class="row-meta">${rowMeta(c)}</span></span>
    <span class="row-nr">${nr}</span>
  </button>`;
}

function rowMeta(c) {
  if (running(c)) return `<span class="spinner"></span>${{ verify: "Gegenprobe läuft", compare: "Wird verglichen" }[c.job.kind] || "Wird bewertet"}`;
  if (c.job?.error) return `${{ verify: "Gegenprobe", compare: "Vergleich" }[c.job.kind] || "Bewertung"} gescheitert`;
  if (c.done) return "Erledigt";
  const parts = [];
  if (c.stack) parts.push(`${c.stack.length} PRs`);
  if (c.assessment && !c.assessment.stale) {
    const n = c.assessment.points.length;
    const r = readCount(c);
    parts.push(n === 0 ? "nichts zu lesen" : r === n ? "alles gelesen" : r ? `${r} von ${n} gelesen` : plural(n, "Stelle zu lesen", "Stellen zu lesen"));
  } else if (c.assessment?.stale) parts.push("Bewertung veraltet");
  else {
    // The first reason of a stack names the stack again; the list wants the
    // short form of a reason, up to its colon.
    const reason = (c.stack ? c.rule.reasons[1] : c.rule.reasons[0]) || "";
    if (reason) parts.push(esc(reason.split(":")[0].split(". ")[0]));
  }
  return parts.join(", ");
}

function renderDetail(c) {
  if (!c) {
    const cards = board.cards || [];
    const allDone = cards.length > 0 && cards.every((x) => x.done);
    $("detail").innerHTML = `<div class="empty">
      <h2>${board.refreshing ? "Einen Moment" : allDone ? "Alles durchgesehen" : "Nichts ausgewählt"}</h2>
      <p>${board.refreshing ? "Die offenen Pull Requests werden gerade abgerufen." : allDone ? "Alle offenen Pull Requests sind erledigt. Neue erscheinen beim nächsten Abruf." : "Wähle links einen Vorgang."}</p></div>`;
    return;
  }
  const v = verdictOf(c.verdict);
  const a = c.assessment;
  const step = primaryStep(c);

  let h = `<div class="detail-inner">
    <header class="head">
      <div class="head-top">
        <span class="head-nr">${c.stack ? `${c.stack.length} PRs, ${link(c.root)} bis ${link(c.tip)}` : link(c.root)}</span>
        <button type="button" class="done-toggle" data-run="done" aria-pressed="${c.done}" title="Als erledigt markieren (x)">${c.done ? "Erledigt" : "Erledigt?"}</button>
      </div>
      <h2>${md(titleOf(c))}</h2>
      <div class="status"><span class="verdict ${c.verdict}">${esc(v.label)}</span>
        <span>${c.source === "agent" ? `bewertet ${when(a.at)}` : a?.stale ? "Bewertung veraltet" : "nach Regeln"}</span></div>
    </header>`;

  // The one sentence on top: the assessment's, or without one the rules'
  // reason (a stack's first reason only names the stack again).
  if (a) h += `<p class="summary${a.stale ? " stale" : ""}">${md(a.summary)}</p>`;
  else {
    const reason = (c.stack ? c.rule.reasons.slice(1) : c.rule.reasons)[0];
    if (reason) h += `<p class="summary">${md(reason.endsWith(".") ? reason : reason + ".")}</p>`;
  }
  h += actionsHtml(c, step);
  h += jobHtml(c);
  h += comparisonsHtml(c);
  if (a) h += pointsHtml(c, a);
  else if (!c.job) h += noAssessmentHtml(c);
  h += factsHtml(c);
  h += moreHtml(c, a);
  $("detail").innerHTML = h + "</div>";
  for (const el of document.querySelectorAll("details[data-key]")) el.open = open.has(el.dataset.key);
}

const link = (n) => `<a href="https://github.com/${esc(board.repo)}/pull/${n}" target="_blank" rel="noopener">#${n}</a>`;

function actionsHtml(c, step) {
  const a = c.actions;
  const isBusy = (kind) => busy.has(kind + ":" + (kind === "assess" || kind === "done" ? c.id : c.root));
  const btn = (kind, label, cls = "", disabled = false, title = "") =>
    `<button type="button" class="btn ${cls}${isBusy(kind) ? " busy" : ""}" data-run="${kind}" ${disabled ? "disabled" : ""} ${title ? `title="${esc(title)}"` : ""}>${label}</button>`;
  const item = (kind, label, key, cls = "", disabled = false) =>
    `<button type="button" class="menu-item ${cls}" data-run="${kind}" ${disabled ? "disabled" : ""}><span>${esc(label)}</span>${key ? `<kbd>${key}</kbd>` : ""}</button>`;

  const visible = [];
  const mergeLabel = c.stack ? `#${c.root} mergen` : "Mergen";
  if (step.kind !== "merge" && c.verdict !== "drop" && !c.done) visible.push(btn("merge", mergeLabel, "", a.merge.blockers.length > 0, a.merge.blockers.join("; ")));

  const more = [];
  if (step.kind !== "assess") more.push(item("assess", c.assessment ? "Neu bewerten" : "Bewerten lassen", "A", "", running(c)));
  if (a.update && step.kind !== "update") more.push(item("update", "Auf main aktualisieren", "U"));
  if (a.rerun && step.kind !== "rerun") more.push(item("rerun", "Fehlgeschlagene CI neu starten"));
  if (step.kind !== "open") more.push(item("open", "Auf GitHub öffnen", "O"));
  more.push(item("compare-pick", "Mit anderem Vorgang vergleichen …", "", "", running(c)));
  if (step.kind !== "close") more.push(`<hr>${item("close", c.stack ? `#${c.root} schließen …` : "Schließen …", "", "danger")}`);
  const menu = `<details class="menu"><summary class="btn quiet" aria-label="Weitere Aktionen">Mehr</summary><div class="menu-list">${more.join("")}</div></details>`;

  let note = "";
  if (!c.done && a.merge.blockers.length && c.verdict !== "drop") note = a.merge.blockers.map(esc).join(". ") + ".";
  else if (c.stack && step.kind === "merge") note = `Danach hängt GitHub #${c.stack[1].number} auf main um.`;
  else if (step.kind === "merge" && c.assessment) {
    const n = c.assessment.points.length;
    const r = readCount(c);
    if (n && r < n) note = `Noch ${plural(n - r, "Stelle", "Stellen")} ungelesen.`;
  }

  return `<div class="actions">
      ${btn(step.kind, `${esc(step.label)}<kbd class="key">↩</kbd>`, "primary", step.kind === "assess" && running(c))}
      ${visible.join("")}${menu}
      ${note ? `<span class="note">${note}</span>` : ""}
    </div>`;
}

function jobHtml(c) {
  if (!c.job) return "";
  const kind = { verify: "Gegenprobe", compare: "Vergleich" }[c.job.kind] || "Bewertung";
  if (c.job.error) {
    // Claude Code's wording when the account's limit is used up, e.g.
    // "You've hit your session limit · resets 9:40pm (Europe/Berlin)".
    // A bare clock time becomes 24-hour time; anything else ("Dec 4, 9am")
    // is shown as it came.
    const limit = /hit your .*limit/i.test(c.job.error);
    const resets = c.job.error.match(/resets\s+([^(]+)/i)?.[1].trim();
    const clock = resets?.match(/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)$/i);
    const at = clock
      ? `, wieder frei ab ${(Number(clock[1]) % 12) + (clock[3].toLowerCase() === "pm" ? 12 : 0)}:${clock[2] || "00"} Uhr`
      : resets ? `, wieder frei: ${esc(resets)}` : "";
    const text = limit ? `Das Claude-Limit ist erreicht${at}. Danach neu starten.` : esc(c.job.error);
    return `<p class="job err" title="${esc(c.job.error)}">${kind} gescheitert: ${text}</p>`;
  }
  if (c.job.started) return `<p class="job"><span class="spinner"></span>${kind} läuft seit ${time(c.job.started)} Uhr, meist einige Minuten. Du kannst solange weitermachen.</p>`;
  return `<p class="job"><span class="spinner"></span>${kind} wartet auf einen freien Platz.</p>`;
}

// The repo's automation (bot bumps, the version PR) merges without an
// assessment; everything else is told what an assessment would give.
function noAssessmentHtml(c) {
  if (["go", "drop"].includes(c.verdict) || c.automation) return "";
  return `<p class="hint">Eine Bewertung liest Diff und Prüfbericht und nennt die Stellen, die du selbst ansehen solltest. Etwa vier Minuten, meist 1 bis 2 USD.</p>`;
}

function pointsHtml(c, a) {
  if (!a.points.length) return a.stale ? "" : `<p class="hint">Nichts, das du selbst lesen müsstest.</p>`;
  const r = readCount(c);
  return `<section class="section">
    <div class="section-head"><h3>Selbst ansehen</h3><span class="read-count${r === a.points.length ? " all" : ""}">${r === a.points.length ? "Alles gelesen" : `${r} von ${a.points.length} gelesen`}</span></div>
    <ol class="points">${a.points.map((p, i) => pointHtml(c, p, i, true)).join("")}</ol>
  </section>`;
}

function pointHtml(c, p, i, checkable) {
  const key = `${c.id}:${checkable ? "p" : "e"}:${i}`;
  const isOpen = expanded.has(key);
  const isRead = checkable && read.has(readKey(c, i));
  const checks = { confirmed: "Gegenprobe: bestätigt", refuted: "Gegenprobe: widerlegt", unclear: "Gegenprobe: unklar" };
  const snip = snippets.get(key);

  let body = "";
  if (isOpen) {
    let snippetHtml = "";
    if (snip?.error) snippetHtml = `<p class="check-note">${esc(snip.error)}</p>`;
    else if (snip)
      snippetHtml = `<div class="snippet"><pre>${snip.lines
        .map((l, j) => `<span class="ln${snip.from + j === snip.line ? " hit" : ""}"><span class="no">${snip.from + j}</span>${esc(l)}</span>`)
        .join("")}</pre></div>`;
    const verifyKey = `verify:${c.id}:${i}`;
    const tools = [
      `<button type="button" class="link" data-snippet="${esc(key)}" data-sha="${esc(p.sha)}" data-file="${esc(p.file)}" data-line="${p.line}">${snip ? "Code ausblenden" : "Code zeigen"}</button>`,
      p.diff ? `<a href="${esc(p.diff)}" target="_blank" rel="noopener">Im Diff</a>` : "",
      `<a href="${esc(p.blob)}" target="_blank" rel="noopener">Datei</a>`,
      checkable && !checks[p.check]
        ? `<button type="button" class="link" data-verify="${esc(c.id)}" data-index="${i}" ${busy.has(verifyKey) || running(c) ? "disabled" : ""} title="Eine zweite Session versucht, diese Stelle zu widerlegen">Gegenprobe</button>`
        : "",
    ];
    body = `<div class="point-body">
      <span class="point-loc">${esc(p.file)}:${p.line}</span>
      <p class="point-why">${md(p.why)}</p>
      ${checks[p.check] ? `<p class="check ${p.check}">${checks[p.check]}${p.check_note ? `. ${md(p.check_note)}` : ""}</p>` : ""}
      <div class="point-tools">${tools.filter(Boolean).join("")}</div>
      ${snippetHtml}
    </div>`;
  }

  return `<li class="point${isOpen ? " open" : ""}${isRead ? " read" : ""}${p.check === "refuted" ? " refuted" : ""}">
    ${checkable ? `<input type="checkbox" class="read-box" data-read="${i}" ${isRead ? "checked" : ""} aria-label="Gelesen">` : `<span class="read-box-gap"></span>`}
    <button type="button" class="point-row" data-expand="${esc(key)}" aria-expanded="${isOpen}">
      <span class="point-title">${md(pointTitle(p))}</span>
      <span class="point-file">${esc(fileName(p.file))}:${p.line}</span>
      <span class="chev" aria-hidden="true">›</span>
    </button>
    ${body}
  </li>`;
}

// The facts of the PR the buttons act on (the root of a stack), as a strip.
function factsHtml(c) {
  const find = (pred) => c.chips.find(pred);
  const tiles = [];
  const ci = find((ch) => ch.label.startsWith("CI") || ch.label === "keine CI");
  if (ci) tiles.push(["CI", ci.label.replace(/^CI /, ""), ci.tone]);
  const conflict = find((ch) => ch.label === "konfliktfrei" || ch.label.includes("Konfliktdatei"));
  if (conflict) tiles.push(["Mit main", conflict.label === "konfliktfrei" ? "konfliktfrei" : conflict.label.replace("Konfliktdatei", "Konflikt").replace("Konfliktdateien", "Konflikte"), conflict.tone]);
  const report = find((ch) => ch.label.startsWith("Prüfbericht") || ch.label === "kein Prüfbericht");
  if (report)
    tiles.push([
      "Prüfbericht",
      report.label === "kein Prüfbericht" ? "fehlt" : report.label === "Prüfbericht aktuell" ? "aktuell" : report.label.replace(/^Prüfbericht \+(\d+) Commits?/, "$1 danach"),
      report.tone,
    ]);
  const behind = find((ch) => ch.label.includes("hinter main"));
  tiles.push(["Hinter main", behind ? behind.label.replace(" hinter main", "") : "0", behind?.tone]);
  tiles.push(["Umfang", `+${c.additions} −${c.deletions}`, null]);
  const prot = find((ch) => ch.label.includes("geschützte"));
  if (prot) tiles.push(["Geschützt", prot.label.replace(/ geschützte Dateien?$/, " Dateien").replace(/^1 Dateien/, "1 Datei"), "warn"]);
  const author = find((ch) => ch.label.startsWith("von "));
  if (author) tiles.push(["Autor", author.label.replace(/^von /, ""), "warn"]);

  return `<dl class="tiles">${tiles.map(([k, val, tone]) => `<div class="tile"><dt>${esc(k)}</dt><dd class="${tone || ""}">${esc(val)}</dd></div>`).join("")}</dl>`;
}

function moreHtml(c, a) {
  let h = "";
  if (a) {
    const rows = [];
    if (a.why) rows.push(`<dt>Warum</dt><dd>${md(a.why)}</dd>`);
    if (a.next) rows.push(`<dt>Weiter</dt><dd>${md(a.next)}</dd>`);
    if (a.effort) rows.push(`<dt>Aufwand</dt><dd>${md(a.effort)}</dd>`);
    if (a.confidence) rows.push(`<dt>Sicherheit</dt><dd>${md(a.confidence)}</dd>`);
    const dropped = a.dropped ? `, ${plural(a.dropped, "Stelle", "Stellen")} verworfen, weil es die Zeile nicht gibt` : "";
    h += details(`${c.id}-why`, a.stale ? "Alte Bewertung" : "Begründung der Bewertung",
      `<dl class="next">${rows.join("")}</dl>
       <p class="meta">Commit ${short(a.head_sha)} gegen main ${short(a.main_sha)}, ${esc(a.model)}${a.cost_usd != null ? `, ${usd(a.cost_usd)}` : ""}${dropped}.</p>`);
  }
  if (c.rule.reasons.length) {
    h += details(`${c.id}-rule`, "Einordnung nach Regeln", `<ul>${c.rule.reasons.map((r) => `<li>${md(r)}</li>`).join("")}</ul>`);
  }
  if (c.stack) h += stackHtml(c);
  if (a?.elsewhere.length) {
    h += details(`${c.id}-elsewhere`, plural(a.elsewhere.length, "Befund am bestehenden Code", "Befunde am bestehenden Code"),
      `<ol class="points">${a.elsewhere.map((p, i) => pointHtml(c, p, i, false)).join("")}</ol>`);
  }
  if (c.overlaps.length) {
    const busyJob = running(c);
    const compared = new Set(c.comparisons.filter((x) => !x.stale).map((x) => x.other));
    h += details(`${c.id}-overlaps`, `Gleiche Dateien wie ${plural(c.overlaps.length, "anderer Vorgang", "andere Vorgänge")}`,
      `<ul class="overlaps">${c.overlaps
        .map((o) => {
          const other = cardByRoot(o.root) || board.cards.find((x) => x.members.includes(o.root));
          const files = o.files.slice(0, 4).map((f) => `<code>${esc(fileName(f))}</code>`).join(", ") + (o.files.length > 4 ? " und weitere" : "");
          const action = compared.has(o.root)
            ? `<span class="muted">verglichen</span>`
            : other ? `<button type="button" class="link" data-compare="${esc(other.id)}" ${busyJob ? "disabled" : ""}>Vergleichen</button>` : "";
          return `<li><span>${link(o.root)} ${other ? esc(titleOf(other)) : ""}<br><span class="muted">${files}</span></span>${action}</li>`;
        })
        .join("")}</ul>`);
  }
  return h ? `<div class="more-group">${h}</div>` : "";
}

function stackHtml(c) {
  const ci = { green: "grün", red: "rot", pending: "läuft", none: "keine" };
  const rows = c.stack
    .map((m) => {
      const report = m.report_after == null ? "fehlt" : m.report_after === 0 ? "aktuell" : `+${m.report_after}`;
      return `<tr><td class="num">${link(m.number)}</td><td>${md(m.title)}</td><td>${ci[m.ci]}${m.conflicts_base.length ? ", Konflikt" : ""}</td><td class="num">${report}</td></tr>`;
    })
    .join("");
  return details(`${c.id}-stack`, `Alle ${c.stack.length} PRs des Stapels`,
    `<div class="table-wrap"><table><thead><tr><th class="num">PR</th><th>Inhalt</th><th>CI</th><th class="num">Prüfbericht</th></tr></thead><tbody>${rows}</tbody></table></div>`);
}

// -- comparisons ------------------------------------------------------------------

const relations = { same_goal: "Gleiches Ziel", overlap: "Überschneiden sich", independent: "Unabhängig" };

// A comparison shows on both groups, in the shape of the points: one
// sentence, what to carry over as a checklist, the reasoning folded away.
// Its proposal comes as a button: close the weaker one with the prepared
// comment, or go to the other group.
function comparisonsHtml(c) {
  return c.comparisons
    .map((x) => {
      const other = cardByRoot(x.other) || board.cards.find((o) => o.members.includes(x.other));
      const key = `${x.group_a}+${x.group_b}`;
      const preferred =
        x.preferred === c.root ? "Dieser ist der bessere." :
        x.preferred === x.other ? `#${x.other} ist der bessere.` :
        x.preferred === "both" ? "Beide werden gebraucht." :
        x.preferred === "neither" ? "Keiner von beiden überzeugt." : "";

      let carry = "";
      if (x.carry_over.length) {
        const done = x.carry_over.filter((_, i) => read.has(carryKey(x, i))).length;
        const all = done === x.carry_over.length;
        carry = `<div class="section-head"><h4>Übernehmen</h4><span class="read-count${all ? " all" : ""}">${all ? "Alles erledigt" : `${done} von ${x.carry_over.length} erledigt`}</span></div>
          <ol class="points">${x.carry_over.map((t, i) => carryHtml(c, x, t, i)).join("")}</ol>`;
      }

      let proposal = "";
      if (!x.stale && x.close === c.root)
        proposal = `<button type="button" class="btn" data-close-with="${esc(x.close_comment)}">#${c.root} schließen …</button>`;
      else if (!x.stale && x.close === x.other && other)
        proposal = `<button type="button" class="btn" data-goto="${esc(other.id)}">Zu #${x.other}, dort schließen</button>`;

      const why = x.why ? `<p>${md(x.why)}</p>` : "";
      const confidence = x.confidence ? `<dl class="next"><dt>Sicherheit</dt><dd>${md(x.confidence)}</dd></dl>` : "";
      const meta = `<p class="meta">${when(x.at)}, ${esc(x.model)}${x.cost_usd != null ? `, ${usd(x.cost_usd)}` : ""}.</p>`;

      return `<section class="section compare${x.stale ? " stale" : ""}">
        <div class="section-head"><h3>Verglichen mit ${link(x.other)}</h3>
          <span class="relation ${x.relation}">${relations[x.relation] || x.relation}${x.stale ? ", veraltet" : ""}</span></div>
        <p class="compare-summary">${md(x.summary)}${preferred ? ` <strong>${esc(preferred)}</strong>` : ""}</p>
        ${carry}
        ${proposal ? `<div class="actions">${proposal}</div>` : ""}
        ${details(`${key}-why`, "Begründung des Vergleichs", why + confidence + meta)}
      </section>`;
    })
    .join("");
}

// A mark belongs to one comparison run and shows on both cards.
const carryKey = (x, i) => `${x.group_a}+${x.group_b}@${x.at}:c${i}`;

// The direction as seen from the card: on the giving side "für #other",
// on the taking side "aus #other".
function carryHtml(c, x, t, i) {
  const key = carryKey(x, i);
  const isOpen = expanded.has(key);
  const direction = t.from === c.root ? `für #${x.other}` : `aus #${t.from}`;
  return `<li class="point${isOpen ? " open" : ""}${read.has(key) ? " read" : ""}">
    <input type="checkbox" class="read-box" data-mark="${esc(key)}" ${read.has(key) ? "checked" : ""} aria-label="Erledigt">
    <button type="button" class="point-row" data-expand="${esc(key)}" aria-expanded="${isOpen}">
      <span class="point-title">${md(t.title)}</span>
      <span class="point-file">${esc(direction)}</span>
      <span class="chev" aria-hidden="true">›</span>
    </button>
    ${isOpen ? `<div class="point-body"><p class="point-why">${md(t.what)}</p></div>` : ""}
  </li>`;
}

function startCompare(c, otherId) {
  return act("compare:" + c.id, `/api/compare/${encodeURIComponent(c.id)}/${encodeURIComponent(otherId)}`, {}, "Vergleich gestartet");
}

// Pick the other group: the ones sharing the most files first, then the rest.
async function pickAndCompare(c) {
  const shared = new Map(c.overlaps.map((o) => [o.root, o.files.length]));
  const compared = new Set(c.comparisons.filter((x) => !x.stale).map((x) => x.other));
  const others = board.cards
    .filter((o) => o.id !== c.id)
    .sort((x, y) => (shared.get(y.root) || 0) - (shared.get(x.root) || 0) || x.root - y.root);
  const option = (o) =>
    `<option value="${esc(o.id)}">#${o.root}${o.stack ? `–${o.tip}` : ""} ${esc(titleOf(o).slice(0, 70))}${compared.has(o.root) ? " (verglichen)" : ""}</option>`;
  const near = others.filter((o) => shared.has(o.root));
  const rest = others.filter((o) => !shared.has(o.root));
  const ok = await confirmDialog({
    title: `#${c.root} vergleichen mit …`,
    ok: "Vergleichen",
    body: `<label class="field">Anderer Vorgang
        <select id="compare-pick">
          ${near.length ? `<optgroup label="Ändern dieselben Dateien">${near.map(option).join("")}</optgroup>` : ""}
          <optgroup label="Alle anderen">${rest.map(option).join("")}</optgroup>
        </select></label>
      <p class="muted">Eine Session liest beide und sagt, ob sie dasselbe wollen, welcher besser ist und was der andere noch übernehmen sollte. Etwa vier Minuten, meist 1 bis 2 USD.</p>`,
  });
  if (ok?.pick) startCompare(c, ok.pick);
}

function details(key, summary, body) {
  return `<details class="more" data-key="${esc(key)}"><summary>${esc(summary)}</summary><div class="more-body">${body}</div></details>`;
}

// -- dialogs ----------------------------------------------------------------------

function confirmDialog({ title, body, ok, comment }) {
  return new Promise((resolve) => {
    const dlg = $("confirm");
    $("confirm-title").textContent = title;
    $("confirm-body").innerHTML = body;
    $("confirm-ok").textContent = ok;
    $("confirm-comment-wrap").hidden = comment == null;
    $("confirm-comment").value = comment || "";
    let settled = false;
    const finish = (value) => {
      if (settled) return;
      settled = true;
      dlg.close();
      resolve(value);
    };
    $("confirm-ok").onclick = () => finish({ comment: $("confirm-comment").value, pick: document.getElementById("compare-pick")?.value });
    $("confirm-cancel").onclick = () => finish(null);
    dlg.onclose = () => finish(null);
    dlg.showModal();
    (comment == null ? $("confirm-ok") : $("confirm-comment")).focus();
  });
}

async function merge(n) {
  const c = cardByRoot(n);
  if (!c || c.actions.merge.blockers.length) return;
  const head = c.stack ? c.root_head_sha : c.head_sha;
  const total = c.assessment ? c.assessment.points.length : 0;
  const unread = total - readCount(c);
  const ok = await confirmDialog({
    title: `#${n} mergen?`,
    ok: "Squash-Merge",
    body: `<p>${md(titleOf(c))}</p>
      ${total ? `<p class="${unread ? "warn" : "ok"}">${unread ? `Noch ${plural(unread, "Stelle", "Stellen")} ungelesen.` : "Alle Stellen gelesen."}</p>` : ""}
      ${c.stack ? `<p class="muted">Nur der unterste PR des Stapels. Die übrigen ${c.stack.length - 1} bleiben offen.</p>` : ""}
      <p class="muted">Gemergt wird Commit ${short(head)}. Kam inzwischen ein neuer dazu, lehnt GitHub ab.</p>`,
  });
  if (ok) act("merge:" + n, `/api/pr/${n}/merge`, { head_sha: head }, `#${n} gemergt`, true);
}

// `prepared`: a comment the caller already has (a comparison's proposal).
async function closePr(n, prepared = null) {
  const c = cardByRoot(n);
  const reason = prepared ?? (c && c.rule.verdict === "drop" ? c.rule.reasons[0] + "." : "");
  const ok = await confirmDialog({
    title: `#${n} schließen?`,
    ok: "Schließen",
    comment: reason,
    body: `<p>${md(c ? titleOf(c) : "")}</p>
      ${prepared != null ? `<p class="warn">Den Kommentar hat der Vergleich vorgeschlagen. Er erscheint unter deinem Namen, bitte prüfen.${/@\w|https?:\/\//.test(prepared) ? " Er enthält einen Link oder eine @-Erwähnung." : ""}</p>` : ""}
      ${c?.stack ? `<p class="muted">Nur #${n}. Die übrigen ${c.stack.length - 1} PRs des Stapels bleiben offen.</p>` : ""}
      <p class="muted">Der Branch bleibt bestehen. Der Kommentar ist optional.</p>`,
  });
  if (ok) act("close:" + n, `/api/pr/${n}/close`, { comment: ok.comment }, `#${n} geschlossen`, true);
}

// -- selection and events ---------------------------------------------------------

function select(id, focusRow = false) {
  if (!id) return;
  selected = id;
  history.replaceState(null, "", "#" + encodeURIComponent(id));
  render();
  $("detail").scrollTop = 0;
  const row = document.querySelector(`[data-select="${CSS.escape(id)}"]`);
  row?.scrollIntoView({ block: "nearest" });
  if (focusRow) row?.focus({ preventScroll: true });
}

document.addEventListener("click", async (e) => {
  // A click anywhere closes an open menu, after its own item ran.
  for (const m of document.querySelectorAll("details.menu[open]")) if (!m.contains(e.target) || e.target.closest(".menu-list")) m.open = false;
  const t = e.target.closest("button");
  if (!t || t.disabled) return;
  const d = t.dataset;
  const c = cardById(selected);
  if (d.select || d.goto) select(d.select || d.goto);
  else if (d.compare) startCompare(c, d.compare);
  else if (d.closeWith != null) closePr(c.root, d.closeWith);
  else if (d.run) run(d.run, c);
  else if (d.expand) {
    if (expanded.has(d.expand)) expanded.delete(d.expand);
    else expanded.add(d.expand);
    render();
  } else if (d.verify) act(`verify:${d.verify}:${d.index}`, `/api/verify/${encodeURIComponent(d.verify)}/${d.index}`, {}, "Gegenprobe gestartet");
  else if (d.snippet) {
    if (snippets.has(d.snippet)) snippets.delete(d.snippet);
    else {
      const res = await fetch("/api/snippet?" + new URLSearchParams({ sha: d.sha, file: d.file, line: d.line }));
      snippets.set(d.snippet, await res.json());
    }
    render();
  }
});

document.addEventListener("change", (e) => {
  if (e.target.id === "hide-done") {
    store.set("hide-done", e.target.checked);
    render();
  } else if (e.target.dataset.read != null) toggleRead(cardById(selected), Number(e.target.dataset.read));
  else if (e.target.dataset.mark) toggleMark(e.target.dataset.mark);
});

document.addEventListener("toggle", (e) => {
  const key = e.target.dataset?.key;
  if (!key) return;
  if (e.target.open) open.add(key);
  else open.delete(key);
}, true);

$("hide-done").checked = store.get("hide-done", false);
$("refresh").addEventListener("click", () => post("/api/refresh").then(load));
$("help-open").addEventListener("click", () => $("help").showModal());
$("help-close").addEventListener("click", () => $("help").close());
$("assess-all").addEventListener("click", async () => {
  const todo = board.cards.filter(needsAssessment);
  if (!todo.length) return;
  const ok = await confirmDialog({
    title: `${plural(todo.length, "Vorgang", "Vorgänge")} bewerten?`,
    ok: "Bewerten",
    body: `<p>Für jeden Vorgang startet eine Claude-Code-Session (${esc(board.model)}), höchstens drei gleichzeitig. Du kannst solange weitermachen.</p>
      <p class="muted">Meist 1 bis 2 USD je Vorgang, höchstens 8 USD. Durchwinken und Schließen werden ausgelassen.</p>`,
  });
  if (!ok) return;
  for (const c of todo) await post(`/api/assess/${encodeURIComponent(c.id)}`);
  load();
});

document.addEventListener("keydown", (e) => {
  if (e.metaKey || e.ctrlKey || e.altKey || document.querySelector("dialog[open]")) return;
  if (["INPUT", "TEXTAREA"].includes(document.activeElement?.tagName) && e.key !== "Escape") return;
  if (!board) return;
  const ids = orderedIds();
  const idx = ids.indexOf(selected);
  const c = cardById(selected);
  switch (e.key) {
    case "j": case "ArrowDown": if (ids.length) select(ids[Math.min(ids.length - 1, idx + 1)], true); break;
    case "k": case "ArrowUp": if (ids.length) select(ids[Math.max(0, idx - 1)], true); break;
    // Enter runs the next step only from the page itself or the selected
    // row; any other focused button, another row too, keeps its own Enter.
    case "Enter": if (c && (e.target === document.body || e.target.id === "detail" || (e.target.matches(".row") && e.target.dataset.select === selected))) run(primaryStep(c).kind, c); else return; break;
    case "a": run("assess", c); break;
    case "m": run("merge", c); break;
    case "u": run("update", c); break;
    case "o": run("open", c); break;
    case "x": run("done", c); break;
    case "r": post("/api/refresh").then(load); break;
    case "?": $("help").showModal(); break;
    default:
      // 1 to 5 tick the points as read.
      if (/^[1-5]$/.test(e.key) && c?.assessment?.points[Number(e.key) - 1]) toggleRead(c, Number(e.key) - 1);
      else return;
  }
  e.preventDefault();
});

window.addEventListener("hashchange", () => {
  const id = decodeURIComponent(location.hash.slice(1));
  if (!id || id === selected) return;
  if (cardById(id)) select(id);
  else selected = id; // the board is not there yet; render() picks it up
});

load();
listen();
