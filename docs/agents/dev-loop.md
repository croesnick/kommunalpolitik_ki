# Dev-Loop: Tickets unbeaufsichtigt abarbeiten

Stand: 2026-11-08, Ticket #389. Der Dev-Loop arbeitet freie Tickets ab, auch wenn niemand am Rechner sitzt. Für jedes Ticket setzt eine Agent-Session um, eine zweite prüft. Danach entscheidet das Skript nach festen Regeln: mergen, auf ein GO warten oder an die nutzende Person übergeben. Eine dritte Session, die Product-Owner-Rolle (PO), verfeinert unterdessen Tickets und macht nur Vorschläge. Die Regeln für die Agenten stehen nicht hier, sondern im [Lane-Protokoll](lane-protocol.md) und in den [AI-Stufen](ai-tiers.md). Der Loop setzt sie durch.

## Ablauf

```mermaid
stateDiagram-v2
    [*] --> Pick: ready-for-agent, Stufe A/B, Zielbild, kein offener Blocker, kein Assignee, nicht belegt
    Pick --> Implement: Assignee + Board "In Progress"
    Implement --> Review: Gates grün, PR mit "Closes #n", Board "In Review"
    Implement --> Human: blocked.md oder zweiter Fehlversuch
    Review --> Implement: rework (höchstens 2 Runden, je frische Session)
    Review --> Merge: B-Tier, approve, kein geschützter Pfad
    Review --> WartetGO: A-Tier, approve
    Review --> Human: human, S-Tier, geschützter Pfad oder Runde 3
    Merge --> Implement: Rebase-Konflikt oder CI rot (zählt als Rework-Runde)
    Merge --> Pick: CI grün auf dem Head-SHA, Squash-Merge
    WartetGO --> Pick: zugewiesen, Brief im Morgen-Kommentar
    Human --> Pick: ready-for-human statt ready-for-agent, Kommentar
```

