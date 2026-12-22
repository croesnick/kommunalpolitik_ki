# Ticket-Triage: offen ist nur, was wir bauen wollen

Stand: 2026-12-22. Ein offenes Ticket nennt ein Ergebnis, das wir bauen wollen und prüfen können. Alles andere ist geschlossen und bleibt über die Suche auffindbar. Dieses Dokument regelt, was ein Ticket werden darf, wann es zugeht und wie ein Durchgang abläuft. `scripts/tickets.exs` prüft davon, was sich zählen lässt: Zustand, Stufe, Ziel, Abnahmepunkte, Fristen, Grenzen, Verweise und Blocker. Ob ein Titel kurz genug ist und das Ergebnis nennt und ob ein Zielbild gut ist, bleibt ein Urteil.

**Maßstab** (nutzende Person, 22.12.2026): Ratsarbeit mit vertraulichen Dokumenten via KI sicher ermöglichen. Was darauf nicht einzahlt, braucht einen eigenen guten Grund.

**Anlass:** Im November 2026 kamen 200 Tickets dazu, 87 gingen zu. Am 22.12.2026 waren 189 offen, 145 davon seit einem Monat unberührt. Der Stapel wächst am Eingang. Deshalb beginnen die Regeln dort.

## Bevor ein Ticket entsteht

Drei Fragen, in dieser Reihenfolge:

1. **Gehört der Fund in den laufenden PR?** Kleine Funde in den Dateien, die der PR ohnehin ändert, behebt der PR selbst.
2. **Gibt es das schon?** Offene und geschlossene Tickets durchsuchen: `gh issue list --state all --search "<Begriff>"`. Steht dort etwas zum selben Ergebnis, kommt der Fund als Kommentar dazu. Ein geparktes Ticket wird wieder geöffnet statt neu geschrieben.
3. **Würden wir es in den nächsten drei Monaten bauen?** Wenn nein, kommt ein Satz in die Liste „Noch kein Ticket“ des passenden Ziels. Eine Idee ist kein Ticket, eine offene Frage auch nicht. Fragen stehen als Liste im Ziel oder im Ticket, das die Antwort braucht.

Bestätigte Fehler, Sicherheitsfunde und falsche Zusagen an Nutzende bekommen immer ein Ticket. Kann der Fehler heute niemanden treffen, wird es gleich geparkt, mit dem Ereignis, das ihn gefährlich macht. Mehrere kleine Funde derselben Datei oder Schnittstelle werden **ein** Ticket.

## Was jedes offene Ticket hat

