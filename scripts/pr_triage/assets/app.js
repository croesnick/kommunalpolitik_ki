// Page of the PR triage (#695). Renders /api/board, re-reads it whenever the
// server announces a change (server-sent events), and sends clicks to the
// server with the start token. No framework: the page is one list of cards.
"use strict";

const TOKEN = document.querySelector('meta[name="triage-token"]').content;
const $ = (id) => document.getElementById(id);

let board = null;
let filter = null;
let focusId = null;
const open = new Set(); // keys of expanded <details>
const snippets = new Map(); // point key -> snippet or {error}
const busy = new Set(); // action keys waiting for the server

// -- helpers ------------------------------------------------------------------

const esc = (s) =>
  String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);

// Backticks become code, #123 a link to the issue or PR (outside code only).
function md(s) {
  const repo = board ? `https://github.com/${board.repo}` : "";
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

const short = (sha) => (sha || "").slice(0, 8);
const when = (iso) => (iso ? new Date(iso).toLocaleString("de-DE", { dateStyle: "short", timeStyle: "short" }) : "");
const verdictOf = (key) => board.verdicts.find((v) => v.key === key);

function toast(text, bad = false) {
  const el = document.createElement("div");
  el.className = "toast" + (bad ? " bad" : "");
  el.textContent = text;
  $("toasts").append(el);
  setTimeout(() => el.remove(), bad ? 9000 : 5000);
}

async function post(path, body = {}) {
  const res = await fetch(path, {
    method: "POST",
    headers: { "content-type": "application/json", "x-triage-token": TOKEN },
    body: JSON.stringify(body),
  });
  let data = {};
  try {
    data = await res.json();
  } catch (_) {
    data = { ok: false, error: `HTTP ${res.status}` };
  }
  return data;
}

async function act(key, path, body, okText) {
  busy.add(key);
  render();
  try {
    const data = await post(path, body);
    if (data.ok === false) toast(data.error || "Abgelehnt", true);
    else toast(data.message || okText);
  } catch (e) {
    toast("Server nicht erreichbar: " + e.message, true);
  } finally {
    busy.delete(key);
    await load();
  }
}

// -- data -----------------------------------------------------------------------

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
  events.onerror = () => {
    // The browser reconnects by itself; a reload catches what was missed.
    setTimeout(load, 3000);
  };
}

// -- rendering ------------------------------------------------------------------

function visible(card) {
  if (filter && card.verdict !== filter) return false;
  if ($("hide-done").checked && card.done) return false;
  return true;
}

function render() {
  if (!board) return;
  const cards = board.cards || [];
  const prs = board.pr_count || 0;

  $("meta").textContent = board.repo
    ? `${board.repo} · main ${short(board.main_sha)} · Fakten vom ${when(board.fetched_at)}`
    : "Noch keine Fakten";
  $("dry-run").hidden = !board.dry_run;
  const problems = [board.error, ...(board.errors || []).map((e) => "Fakten nicht lesbar: " + e)].filter(Boolean);
  $("error").hidden = problems.length === 0;
  $("error").textContent = problems.join(" · ");
  $("lead").textContent = cards.length
    ? `${prs} offene Pull Requests in ${cards.length} Vorgängen. ${cards.filter((c) => c.assessment && !c.assessment.stale).length} davon mit aktueller Bewertung.`
    : board.refreshing
      ? "Fakten werden abgerufen …"
      : "";
  const refresh = $("refresh");
  refresh.classList.toggle("busy", !!board.refreshing);
  refresh.disabled = !!board.refreshing;

  $("tally").innerHTML = board.verdicts
    .map((v) => {
      const own = cards.filter((c) => c.verdict === v.key);
      const n = own.reduce((sum, c) => sum + c.members.length, 0);
      const sub = n === own.length ? v.sub : `${n} PRs, ${v.sub}`;
      return `<button type="button" data-filter="${v.key}" aria-pressed="${filter === v.key}" title="Taste ${v.step}">
        <span class="num u-${v.key}">${own.length}</span><span class="lab u-${v.key}">${esc(v.label)}</span><span class="sub">${esc(sub)}</span></button>`;
    })
    .join("");

  const done = cards.filter((c) => c.done).length;
  $("progress").textContent = `${done} von ${cards.length} Vorgängen erledigt`;

  const steps = board.verdicts
    .map((v) => {
      const own = cards.filter((c) => c.verdict === v.key && visible(c));
      if (!own.length) return "";
      return `<section class="step"><div class="step-head"><span class="eyebrow">Schritt ${v.step} von 6</span>
        <h2>${esc(v.label)}</h2><p class="muted">${esc(v.sub)}</p></div>
        <div class="cards">${own.map(cardHtml).join("")}</div></section>`;
    })
    .join("");

  $("steps").innerHTML =
    steps || `<p class="empty">${board.refreshing ? "Fakten werden abgerufen …" : "Nichts zu zeigen."}</p>`;

  for (const el of document.querySelectorAll("details[data-key]")) el.open = open.has(el.dataset.key);
  if (focusId) document.querySelector(`[data-card="${focusId}"]`)?.classList.add("focus");
}

