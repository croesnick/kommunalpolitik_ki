# Realmodell-Smoke-Test (Ticket #158)

Fünf Aufgaben plus Compaction-Experiment gegen den **echten** llama-server
(Gemma 4 26B) der komki-Instanz — die Ergänzung der Mock-Experimente aus
[2026-10-24](../../../../../docs/research/2026-10-24-pi-package-experiments.md).
Ergebnisse: [Labbook 2026-10-30](../../../../../docs/research/2026-10-30-pi-realmodell-smoke-test.md).

Der Smoke-Test dokumentierte in Aufgabe 1 eine Qualitätslücke (Eigenanteil
fehlt in jeder Zusammenfassung unter natürlichem Prompt). Der
[`run-top-bench.mjs`](#benchmark-aufgabe-1) misst dagegen gegen explizit
definiertes gewünschtes Verhalten (Muss-Kriterien K1–K8) in zwei
Prompt-Varianten — natürlich vs. spec-explizit, je drei Läufe.

Der Harness startet llama-server **nicht** selbst. Er erwartet die laufende
komki-Instanz (`KOMKI_HOME`, default `~/.local/share/komki`), liest Port und
API-Key aus ihr und verweigert den Lauf mit klarer Meldung, wenn
`/health` nicht antwortet. Zwischen pi und llama-server liegt ein
Logging-Forward-Proxy (`../lib/provider.mjs`): Er leitet Requests 1:1 weiter
und zeichnet jeden Request/Response als JSONL auf — der Messdatenbestand
(Latenz, Usage, Tool-Calls, Fehlerkorpus) für den Smoke-Test.

## Voraussetzungen

- pi 1.4.0, Node 24.22.1
- Laufende komki-Instanz mit llama-server: `komki up` (Health und API-Key-Pflicht werden geprüft)
- Die zwei vendored Packages (GO 2026-10-30, siehe Ticket #158):

```bash
export KOMKI_PI_EXPERIMENTS_DIR="${TMPDIR:-/tmp}/komki-pi-experiments"
mkdir -p "$KOMKI_PI_EXPERIMENTS_DIR/pkgs" "$KOMKI_PI_EXPERIMENTS_DIR/vendor"

npm pack @juicesharp/rpiv-todo@2.15.0 @juicesharp/rpiv-ask-user-question@2.15.0 \
  --pack-destination "$KOMKI_PI_EXPERIMENTS_DIR/pkgs"

cd "$KOMKI_PI_EXPERIMENTS_DIR/vendor"
printf '{\n  "name": "komki-pi-vendor",\n  "private": true,\n  "version": "0.0.0"\n}\n' > package.json
pnpm add --ignore-scripts \
  ../pkgs/juicesharp-rpiv-todo-2.15.0.tgz \
  ../pkgs/juicesharp-rpiv-ask-user-question-2.15.0.tgz
```

## Ausführen

```bash
# Aufgaben 1–4, 6, 7 und 8–10 (headless): TOP zusammenfassen, Quellen
# extrahieren, Text redigieren, Todo-Workflow, Compaction-Experiment,
# Bürgerinformation, die schwereren Aufgaben aus #719
node apps/komki_cli/experiments/pi_packages/smoke/run-smoke.mjs

# Aufgabe 5 (interaktives TUI unter tmux): ask_user_question
node apps/komki_cli/experiments/pi_packages/smoke/run-tui.mjs --root <run-root>
```

Optionen von `run-smoke.mjs`: `--only 1,2,3,4,6,7` (Teilmenge) und
`--root <dir>` (eigenes Laufverzeichnis). Der Standard-Lauf schreibt unter
`$KOMKI_PI_EXPERIMENTS_DIR/runs/<timestamp>/`. Die Gesamtübersicht
(`results.json`, `SMOKE.md`) wird aus allen `results/*.json` des Roots
zusammengesetzt — Teil-Nachläufe mit `--only` überschreiben sie nicht.

## Benchmark: Aufgabe 1

```bash
# TOP-Benchmark gegen Muss-Kriterien K1–K8 (siehe Labbook): zwei
# Prompt-Varianten (natürlich / spec-explizit), je drei Läufe
node apps/komki_cli/experiments/pi_packages/smoke/run-top-bench.mjs --root <run-root> [--runs 3]
```

Gewünschtes Verhalten ist im Skript definiert und im Labbook begründet
(Sitzungsmappe-Vorlage, Finanzierungs-TOPs, Quellenpflicht). Verdikt-Maßstab:
Variante B (explizit) liefert alle Kriterien in jedem Lauf — sonst läge ein
Modelldefizit statt Prompt-Sensitivität vor.

## Modell als Parameter und Modell-A/B (Ticket #285)

Ohne `--gguf` läuft `run-smoke.mjs` unverändert gegen die komki-Instanz. Mit
`--gguf` startet der Harness einen eigenen Staging-llama-server
([`staging-server.mjs`](staging-server.mjs)): gleiche Flags wie der
Produktivstart, aber ohne Seatbelt-Profil, auf eigenem Port, mit eigenem Key
und Log unter `<root>/server/`. Er beendet ihn am Ende wieder.

```bash
node apps/komki_cli/experiments/pi_packages/smoke/run-smoke.mjs \
  --gguf ~/.local/share/komki/models-staging/<datei>.gguf --port 49611 \
  --sampling '{"temp":1.0,"top-p":0.95,"top-k":64}' --seed 285001 \
  [--ctx 131072] [--timeout-factor 6] [--only 1,2,3,4,6] [--root <dir>]
```

Der A/B selbst besteht aus drei Skripten:

```bash
# 1. Kandidaten stagen: feste Revision, SHA-256 vor und nach dem Download
node smoke/stage-gguf.mjs --repo <hf-repo> --revision <commit> --file <gguf> --sha256 <hex>

# 2. Preflight-Check, dann Warm-up + n Messläufe je Arm, interleaved (A B C …)
node smoke/run-ab.mjs --root <ab-root> --preflight
node smoke/run-ab.mjs --root <ab-root> [--runs 3] [--timeout-factor 6]

# 3. Verblinden, manuell bewerten (blind/grades.json), entblinden
node smoke/grade-ab.mjs blind  --root <ab-root>
node smoke/grade-ab.mjs report --root <ab-root>
```

Arme, Revisionen, Prüfsummen und Sampling stehen in [`ab-arms.mjs`](ab-arms.mjs),
die vorab registrierten Checklisten in [`grade-ab.mjs`](grade-ab.mjs) und
[`criteria.mjs`](criteria.mjs). `run-ab.mjs` ist fortsetzbar: Läufe mit
`results.json` werden übersprungen. Protokoll und Ergebnisse:
[Labbook 2026-10-31](../../../../../docs/research/2026-10-31-modell-ab.md).

Das Build-A/B (#320) variiert statt des GGUFs die Binärdatei: Die Arme
`V7`/`V8` in `ab-arms.mjs` tragen die Produktivkonfiguration nach #319
(Thinking aus per `--reasoning off`, MTP-Drafter) je auf llama-server 0.7.0
(Homebrew-Pin) und 0.8.0 (side-by-side aus dem Release-Bundle b11960). Ein
Arm mit `bin` überschreibt `KOMKI_LLAMA_SERVER`; `run-ab.mjs` reicht ihn als
`--bin` an `run-smoke.mjs` weiter und notiert Version und SHA-256 der
Binärdatei je Arm im Provenance-Protokoll.

```bash
node smoke/run-ab.mjs --root <ab-root> --arms V7,V8 --preflight
node smoke/run-ab.mjs --root <ab-root> --arms V7,V8 --runs 3 \
  --timeout-factor 6 --seed-base 320000
node smoke/grade-ab.mjs blind --root <ab-root>   # dann blind/grades.json ausfüllen
node smoke/grade-ab.mjs report --root <ab-root> --reference V7
```

Das A/B zu 0.9.0 (#372) ergänzt den Arm `V9` (Release-Bundle b12110,
side-by-side) und läuft mit `--arms V7,V8,V9 --seed-base 372000`. Seit #372
liest der Harness die draft acceptance des MTP-Drafters aus dem llama-Log
(gepoolt und je Aufgabe im Bericht). Der Bericht listet außerdem Läufe, in
denen eine Messgröße fehlt, als Hinweis auf ein geändertes Log-Format.
Der Arm `VB` ist das Homebrew-Bottle 0.9.0 samt ggml-Bottle, hergerichtet
neben der Live-Instanz. Herkunft und Skript stehen im Labbook zu #372.

Das Modell-A/B zu Inkling 2 Mini (#642) vergleicht den Produktivstart `G`
mit `IL` und `IH` (Inkling, reasoning effort low und high), alle auf dem
Release-Bundle b12720. Es bringt Aufgabe 7 mit (Bürgerinformation, freies
Schreiben auf Deutsch) und eine blinde Deutsch-Checkliste (D1–D5, Fehler je
100 Wörter) für die Aufgaben 1, 3 und 7. `grade-ab.mjs` verblindet Aufgabe 7
und bewertet Deutsch nur, wenn die Läufe Aufgabe 7 enthalten. Ältere Studien
behalten ihre Punkte und Gates; ihr Bericht zeigt zwei zusätzliche Spalten
(Deutsch, Fehler je 100 Wörter), und Gate Q des Referenzarms steht für jede
`--reference` auf „–“. Ohne `--only` misst `run-smoke.mjs` Aufgabe 7 mit.

```bash
node smoke/run-ab.mjs --root <ab-root> --arms G,IL,IH --runs 3 \
  --only 1,2,3,4,6,7 --timeout-factor 6 --seed-base 642000
node smoke/grade-ab.mjs report --root <ab-root> --reference G
```

## Schwerere Aufgaben und Statistik (#719)

Die Aufgaben 1–3 trennen die Modelle kaum noch: Jeder Arm aus #285 und
#642 holt dort fast alle Punkte. Aufgabe 7 trennt noch, ist aber klein und
wird überwiegend von Hand bewertet. #719 bringt drei schwerere Aufgaben
aus der Ratsarbeit. Sie verlangen strukturierte Antworten und werden ohne
Menschen bewertet ([`hard-tasks.mjs`](hard-tasks.mjs)). Dadurch können sie
so oft laufen, wie die Statistik es verlangt.

| Aufgabe | Was das Modell tut | Fallen |
|---|---|---|
| 8 Finanzierung | rechnet die Förderung einer Schulsanierung nach Richtlinie nach | nicht förderfähige Posten, Deckel für Nebenkosten, Höchstbetrag, falscher Eigenanteil in der Vorlage |
| 9 Faktencheck | trennt den verbindlichen Stand aus vier Unterlagen | Änderungsantrag und Vertagung mitten in der Niederschrift, Pressemitteilung meldet die Vorlage, Eröffnung nur „angestrebt“ |
| 10 Sitzungsmappe | wertet eine 110 KB lange Mappe mit 24 TOPs aus | pis `read` liefert höchstens 50 KB, also drei Lesezugriffe; Beträge in T€ und Mio. €, genau 100.000 €, Fristen am Stichtag |

Die Fixtures sind erfunden ([`fixtures-hard.mjs`](fixtures-hard.mjs),
[`sitzungsmappe.mjs`](sitzungsmappe.mjs)). Die Mappe entsteht
deterministisch aus einer Liste der TOPs, aus der sich auch die
erwarteten Antworten berechnen. Jeder Punkt zählt 1. Die Kernpunkte je
Aufgabe (`kern`) entscheiden, ob ein Lauf als gelungen zählt.

Der Bericht von `grade-ab.mjs report` hat dazu einen Abschnitt „Statistik“
([`stats.mjs`](stats.mjs)):

- Anteil der Punkte je Aufgabe und Arm, mit 95-%-Konfidenzintervall
- Vergleich mit der Referenz, gepaart über dieselbe Runde: Punkte als
  Differenz in Prozentpunkten; Zeiten, Raten, Token und Speicher als Faktor;
  Zähler je Lauf wie Tool-Fehler oder Abbrüche als Differenz
- pass^k je Aufgabe: die Wahrscheinlichkeit, dass k Läufe alle gelingen
- benötigte Runden, um einen Unterschied von 5, 10 oder 15 Punkten zu finden
- Gates QI (Intervall der neuen Aufgaben gegen eine Marge) und KI
  (Intervall des Faktors der Gesamtdauer); R1 und L aus #642 stehen jetzt in
  jedem Bericht, auch ohne Deutsch-Bewertung

Wie eine Studie das vorab festlegt, steht in der
[Vorlage für die Pre-Registration](preregistration-vorlage.md). Herleitung
und Vorlauf: [Labbook 2026-12-21](../../../../../docs/research/2026-12-21-ab-harness-schwerere-aufgaben.md).
Der Vorlauf am Pin empfiehlt 38 Runden, um einen Unterschied von 10 Punkten
zu finden. Pin gegen einen Kandidaten dauert damit je nach Kandidat 3 bis
7,5 Stunden.

Die Arme `P` und `PT` lesen GGUF und Drafter direkt aus der komki-Instanz
(`path` in `ab-arms.mjs`, SHA-256 geprüft), statt eine Kopie zu stagen:
`P` ist der Produktivstart, `PT` derselbe mit Thinking.

```bash
node smoke/run-ab.mjs --root <ab-root> --arms P,PT --only 8,9,10 \
  --runs 38 --timeout-factor 2 --seed-base 719000
node smoke/grade-ab.mjs blind  --root <ab-root>   # nur Auto-Punkte, grades.json bleibt leer
node smoke/grade-ab.mjs report --root <ab-root> --reference P
node --test smoke/*.test.mjs                     # Bewerter, Statistik, Auswertung
```

llama-server braucht Metal, das in der Claude-Sandbox nicht startet
(„failed to create command queue“). Die Messläufe laufen deshalb außerhalb
der Sandbox.

Context-Checkpoints und den FA-Modus je Kontext zeigt das llama-Log nur mit
`-lv 4`. Dafür gibt es die Debug-Arme `V7D`/`V9D` (V7/V9 plus `-lv 4`) und
[`probe-lv4.mjs`](probe-lv4.mjs). Diese beschreibende Sonde geht in kein Gate
ein:

```bash
node smoke/run-ab.mjs --root <probe-root> --arms V7D,V9D --runs 0 --seed-base 372800
node smoke/probe-lv4.mjs --root <probe-root>   # probe.json, PROBE.md
```

Zusätzlich misst der Proxy seit #285 je Request die Zeit bis zum ersten
Delta (`firstTokenMs`, Thinking eingeschlossen) und bis zur ersten sichtbaren
Antwort (`firstAnswerMs`) und hält den Thinking-Text (`reasoning`) fest. Der
Harness zählt die Thinking-Token mit dem Tokenizer des laufenden Servers
(`/tokenize`) und misst den `phys_footprint` des llama-server.

## Ergebnisse

- `<root>/results/<task>.json` — je Aufgabe Requirements, Messwerte, Captures
- `<root>/results.json`, `<root>/SMOKE.md` — Gesamtübersicht (Entwurf; das
  Labbook im Repo ist das Dokument)
- `<root>/task-*/harness/*/requests.jsonl` — vollständiger Request/Response-Mitschnitt

## Was gemessen wird

- Wandzeit je Lauf; Dauer, `usage` (inkl. `cached_tokens`) und `finishReason` je Proxy-Request
- Token-Summen aus Proxy (llama-Sicht) und Session (pi-Sicht)
- llama-server-Log-Segment je Aufgabe: prompt-/eval-Tokens und Tokens/s je Request
- RSS des llama-server vor/nach jeder Aufgabe (`ps`, Richtwert — Metal-Speicher wird nicht vollständig erfasst)
- Tool-Call-Validierung: jedes vom Modell gelieferte Argument gegen das JSON-Schema aus dem aufgezeichneten Request; Fehlerklassen inkl. Truncation-Erkennung (`invalid-json`, `unknown-tool`, `missing-required`, `wrong-type`, `extra-keys`)
- Benchmark (Aufgabe 1): Muss-Kriterien K1–K8 je Lauf, inkl. Erfindungs-Check — jede Zahl der Antwort muss aus der Quelle stammen oder als Summe/Differenz aus Quellenzahlen ableitbar sein
- Session-Zustand: Persistenz (`rpiv-todo-state`), `--continue`-Verhalten, Compaction-Entries

## Grenzen

- Ein Lauf je Aufgabe; das Modell ist bei temp 1.0 nicht deterministisch — Varianz zwischen Läufen ist dokumentierter Befund, kein Rauschen im Weg.
- pis Default-System-Prompt (wie in den Mock-Experimenten), nicht der KomKI-Produktiv-Prompt; Mediator/MCP-Tools sind außen vor.
- Aufgabe 5 wird per tmux `send-keys` gesteuert (120×40, keine echte Interaktion).
