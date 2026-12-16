# Sprachqualität

Die erste Fassung der README zu den Beweisen in `komki_policy` steckte voller undefinierter Begriffe und erfundener Metaphern. Trotzdem hatte sie fast dieselbe Satzlänge wie ihre zweite, gut lesbare Überarbeitung (11,2 zu 11,4 Wörter je Satz) und einen ähnlichen Lesbarkeitswert. Zahlen über Wörter und Sätze sagen also wenig darüber, ob ein Text verständlich ist. Deshalb prüfen wir Texte auf bis zu drei Wegen: mit einem Skript, mit einem Testleser und mit zwei Bewertern. Das Skript prüft feste Regeln; Testleser und Bewerter sind Sprachmodelle in frischen Sessions, die den Text nicht geschrieben haben. Nach den Ergebnissen ordnen wir einen Text einer von drei Stufen zu, „Ziel erreicht“, „gut“ oder „überarbeiten“, und die Befunde zeigen, wo man nachbessern muss. README, Seiten der Doku-Site und Prozessdokumente durchlaufen alle drei Prüfungen. PR-Texte, Changesets, Tickets und Code-Kommentare bekommen keine Stufe, sondern müssen das Skript ohne Fehler bestehen.

Das Ziel sind Texte, die man beim ersten Lesen versteht und gern zu Ende liest: kurz, genau, gut gegliedert, mit einem Beispiel, wo eines hilft, und ohne Werbeton. Die Stufe ist ein Mindestmaß, kein Gütesiegel. Ob ein Text den Ton trifft und welche von zwei guten Fassungen besser ist, entscheidet die nutzende Person.

Dieses Dokument richtet sich an Agenten und Menschen, die im Repo Doku, Kommentare, PR-Texte oder Changesets schreiben. Die Bewertungsregeln und die Vorlagen für Bewerter und Testleser stehen im [Bewertungsbogen](sprachqualitaet-bewertung.md). Wie wir das Verfahren erprobt haben, steht im [Labbook](../research/2026-11-29-sprachqualitaet-labbook.md), unserem Versuchsprotokoll.

## Vorbilder