function cardHtml(c) {
  const repoUrl = `https://github.com/${board.repo}`;
  const nr = c.stack
    ? `<a href="${repoUrl}/pull/${c.root}" target="_blank" rel="noopener">#${c.root}</a> … <a href="${repoUrl}/pull/${c.tip}" target="_blank" rel="noopener">#${c.tip}</a>`
    : `<a href="${esc(c.url)}" target="_blank" rel="noopener">#${c.root}</a>`;
  const v = verdictOf(c.verdict);
  const source = c.source === "agent" ? "Bewertung" : "Regel";
  const a = c.assessment;

  let h = `<article class="card${c.done ? " done" : ""}" data-card="${esc(c.id)}">
    <div class="card-head">
      <div class="ttl"><span class="nr">${nr}</span><h3>${md(c.title)}</h3></div>
      <div><span class="pill ${c.verdict}">${esc(v.label)}</span><div class="source">${source}</div></div>
    </div>
    <div class="chips">${c.chips.map((ch) => `<span class="chip ${ch.tone || ""}">${md(ch.label)}</span>`).join("")}
      <span class="chip">+${c.additions} / −${c.deletions}, ${c.files} Dateien</span></div>`;

  const ruleNote = c.source === "agent" && c.rule.verdict !== c.verdict ? ` (Regel: ${esc(verdictOf(c.rule.verdict).label)})` : "";
  if (c.rule.reasons.length)
    h += `<ul class="reasons">${c.rule.reasons.map((r) => `<li>${md(r)}</li>`).join("")}</ul>`;

  if (a) h += assessmentHtml(c, a, ruleNote);
  h += jobHtml(c);
  if (c.stack) h += stackHtml(c);
  if (c.overlaps.length)
    h += details(`${c.id}-overlaps`, `Berührt dieselben Dateien wie ${c.overlaps.length} andere Vorgänge`,
      `<ul>${c.overlaps.map((o) => `<li>${md(`#${o.root}`)}: ${o.files.slice(0, 8).map((f) => `<code>${esc(f)}</code>`).join(", ")}${o.files.length > 8 ? " …" : ""}</li>`).join("")}</ul>`);
  h += actionsHtml(c);
  return h + "</article>";
}

function assessmentHtml(c, a, ruleNote) {
  let h = `<p class="summary">${md(a.summary)}</p>`;
  if (a.why) h += `<p class="muted">${md(a.why)}${ruleNote}</p>`;
  if (a.points.length) {
    h += `<div class="du"><span class="eyebrow">Darauf musst du selbst schauen</span><ol class="points">${a.points
      .map((p, i) => pointHtml(c, p, i, true))
      .join("")}</ol></div>`;
  }
  if (a.next) h += `<p class="next"><b>Weiter</b><span>${md(a.next)}</span></p>`;
  const more = [];
  if (a.effort) more.push(`<li><b>Aufwand:</b> ${md(a.effort)}</li>`);
  if (a.confidence) more.push(`<li><b>Sicherheit:</b> ${md(a.confidence)}</li>`);
  if (a.dropped) more.push(`<li>${a.dropped} Stellen verworfen, weil es die Zeile im Head-Commit nicht gibt.</li>`);
  for (const [i, p] of a.elsewhere.entries()) more.push(`<li>${pointHtml(c, p, i, false)}</li>`);
  if (more.length) h += details(`${c.id}-more`, a.elsewhere.length ? `Mehr dazu, mit ${a.elsewhere.length} Befunden am Altbestand` : "Mehr dazu", `<ul>${more.join("")}</ul>`);
  const cost = a.cost_usd != null ? `, ${a.cost_usd.toFixed(2)} USD` : "";
  h += `<p class="meta-line">Bewertet ${when(a.at)} für ${short(a.head_sha)} gegen main ${short(a.main_sha)}, ${esc(a.model)}${cost}${
    a.stale ? ` · <span class="stale">veraltet: neuer Commit oder main hat eine der Dateien geändert</span>` : ""}</p>`;
  return h;
}

