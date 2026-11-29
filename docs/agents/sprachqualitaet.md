# Sprachqualität

Die erste Fassung der README zu den Lean-Beweisen in `komki_policy` steckte voller undefinierter Begriffe und erfundener Metaphern. Trotzdem hatte sie fast dieselbe Satzlänge wie ihre gut lesbare Neufassung (11,2 zu 11,4 Wörter je Satz) und einen ähnlichen Lesbarkeitswert. Zahlen über Wörter und Sätze sagen also wenig darüber, ob ein Text verständlich ist. Deshalb prüfen wir Texte auf bis zu drei Wegen: mit einem Skript, mit einem Testleser und mit zwei Bewertern. Testleser und Bewerter sind Sprachmodelle in frischen Sessions, die den Text nicht geschrieben haben. Wie viele Prüfungen ein Text braucht, hängt von seiner Sorte ab: Für PR-Texte, Changesets, Tickets und Code-Kommentare genügt das Skript; README, Seiten der Doku-Site und Prozessdokumente durchlaufen alle drei. Erklär- und Referenztexte bekommen aus den Ergebnissen eine von drei Stufen, „Ziel erreicht“, „gut“ oder „überarbeiten“; Kurztexte und Kommentare müssen nur ohne Fehler durch das Skript. In jedem Fall zeigen die Befunde, wo ein Text nachbessern muss.

Das Ziel sind Texte, die man beim ersten Lesen versteht und gern zu Ende liest: kurz, genau, gut gegliedert, mit einem Beispiel, wo eines hilft, und ohne Werbeton. Die Stufe ist ein Mindestmaß, kein Gütesiegel; ob ein Text den Ton trifft, entscheidet die nutzende Person.

Dieses Dokument richtet sich an Agenten und Menschen, die im Repo Doku, Kommentare, PR-Texte oder Changesets schreiben. Die Bewertungsregeln und die Vorlagen für Bewerter und Testleser stehen im [Bewertungsbogen](sprachqualitaet-bewertung.md). Wie wir das Verfahren erprobt haben, steht im [Labbook](../research/2026-11-29-sprachqualitaet-labbook.md), unserem Versuchsprotokoll.

## Die drei Prüfungen

### Skript

`scripts/prose_check.exs` prüft, was sich ohne Urteil prüfen lässt. Ein **Fehler** verletzt eine feste Regel und muss weg:

- ein Begriff, den [docs/sprachinventur.md](../sprachinventur.md) als verboten, als Fehlform oder als zu ersetzen führt; Verbote, die nur für eine Bedeutung gelten, und Einträge mit mehr als drei Wörtern prüfen die Bewerter. Wer über einen Begriff schreibt, statt ihn zu verwenden, setzt ihn in „…“ oder Backticks; dort zählt er nicht,
- gerade Anführungszeichen in deutscher Prosa,
- eine Tabelle ohne einleitenden Satz,
- ein deutscher Kommentar in englischem Code.

Ein **Hinweis** meldet eine Floskel oder einen Messwert außerhalb seines Korridors. Ein Korridor ist ein Richtbereich, der sich an den Seiten der Doku-Site orientiert. Beispiele sind 8 bis 16 Wörter je Satz oder höchstens 5 % Nominalstil, also Wörter auf -ung, -heit, -keit statt Verben. Hinweise sind Anlass zum Nachsehen, kein Gate. Passiv erkennt das Skript nur an Partizipien mit ge- oder auf -iert; der Wert ist eine Untergrenze. Referenztexte wie CONTRACT.md folgen anderen Normen; sie prüft man mit `--referenz` ohne Korridore.