Wir orientieren uns an zwei Mathematikern, die für Studienanfänger schreiben. Albrecht Beutelspacher beschreibt die Aufgabe in „Das ist o. B. d. A. trivial!“ so: „Die Aufgabe des Verfassers ist es, den Text so zu gestalten, dass der Leser möglichst wenig Mühe und Zeit aufwenden muss, um den Text zu verstehen.“ Klaus Jänich teilt seine „Lineare Algebra“ in einen Kerntext mit den wichtigsten Sätzen und einen Nebentext im Kleindruck, in dem nach einer Rezension „Erläuterungen, Motivation, gutes Zureden“ stehen. Belege stehen im [Stand der Forschung](../research/2026-11-29-sprachqualitaet-stand-der-forschung.md#9-deutschsprachige-verständlichkeitsforschung-und-leichte-sprache). Für unsere Texte heißt das:

1. **Reinschrift, nicht Schmierzettel.** Beutelspacher trennt die Phase, in der Gedanken entstehen, von der Reinschrift. In ihr ordnet man die Argumente, ergänzt fehlende Begründungen, führt Bezeichnungen ein und hält sie einheitlich. Ein Erklärtext erzählt also nicht, wie wir zu etwas gekommen sind, und jeder Begriff heißt im ganzen Text gleich.
2. **Unangenehme Fragen stellen.** „Stellen Sie unangenehme Fragen an Ihre Gedanken!“, rät Beutelspacher. Bevor ein Text fertig ist, stellen wir ihm die Fragen eines kundigen Lesers: Gilt die Aussage in beide Richtungen? Unter welchen Voraussetzungen? Ist eine Lücke grundsätzlich offen oder nur noch nicht versucht?
3. **Kerntext, Nebentext und Ergänzungen.** Der Kerntext sagt, was gilt und was zu tun ist. Erläuterung, Motivation und Beispiel stehen wie Jänichs Nebentext daneben, auch wenn sie wiederholen, was der Kerntext knapp sagt. Was nur eine Lesergruppe braucht, steht wie seine „Ergänzungen für Mathematiker und für Physiker“ in einem eigenen Abschnitt, etwa „Wenn sich der Elixir-Code ändert“.
4. **Testfragen.** Jänich schließt jeden Paragraphen mit Testfragen, an denen Studierende ihr Verständnis prüfen. Bei uns stellt sie der Testleser, und ihre Antworten legen wir vor dem Schreiben fest (Schritt 1).

## Die drei Prüfungen

### Skript

`scripts/prose_check.exs` prüft, was sich ohne Urteil prüfen lässt. Ein **Fehler** verletzt eine feste Regel und muss weg:

- ein Begriff, den [docs/sprachinventur.md](../sprachinventur.md) als verboten, als Fehlform oder als zu ersetzen führt,
- gerade Anführungszeichen in deutscher Prosa,
- eine Tabelle ohne einleitenden Satz,
- ein deutscher Kommentar in englischem Code.

Aus der Sprachinventur liest das Skript die Tabelle „Alt (verboten)“, jede Zeile mit FEHLFORM und jede Tabellenzeile, deren dritte Spalte mit „ersetzen“ oder „nie verwenden“ beginnt. Ersetzungen aus den Sweeps (etwa „Wurzel“ → „Root“), Verbote, die nur für eine Bedeutung gelten, und Einträge mit mehr als drei Wörtern prüft es nicht; bei Erklär- und Referenztexten achten die Bewerter darauf. Wer über einen Begriff schreibt, statt ihn zu verwenden, setzt ihn in „…“ oder Backticks; dort zählt er nicht.

Ein **Hinweis** meldet eine Floskel oder einen Messwert außerhalb seines Korridors. Ein Korridor ist ein Richtbereich, der sich an den Seiten der Doku-Site orientiert. Beispiele sind 8 bis 16 Wörter je Satz oder höchstens 5 % Nominalstil, also Substantive auf -ung, -heit, -keit, -ität, -tion oder -ismus. Die Messwerte gibt das Skript für jede Datei mit deutscher Prosa in einer Zeile „Profil“ aus; Hinweise zu Korridoren gibt es erst ab zehn Sätzen. Hinweise sind Anlass zum Nachsehen, kein Gate. Passiv erkennt das Skript nur grob, an einer Form von „werden“ zusammen mit einem Partizip auf ge- oder -iert: „wird erklärt“ übersieht es, „wird gelten“ zählt es mit. Referenztexte wie CONTRACT.md folgen anderen Normen; sie prüft man mit `--referenz` ohne Korridore.

Das Skript prüft Markdown, Elixir und Lean; in MDX überspringt es Frontmatter, Importe und JSX. Andere Endungen meldet es als nicht geprüft. Vor jedem Commit läuft es als Pre-Commit-Hook `prose-check` über die gestagten Zeilen; ein Fehler hält den Commit auf. Vom Repo-Root aus ruft man es so auf; ein PR-Text oder Ticket, das noch keine Datei ist, kommt vorher in eine, etwa `$TMPDIR/pr.md`:

```bash
elixir scripts/prose_check.exs apps/komki_policy/README.md
elixir scripts/prose_check.exs --base origin/main        # nur geänderte und neue Zeilen
elixir scripts/prose_check.exs --referenz apps/komki_policy/CONTRACT.md
elixir scripts/prose_check.exs $TMPDIR/pr.md               # PR-Text oder Ticket
```

Mit `--base` meldet das Skript nur Fehler in geänderten Zeilen, damit der Altbestand keinen Commit aufhält (1 849 Fehler in 306 von 581 geprüften Dateien außerhalb von `priv/` und `fixtures/`, Stand 29.11.2026, siehe [Prüfpunkte](pruefpunkte.md#sprachqualität)). Eine Tabelle ohne Einleitung meldet es dann nur, wenn ihre Kopfzeile geändert ist, einen deutschen Kommentar nur, wenn seine geänderten Zeilen deutsch sind. Auch das Profil misst dann nur geänderte Zeilen. Eine umbenannte Datei vergleicht es mit ihrem alten Pfad, sofern Git die Umbenennung erkennt (ab 50 % Ähnlichkeit). Ohne Dateiliste nimmt `--base` alle geänderten und alle neuen Dateien dieser Arten, die Git noch nicht verfolgt. Ohne Git-Repository oder mit einem Ref, den Git nicht kennt, bricht das Skript mit Exit-Code 2 ab.

### Testleser

Der Testleser ist eine frische Session, die nur den Text liest und Fragen dazu beantwortet. Er läuft mit einem kleineren Modell, möglichst aus einer anderen Modellfamilie als der Autor. Bisher lief er mit `model: "haiku"`. Welches Modell dahinter steht, hängt von der Umgebung ab; in den Runden von L-013 war es laut Sitzungsprotokoll `claude-haiku-5-5`, also dieselbe Modellfamilie wie bei den Bewertern. Das klären wir vor jedem Test ([Stand der Forschung](../research/2026-11-29-sprachqualitaet-stand-der-forschung.md#12-folgerungen), Folgerung 1). Wer den Text schreibt, legt die Fragen und die erwarteten Antworten vor dem Test fest, und zwar aus Code, Tests und Quellen, nicht aus dem Text:

- zwei bis vier **Einstiegsfragen**, die sich aus den ersten 200 Wörtern beantworten lassen müssen: Was ist das, wozu ist es da, wer oder was benutzt es, was leistet es nicht?
- vier bis acht **Anwendungsfragen**, die Wissen aus mehreren Abschnitten verbinden, etwa „Du änderst Datei X. Was schlägt fehl, und was tust du?“, darunter mindestens eine zur **Einordnung**: Wer liefert die Eingabe, wer nutzt das Ergebnis, und was geschieht danach?
- zwei bis vier **Fehlvorstellungen**: falsche Annahmen, die ein Leser aus dem Text ziehen könnte. Ein Beispiel ist „der Elixir-Code ist bewiesen“, wo die README nur Aussagen über ein formales Modell des Codes beweist.

Bevor er den Text sieht, beantwortet der Testleser die Fragen einmal ohne ihn, in einer eigenen ersten Nachricht. Was er so schon weiß, zählt nicht für den Text ([Stand der Forschung](../research/2026-11-29-sprachqualitaet-stand-der-forschung.md#12-folgerungen), Folgerung 5). Eine Frage, die er dabei schon richtig beantwortet, fällt deshalb aus der Wertung, und die Anteile in den Stufen beziehen sich auf die übrigen Fragen. Fällt jede Einstiegsfrage heraus, braucht der Test neue Einstiegsfragen. Am Ende nennt er seine **Stolperstelle**, also die Stelle, an der er am längsten gebraucht hat, einen Begriff, der ihm unerklärt vorkam, und die Frage, die ihm nach dem Lesen als erste offen bleibt. Auch diese Frage zählt als Stolperstelle. Eine weitere frische Session wertet die Antworten gegen den Schlüssel aus, also gegen die vorher festgelegten Antworten. Sie gibt je Frage 1, 0,5 oder 0 Punkte und nennt jede Fehlvorstellung, die auftaucht, auch eine, die nicht vorab festgelegt war.

Erprobt haben wir das an Fassungen jener README: am Original und an zwei Überarbeitungen, deren Rangfolge vorher feststand. Reine Wissensfragen beantworteten die Testleser bei allen drei fast vollständig. Erst Anwendungsfragen trennten die Fassungen: Von neun Punkten (eine Einstiegs-, acht Anwendungsfragen) erreichte das Original 50 % und die zweite Überarbeitung 67 %. Eine dritte Überarbeitung, die wir aus den Stolperstellen schrieben, erreichte 89 %. Gewertet hat dabei noch der Autor der Überarbeitungen, nach einem vorher festgelegten Schlüssel. Die Stolperstellen benannten dieselben Schwächen, die auch die Bewerter fanden. Die Antworten deckten außerdem eine Fehlvorstellung auf, die keiner der Bewerter gesehen hatte: Ein offener Beweis, in der Beweissprache Lean mit `sorry` markiert, sei lokal nur eine Warnung. Dass jede Warnung als Fehler gilt, stand nur im Abschnitt zur CI. Die Frage zur Einordnung kam später dazu. In drei weiteren Runden beantwortete der Testleser die Fragen zur Lean-README fast vollständig, und doch verstand die nutzende Person nicht, wie `derive` und `verify` zusammenhängen. Danach hatte keine Frage gefragt ([Labbook L-014](../research/2026-11-29-sprachqualitaet-labbook.md#l-014-bewerter-gegen-ein-urteil-der-nutzenden-person)).

### Bewerter

Zwei Bewerter bewerten den Text unabhängig voneinander nach dem Bewertungsbogen; wo möglich, stammt einer aus einer anderen Modellfamilie als der Autor. Jeder vergibt in sechs Dimensionen einen Wert von −2 bis +2: Einfachheit, Gliederung, Kürze, Anregung, Präzision und Gebrauchstauglichkeit. Woran man jeden Wert erkennt, beschreibt der Bogen in **Ankern**. Anregung heißt, dass man weiterlesen will, ohne dass der Text um Aufmerksamkeit wirbt. Gebrauchstauglichkeit heißt, dass man mit dem Text ans Ziel kommt, wenn man etwas tun will. Jeden Wert begründet der Bewerter mit einem Zitat und schlägt eine konkrete Umformulierung vor.

Für jede Dimension legt der Bogen ein Soll fest: +2 für Einfachheit, Gliederung, Präzision und Gebrauchstauglichkeit, +1 für Kürze und Anregung. Bei diesen beiden ist +2 schlechter als +1: Ein sehr knapper Text lässt Zusammenhänge weg, ein sehr anregender lenkt ab. Die ersten vier Dimensionen stammen aus dem Hamburger Verständlichkeitsmodell (Langer, Schulz von Thun und Tausch), das Verständlichkeit in diese vier Merkmale zerlegt. Nach ihm verstanden Leser Texte mit mittlerer Kürze und mittlerer Anregung am besten. Präzision und Gebrauchstauglichkeit kommen aus dem Kremser Modell für Fachkommunikation (Lutz 2017); Quellen im Bogen.

Je Dimension zählt der Mittelwert der beiden Bewerter; halbe Punkte bleiben stehen. Liegen ihre Werte zwei oder mehr Punkte auseinander, bewertet ein dritter, und es zählt der Median der drei. Der **Abstand** eines Textes ist die Summe der Abweichungen vom Soll über alle sechs Dimensionen, gleich in welche Richtung; 0 heißt, der Text erreicht das Soll überall.

## Die Stufen

Ein Text hat die Stufe „Ziel erreicht“, wenn er alle Bedingungen der ersten Zeile erfüllt, sonst „gut“, wenn er alle Bedingungen der zweiten Zeile erfüllt, sonst „überarbeiten“:

| Stufe | Skript | Testleser | Bewerter |
|---|---|---|---|
| Ziel erreicht | keine Fehler | alle Einstiegsfragen richtig, mindestens 80 % der Anwendungsfragen, keine Fehlvorstellung, jede Stolperstelle behoben oder begründet | Abstand höchstens 2, keine Dimension mehr als einen Punkt unter dem Soll |
| gut | keine Fehler | mindestens 60 % der Anwendungsfragen, keine Fehlvorstellung | Abstand höchstens 4, keine Dimension unter 0 |

Eine Einstiegsfrage zählt nur mit vollem Punkt als richtig; die Anteile bei den Anwendungsfragen beziehen sich auf die Punkte. Die Grenzwerte sind gesetzt, nicht gemessen: Sie orientieren sich an den Ergebnissen der erprobten Fassungen und sind Richtwerte. Wo eine Textsorte keinen Testleser vorsieht, wie Referenztexte im nächsten Abschnitt, entfällt seine Spalte.

## Welche Prüfung für welchen Text

Je länger ein Text lebt und je mehr Leser er hat, desto mehr Aufwand lohnt sich:

| Textsorte | Beispiele | Prüfungen | Ziel |
|---|---|---|---|
| Erklärtext | README, Seiten unter `docs/site/`, Prozessdokumente unter `docs/agents/`, Skills | Skript, Testleser, zwei Bewerter | Ziel erreicht |
| Referenztext | CONTRACT.md, RFCs, ADRs, GLOSSARY.md, Labbooks | Skript mit `--referenz`, zwei Bewerter | gut |
| Kurztext | PR-Text, Changeset, Ticket | Skript | keine Fehler |
| Kommentar | `@moduledoc`, `@doc`, Lean-Docstrings, Code-Kommentare | Skript mit `--base` | keine Fehler |

Kommentare zu Code mit englischen Bezeichnern sind englisch (Sprachregelung in AGENTS.md); bei ihnen meldet das Skript englische Floskeln.

Die sieben Schritte im nächsten Abschnitt gelten für Erklärtexte. Referenztexte durchlaufen sie ohne Testleser und mit `--referenz` beim Skript. Deutsche Kurztexte durchlaufen Schreiben, Stil und Skript (Schritte 2 bis 4), englische wie die Changesets von sidecar, seatbelt und sealed_envelope nur Schreiben und Skript. Für Kommentare gelten Schreiben und Skript mit `--base origin/main`.

## So arbeiten wir an einem Erklärtext

Ein Erklärtext entsteht in sieben Schritten. Die Schritte 3 bis 6 bilden eine Runde, die sich wiederholt; wann Schluss ist, sagt Schritt 6:

1. **Ziel festhalten.** Zielgruppe, Textsorte und drei bis fünf Kernaussagen aufschreiben, jede mit ihrem Beleg in Code, Test oder Quelle. Eine davon ordnet den Gegenstand ein: wer ihn benutzt, mit welcher Eingabe und was herauskommt. Daraus die Fragen und Fehlvorstellungen für den Testleser ableiten. Fertig, wenn jede Kernaussage belegt ist und jede Frage eine erwartete Antwort hat.
2. **Schreiben.** Es gelten die Regeln unter [Vorbilder](#vorbilder). Der Einstieg sagt, was der Gegenstand ist, wozu er da ist und was er nicht leistet. Danach geht es vom Warum über das Was zum Wie; Anleitungen stehen als nummerierte Schritte. Begriffe kommen aus GLOSSARY.md und docs/sprachinventur.md. Gibt ein deutsches Wort einen englischen Begriff wieder, schlagen wir es im DWDS (Digitales Wörterbuch der deutschen Sprache) oder im Duden nach, ob es dort die gemeinte Bedeutung trägt: Englisch „to forge“ heißt schmieden und fälschen, deutsch „schmieden“ nur das Erste. Ein neuer Begriff wird beim ersten Auftreten erklärt; seine Form schlägt der Skill [`sprachinventur`](../../skills/sprachinventur/SKILL.md) vor, entschieden wird sie per GO der nutzenden Person.
3. **Stil.** Deutsche Prosa durch den Skill `humanizer-de` schicken. Er findet Schreibmuster, die Sprachmodelle typischerweise erzeugen, etwa Floskeln, Werbeton und gleichförmige Satzanfänge, und schreibt die betroffenen Stellen um. Der Skill liegt nicht im Repo, sondern in der Claude-Code-Umgebung der nutzenden Person; fehlt er, steht der Schritt im Prüfbericht als „nicht geprüft“ mit Grund.
4. **Skript.** Eine neue Datei mit `elixir scripts/prose_check.exs <datei>` prüfen, einen neu geschriebenen Abschnitt einer bestehenden Datei mit `--base origin/main <datei>`. Laufen lassen, bis es keine Fehler mehr meldet, und jeden Hinweis ansehen. Das Skript kommt nach dem Stil, damit es die Fassung prüft, die in den Commit geht.
5. **Prüfen lassen.** Testleser und zwei Bewerter parallel starten, jeden in einer frischen Session, mit den Vorlagen aus dem Bewertungsbogen. Liegen die Bewerter in einer Dimension zwei oder mehr Punkte auseinander, einen dritten starten. Die Antworten des Testlesers wertet eine weitere frische Session aus.
6. **Überarbeiten.** Stolperstellen beheben, sachliche Befunde der Bewerter immer einarbeiten und ihre wirksamsten sprachlichen Änderungen übernehmen, sofern sie keinen Überblick und kein Beispiel streichen. Dann ab Schritt 3 wiederholen. Fertig, wenn die Zielstufe erreicht ist, spätestens nach drei Runden, außer die nutzende Person gibt weitere frei; was dann noch fehlt, steht im Prüfbericht. Die Stufe gilt für die bewertete Fassung; was danach noch eingearbeitet wird, nennt der Prüfbericht als nicht mehr bewertet.
7. **Nachweisen.** Der [Prüfbericht](lane-protocol.md#prüfbericht-the-verification-report) nennt, was der [Prüfpunkt Sprachqualität](pruefpunkte.md#sprachqualität) verlangt: die erreichte Stufe, die Werte beider Bewerter je Dimension, die Punkte und Stolperstellen des Testlesers. Dazu kommt die Ausgabe des Skripts.

## Was die Prüfungen nicht leisten

In unseren Versuchen trennten die Bewerter grobe Unterschiede, feine nicht verlässlich. In der Prüfung des Verfahrens setzten zwei Bewerter einen schwachen Text weit hinter zwei gute Fassungen. Bei den beiden guten waren sie sich nicht einig: Der eine zog die Fassung vor, die die nutzende Person und ein Review-Agent schwächer fanden, der andere gab beiden denselben Abstand ([Labbook L-012](../research/2026-11-29-sprachqualitaet-labbook.md#l-012-unabhängige-prüfung-des-verfahrens)). In einer zweiten Probe ordneten vier Bewerter zwei Fassungen der Lean-README sogar umgekehrt zur nutzenden Person. Die Fassung, die sie deutlich besser fand, bekam den größeren Abstand, vor allem weil die Bewerter ihren Überblick in der Einleitung als Wiederholung werteten ([Labbook L-014](../research/2026-11-29-sprachqualitaet-labbook.md#l-014-bewerter-gegen-ein-urteil-der-nutzenden-person)). Danach haben wir die Anker für Gliederung und Kürze geschärft. Welche von zwei guten Fassungen besser ist, entscheidet weiter die nutzende Person, und ein kleinerer Abstand allein ist kein Grund, einen Text zu kürzen. Ob die geschärften Anker ihre Ordnung treffen, misst das offene Ticket [#691](https://github.com/croesnick/kommunalpolitik_ki/issues/691) an neuen Fassungspaaren.

Weil Bewerter und Testleser Sprachmodelle sind, teilen sie womöglich blinde Flecken und bewerten Texte verwandter Modelle zu gut; dass Modelle eigene Texte bevorzugen, ist gut belegt. Stimmen zwei Bewerter desselben Modells überein, belegt das Stabilität, nicht Richtigkeit. Außerdem lesen sie anders als Menschen: Simulierte Leser beantworten Fragen zu einem Text fast fehlerfrei, wo die Menschen, die sie nachahmen sollen, scheitern ([Stand der Forschung](../research/2026-11-29-sprachqualitaet-stand-der-forschung.md#7-fragen-an-den-text-testleser-und-simulierte-leser), Abschnitt 7). Und eine Subagent-Session sieht mehr als ihre Nachricht, etwa die Titel der letzten Commits; was der Testleser ohne Text weiß, kann daher aus ihnen stammen ([Labbook L-013](../research/2026-11-29-sprachqualitaet-labbook.md#l-013-weitere-runden-nach-freigabe)).