| Was | Regel |
|---|---|
| Titel | nennt das Ergebnis oder den Fehler, höchstens etwa 80 Zeichen |
| Zielbild | `## Zielbild` mit Ziel, prüfbarem „Fertig, wenn“ und „Nicht anfassen“ ([ai-tiers.md](ai-tiers.md#zielbild-für-günstigere-modelle)). Ein Ticket ist ein Ergebnis und passt in einen PR |
| Ziel | Das Ticket ist Sub-Issue eines Ziels, direkt oder über eine Karte |
| Zustand | genau ein Label: `needs-triage`, `ready-for-agent` oder `ready-for-human` ([triage-labels.md](triage-labels.md)) |
| Stufe | genau ein Label `ai:…` ([ai-tiers.md](ai-tiers.md)) |

Ein Ticket mit `needs-triage` braucht davon nur das Label. Den Rest bekommt es mit der Entscheidung. Die Labels `geparkt` und `wontfix` trägt nur ein geschlossenes Ticket.

Ob ein Ticket auf einen PR oder ein anderes Ticket wartet, steht nicht in einem Label. Das wissen `Closes #<n>` im PR und die nativen Abhängigkeiten (`gh issue edit <n> --add-blocked-by <m>`).

**Ziele** sind Tickets mit dem Label `ziel`. Sie beschreiben einen Zustand, an dem man merkt, dass man angekommen ist, und sammeln ihre Tickets als Sub-Issues. Was für später notiert ist, steht als Liste im Ziel: geparkte Tickets und Ideen, die noch kein Ticket sind.

## Grenzen

- höchstens 7 Ziele
- höchstens 60 Tickets ohne die Ziele. Ist die Grenze erreicht, geht für jedes neue Ticket ein altes zu. Die Session schlägt es vor, die nutzende Person entscheidet
- höchstens 5 Tickets mit `next`. Das ist die Antwort auf „Was baue ich als Nächstes?“
- `needs-triage` höchstens 14 Tage
- Was 90 Tage niemand berührt, wird gebaut, geparkt oder geschlossen

Die Zahlen sind Richtwerte für eine Person mit unter zehn Stunden in der Woche. Wer sie ändert, ändert sie hier und in `scripts/tickets.exs`. Ein Test hält beide zusammen.

## Schließen, ohne die Historie zu verlieren

Eine Session schließt ein Ticket nur, wenn die nutzende Person es sagt, etwa in einem Durchgang. Ein Bot schließt nie von selbst. Zwei Fälle brauchen keine eigene Zusage:

- Die Session parkt einen Fund, den sie gerade selbst angelegt hat und der heute niemanden trifft.
- Eine Wayfinder-Session schließt das Ticket, dessen Frage sie beantwortet hat ([issue-tracker.md](issue-tracker.md#wayfinding-operations)).

| Grund | Beleg im Schlusskommentar | Befehl |
|---|---|---|
| Erledigt | PR oder Commit auf `main` und die Stelle, je Punkt aus „Fertig, wenn“ | `gh issue close <n> --reason completed` |
| Duplikat | das offene Ticket mit demselben Ergebnis | `gh issue close <n> --duplicate-of <m>` |
| Aufgegangen | das offene Ticket und was dorthin übernommen wurde | `gh issue close <n> --duplicate-of <m>` |
| Geparkt | warum nicht jetzt und welches Ereignis es zurückholt | `gh issue edit <n> --add-label geparkt --remove-label <zustand>`, dann `gh issue close <n> --reason "not planned"` |
| Verworfen | warum wir es nicht wollen | `gh issue edit <n> --add-label wontfix --remove-label <zustand>`, dann `gh issue close <n> --reason "not planned"` |

- **Nichts löschen, nichts verschieben.** Nummern stehen in PRs, Commits und Doku.
- **Der alte Text bleibt.** Ein neues Zielbild kommt nach oben, der bisherige Text darunter in einen aufklappbaren Block „Bisheriger Text“. Steht das gültige Zielbild in einem Kommentar, kommt das neue ebenfalls als Kommentar, denn der jüngste Kommentar der nutzenden Person mit `## Zielbild` gilt für das Gate `Abnahme`.
- **Finger weg bei offenem PR.** Nennt ein offener PR das Ticket mit `Closes`, auch einer auf einem anderen Branch als `main`, bleiben Text und Nummern der Abnahmepunkte, wie sie sind. `Abnahme` vergleicht PR und Ticket.
- **Erst übernehmen, dann schließen.** Bei „Aufgegangen“ steht der Inhalt schon im Zielticket, bevor das alte zugeht.
- **Blocker ziehen mit um.** Für GitHub ist ein geschlossener Blocker erledigt, auch wenn seine Arbeit im Zielticket weitergeht. Was auf das alte Ticket gewartet hat, wartet danach auf das Zielticket. Wird ein Blocker geparkt oder verworfen, braucht das wartende Ticket eine Entscheidung: ohne ihn bauen (`gh issue edit <n> --remove-blocked-by <m>`) oder auch parken.
- **Das Zustandslabel geht beim Parken und Verwerfen ab.** Sonst trägt ein zurückgeholtes Ticket zwei Zustände, und der Dev-Loop könnte es bauen, bevor jemand neu entschieden hat.
- **Ein Verweis führt zu etwas Lebendigem.** Das Ziel eines Duplikats ist offen oder erledigt, nie selbst verworfen. `scripts/tickets.exs` findet Kreise und tote Verweise.
- **Zurückholen kostet nichts.** `gh issue reopen <n>`, dann `gh issue edit <n> --remove-label geparkt --add-label needs-triage`. Die Frist beginnt damit neu. Geparktes finden: `gh issue list --state closed --label geparkt --search "<Begriff>"`.

## Der wöchentliche Durchgang

Etwa eine Viertelstunde, nutzende Person mit einer Session:

1. `elixir scripts/tickets.exs show` im eigenen Terminal laufen lassen. Es zeigt die Ziele mit ihren Tickets und darunter jeden Verstoß, den es zählen kann.
2. Offene PRs zuerst: Ein Ticket mit fertigem PR braucht einen Merge, kein neues Ticket ([pr-triage.md](pr-triage.md)).
3. Jedes `needs-triage` entscheiden: Zielbild und Ziel geben, ins passende Ticket übernehmen, parken oder verwerfen.
4. `next` neu setzen. Zuerst zählt, was das vorderste Ziel voranbringt.

## Ein großer Durchgang mit Agenten

Wenn viele Tickets auf einmal dran sind, etwa nach einem Audit:

1. **Vorschlagen.** Je Thema liest eine Session jedes Ticket mit allen Kommentaren und prüft es gegen `main` und die offenen PRs. Sie schreibt nichts nach GitHub. Jeder Vorschlag nennt seinen Beleg.
2. **Gegenprüfen.** Wer schließt, hat nicht vorgeschlagen. Eine zweite Session schlägt den Beleg jeder Schließung nach. Eine Konfidenz in Prozent ersetzt das nicht.
3. **Im Zweifel offen lassen.** Eine falsche Schließung kostet mehr als ein offenes Ticket.
4. **Neue Zielbilder brauchen ein GO.** Schreibt eine Session das Zielbild eines `ai:a-tier`- oder `ai:b-tier`-Tickets neu, bekommt es `ready-for-human`. Der Dev-Loop hält ein Zielbild im Ticket für bestätigt. Erst die nutzende Person setzt `ready-for-agent`.
5. **In kleinen Paketen schreiben.** Erst Ziele und neue Texte, dann Übernahmen, zuletzt die Schließungen. Am 22.12.2026 brach GitHub einen Aufruf nach etwa zehn Sekunden ab, das reichte für rund 14 Änderungen. Nach einem Abbruch zuerst den Stand vergleichen, dann wiederholen. Sonst stehen Kommentare doppelt da.
6. **Messen.** `scripts/tickets.exs` vorher und nachher.

## Woher die Regeln kommen

Abgerufen am 22.12.2026.

| Quelle | Was wir übernehmen |
|---|---|
| [VS Code Sweeper](https://code.visualstudio.com/blogs/2026/12/10/vscode-sweeper) (Microsoft, 10.12.2026) | Beleg für jede Schließung und eine Zweitprüfung. Dort gilt die Zweitprüfung nur für Schließungen mit nachprüfbarer Behauptung, bei uns für alle. Von rund 90 Vorschlägen mit hoher Konfidenz war dort mindestens jeder fünfte falsch. „Offen lassen“ ist der Normalfall |
| [VS Code, Issues Triaging](https://github.com/microsoft/vscode/wiki/Issues-Triaging) und [Automated Issue Triaging](https://github.com/microsoft/vscode/wiki/Automated-Issue-Triaging) (April 2025) | Ideen haben eine Frist. Finden sie dort in 60 Tagen nicht genug Stimmen, schließt sie ein Bot. Solo gibt es keine Stimmen, deshalb entscheidet Frage 3 oben |
| [Linear Method](https://linear.app/method/introduction) (ohne Datum) | Ein kleiner Backlog: Wichtiges kommt von selbst wieder. [Ein Ticket ist eine Aufgabe](https://linear.app/method/write-issues-not-user-stories) mit klarem Ergebnis |
| [Shape Up, Kapitel 7](https://basecamp.com/shapeup/2.1-chapter-07) (Basecamp, ohne Datum) | Bewusst wählen, was als Nächstes kommt, statt eine lange Liste zu pflegen |
| [claude-code #35923](https://github.com/anthropics/claude-code/issues/35923) (März 2026, Angaben des Meldenden) | Warnung: In 36 Fällen (gezählt in #19267 dort) schloss ein Bot Tickets als Duplikate voneinander, bis keines mehr offen war. Deshalb die Regel zum lebendigen Verweis |
| [triage-Skill von Matt Pocock](https://www.aihero.dev/burn-through-your-backlog-with-my-triage-skill) (zuletzt geändert im Mai 2026) | Zustände für Mensch und Agent. Abgelehntes bleibt mit Grund auffindbar |

Nicht übernommen: Stimmen zählen, Zuständige zuweisen, automatisches Schließen. Das löst Probleme großer Teams mit fremden Meldenden.
