# Labbook: PR-Format und prüfbare Gates

- **Status:** entschieden am 2026-12-21, Umsetzung in Stufen (Ticket [#724](https://github.com/croesnick/kommunalpolitik_ki/issues/724) für Stufe 1 und 2, [#725](https://github.com/croesnick/kommunalpolitik_ki/issues/725) für Stufe 3)
- **Maßstab:** Gates und PR-Format sollen mindestens dem Stand der Technik entsprechen, am besten darüber hinausgehen (Entscheidung vom 21.12.2026)
- **Ergebnis:** Der Prüfbericht als Prosa im PR-Text entfällt. An seine Stelle treten ein kurzer PR-Text, eine Abnahme-Tabelle mit einer Prüfung je Kriterium, „Lücken und Risiken“ und das unabhängige Review nach Schwere in einer aufklappbaren Box. Die Gates wachsen in drei Stufen vom Stand der Technik bis zu Prüfungen der Prüfung selbst

## Anlass

Der Prüfbericht nach dem Lane-Protokoll ist Prosa im PR-Text. PR #723 zeigt das Problem:

- Der Text hat rund 21.000 Zeichen.
- Der Prüfbericht hat 19 Tabellenzeilen und 28 „Entscheidungen“. Ein echter Bug (Timeout von Aufgabe 10) steht dort gleichrangig neben Details wie „±1 € Toleranz“.
- Ob ein „bestanden“ stimmt, prüft keine Maschine. Der PR-Hook prüft nur die Form.
- Jede Korrektur braucht eine neue Prüfrunde von Hand. Bei #723 waren es drei.

Begriffe: Ein **Gate** ist eine Prüfung, die die Plattform vor dem Merge erzwingt. Ein **Pflicht-Check** ist ein Gate in der Branch Protection von GitHub. **Fail-to-pass** heißt: Ein neuer Test scheitert am alten Code und besteht am neuen. **Mutation testing** baut kleine Fehler in den Code ein und prüft, ob ein Test sie bemerkt.

## Was die Firmen tun

Grundlage sind die PR-Vorlagen ihrer Repos, ihre offizielle Doku und ihre Engineering-Blogs. Alle Quellen wurden am 21.12.2026 abgerufen, die Zitate stehen wörtlich auf der Seite.

| Firma | Beschreibung | Testnachweis | Lücken | Was über die Vorlage hinausgeht |
|---|---|---|---|---|
| Anthropic | Summary in 1–3 Punkten, Test plan | Checkliste | Doku: Claude nach Risiken fragen | Code Review als Check-Run, Befunde nach Schwere; gibt nicht frei |
| OpenAI | Summary, Test plan, Issue | ausgeführte Befehle mit Ergebnis | fehlgeschlagenen Befehl nennen | Codex-Belege außerhalb des PR-Texts; Review meldet nur P0 und P1 |
| Meta | Summary, Test Plan, Revert Plan | „exact commands you ran and their output“ | Risiken, Revert Plan | Diff Risk Score, automatisches Landen risikoarmer Diffs |
| Apple | Swift-Release: Explanation, Risk, Testing; WebKit: Tests | `Tests:` oder begründetes Fehlen | Platzhalter, den die CI ablehnt | Platzhalterzeilen als maschinelle Pflicht |
| Google | erste Zeile Was, dann Warum | Chromium `Test:`, entfällt bei voller CI-Abdeckung | „shortcomings … should be mentioned“ | Prüfergebnisse als Status-Chips unter der Beschreibung |

Belege (Auswahl):

- Google: „If there are any shortcomings to the approach, they should be mentioned.“ ([eng-practices](https://google.github.io/eng-practices/review/developer/cl-descriptions.html))
- Phabricator (Meta): „A test plan is a repeatable list of steps which document what you have done to verify the behavior of a change.“ ([Doku](https://secure.phabricator.com/book/phabricator/article/differential_test_plans/))
- React (Meta): „The exact commands you ran and their output“ ([PR-Vorlage](https://github.com/react/react/blob/main/.github/PULL_REQUEST_TEMPLATE.md))
- Swift: „Risk: The (specific) risk to the release for taking the changes.“ ([Release-Vorlage](https://github.com/swiftlang/.github/blob/main/PULL_REQUEST_TEMPLATE/release.md))
- WebKit: Fehlen Tests, muss der Grund „explained in the accompanying commit message“ sein. ([Doku](https://docs.webkit.org/Getting%20Started/ContributingCode.html))
- OpenAI: „Leave the pass checkbox below unchecked until all verification steps pass“ ([PR-Vorlage, Commit 106ecb6](https://github.com/openai/openai-agents-python/blob/106ecb6bfe81894edc57482c0a024be16c8f5fec/.github/PULL_REQUEST_TEMPLATE/pull_request_template.md)); Codex „explicitly communicates these issues“ bei Unsicherheit oder Testfehlern ([Blog](https://openai.com/index/introducing-codex/)); „Codex flags only P0 and P1 issues“ ([Doku](https://learn.chatgpt.com/docs/third-party/github))
- Anthropic: „Test plan checklist“ ([commit-commands](https://github.com/anthropics/claude-plugins-official/blob/main/plugins/commit-commands/README.md)); Code Review „won't approve PRs — that's still a human call“ ([Blog](https://claude.com/blog/code-review))
- GitHub: Copilot-Reviews „do not count toward required approvals“ ([Doku](https://docs.github.com/en/copilot/concepts/agent-capabilities/agent-powered-workflows-and-operations/code-review))

Fünf Muster kehren wieder:

1. Die Zusammenfassung mit dem Warum steht zuerst.
2. Ein eigener Abschnitt belegt die Tests nachvollziehbar, mit Befehl und Ergebnis.
3. Lücken, Risiken und nicht Getestetes werden ausdrücklich benannt.
4. Maschinen prüfen die Struktur des Textes. Die Prüfergebnisse stehen neben der Beschreibung, nicht in ihr.
5. KI-Reviewer melden wenig und nach Schwere gestuft. Die Freigabe bleibt beim Menschen.

## Was empirisch belegt ist

- **Beschreibung und Diff müssen übereinstimmen.** Agenten-PRs, deren Beschreibung dem Code widerspricht, wurden in 28,3 % statt 80,0 % der Fälle angenommen und brauchten 3,5-mal so lange. Der häufigste Widerspruch: „descriptions claim unimplemented changes“ (45,4 %). (Gong et al., [arXiv 2601.04886](https://arxiv.org/abs/2601.04886), MSR '26)
- **Agenten schreiben viel länger.** Agenten schreiben im Median 355 Wörter, Menschen 56 (Watanabe et al., [arXiv 2509.14745](https://arxiv.org/abs/2509.14745), Abschnitt 4.1, angenommen bei TOSEM). Ob die Länge ein Review erleichtert oder erschwert, misst diese Arbeit nicht. Die Autoren halten die Details sogar für möglicherweise hilfreich für Reviewer. Einen geprüften Beleg, dass Länge schadet, haben wir nicht.
- **Verbindlich ist nur, was die Plattform erzwingt.** Bei GitHub meldet ein übersprungener Job „Success“: „A job that is skipped will report its status as "Success"“ ([Doku](https://docs.github.com/en/pull-requests/reference/status-checks)). Anthropic für fehlende Review-Ergebnisse: „Treat that as no verdict rather than as zero findings.“ ([Doku](https://code.claude.com/docs/en/code-review-pull-requests))
- **Abnahmekriterien brauchen eine Prüfung.** Anthropic fragt vor jedem unbeaufsichtigten Lauf, ob der Agent weiß, „what done looks like“ ([Best Practices](https://code.claude.com/docs/en/best-practices)). GitHub Spec Kit markiert offene Punkte als „[NEEDS CLARIFICATION]“ ([Vorlage](https://github.com/github/spec-kit/blob/main/templates/spec-template.md)).
- **Tests der Agenten brauchen selbst eine Prüfung.** OpenAI fand bei 61,1 % der geprüften SWE-bench-Aufgaben Tests, die richtige Lösungen ablehnen können ([SWE-bench Verified](https://openai.com/index/introducing-swe-bench-verified/)).
- **KI-Review blockiert erst nach Messung.** Google rollte AutoCommenter erst bei einer „target useful ratio of 80%“ weiter aus ([arXiv 2405.13565](https://arxiv.org/abs/2405.13565)).

Eine Studie zur Wirkung von „Zusammenfassung zuerst“ fand sich nicht. Das ist Praxis, kein Befund.

## Unser Stand

| Praxis | Stand der Technik | wir heute |
|---|---|---|
| Kurze Beschreibung, Warum zuerst | ja | Summary ja, aber der Prüfbericht macht den Text lang |
| Nachweis neben der Beschreibung, maschinell erzeugt | ja | Prosa im PR-Text, von einem Agenten geschrieben |
| Nur Erzwungenes zählt | ja | Pflicht sind nur „Elixir quality gates“ und „komki-anzeige“; Changesets, Links und Python blockieren nicht; die Harness-Tests laufen gar nicht in der CI |
| Übersprungen zählt als rot | ja | nicht abgesichert |
| Lücken ausdrücklich | ja | ja („nicht geprüft“), aber verstreut |
| Kriterium mit Prüfung | ja | „Fertig wenn“ ist Prosa, die Zuordnung zur Prüfung entsteht in jedem Review neu |
| Struktur maschinell geprüft | ja | ja, der PR-Hook prüft die Form des Prüfberichts |
| Unabhängiges Review | ja | ja, eine Session, die nicht gebaut hat. Das bleibt |
| Befunde nach Schwere | Frontier | nein, alle Punkte gleichrangig |
| Tests werden geprüft (fail-to-pass, Mutanten) | Frontier | nein |
| Beweise als Gate | Frontier | geplant: Lean für die Policy-Engine (#627) |
| Evals als Gate für Modellwechsel | Frontier | A/B-Harness mit Intervall-Gates (#719), noch nicht verbindlich |

## Vorschlag

### Ebene 1: Gates in der Codebasis

| Gate | Was es prüft | Stufe | Grundlage |
|---|---|---|---|
| G1 ein Pflicht-Check „Gates“ | sammelt alle CI-Jobs; übersprungen oder abgebrochen zählt als rot | 1 | GitHub-Doku zu skipped |
| G2 alles in der CI | Changesets, Links, Python, Harness-Tests | 1 | nur Erzwungenes zählt |
| G3 Gate-Dateien geschützt | CODEOWNERS für `.github/`, `.claude/hooks/` und die Gate-Skripte; umgesetzt über die geschützten Pfade, siehe „Umsetzung“ | 1 | GitHub-Doku |
| G4 Struktur des PR-Texts | Pflichtabschnitte, `Closes`/`Refs`, keine Platzhalter mehr | 1 | WebKit, React |
| G5 Abnahme-Tabelle aus der CI | jedes Kriterium aus „Fertig wenn“ hat eine ID und eine Prüfung (Test, Befehl oder „Urteil“); die CI schreibt die Tabelle mit Ergebnis und Link, gebunden an den Head | 2 | Spec Kit, Critique-Chips |
| G6 Beschreibung gegen Diff | behauptete Teständerungen gegen geänderte Testdateien, genannte Dateien gegen den Diff | 2 | Gong et al. |
| G7 Tests prüfen die Änderung | fail-to-pass für neue Tests, dreifacher Lauf gegen Flakiness | 2 | SWE-bench, Meta |
| G8 KI-Review mit gemessener Präzision | Befunde nach Schwere; wir zählen, wie viele behoben werden; blockieren erst ab gemessener Präzision | 2 | Google AutoCommenter |
| G9 Mutation testing auf dem Diff | überlebende Mutanten als Kommentar, nicht blockierend (`muex --since`) | 3 | Google |
| G10 Beweise als Pflicht-Check | Lean baut, kein `sorry`, dazu ein Negativtest: eine absichtlich falsche Variante muss rot werden | 3, nach #627 | AWS Cedar, s2n |
| G11 Evals als Gate für Modellwechsel | ein Pin-Wechsel nur mit QI und KI aus dem A/B-Harness | 3, nach #722 | #719 |
| G12 Ergebnis attestiert | Testergebnis als in-toto-Attestierung an den Commit gebunden; geht, weil das Repo öffentlich ist | 3 | SLSA; Wirkung nicht gemessen |

G1–G4 sind Stand der Technik. G5–G12 gehen darüber hinaus. Jeder dieser Bausteine ist bei großen Teams belegt. Am weitesten gehen G7, G10 und G11: Sie prüfen die Prüfung selbst.

Nicht übertragbar sind ML-Risikoscores und automatisches Landen nach Metas Vorbild. Beides braucht große Historien von Vorfällen und Reverts.

### Ebene 2: PR-Text

```markdown
<Eine Zeile: was die Änderung tut>

**Warum:** <Anlass in 1–3 Sätzen>. Closes #<n>
**Feedback gewünscht zu:** <konkrete Stelle oder „nichts Besonderes“>

## Was sich ändert
<3–5 Punkte oder ein Diff-Bild>

## Abnahme
<Tabelle aus der CI: ID, Kriterium, Prüfung, Ergebnis ✅/❌/⏭, Link; gebunden an den Head>

## Lücken und Risiken
- <nicht erfüllt, nicht geprüft, bewusst offen: je mit Grund und Folgeticket>
- Door · Blast Radius · Rückweg

<details><summary>Unabhängiges Review (Head, Zahl der Befunde)</summary>
🔴 blockierend · 🟡 sollte behoben werden · ⚪ Hinweis, je mit „behoben in <sha>“
Abweichungen vom Bestand
</details>
```

- Sichtbare Prosa höchstens 250 Wörter, Tabellen, Code und Review-Box nicht mitgezählt. Das ist eine Setzung, keine Messung. Sie liegt unter dem Median von Agenten (355) und lässt Raum über dem von Menschen (56). Belegt ist nur der Abstand, nicht der Nutzen der Grenze.
- Der Prüfbericht entfällt in seiner heutigen Form. An seine Stelle treten die Abnahme-Tabelle aus der CI, der Abschnitt „Lücken und Risiken“ und das Review in der aufklappbaren Box.
- Das unabhängige Review bleibt. Es prüft vor allem, ob die Prüfungen die Kriterien wirklich treffen, ob Beschreibung und Diff übereinstimmen und ob es Bugs gibt. Es meldet nur, was zählt, nach Schwere.
- „Entscheidungen“ heißen künftig „Abweichungen vom Bestand“ und stehen im Review. Was du entscheiden musst, steht unter „Lücken und Risiken“.

## Beispiel: #723 im neuen Format

```markdown
A/B-Harness: schwerere Aufgaben 8–10 und Statistik mit Konfidenzintervallen

**Warum:** Die alten Aufgaben trennen die Modelle nicht mehr, und ein Median aus drei Läufen trägt keine Entscheidung. #720 braucht beides, bevor neue Modelle gegen den Pin antreten. Closes #719
**Feedback gewünscht zu:** der Regel für die Rundenzahl (Labbook, „Runden für #720“)

## Was sich ändert
- Drei Aufgaben aus der Ratsarbeit mit automatischer Bewertung, Fixtures erfunden
- Bericht mit gepaartem Vergleich, 95-%-Intervallen, pass^k und Rundenzahl
- Vorlauf am Pin: P 79 % [66; 91], PT 99 %, Differenz +19,8 Punkte [+7,3; +32,3]; für #720 empfohlen: 38 Runden

## Abnahme (715d771f)
| ID | Kriterium | Prüfung | Ergebnis |
|---|---|---|---|
| A1 | Pin je Aufgabe nicht an der Decke | Vorlauf, Labbook Befund 1 | ❌ Aufgabe 8 (93 %), geht nach #722 |
| A2 | jede Kennzahl gepaart, Intervall, pass^k | `grade-ab.test.mjs` | ✅ |
| A3 | Rundenzahl aus dem Vorlauf | `stats.test.mjs`, Labbook | ✅ |
| A4 | Vorlage mit Gates auf Intervallen | Urteil im Review | ✅ |
| A5 | Labbook und README | Urteil, lychee | ✅ |
| A6 | über Nacht machbar | Vorlauf: 141 s und 549 s je Runde | ✅ 3–7,5 h |
| N1 | Aufgaben 1–7 und Pins unverändert | Diff | ✅ |

## Lücken und Risiken
- A1 nicht erfüllt: Aufgabe 8 liegt an der Decke, Aufgabe 9 nur formal darunter. Geht nach #722, entschieden am 21.12.
- Die 25 Harness-Tests laufen nicht in der CI, nur lokal grün.
- Kein Test prüft, dass `run-smoke.mjs` das Timeout je Aufgabe nutzt; das braucht pi und llama-server.
- Door: two-way · Blast Radius: Experiment-Harness · Rückweg: Revert

<details><summary>Unabhängiges Review: 3 Durchgänge, 16 Befunde, alle behoben oder entschieden</summary>

- 🔴 Timeout von Aufgabe 10 wirkte nicht (String gegen Zahl), behoben in 60e2f85c
- 🟡 nur 4 Kennzahlen gepaart, behoben in 60e2f85c und 715d771f
- 🟡 R1 und L fehlten ohne Deutsch-Bewertung, behoben in 60e2f85c
- …

Abweichungen vom Bestand: R1, L und KI stehen in jedem Bericht; der Bewerter liest JSON auch aus Codeblöcken.
</details>
```

Das sind rund 2.500 statt 21.000 Zeichen. Nichts Wichtiges fehlt. Der echte Bug steht als einziger 🔴 oben im Review.

## Entscheidungen

Die nutzende Person hat am 21.12.2026 entschieden:

1. **Format:** Das neue Format des PR-Texts gilt. Der Prüfbericht in heutiger Form entfällt, das unabhängige Review bleibt.
2. **Umfang:** #724 setzt Stufe 1 und 2 um, #725 Stufe 3.
3. **Blockieren:** ❌-Zeilen mit maschineller Prüfung blockieren den Merge, „Urteil“-Zeilen nicht.
4. **Ort:** Das Format lebt im Repo (`.github/pull_request_template.md`, `docs/agents/lane-protocol.md`). Der globale PR-Skill verweist auf die Vorlage eines Repos, wenn es eine hat.

## Umsetzung

#724 kommt in mehreren kleinen PRs, je ein Anliegen:

1. **Format:** Vorlage, Lane-Protokoll, PR-Hook mit den gemeinsamen Regeln in `scripts/pr_text.exs`, PR-Triage
2. **Dev-Loop:** Umstellung auf das neue Format
3. **Sammel-Check „Gates“** über alle CI-Jobs (G1–G4)
4. **Abnahme-Tabelle aus der CI** und Beschreibung gegen Diff (G5, G6)
5. **Tests prüfen die Änderung** (G7)
6. **KI-Review mit gemessener Präzision** (G8)

**G3 ohne CODEOWNERS.** Eine Freigabe durch Code Owner setzt Pflicht-Reviews voraus, und „Pull request authors cannot approve their own pull requests.“ ([GitHub-Doku](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/reviewing-changes-in-pull-requests/approving-a-pull-request-with-required-reviews), abgerufen am 21.12.2026). Hier laufen alle PRs unter dem Konto der nutzenden Person, und die Branch Protection gilt auch für Admins. Ein Pflicht-Review durch Code Owner würde also jeden PR blockieren. Den Schutz der Gate-Dateien übernehmen deshalb die geschützten Pfade: `.github/`, `.claude/`, `docs/agents/`, `scripts/pr_text*`, `scripts/gates*` und `scripts/changesets*` gehen im Dev-Loop immer an die nutzende Person, und die PR-Triage markiert sie. Die Skripte gehören dazu, weil „Gates“ und die Changeset-Prüfung am PR aus dessen eigenem Checkout laufen. Ein PR könnte sie sonst selbst aufweichen. Das weicht vom Vorschlag G3 ab und ist als Entscheidung im Ticket festgehalten.

**Sammel-Check „Gates“** (`scripts/gates.exs`, Workflow `gates.yml`). Er ist der eine Pflicht-Check. Er wartet bis zu 90 Minuten, bis jeder Check am Head fertig ist. Rot ist er, wenn einer scheitert, übersprungen oder abgebrochen wird oder ein erwarteter nie läuft. Damit jeder erwartete Check bei jedem PR läuft, haben die Workflows keine Pfadfilter und keine Job-Bedingungen mehr, und sie laufen für alle Basis-Branches. Ausgenommen ist allein der Pages-Deploy, der bei PRs immer übersprungen wird. Den Version-PR startet `versionen.yml` per `workflow_dispatch`; dort erwartet der Check nur die CI-Jobs. Ohne PR-Format kommen PRs von Bots und von Renovate aus. Renovate legt seine PRs mit dem Token der nutzenden Person an, GitHub führt sie also als „User“ (geprüft an #715). „PR-Text“ erkennt sie deshalb am Branch `renovate/` in diesem Repo. Wer einen roten Job erneut startet, startet auch „Gates“ neu, denn „Gates“ endet beim ersten roten Check. Die Tests in `scripts/gates/test/` zeigen für jeden Fehlerfall, dass das Gate rot wird („verify the verifier“).

Die Quellen der Recherche wurden am 21.12.2026 abgerufen. 16 Belege aus beiden Recherchen und alle in diesem Labbook zitierten Stellen wurden zusätzlich an der Quelle gegen den Wortlaut geprüft.