function pointHtml(c, p, i, verifiable) {
  const key = `${c.id}:${verifiable ? "p" : "e"}:${i}`;
  const labels = { unchecked: "ungeprüft", confirmed: "bestätigt", refuted: "widerlegt", unclear: "unklar" };
  const check = verifiable ? `<span class="check ${p.check}" title="Gegenprobe">${labels[p.check] || p.check}</span>` : "";
  const verifyKey = `verify:${c.id}:${i}`;
  const verifyBtn =
    verifiable && p.check === "unchecked"
      ? `<button type="button" class="linkbtn" data-verify="${esc(c.id)}" data-index="${i}" ${busy.has(verifyKey) || c.job ? "disabled" : ""}>Gegenprobe</button>`
      : "";
  const snip = snippets.get(key);
  let snippetHtml = "";
  if (snip && snip.error) snippetHtml = `<p class="check-note">${esc(snip.error)}</p>`;
  else if (snip)
    snippetHtml = `<div class="snippet"><pre>${snip.lines
      .map((l, j) => {
        const no = snip.from + j;
        return `<span class="ln${no === snip.line ? " hit" : ""}"><span class="no">${no}</span>${esc(l)}</span>`;
      })
      .join("")}</pre></div>`;

  return `<li class="point"><div class="point-head">${check}<code>${esc(p.file)}:${p.line}</code>
      <span class="point-links">
        <button type="button" class="linkbtn" data-snippet="${esc(key)}" data-sha="${esc(p.sha)}" data-file="${esc(p.file)}" data-line="${p.line}">${snip ? "Code zu" : "Code"}</button>
        ${p.diff ? `<a href="${esc(p.diff)}" target="_blank" rel="noopener">im Diff</a>` : ""}
        <a href="${esc(p.blob)}" target="_blank" rel="noopener">Datei</a>
        ${verifyBtn}
      </span></div>
    <span>${md(p.why)}</span>
    ${p.check_note ? `<span class="check-note">${md(p.check_note)}</span>` : ""}
    ${snippetHtml}</li>`;
}

function jobHtml(c) {
  if (!c.job) return "";
  const kind = c.job.kind === "verify" ? "Gegenprobe" : "Bewertung";
  if (c.job.error) return `<p class="job err">${kind} gescheitert: ${esc(c.job.error)}</p>`;
  if (c.job.started) return `<p class="job"><span class="btn ghost busy" aria-hidden="true"></span>${kind} läuft seit ${when(c.job.started)}</p>`;
  return `<p class="job muted">${kind} wartet auf einen freien Platz</p>`;
}

function stackHtml(c) {
  const rows = c.stack
    .map((m) => {
      const ci = { green: "grün", red: "rot", pending: "läuft", none: "–" }[m.ci];
      const report = m.report_after == null ? "–" : m.report_after === 0 ? "aktuell" : `+${m.report_after}`;
      return `<tr><td class="num"><a href="${esc(m.url)}" target="_blank" rel="noopener">#${m.number}</a></td><td>${md(m.title)}</td>
        <td class="num">+${m.additions} / −${m.deletions}</td><td>${ci}</td><td>${m.conflicts_base.length ? "Konflikt" : ""}</td><td class="num">${report}</td></tr>`;
    })
    .join("");
  return details(`${c.id}-stack`, `Alle ${c.stack.length} PRs des Stapels`,
    `<div class="scroll"><table class="members"><thead><tr><th>PR</th><th>Inhalt</th><th>Umfang</th><th>CI</th><th>Basis</th><th>Prüfbericht</th></tr></thead><tbody>${rows}</tbody></table></div>`);
}