Das Skript prüft Markdown (auch MDX ohne Frontmatter, Importe und JSX), Elixir und Lean; andere Endungen meldet es als nicht geprüft. Vor jedem Commit läuft es als Pre-Commit-Hook `prose-check` über die gestagten Zeilen; ein Fehler hält den Commit auf. Mit `--base` zählen nur geänderte Zeilen: Eine Tabelle gilt als neu, wenn ihre Kopfzeile geändert ist, und ob ein Kommentar deutsch ist, entscheiden seine geänderten Zeilen. Eine umbenannte Datei vergleicht es mit ihrem alten Pfad, sofern Git die Umbenennung erkennt (ab 50 % Ähnlichkeit); eine reine Umbenennung hat also keine geänderten Zeilen. Auch das Profil misst dann nur die geänderten Zeilen. Ohne Git-Repository oder mit einem Ref, den Git nicht kennt, bricht `--base` mit Exit-Code 2 ab. `--base` ohne Dateiliste nimmt alle geänderten und alle neuen, noch nicht eingecheckten Dateien dieser Arten. Ein PR-Text oder Ticket, das noch keine Datei ist, kommt vorher in eine, etwa `$TMPDIR/pr.md`:

```bash
elixir scripts/prose_check.exs apps/komki_policy/README.md
elixir scripts/prose_check.exs --base origin/main        # nur geänderte und neue Zeilen
elixir scripts/prose_check.exs --referenz apps/komki_policy/CONTRACT.md
elixir scripts/prose_check.exs $TMPDIR/pr.md               # PR-Text oder Ticket
```

### Testleser

Der Testleser ist eine frische Session mit einem kleineren Modell, möglichst aus einer anderen Modellfamilie als der Autor (bisher `model: "haiku"`), die nur den Text liest und Fragen dazu beantwortet. Wer den Text schreibt, legt die Fragen und die erwarteten Antworten vor dem Test fest, und zwar aus Code, Tests und Quellen, nicht aus dem Text:

- zwei bis vier **Einstiegsfragen**, die sich aus den ersten 200 Wörtern beantworten lassen müssen: Was ist das, wozu ist es da, was leistet es nicht?
- vier bis acht **Anwendungsfragen**, die Wissen aus mehreren Abschnitten verbinden, etwa „Du änderst Datei X. Was schlägt fehl, und was tust du?“,
- zwei bis vier **Fehlvorstellungen**: falsche Annahmen, die ein Leser aus dem Text ziehen könnte. Ein Beispiel ist „der Elixir-Code ist bewiesen“, wo eine README nur ein Lean-Modell des Codes beweist.

