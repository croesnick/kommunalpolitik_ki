# PR-Triage: offene Pull Requests auf einer lokalen Seite durchgehen

Stand: 2026-12-02, Ticket #695. Die PR-Triage ordnet alle offenen PRs in sechs Urteile und zeigt sie auf einer Seite im Browser. Zu jedem Vorgang stehen dort die Fakten, die Stellen, die die nutzende Person selbst lesen muss, und Knöpfe zum Mergen, Schließen, Aktualisieren und für einen neuen CI-Lauf. Die Seite läuft lokal und schreibt nur nach GitHub, wenn die Person klickt.

```bash
make pr-triage                       # http://127.0.0.1:4747, öffnet den Browser
make pr-triage ARGS=--dry-run        # Schreibzugriffe nur protokolliert, Bewertungen laufen echt
elixir scripts/pr_triage.exs --help
```

Das Skript läuft im eigenen Terminal, nicht in einer Claude-Code-Session: Es braucht das gh-Login, das die Sandbox einer Session sperrt ([interaktive-sessions.md](interaktive-sessions.md#sandbox)).

## Ablauf

```mermaid
flowchart LR
  A["Fakten<br/>git und GitHub, ohne Modell"] --> B["Vorgänge<br/>Stapel zusammengefasst"]
  B --> C["Regelurteil<br/>je Vorgang"]
  C --> D["Bewertung<br/>Agent, nur lesend, auf Klick"]
  D --> E["Stellen geprüft<br/>gibt es die Zeile?"]
  E --> F["Seite"]
  F --> G["Klick: mergen, schließen, …<br/>erneut geprüft, protokolliert"]
```

1. **Fakten.** `facts.exs` holt die offenen PRs über die GraphQL-API und liest den Rest aus dem lokalen Clone: Probe-Merge gegen `main` und gegen die eigene Basis (`git merge-tree --write-tree`, ohne Worktree und Index anzufassen), Rückstand auf `main`, geänderte Dateien, CI am Head, die Pflicht-Checks der Branch Protection, den Commit, für den das Review gilt (`Gilt für <sha>`), und die Commits danach. Bei 64 PRs dauert das etwa 15 Sekunden.
2. **Vorgänge.** Ein PR, dessen Basis der Branch eines anderen offenen PRs ist, gehört zu dessen Stapel. Der Vorgang heißt nach der Wurzel, dem PR auf `main`.
3. **Regelurteil.** `core.exs` urteilt aus den Fakten allein (`rule_verdict/3`). Ein *hartes* Urteil beruht auf einer Tatsache, die keine Bewertung wegdiskutiert: rote CI, ein Konflikt mit `main`, ein neuerer Bot-PR für dieselbe Zeile, der Version-PR. Bei einem Stapel gelten rote CI, Konflikt und Entwurf der Wurzel genauso, denn ein Stapel geht von der Wurzel aus hinein. Ein *weiches* Urteil ist die beste Schätzung der Regeln, etwa „berührt geschützte Pfade“ oder „kein Review“. Ist ein PR-Abruf nicht lesbar, fehlt nur dieser PR, und die Seite nennt ihn oben.
4. **Bewertung.** Auf Klick liest eine frische Claude-Code-Session den Vorgang (`prompts/assess.md`). Sie antwortet in einem festen JSON-Schema (`claude --json-schema`): Urteil, ein Satz zum Inhalt, Begründung, nächster Schritt, höchstens fünf Stellen mit Kurzzeile, Datei, Zeile und Grund, getrennt davon Befunde am Altbestand.
5. **Stellen geprüft.** Jede Stelle muss es im Head-Commit geben, sonst verwirft `ground/2` sie. Das gilt auch für die Befunde am Altbestand, und beide Listen sind auf fünf begrenzt. Die Karte nennt, wie viele verworfen wurden. Eine Stelle lässt sich auf Klick einer zweiten Session zur Gegenprobe geben (`prompts/verify.md`): Sie soll den Befund widerlegen und meldet `bestätigt`, `widerlegt` oder `unklar`.
6. **Klick.** Vor jedem Merge fragt der Server GitHub erneut nach Head, Mergebarkeit und CI und mergt nur mit `--match-head-commit`. Jeder Klick landet im Protokoll.

## Die sechs Urteile

| Urteil | Heißt | Typischer Fall |
|---|---|---|
| Durchwinken | grün, sauber, nichts zu lesen | Bot-PR ohne neue Hauptversion, CI grün, konfliktfrei |
| Lesen, dann mergen | fertig, wenige Stellen für die nutzende Person | PR mit aktuellem Review. Bot-PR mit neuer Hauptversion oder für Laufzeit und Agent (`.tool-versions`, `packaging/pi/package.json`) |
| Erst nachziehen | ein Handgriff fehlt | Konflikt mit `main`, Bot-PR mit roter CI |
| Nacharbeit | ein Befund muss vor dem Merge weg | rote CI, kein Review |
| Deine Entscheidung | ohne die nutzende Person geht es nicht weiter | geschützte Pfade, Stapel, Entwurf, Version-PR |
| Schließen | überholt | neuerer Bot-PR für dieselbe Zeile, Inhalt schon auf `main` |

Die Seite zeigt das Urteil der Bewertung, mit drei Grenzen (`final_verdict/3`):

- Ein hartes Regelurteil ist eine Untergrenze, die Bewertung kann es nur verschärfen. Ein Vorschlag zum Schließen gilt trotzdem, die Person klickt ihn ohnehin selbst.
- Das Urteil zum Version-PR bleibt „Deine Entscheidung“, was die Bewertung auch sagt.
- „Durchwinken“ gibt es nicht, wenn ein PR des Vorgangs geschützte Pfade berührt (die Liste aus [ai-tiers.md](ai-tiers.md#geschützte-pfade) und die Pfade, die der Dev-Loop zusätzlich schützt: `.github/`, `docs/agents/`, `AGENTS.md`, seine Skripte), aus einem Fork kommt oder einen anderen Autor als den Owner hat. Dann wird daraus „Lesen, dann mergen“, auch wenn die Regeln selbst „Durchwinken“ sagen. Die Karte zeigt fremde Autoren an.

## Wann der Merge-Knopf geht

Der Knopf ist aus, solange `merge_blockers/3` einen Grund nennt, und die Karte zeigt ihn an:

- Basis ist nicht `main`. Bei einem Stapel bietet die Karte deshalb nur die Wurzel an. Nach deren Merge hängt GitHub den nächsten PR auf `main` um.
- Entwurf, neuer Commit seit dem Abruf, GitHub meldet einen Konflikt, CI nicht grün.
- Noch nicht bewertet. Ausnahme ist die Automation des Repos: Bot-PRs (Dependabot, Renovate) und der Version-PR, jeweils in diesem Repo, nicht aus einem Fork. Ihr Text ist erzeugt. Die Regeln prüfen bei Bot-PRs Titel, Dateinamen und CI, nicht den Inhalt der Änderung (Entscheidung offen in #695). Wer ein Bot ist, sagt dieselbe Regel wie im Check „PR-Text“ (`PrText.exemption/4`): Dependabot am Autor, Renovate am Konto der nutzenden Person und dem Branch `renovate/…`. Ein PR der GitHub App der Agenten ist nie ein Bot-PR, auch nicht auf `renovate/…` (#736).
- Die Bewertung ist veraltet: Ein PR des Vorgangs hat einen neuen Head, oder `main` hat seit der Bewertung eine Datei eines PRs des Vorgangs geändert. Bei einem Stapel zählt also auch die Wurzel, nicht nur die Spitze.
- Das Regelurteil ist ein hartes „Schließen“.

Der Server prüft dieselbe Liste beim Klick noch einmal, mit dem Stand, den GitHub in diesem Moment meldet (`merge_gate/4` und `merge_blockers/3` für Karte und Klick gleich).

„CI grün“ verlangt, dass jeder Pflicht-Check bestanden hat, dass jeder andere Check fertig ist und dass kein Check rot ist, auch keiner, den die Branch Protection nicht verlangt (etwa der Bau der Doku-Site).

## Sicherheitsgrenze

- **Nur lokal.** Der Server lauscht auf `127.0.0.1`. Er nimmt nur Anfragen an, deren `Host` auf Loopback mit seinem Port zeigt. Das hält DNS-Rebinding ab.
- **Schreiben nur von der eigenen Seite.** Jeder Schreibzugriff braucht ein Token, das bei jedem Start neu entsteht und nur in der ausgelieferten Seite steht. Schickt der Browser einen `Origin`, muss es der eigene sein. Eine andere Website im selben Browser kann so nichts mergen. Die Seite lädt nichts von außen (`Content-Security-Policy`).
- **Schreiben nur auf Klick.** Der Server mergt, schließt, aktualisiert und startet CI nur auf einen Klick, nie selbst. Mergen und Schließen fragen vorher nach, Aktualisieren und CI neu starten nicht (beides lässt sich zurücknehmen oder wiederholen). `--dry-run` protokolliert die Schreibzugriffe nur.
- **Agenten lesen nur.** Die Sessions der Bewertung laufen unter den Regeln des Dev-Loops (`scripts/dev_loop/agent_settings.json`: Bash-Sandbox, kein `gh`, kein Push, keine Zugangsdaten), ohne Edit und Write, jede in einem eigenen Worktree auf `main`, der danach gelöscht wird. Was ein abgebrochener Lauf an Worktrees zurücklässt, räumt der nächste Start ab. Sie sehen die PRs nur über Git-Objekte. PR- und Ticket-Texte stehen im Prompt als Daten. Von Ticket-Kommentaren kommen nur die des Repository-Owners in den Prompt, wie beim Dev-Loop.
- **Kosten.** Jede Session hat eine Obergrenze (`--max-budget-usd`, je 8 USD für eine Bewertung und einen Vergleich, 2 USD für eine Gegenprobe). Höchstens drei laufen gleichzeitig. Am 2026-12-02 kostete die Bewertung von #579 (ein PR, +129/−6) 1,15 USD in etwa vier Minuten, die des Stapels #390/#395 1,86 USD.

Was die Grenze nicht leistet: Der Server läuft im Konto der nutzenden Person mit ihrem gh-Login. Wer lokal Code im Konto ausführen kann, kann auch ohne die Seite mergen.

## Ablage

Alles liegt unter `~/.pr-triage/` (anders mit `--home`):

| Datei | Inhalt |
|---|---|
| `snapshot.json` | die letzten Fakten, für einen schnellen Start |
| `assessments/<vorgang>.json` | Bewertungen, mit Head, `main`, Modell und Kosten |
| `comparisons/<vorgang>+<vorgang>.json` | Vergleiche zweier Vorgänge, mit den Heads beider |
| `done.json` | Vorgänge, die die Person abgehakt hat |
| `journal.jsonl` | jeder Klick, der nach GitHub schreibt: PR, Head, Ergebnis, Probelauf ja oder nein |
| `logs/*.jsonl` | Verlauf jeder Session (stream-json von Claude Code) |

## Bedienung

Die Seite ist aufgebaut wie ein Mail-Programm auf dem Weg zum leeren Posteingang:

- **Links** stehen die Vorgänge, gruppiert nach Urteil, in der Reihenfolge des Durchgangs. Eine Zeile je Vorgang, darunter in einem Halbsatz, was ansteht.
- **Rechts** steht der gewählte Vorgang:
  - der Titel,
  - ein Satz, was er tut (aus der Bewertung, ohne Bewertung der Grund der Regeln),
  - genau ein hervorgehobener nächster Schritt; Mergen und ein Menü „Mehr“ stehen daneben,
  - die Stellen zum Selbst-Ansehen als Leseliste,
  - die Fakten als schmale Kachelreihe.

  Begründung, Einordnung nach Regeln, Stapel und Überschneidungen sind eingeklappt.
- **Leseliste:** Jede Stelle zeigt eine Kurzzeile (Feld `title` der Bewertung) und `datei:zeile`. Ein Klick klappt Begründung, Code im Head-Commit, Links zu Diff und Datei und die Gegenprobe auf. Das Häkchen „gelesen“ merkt sich der Browser je Bewertung. Der Merge-Dialog sagt, ob noch Stellen ungelesen sind.
- **Weiter:** Nach Mergen, Schließen oder „Erledigt“ springt die Seite zum nächsten offenen Vorgang.
- **Gescheitert:** Scheitert eine Session, steht der Grund auf der Karte, beim Claude-Limit mit der Uhrzeit, zu der es wieder frei ist. Der hervorgehobene Schritt ist dann „Nochmal bewerten“, und der Vorgang zählt bei „unbewertete Vorgänge bewerten“ wieder mit.
- **Vergleichen:** Tun zwei Vorgänge vielleicht dasselbe auf verschiedenen Wegen, vergleicht eine nur lesende Session beide (`prompts/compare.md`, festes Schema). Sie sagt:
  - ob die beiden dasselbe Ziel haben, sich überschneiden oder unabhängig sind,
  - welcher besser ist,
  - was aus dem anderen übernommen werden sollte,
  - ob einer geschlossen werden soll, mit fertigem Kommentar „Überholt durch #…“.

  Starten lässt sich der Vergleich in der Liste „Gleiche Dateien wie …“ je Eintrag oder über „Mehr → Mit anderem Vorgang vergleichen …“ für beliebige Paare. Das Ergebnis steht auf beiden Karten: ein Satz, darunter das zu Übernehmende als Liste zum Abhaken wie die Leseliste. Die Begründung ist eingeklappt. Der Vorschlag kommt als Knopf. Der Vergleich veraltet wie eine Bewertung: Ein PR eines der beiden Vorgänge bekommt einen neuen Commit, oder `main` ändert eine ihrer Dateien. Abgelegt wird er unter `comparisons/`.
- **Tasten:**
  - `j`/`k`: nächster, voriger Vorgang
  - `↩`: führt den hervorgehobenen Schritt aus
  - `1` bis `5`: Stelle als gelesen abhaken
  - `x`: erledigt
  - `m`: mergen (mit Bestätigung)
  - `a`: bewerten
  - `u`: auf `main` aktualisieren
  - `o`: auf GitHub öffnen
  - `r`: neu abrufen
  - `?`: zeigt die Liste
- **Live:** Ändert sich etwas (Abruf fertig, Bewertung fertig, Klick ausgeführt), aktualisiert sich jede offene Seite selbst (server-sent events). Der Server liest die Seitendateien bei jedem Aufruf neu, Änderungen an den Elixir-Dateien greifen erst nach einem Neustart.

## Vorbilder

Abgerufen am 2026-12-02. Was die Triage übernimmt:

- [DefinitelyTyped mergebot](https://github.com/microsoft/DefinitelyTyped-tools/tree/main/packages/mergebot): die Trennung in PR-Daten holen, Aktionen berechnen, Aktionen ausführen, und Tests der Entscheidung an aufgezeichneten PRs („Most of the tests run against a fixtured PR“).
- [Prow Tide](https://docs.prow.k8s.io/docs/components/core/tide/): gegen den neuesten Stand von `main` prüfen und je PR anzeigen, „what requirements are missing“.
- [gh-dash](https://www.gh-dash.dev/): Aktionen per Taste über `gh`, mit Bestätigung.
- [Sashiko](https://lwn.net/Articles/1096963/) (LLM-Reviews für Patches des Linux-Kernels): Befunde am umgebenden Code getrennt halten, weil sie das Urteil über den Patch verzerren.
- [Uber uReview](https://www.uber.com/us/en/blog/ureview/): „Precision Is More Valuable than Volume“. Daher höchstens fünf Stellen, jede gegen den Code geprüft.

## Tests und Lizenzen

- `elixir scripts/pr_triage/test/core_test.exs` prüft Regelurteile, Merge-Sperre, Veralten, die Ausgabe der Agenten und den Schutz des Servers. Ein Teil läuft gegen die aufgezeichneten Fakten der 64 offenen PRs vom 2026-12-02 (`test/fixtures/`, ohne PR-Texte). Die CI führt die Datei aus.
- Server und Oberfläche haben keine automatischen Tests. Geprüft wurden sie am 2026-12-02 mit echten Läufen gegen das Repo im Probelauf.
- Abhängigkeiten, gepinnt in `scripts/pr_triage/mix.lock`: `bandit` (MIT), `thousand_island` (MIT), `plug` (Apache-2.0), dazu deren Abhängigkeiten `plug_crypto`, `mime`, `telemetry`, `websock` und `hpax` (alle Apache-2.0 oder MIT).

## Bewusst offen

- Die Karte als Kommentar am PR (ein Kommentar je PR, bei jedem Lauf ersetzt). Dafür braucht es ein eigenes GitHub-Konto für Agenten, sonst lässt sich ein GO der Person nicht von einem Agenten-Kommentar unterscheiden.
- „Nachziehen lassen“ als Knopf, der eine Session im eigenen Worktree startet.
- Gruppierte Renovate-PRs, damit sie sich nicht gegenseitig zum Neubau zwingen.
- Ein Durchgang von Hand mit echtem Merge aus der Seite. Bisher lief nur der Probelauf.