function actionsHtml(c) {
  const a = c.actions;
  const assessing = !!(c.job && !c.job.error);
  const assessLabel = c.assessment ? (c.assessment.stale ? "Neu bewerten" : "Nochmal bewerten") : "Bewerten lassen";
  const mergeOk = a.merge.blockers.length === 0;
  const which = c.stack ? ` #${c.root}` : "";
  let h = `<div class="actions">
    <button type="button" class="btn${busy.has("assess:" + c.id) ? " busy" : ""}" data-assess="${esc(c.id)}" ${assessing ? "disabled" : ""}>${assessLabel}</button>
    <button type="button" class="btn primary${busy.has("merge:" + c.root) ? " busy" : ""}" data-merge="${c.root}" ${mergeOk ? "" : "disabled"} title="${esc(a.merge.blockers.join("; "))}">${c.stack ? `#${c.root} mergen` : "Mergen"}</button>`;
  if (a.update) h += `<button type="button" class="btn${busy.has("update:" + c.root) ? " busy" : ""}" data-update="${c.root}">${c.stack ? `#${c.root} auf main aktualisieren` : "Auf main aktualisieren"}</button>`;
  if (a.rerun) h += `<button type="button" class="btn${busy.has("rerun:" + c.root) ? " busy" : ""}" data-rerun="${c.root}">CI neu starten</button>`;
  h += `<button type="button" class="btn danger" data-close="${c.root}">${c.stack ? `#${c.root} schließen` : "Schließen"}</button>
    <a class="btn ghost" href="${esc(c.url)}" target="_blank" rel="noopener">Auf GitHub</a>
    <span class="grow"></span>
    <label><input type="checkbox" data-done="${esc(c.id)}" ${c.done ? "checked" : ""}> erledigt</label>`;
  if (a.merge.blockers.length) h += `<p class="blockers">Mergen${which} geht nicht: ${a.merge.blockers.map(esc).join("; ")}</p>`;
  else if (c.stack) h += `<p class="blockers">Nach dem Merge hängt GitHub #${c.stack[1].number} auf main um, der Stapel geht von unten hinein.</p>`;
  return h + "</div>";
}

function details(key, summary, body) {
  return `<details class="more" data-key="${esc(key)}"><summary>${esc(summary)}</summary>${body}</details>`;
}

// -- dialogs --------------------------------------------------------------------

function confirmDialog({ title, body, ok, comment }) {
  return new Promise((resolve) => {
    const dlg = $("confirm");
    $("confirm-title").textContent = title;
    $("confirm-body").innerHTML = body;
    $("confirm-ok").textContent = ok;
    $("confirm-comment-wrap").hidden = comment == null;
    $("confirm-comment").value = comment || "";
    const finish = (value) => {
      dlg.close();
      $("confirm-ok").onclick = $("confirm-cancel").onclick = null;
      resolve(value);
    };
    $("confirm-ok").onclick = () => finish({ comment: $("confirm-comment").value });
    $("confirm-cancel").onclick = () => finish(null);
    dlg.onclose = () => resolve(null);
    dlg.showModal();
    (comment == null ? $("confirm-ok") : $("confirm-comment")).focus();
  });
}

const cardById = (id) => board.cards.find((c) => c.id === id);
const cardByRoot = (n) => board.cards.find((c) => c.root === n);

async function merge(n) {
  const c = cardByRoot(n);
  if (!c || c.actions.merge.blockers.length) return;
  const points = c.assessment ? c.assessment.points.filter((p) => p.check !== "refuted").length : 0;
  const head = c.stack ? c.root_head_sha : c.head_sha;
  const ok = await confirmDialog({
    title: `#${n} mergen?`,
    ok: "Squash-Merge",
    body: `<p>${md(c.stack ? c.stack[0].title : c.title)}</p><ul>
      ${c.stack ? `<li>Nur der unterste PR des Stapels. Die übrigen ${c.stack.length - 1} bleiben offen.</li>` : ""}
      <li>Head <code>${short(head)}</code>. GitHub lehnt ab, falls inzwischen ein neuer Commit kam.</li>
      <li>Urteil: ${esc(verdictOf(c.verdict).label)}${c.assessment ? "" : ", ohne Bewertung durch einen Agenten"}</li>
      ${points ? `<li>${points} Stellen zum selbst Ansehen. Gelesen?</li>` : ""}
      <li>Der Server prüft CI und Mergebarkeit beim Klick noch einmal.</li></ul>`,
  });
  if (ok) act("merge:" + n, `/api/pr/${n}/merge`, { head_sha: head }, `#${n} gemergt`);
}

async function closePr(n) {
  const c = cardByRoot(n);
  const reason = c && c.rule.verdict === "drop" ? c.rule.reasons[0] + "." : "";
  const ok = await confirmDialog({
    title: `#${n} schließen?`,
    ok: "Schließen",
    comment: reason,
    body: `<p>${md(c ? c.title : "")}</p><p class="muted">Der Branch bleibt bestehen. Der Kommentar ist optional.</p>`,
  });
  if (ok) act("close:" + n, `/api/pr/${n}/close`, { comment: ok.comment }, `#${n} geschlossen`);
}

// -- events ---------------------------------------------------------------------