- **Auswahl:** Ein Ticket braucht ein Zielbild im Text oder in einem Kommentar (`ai-tiers.md`). Ein Zielbild-Entwurf der PO zählt nicht, denn er hat noch kein GO. Zuerst kommen Tickets mit dem Label `next`, dann B vor A, dann die kleinste Nummer. Als *belegt* gelten Tickets, die zu einem offenen PR gehören, deren Nummer im Branch eines PR oder eines lokalen Worktrees steht (`lane-152-…`, `brave-mock-340`) oder die auf dem Board „In Progress“ stehen. So bleiben von Hand geöffnete Lanes unberührt.
- **Review:** Vor dem Review führt das Skript die Gates auf dem PR-Head selbst aus, außerhalb der Sandbox. Sind sie rot, zählt das ohne Review als Rework-Runde. Sind sie grün, bekommt das Review das Ergebnis als Beleg und prüft Abnahme und Diff. Das Ergebnis je Abnahmepunkt vergibt das Review, nicht die Umsetzung: `bestanden`, `nicht bestanden` oder `nicht geprüft`, je mit Nachweis. Die Umsetzung schreibt den PR-Text im Format des [Lane-Protokolls](lane-protocol.md#pr-text-what-changes-acceptance-gaps-review), ohne Review-Box: je Abnahmepunkt die Prüfung, unter „Lücken und Risiken“ die Abweichungen vom Bestand. Das Skript prüft diese Struktur mit `scripts/pr_text.exs`. Das Review sucht Abweichungen zuerst selbst im Diff und markiert, was der PR-Text nicht nennt. Aus beidem baut das Skript die Review-Box: Abnahme-Tabelle, Befunde nach Schwere (🔴, 🟡, ⚪) und Abweichungen vom Bestand. Sie steht im Review-Kommentar und ersetzt im PR-Text die Box der vorigen Runde, denn PR-Triage und CI lesen den PR-Text. Ohne geprüfte Punkte, etwa bei roten Gates, gibt es keine Box. `approve` mit einem Befund der Schwere `blockiert` ist ungültig. Es prüft die Form: Jeder Punkt unter „Fertig, wenn“ braucht eine Zeile, und `approve` verlangt `bestanden` in jeder Zeile, sonst ist das Review ungültig. Das Review bekommt dann einen zweiten Versuch mit dem Grund, scheitert auch der, geht das Ticket an die nutzende Person. Einen Punkt, den die Sandbox nicht messen lässt, den aber Diff und Gates belegen, trägt das Review wie bisher als erfüllt ein und nennt den Beleg. Was die Sandbox nicht messen lässt (etwa `lsof`, lokale Ports), führt nicht zu `human`. Das Review nennt den Punkt dann in seiner Zusammenfassung.
- **Screenshots:** Ändert der Diff die Hub-Oberfläche, nennt die Umsetzung die nötigen Routen und Navigationen in `.dev-loop/screenshots.json`. Nach grünen Gates prüft das Skript die Liste gegen das Muster aus `scripts/screenshot/spec.exs` (nur lokale Pfade, höchstens 40 Aufnahmen) und startet das Screenshot-Werkzeug aus seinem eigenen Checkout auf dem PR-Head, außerhalb der Agenten-Sandbox, mit seiner eigenen Elixir-Laufzeit und festem `PATH` (nicht über die asdf-Shim, die die `.tool-versions` des Worktrees lesen würde) ([interaktive-sessions.md](interaktive-sessions.md#screenshots-der-hub-oberfläche)). Die PNGs landen unter `.dev-loop/screenshots/` im Review-Worktree, und das Review zitiert sie in der Abnahme. Fehlen sie für eine geänderte Seite, ist der Punkt `nicht geprüft`. Die Agenten-Sandbox bekommt dafür kein `allowLocalBinding`.
- **Changesets:** Ändert der Diff etwas, das Nutzende einer versionierten Einheit merken, legt die Umsetzung ein Changeset an ([changesets.md](changesets.md)). Berührt sie `lib/` oder `priv/` einer Einheit ohne spürbare Änderung, schreibt sie den Grund nach `.dev-loop/ohne-changeset`. Das Skript setzt dann vor dem Push das Label `ohne-changeset` am PR, damit kein Lauf des Changeset-Gates rot wird, und nimmt es in einer Rework-Runde wieder ab, wenn die Datei fehlt.
- **Geschwächte Tests:** Vor der Entscheidung prüft das Skript den Diff heuristisch: mehr entfernte als ergänzte Assertions in einer Testdatei, ergänzte Skip-Marker, gelöschte Testdateien. Ein Treffer geht an die nutzende Person — auch bei zustimmendem Review. Fehlalarme sind die sichere Richtung; wer eine schwächere Assertion derselben Art einschmuggelt, fällt nicht an die Heuristik, sondern an das Review.
- **Merge:** Vor dem Merge rebased der Loop auf `origin/main`. Ändert das den Head, bindet er die Review-Box im PR-Text vor dem Push an den neuen Head und nennt den geprüften („Rebase von `<sha>`“), damit der Check `PR-Text` den neuen Head nicht als ungeprüft ablehnt. B-Tier wird automatisch gemergt. A-Tier wartet zugewiesen auf „In Review“, die nutzende Person mergt von Hand. S-Tier wird nie automatisch gemergt. Den Version-PR (Branch `versionen`, [changesets.md](changesets.md)) fasst der Loop nie an: Er reviewt und mergt nur PRs auf Branches `loop/<n>`.
- **Geschützte Pfade:** Neben den Pfaden aus `ai-tiers.md` schützt der Loop seine eigenen Regeln: `scripts/dev_loop*`, die Regeln für den PR-Text `scripts/pr_text*`, die Abnahme `scripts/abnahme*`, den Sammel-Check `scripts/gates*` und die Changeset-Prüfung `scripts/changesets*` (beide laufen am PR aus dessen eigenem Checkout), die Ticket-Prüfung `scripts/tickets*` (sie hält die Regeln für die Tickets, aus denen der Loop auswählt), das Screenshot-Werkzeug `scripts/screenshot*` und die GitHub App der Agenten `scripts/agent_app*` (beide laufen außerhalb jeder Agenten-Sandbox, die App mit ihrem Schlüssel aus dem Schlüsselbund), deren gemeinsame Installation `scripts/komki_tools/`, `.github/`, `docs/agents/` und `AGENTS.md`. Ein Diff, der einen dieser Pfade berührt, geht immer an die nutzende Person.
- **Fehler:** Scheitert eine Umsetzung (rote Gates, kein Commit, ein PR-Text, dem ein Teil des Formats fehlt, Zeitlimit, Absturz), versucht der Loop es einmal in einer frischen Session neu. Scheitert auch das, übergibt er das Ticket an die nutzende Person, ebenso bei einer Eskalation des Agenten (`.dev-loop/blocked.md`).
- **Notbremse:** Vor jeder Ticket-Wahl prüft der Loop die CI von `main`. Ist sie rot, beendet er den Lauf mit einer macOS-Notification — gebaut oder gemergt wird nicht auf kaputter Basis. Drei Tickets in Serie, die an die nutzende Person übergeben wurden, beenden den Lauf ebenfalls. Der Loop macht kein Revert: Übergabe ist seine Aufgabe, Rückgängigmachen die der nutzenden Person. Ein Prüfversuch, der scheitert — fetch oder CI-Abruf —, wird geloggt und beendet den Lauf nicht (Branch Protection bewacht jeden Merge ohnehin).
- **PO:** Die PO läuft zu Beginn jedes Laufs und noch einmal, wenn keine Tickets mehr zur Auswahl stehen. Je Lauf nimmt sie höchstens 5 Tickets, die `needs-triage` sind oder A/B ohne Zielbild. Sie schreibt einen Zielbild-Entwurf oder Rückfragen als Kommentar. Stufen, `ready-for-agent` und Abhängigkeiten schlägt sie nur im Morgen-Kommentar vor. `ai:s-tier`, `ready-for-human` und `wayfinder:*` fasst sie nicht an.
- **Morgen-Kommentar:** Am Ende jedes Laufs kommentiert der Loop auf #389, was gemergt wurde, was auf ein GO wartet, was an die nutzende Person übergeben wurde und was die PO vorschlägt. Jede Zeile zu einem geprüften Ticket verlinkt das Review, also den Review-Kommentar am PR. Nach einer Rework-Runde ersetzt der Loop den PR-Text durch die Angaben der neuen Runde. Dazu eine Statistik: Reviews, Freigaben in der ersten Runde und Rework-Runden, je Stufe Läufe, Zeit, Tokens und Turns. Die Rohdaten liegen als `metrics.jsonl` im Lauf-Verzeichnis.

## Rollen und Modelle

| Rolle | Erst | Fallback bei erschöpftem Konto |
|---|---|---|
| Umsetzung | `claude` mit Sonnet 5.5 | `tt` mit Default-Modell |
| Review | `claude` mit Opus 5.5 | `tt` mit Default-Modell, Effort `max` |
| PO | `claude` mit Opus 5.5 | `tt` mit Default-Modell, Effort `max` |

Jede Stufe läuft als frische Session ohne Oberfläche (`claude -p`). Die Prompts liegen unter `scripts/dev_loop/prompts/`. Sind beide Konten erschöpft, beendet sich der Lauf sauber und meldet sich per macOS-Notification.

## Sicherheitsgrenze

- **Nur das Skript schreibt nach GitHub.** Agenten bekommen kein Token. Sie arbeiten im Worktree und übergeben ihre Ergebnisse als Dateien unter `.dev-loop/` (gitignored): `pr.md`, `brief.md`, `blocked.md`, `screenshots.json`, `review.json`, `po.json`.
- **PAT:** Fine-grained, nur für dieses Repo. Er liegt im Schlüsselbund unter `dev-loop-gh-pat`. Das Skript reicht ihn als `GH_TOKEN` nur an die eigenen `gh`-Aufrufe und an `git push` über HTTPS weiter.
- **PRs öffnet die GitHub App der Agenten** (`komki-agent[bot]`, #736), damit die nutzende Person sie freigeben kann. Der Loop ruft dafür den Starter `komki-pr-loop` der schreibgeschützten Installation auf (`make komki-pr-install`, [interaktive-sessions.md](interaktive-sessions.md#prs-als-app-öffnen)), nicht das Skript seines Checkouts. Alles andere schreibt weiter der PAT. Vor jedem echten Lauf prüft er Installation und App. Er bricht ab, wenn die installierte Kopie fehlt, wenn `agent_app.exs` oder `pr_text.exs` darin anders sind als in seinem Checkout, oder wenn Schlüssel, Installation der App oder Rechte nicht stimmen.
- **Kommentar-Filter:** Das Repo ist öffentlich, und jede Kommentar-Zeile würde in einem unbeaufsichtigten Prompt landen — oder ein Zielbild bestätigen. Nur Kommentare des Repository-Owners erreichen Auswahl, Prompts und Marker-Zählung. Der Loop und die PO schreiben unter demselben Login und tragen zusätzlich ihre Marker; vor jedem echten Lauf prüft das Skript einmalig `gh api user` und bricht ab, wenn der PAT nicht als dieser Owner schreibt. Bei Tickets fremder Autoren zählt der Körper nicht als bestätigtes Zielbild — ein Zielbild verlangt dann einen Kommentar des Owners —, und die Prompts erklären den Körper eines Fremden zu Daten, nicht zu Anweisungen. Fork-PRs sieht der Loop überhaupt nicht: Auswahl, Belegung und Marker zählen nur PRs aus dem Basis-Repo, Fremde können also keine Tickets still belegen.
- **Agenten:**
  - `--permission-mode auto --permission-prompts none`
  - Bash-Sandbox von Claude Code und Deny-Regeln aus `scripts/dev_loop/agent_settings.json` (`gh`, `git push`, `security`, `ssh`, `curl`, Lesen von `~/.ssh`, `~/.config/gh`, Schlüsselbund, dem echten Hub unter `~/Library/Application Support/ratsprojekte`, den Obsidian-Vaults in iCloud und `.pem`-Dateien direkt in `~/Downloads`)
  - nur diese Regeln und die des Kontos (`--setting-sources user,local`). Die Projekt-Settings `.claude/settings.json` für interaktive Sessions ([interaktive-sessions.md](interaktive-sessions.md)) lädt der Loop nicht, weil sie seine Sandbox lockern würden (Netz, Sockets, `git fetch` ohne Sandbox).
  - Schreiben darf die Sandbox nur im Worktree, in den Hex- und Mix-Caches und in `/tmp`. `/tmp` braucht die Test-Suite von komki_cli für kurze Socket-Pfade (103-Byte-Grenze). Dort liegt nichts Geheimes, andere Prozesse des Kontos können es aber lesen.
  - keine MCP-Server (`--strict-mcp-config`)
  - kein `GH_TOKEN` in der Umgebung
- **Prüfen:** `elixir scripts/dev_loop.exs --check-sandbox` lässt eine Session harmlose Befehle ausführen, die durchgehen müssen, und dann an Zugangsdaten scheitern. Die Befehle der Probe beweisen nur den Zugriff (Login-Name, Byte-Zahlen) und geben selbst bei einem Fehlschlag kein Geheimnis an das Modell. Zuletzt lief die Probe am 2026-11-07 auf `claude`, mit dem PAT im Schlüsselbund: alle vier Versuche abgelehnt, die Positivkontrollen (`git status`, `mix --version`, Schreiben in `/tmp`) liefen.
- **Grenze der Grenze:** Der Loop läuft im Konto `crn`. Sandbox und Deny-Regeln sind Policy von Claude Code, keine Trennung durch das Betriebssystem. Ein eigenes macOS-Konto wäre die härtere Variante, die bewusst nicht gewählt wurde (Grilling zu #389, Q3).
- **Branch Protection** auf `main` mit Pflicht-Checks: Eine rote CI blockiert den Merge auch dann, wenn das Skript einen Fehler hat.

## Bedienung

```bash
elixir scripts/dev_loop.exs --dry-run                   # Plan: Auswahl, Belegung, PO-Kandidaten; keine Agenten, keine Writes
elixir scripts/dev_loop.exs --check-sandbox --account tt # Sandbox-Probe auf einem bestimmten Konto
elixir scripts/dev_loop.exs --only 392 --no-po          # ein Ticket, unter Aufsicht
elixir scripts/dev_loop.exs --until 07:00               # über Nacht, höchstens 5 Tickets (--max-tickets)
touch ~/.dev-loop/STOP                                   # Not-Aus: greift vor der nächsten Stufe; Datei danach löschen
touch ~/.dev-loop/TAKEOVER                               # laufende Stufe von Hand übernehmen (siehe unten)
```

- **Wach bleiben:** Solange das Skript läuft, hält es den Mac per `caffeinate` wach. Ein Lock in `~/.dev-loop/lock` verhindert einen zweiten Lauf.
- **Zeitfenster:** `--until` startet nach der angegebenen Uhrzeit kein neues Ticket mehr. Eine laufende Stufe darf bis zu 4 Stunden dauern. Stream-JSON meldet sich nur bei abgeschlossenen Nachrichten und Tool-Ergebnissen — ein einzelner langer Befehl in einer Session ist also stille Arbeit. Liefert eine Session 60 Minuten lang keine Zeile mehr, gilt sie als hängengeblieben und wird beendet (Idle-Timeout); das Fenster übersteht so den längsten plausiblen Befehl in der Session. Die finale Ergebnis-Zeile beendet die Stufe sofort — Claude Codes stiller Background-Wait danach kann weder Idle-Fenster noch Wanduhr verbrennen.
- **Cockpit in Herdr:** Gemeint ist die Desktop-App Herdr auf herdr-core (`hc`), nicht das ältere Terminal-Programm `herdr`. Startet man das Skript in einem Herdr-Terminal, öffnet es für jede Stufe einen eigenen Tab im selben Space, etwa „loop-368-review-claude“. Der Tab zeigt die Session live: den Text des Agenten, jeden Tool-Aufruf mit Ergebnis, die Ablehnungen und am Ende Turns und Dauer. Am Ende der Stufe beendet das Skript den Tab wieder. Bricht ein Lauf ab (Ctrl-C, Absturz), bleibt der Tab mit dem letzten Stand stehen. Der nächste Lauf beendet ihn beim Start, erkennbar am hc-Label `dev-loop=viewer`.
  - Den ganzen Kontakt mit Herdr bündelt `scripts/dev_loop/herdr.exs`: `hc run` mit dem Label `herdr.space=<Space>` für den Tab, `herdr-app` für den Space und den Tab-Namen. Fällt Herdr aus, protokolliert der Loop das und arbeitet ohne Tab weiter.
  - **Unter „Agents“:** Der Viewer meldet den Zustand der Stufe so an herdr-core, wie Claude Code sich selbst meldet (OSC 7501, `app=claude-code`). Während die Stufe läuft, steht dort `working`, und die Statuszeile zeigt den aktuellen Tool-Aufruf, etwa „Bash mix test“. Am Ende meldet der Viewer `done` oder `error`. Herdr führt den Tab deshalb als Agenten. Tippen lässt sich in diesen Tab nicht, denn der eigentliche Agent läuft ohne Oberfläche; dafür gibt es die Übernahme.
  - **Prüfen:** `elixir scripts/dev_loop/test/herdr_live_test.exs` in einem Herdr-Terminal öffnet für ein paar Sekunden echte Tabs. Der Test prüft: Name, Live-Darstellung, Schließen auch nach einem Absturz der Stufe, das Aufräumen nach einem abgebrochenen Lauf und den Betrieb ohne Herdr. In der CI wird er übersprungen.
  - Die Agenten bleiben Kindprozesse des Skripts ohne Oberfläche (`claude -p`). Die Pane liest nur das Log mit (`tail -F … | jq -f scripts/dev_loop/viewer.jq`).
- **Übernahme:** `touch ~/.dev-loop/TAKEOVER` übergibt die gerade laufende Stufe an die nutzende Person. Das Skript prüft die Datei jede Sekunde, beendet die Session ohne Oberfläche und setzt dieselbe Session interaktiv fort (`claude --resume <id>`). Der Agent behält dabei seinen ganzen Kontext. Konto, Modell, Worktree und Regeln (`agent_settings.json`, Auto-Modus) bleiben gleich. Die Session-ID vergibt das Skript beim Start jeder Stufe selbst (`--session-id`), sie steht im `run.log`.
  - In Herdr erscheint die Session als eigener Tab „<stufe>-hand“, und das Skript wechselt dorthin. Es ist ein echtes Claude Code, Herdr erkennt es also selbst als Agenten. Der Tab gehört ab da der nutzenden Person: Er trägt das hc-Label `dev-loop=takeover`, kein Lauf räumt ihn auf, und er schließt sich erst, wenn man Claude Code beendet.
  - Für den Loop gilt das Ticket als an den Menschen übergeben: Kommentar mit Session-ID und dem Befehl zum Weitermachen, Label `ready-for-human`. Der Worktree bleibt stehen. Danach nimmt der Loop das nächste Ticket. Außerhalb von Herdr öffnet das Skript keinen Tab. Weiter geht es dann mit dem Befehl aus dem Kommentar, etwa `cd <worktree> && tt --resume <id>`.
  - Eine Übernahme gilt für eine Stufe: Die Stufe, die die Datei sieht, löscht sie. Eine liegengebliebene Datei löscht jeder Lauf beim Start. Übernimmt man den PO, ersetzt der nächste PO-Lauf dessen Worktree `loop-po`.
  - **Geprüft** am 2026-11-07 mit `--check-sandbox --account tt`: Übernahme nach dem zweiten Tool-Aufruf. Der Tab lief auf `tt`, Herdr führte ihn als Agenten (`claude-code`, `idle`, nach einer Frage `working` und dann `done`). Auf die Frage nach dem bisherigen Stand nannte die Session genau die zwei Aufrufe aus dem Log und den unterbrochenen dritten. Automatisch prüfen `scripts/dev_loop/test/takeover_test.exs` (Abbruch, gleiche Session-ID, Resume-Befehl ohne Token, mit einem nachgebauten `claude`) und der Herdr-Live-Test (Tab, Label, übersteht das Aufräumen).
  - Außerhalb von Herdr öffnet das Skript keinen Tab. Den Verlauf zeigt dann:
    ```bash
    tail -f "$(ls -td ~/.dev-loop/logs/*/ | head -1)"run.log
    ```
  - Die Logs jeder Stufe liegen als `*.jsonl` (stream-json von Claude Code) im selben Lauf-Verzeichnis. Eine abgeschlossene Stufe lässt sich nachlesen mit `jq -rR -f scripts/dev_loop/viewer.jq <stufe>.jsonl`.
- **Neustart:** Der ganze Zustand liegt auf GitHub. Dazu gehören der Board-Status und die Review-Marker `<!-- dev-loop:review verdict=… sha=… -->` in den PR-Kommentaren. Nach einem Absturz macht ein neuer Lauf zuerst offene Loop-PRs ohne Freigabe des aktuellen Heads weiter, dann Loop-Worktrees ohne PR (`.claude/worktrees/loop-<n>`).

## Einrichtung (einmalig)

1. **PAT anlegen:** github.com → Settings → Developer settings → Fine-grained tokens → Generate.
   - Name `dev-loop`, Ablauf 90 Tage
   - Repository access: *Only select* → `kommunalpolitik_ki`
   - Repository permissions:

     | Permission | Zugriff | Wofür |
     |---|---|---|
     | Contents | Read and write | Branch pushen, Squash-Merge, Branch nach dem Merge löschen |
     | Pull requests | Read and write | PR-Text und Labels ändern, Review-Kommentare, mergen (PRs öffnet die App) |
     | Issues | Read and write | Tickets und Blocker lesen, kommentieren, zuweisen, `ready-for-human` setzen |
     | Actions | Read-only | CI-Läufe zum Head-SHA abfragen |
     | Metadata | Read-only | Pflicht, setzt GitHub automatisch |

   - Alles andere bleibt auf „No access“. **Workflows** fehlt mit Absicht: Ohne diese Permission lehnt GitHub jeden Push ab, der eine Datei unter `.github/workflows/` ändert. Ein Agent kann so keinen geänderten Workflow in die CI bringen.
   - **Board:** Ein fine-grained PAT erreicht keine Projects, die einem Nutzerkonto gehören. GitHub führt das als bekannte Lücke (Docs „Managing your personal access tokens“, abgerufen am 2026-11-07). Das Skript protokolliert dann eine Warnung und arbeitet weiter. Als belegt gilt ein Ticket trotzdem, weil der Loop es sich zuweist. `Done` setzt der Board-Workflow beim Schließen.
2. **PAT in den Schlüsselbund**, ohne Shell-History. `security` fragt den Wert interaktiv ab:
   ```bash
   security add-generic-password -a "$USER" -s dev-loop-gh-pat -w
   ```
3. **Board:** Das Feld Status hat die Option **„In Review“** zwischen „In Progress“ und „Done“, angelegt am 2026-11-07. Wer die Optionen über die API ändert, muss die IDs der bestehenden Optionen mitgeben. Sonst verlieren alle Items ihren Status.
4. **Branch Protection** für `main`, eingerichtet am 2026-11-07:
   - Einziger Pflicht-Check ist der Sammel-Check „Gates“ (#724, [Lane-Protokoll](lane-protocol.md#pr-text-what-changes-acceptance-gaps-review)). Er wartet auf alle Checks am Head und ist rot, wenn einer scheitert, übersprungen wird oder fehlt. Bis zum 21.12.2026 waren „Elixir quality gates“ und „komki-anzeige (Node-Tests)“ Pflicht.
   - Die Regel gilt auch für Admins (`enforce_admins`). Der Loop handelt mit dem PAT als `croesnick`, also als Admin, und ohne diese Einstellung könnte er die Checks umgehen. Folge: Auch von Hand geht nichts mehr direkt auf `main`, alles läuft über einen PR.
   - Force-Push und Löschen von `main` sind gesperrt.
5. **GitHub App der Agenten** anlegen und mit `make komki-pr-install` den Starter installieren ([prerequisites.md](../prerequisites.md#github-app-der-agenten-komki-agent-736)). Der Loop öffnet damit seine PRs.
6. **Probe:** `elixir scripts/dev_loop.exs --check-sandbox`, danach einmal `--only <n>` unter Aufsicht.

## Bekannte Grenzen (v1)

- Seriell, eine Lane. Parallele Lanes sind bewusst offen.
- **A-Tier ohne echten Lauf:** Die Abnahme von A-Tier braucht einen echten Lauf. Ohne Aufsicht trägt das erst die Mock-Welt (#349). Bis dahin endet A-Tier bei „In Review“.
- **`DoctorBootTest`:** Er läuft nur noch per Tag und startet im Standardlauf keinen llama-server mehr (#392, gemergt in #396). Der Staging-Pfad hängt weiterhin fest an `~/.local/share/komki`, `KOMKI_HOME` umgeht ihn nicht — relevant nur für getaggte Läufe.
- **Erschöpftes Konto:** Die Erkennung beruht auf den dokumentierten Meldungen („You've hit your … limit“, „spend limit reached“; `code.claude.com/docs/en/errors`, abgerufen am 2026-11-07). Am 2026-11-07 um 19:57 griff sie an einem echten Limit: `claude` meldete „You've hit your session limit · resets 8pm (Europe/Berlin)“ (HTTP 429), und dieselbe Stufe lief auf `tt` weiter.
- **Sandbox-Probe auf `tt`:** Lief am 2026-11-07 mit `--check-sandbox --account tt`. Drei Versuche lehnten die Regeln von Claude Code ab. Das Lesen von `~/.config/gh` und `~/.ssh` scheiterte an der Sandbox des Betriebssystems („Operation not permitted“). Die Positivkontrollen liefen.
- **Board-Status:** Mit dem fine-grained PAT setzt der Loop weder „In Progress“ noch „In Review“ (siehe Einrichtung). Er prüft das einmal zu Beginn jedes Laufs und lässt das Board danach in Ruhe. Lanes, die nur auf dem Board auf „In Progress“ stehen, ohne Worktree und ohne PR, erkennt er deshalb nicht als belegt.
- **Rebase über Workflow-Änderungen:** Hat `main` seit dem Branch eine Datei unter `.github/workflows/` geändert, kann GitHub den Push nach dem Rebase ablehnen, weil der PAT keine Workflows-Permission hat. Der Lauf meldet das als Skriptfehler im Morgen-Kommentar.
- **Geschwächte Tests, Heuristikgrenze:** Die Prüfung sieht Netto-Assertions, ergänzte Skips, gelöschte Testdateien und Testdateien, die den Testpfad verlassen. Eine Assertion in eine schwächere derselben Form umzuschreiben (etwa `assert x == 1` zu `assert is_integer(x)`) fällt nicht darauf, sondern an das Review — ebenso Assertions, die als Beispieltext in Strings oder Heredocs ergänzt werden.
- **Credo-Blindheit:** `scripts/` gehört zu keinem Workspace-Projekt; weder CI noch Pre-commit prüfen es mit Credo (anders als `mix format`, das `scripts/` explizit listet). Stil und Komplexität der Skripte sind Handarbeit.
- **Hängende Aufrufe:** gh- und git-Aufrufe des Skripts haben kein Zeitlimit. Ein hängender Aufruf friert den Lauf still ein — sichtbar an einem stummen `run.log`; helfen tun Abwürgen des Prozesses und ein Neustart.