Bevor er den Text sieht, beantwortet der Testleser die Fragen einmal ohne ihn, in einer eigenen ersten Nachricht; was er so schon weiß, zählt nicht für den Text ([Stand der Forschung](../research/2026-11-29-sprachqualitaet-stand-der-forschung.md#12-folgerungen), Folgerung 5). Am Ende nennt er seine **Stolperstelle**, also die Stelle, an der er am längsten gebraucht hat, und einen Begriff, der ihm unerklärt vorkam. Eine weitere frische Session wertet die Antworten gegen den Schlüssel aus, also gegen die vorher festgelegten Antworten: je Frage 1, 0,5 oder 0 Punkte, dazu jede Fehlvorstellung, die auftaucht.

Erprobt haben wir das an Fassungen jener README. Die Rangfolge des Originals und zweier Überarbeitungen stand vorher fest. Eine dritte Überarbeitung entstand erst im Versuch aus den Stolperstellen. Reine Wissensfragen beantworteten die Testleser bei jeder Fassung fast vollständig. Erst die Anwendungsfragen trennten die Fassungen: Von neun Punkten (eine Einstiegs-, acht Anwendungsfragen) erreichte das Original 50 %, die zweite Überarbeitung 67 % und die dritte 89 %. Gewertet hat dabei noch der Autor der Überarbeitungen, nach einem vorher festgelegten Schlüssel. Die Stolperstellen benannten dieselben Schwächen, die auch die Bewerter fanden, und die Antworten deckten einmal eine Fehlvorstellung auf, die keiner der Bewerter gesehen hatte: Ein offener Beweis mit `sorry` sei lokal nur eine Warnung.

### Bewerter

Zwei Bewerter bewerten den Text unabhängig voneinander nach dem Bewertungsbogen; wo möglich, stammt einer aus einer anderen Modellfamilie als der Autor. Jeder vergibt in sechs Dimensionen einen Wert von −2 bis +2: Einfachheit, Gliederung, Kürze, Anregung, Präzision und Gebrauchstauglichkeit, also ob man mit dem Text ans Ziel kommt, wenn man etwas tun will. Jeden Wert begründet er mit einem Zitat und schlägt eine konkrete Umformulierung vor. Für jede Dimension legt der Bogen ein Soll fest: +2 für Einfachheit, Gliederung, Präzision und Gebrauchstauglichkeit, aber nur +1 für Kürze und Anregung. Das Hamburger Verständlichkeitsmodell stammt aus der Verständlichkeitsforschung (Langer, Schulz von Thun und Tausch; Quellen im Bogen). Nach ihm verstanden Leser Texte mit mittlerer Kürze und mittlerer Anregung am besten.

Je Dimension zählt der Mittelwert der beiden Bewerter; halbe Punkte bleiben stehen. Liegen ihre Werte zwei oder mehr Punkte auseinander, bewertet ein dritter, und es zählt der Median der drei. Der **Abstand** eines Textes ist die Summe der Abweichungen vom Soll über alle sechs Dimensionen, gleich in welche Richtung; 0 heißt, der Text erreicht das Soll überall.

## Die Stufen

Ein Text hat die Stufe „Ziel erreicht“, wenn er alle Bedingungen dieser Zeile erfüllt, sonst „gut“, wenn er alle Bedingungen der zweiten Zeile erfüllt, sonst „überarbeiten“:

| Stufe | Skript | Testleser | Bewerter |
|---|---|---|---|
| Ziel erreicht | keine Fehler | alle Einstiegsfragen richtig, mindestens 80 % der Anwendungsfragen, keine Fehlvorstellung, jede Stolperstelle behoben oder begründet | Abstand höchstens 2, keine Dimension mehr als einen Punkt unter dem Soll |
| gut | keine Fehler | mindestens 60 % der Anwendungsfragen, keine Fehlvorstellung | Abstand höchstens 4, keine Dimension unter 0 |

Die Grenzwerte sind gesetzt, nicht gemessen: Sie orientieren sich an den Ergebnissen der erprobten Fassungen und sind Richtwerte. Wo eine Textsorte keinen Testleser vorsieht, entfällt seine Spalte.

## Welche Prüfung für welchen Text

Je länger ein Text lebt und je mehr Leser er hat, desto mehr Aufwand lohnt sich:

| Textsorte | Beispiele | Prüfungen | Ziel |
|---|---|---|---|
| Erklärtext | README, Seiten unter `docs/site/`, Prozessdokumente unter `docs/agents/`, Skills | Skript, Testleser, zwei Bewerter | Ziel erreicht |
| Referenztext | CONTRACT.md, RFCs, ADRs, GLOSSARY.md, Labbooks | Skript mit `--referenz`, zwei Bewerter | gut |
| Kurztext | PR-Text, Changeset, Ticket | Skript | keine Fehler |
| Kommentar | `@moduledoc`, `@doc`, Lean-Docstrings, Code-Kommentare | Skript mit `--base` | keine Fehler |

Kommentare zu Code mit englischen Bezeichnern sind englisch (Sprachregelung in AGENTS.md). Das Skript prüft dort, dass kein deutscher Kommentar dazukommt, und meldet englische Floskeln.

Für Referenztexte gelten die Schritte unten ohne Testleser, mit `--referenz` in Schritt 4. Für deutsche Kurztexte gelten die Schritte 2 bis 4, für Kommentare die Schritte 2 und 4 mit `--base origin/main`; ihr Ziel ist „keine Fehler“, nicht eine der drei Stufen.

## So arbeiten wir an einem Erklärtext

Ein Erklärtext entsteht in sieben Schritten; die Schritte 3 bis 6 wiederholen sich, bis die Zielstufe erreicht ist:

1. **Ziel festhalten.** Zielgruppe, Textsorte und drei bis fünf Kernaussagen aufschreiben, jede mit ihrem Beleg in Code, Test oder Quelle. Daraus die Fragen für den Testleser ableiten. Fertig, wenn jede Kernaussage belegt ist und jede Frage eine erwartete Antwort hat.
2. **Schreiben.** Der Einstieg sagt, was der Gegenstand ist, wozu er da ist und was er nicht leistet. Danach geht es vom Warum über das Was zum Wie; Anleitungen stehen als nummerierte Schritte. Begriffe kommen aus GLOSSARY.md und docs/sprachinventur.md. Gibt ein deutsches Wort einen englischen Begriff wieder, schlagen wir es im DWDS oder im Duden nach, ob es dort die gemeinte Bedeutung trägt: Englisch „to forge“ heißt schmieden und fälschen, deutsch „schmieden“ nur das Erste. Ein neuer Begriff wird beim ersten Auftreten erklärt; seine Form schlägt der Skill [`sprachinventur`](../../skills/sprachinventur/SKILL.md) vor, entschieden wird sie per GO der nutzenden Person.
3. **Stil.** Deutsche Prosa geht durch den Skill `humanizer-de`, der in der Claude-Code-Umgebung der nutzenden Person installiert ist, nicht im Repo. Er findet Schreibmuster, die Sprachmodelle typischerweise erzeugen, etwa Floskeln, Werbeton und gleichförmige Satzanfänge, und schreibt die betroffenen Stellen um.
4. **Skript.** `elixir scripts/prose_check.exs <datei>` laufen lassen, bis es keine Fehler mehr meldet, und jeden Hinweis ansehen. Das Skript kommt nach dem Stil, damit es die Fassung prüft, die eingecheckt wird.
5. **Prüfen lassen.** Testleser und zwei Bewerter parallel starten, jeden in einer frischen Session, mit den Vorlagen aus dem Bewertungsbogen; bei Bedarf einen dritten Bewerter. Die Antworten des Testlesers wertet eine weitere frische Session aus.
6. **Überarbeiten.** Stolperstellen beheben und die wirksamsten Änderungen der Bewerter einarbeiten, dann ab Schritt 3 wiederholen. Fertig, wenn die Zielstufe erreicht ist, spätestens nach drei Runden, außer die nutzende Person gibt weitere frei; was dann noch fehlt, steht im Prüfbericht.
7. **Nachweisen.** Der [Prüfbericht](lane-protocol.md#prüfbericht-the-verification-report) nennt die erreichte Stufe, die Werte beider Bewerter je Dimension, die Punkte und Stolperstellen des Testlesers und die Ausgabe des Skripts.

## Was die Prüfungen nicht leisten

Weil Bewerter und Testleser Sprachmodelle sind, teilen sie womöglich blinde Flecken und bewerten Texte verwandter Modelle zu gut; dass Modelle eigene Texte bevorzugen, ist gut belegt. Stimmen zwei Bewerter desselben Modells überein, belegt das Stabilität, nicht Richtigkeit. Außerdem lesen sie jeden Satz, während ein Mensch überfliegt, und ergänzen fehlenden Kontext leichter. Einen schwachen Text setzen die Bewerter sicher hinter gute. Zwei gute Fassungen, die die nutzende Person und ein Review-Agent unterschieden haben, trennten zwei Bewerter nicht verlässlich ([Labbook L-012](../research/2026-11-29-sprachqualitaet-labbook.md#l-012-unabhängige-prüfung-des-verfahrens)). Ob eine Kalibrierung an weiteren Fassungspaaren, die ein Mensch geordnet hat, das ändert, ist eine offene Frage im Labbook.