document.addEventListener("click", async (e) => {
  const t = e.target.closest("button, [data-filter]");
  if (!t) return;
  const d = t.dataset;
  if (d.filter) {
    filter = filter === d.filter ? null : d.filter;
    render();
  } else if (d.assess) {
    act("assess:" + d.assess, `/api/assess/${encodeURIComponent(d.assess)}`, {}, "Bewertung gestartet");
  } else if (d.verify) {
    act(`verify:${d.verify}:${d.index}`, `/api/verify/${encodeURIComponent(d.verify)}/${d.index}`, {}, "Gegenprobe gestartet");
  } else if (d.merge) {
    merge(Number(d.merge));
  } else if (d.close) {
    closePr(Number(d.close));
  } else if (d.update) {
    act("update:" + d.update, `/api/pr/${d.update}/update`, {}, "Aktualisiert");
  } else if (d.rerun) {
    act("rerun:" + d.rerun, `/api/pr/${d.rerun}/rerun`, {}, "Neu gestartet");
  } else if (d.snippet) {
    if (snippets.has(d.snippet)) snippets.delete(d.snippet);
    else {
      const q = new URLSearchParams({ sha: d.sha, file: d.file, line: d.line });
      const res = await fetch("/api/snippet?" + q);
      snippets.set(d.snippet, await res.json());
    }
    render();
  }
});

document.addEventListener("change", (e) => {
  if (e.target.dataset.done) act("done:" + e.target.dataset.done, `/api/done/${encodeURIComponent(e.target.dataset.done)}`, {}, "Gespeichert");
  if (e.target.id === "hide-done") render();
});

document.addEventListener("toggle", (e) => {
  const key = e.target.dataset?.key;
  if (!key) return;
  if (e.target.open) open.add(key);
  else open.delete(key);
}, true);

$("refresh").addEventListener("click", () => post("/api/refresh").then(load));
$("assess-all").addEventListener("click", async () => {
  const todo = board.cards.filter((c) => (!c.assessment || c.assessment.stale) && !c.job && c.verdict !== "go" && c.verdict !== "drop" && !c.done);
  if (!todo.length) return toast("Alles bewertet");
  const ok = await confirmDialog({
    title: `${todo.length} Vorgänge bewerten?`,
    ok: "Bewerten",
    body: `<p>Je Vorgang startet eine Claude-Code-Session (${esc(board.model)}), höchstens drei gleichzeitig. Ein großer Stapel kostet einige Dollar.</p>`,
  });
  if (!ok) return;
  for (const c of todo) await post(`/api/assess/${encodeURIComponent(c.id)}`);
  load();
});
$("help-open").addEventListener("click", () => $("help").showModal());
$("help-close").addEventListener("click", () => $("help").close());

document.addEventListener("keydown", (e) => {
  if (e.metaKey || e.ctrlKey || e.altKey || document.querySelector("dialog[open]")) return;
  if (["INPUT", "TEXTAREA"].includes(document.activeElement?.tagName)) return;
  const shown = [...document.querySelectorAll("[data-card]")];
  const idx = shown.findIndex((el) => el.dataset.card === focusId);
  const focusCard = (i) => {
    const el = shown[Math.max(0, Math.min(shown.length - 1, i))];
    if (!el) return;
    focusId = el.dataset.card;
    document.querySelectorAll(".card.focus").forEach((x) => x.classList.remove("focus"));
    el.classList.add("focus");
    el.scrollIntoView({ block: "nearest", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  };
  const c = focusId && cardById(focusId);
  switch (e.key) {
    case "j": focusCard(idx + 1); break;
    case "k": focusCard(idx - 1); break;
    case "o": if (c) window.open(c.url, "_blank", "noopener"); break;
    case "a": if (c) act("assess:" + c.id, `/api/assess/${encodeURIComponent(c.id)}`, {}, "Bewertung gestartet"); break;
    case "m": if (c) merge(c.root); break;
    case "u": if (c && c.actions.update) act("update:" + c.root, `/api/pr/${c.root}/update`, {}, "Aktualisiert"); break;
    case "x": if (c) act("done:" + c.id, `/api/done/${encodeURIComponent(c.id)}`, {}, "Gespeichert"); break;
    case "r": post("/api/refresh").then(load); break;
    case "?": $("help").showModal(); break;
    case "0": filter = null; render(); break;
    default:
      if (/^[1-6]$/.test(e.key) && board) {
        const v = board.verdicts.find((x) => String(x.step) === e.key);
        filter = filter === v.key ? null : v.key;
        render();
      } else return;
  }
  e.preventDefault();
});

load();
listen();
