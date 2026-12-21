# Vorlage: Pre-Registration eines Modell-A/B

Diese Vorlage gilt seit #719. Ein Labbook kopiert sie in seinen Abschnitt „Pre-Registration“, füllt die Lücken aus und committet ihn vor dem ersten Messlauf. Danach ändert sich daran nichts. Was sich beim Messen als unklar erweist, steht als Befund im Ergebnisteil. Gewertet wird wie registriert.

Begriffe: Ein **Arm** ist eine Variante, die gegen die anderen gemessen wird, also ein Modell-Artefakt samt Server-Konfiguration. Die **Referenz** ist der Arm, an dem alle anderen gemessen werden, in der Regel der Produktivstart. Eine **Runde** ist ein Durchlauf aller Arme mit demselben Seed. Die **Marge** ist der größte Rückstand gegenüber der Referenz, der noch als „nicht schlechter“ gilt.

## Arme

| Arm | Artefakt (Repo, Revision, Datei, SHA-256) | Sampling | Server-Schalter |
|---|---|---|---|
| Referenz | … | … | … |
| Kandidat | … | laut Modellkarte, Quelle mit Abrufdatum | … |

Alle Arme laufen auf demselben llama.cpp-Build. Die Revisionen und Prüfsummen stehen in `smoke/ab-arms.mjs`.

## Aufgaben

- **Neue Aufgaben 8–10** (`smoke/hard-tasks.mjs`): automatisch bewertet. Sie tragen die Entscheidungsregel.
- **Alte Aufgaben 1–4, 6 und 7**: nur für die Vergleichbarkeit mit #285 und #642, dann mit Blindbewertung wie dort. Ob sie mitlaufen, steht hier: …

Prompts und Fixtures bleiben unverändert. Ein Task-Fehler ist ein Messwert.

## Zahl der Runden

Die Zahl der Runden folgt aus der Tabelle „Benötigte Runden“ im Bericht des Vorlaufs (#719) oder einer früheren Studie mit denselben Aufgaben. Eingetragen werden die Grundlage (Studie, Standardabweichung der gepaarten Differenz), der kleinste Unterschied, der gefunden werden soll, und die daraus folgende Zahl: …

Weniger Runden als dort gefordert sind erlaubt, wenn die Laufzeit sonst nicht über Nacht reicht. Das steht dann hier, mit dem Unterschied, den die Studie stattdessen noch findet.

## Kennzahlen

- **Qualität:** Anteil der Punkte je Lauf und Aufgabe. „Neue Aufgaben“ ist der Mittelwert über die Aufgaben 8–10 eines Laufs.
- **Vergleich:** gepaart mit der Referenz über dieselbe Runde, als Differenz in Prozentpunkten mit 95-%-Konfidenzintervall (t-Verteilung). Dauer und Geschwindigkeit werden als Faktor verglichen (geometrisches Mittel der Verhältnisse, Intervall auf der Log-Skala).
- **Verlässlichkeit:** pass^k je Aufgabe. Eine Aufgabe 8–10 gilt als gelungen, wenn alle ihre Kernpunkte stimmen (`kern` in `hard-tasks.mjs`), die übrigen Aufgaben bei Prüfergebnis `pass`.
- **Kosten:** Gesamtdauer, Decode-Rate, erste sichtbare Antwort, Speicher, Ladezeit.

## Gates

| Gate | Regel |
|---|---|
| QI | Ein Kandidat gilt in den neuen Aufgaben als „nicht schlechter“, wenn die Untergrenze des 95-%-Intervalls der Differenz über −Marge liegt, und als „besser“, wenn sie über 0 liegt. Marge: … Punkte (Standard 5). |
| KI | Die Obergrenze des 95-%-Intervalls für den Faktor der Gesamtdauer liegt bei höchstens …; Standard ist 2. |
| L | Läufe mit repetition loop: nicht mehr als bei der Referenz. |
| R1 | Aufgaben mit `fail` oder Timeout: nicht mehr als bei der Referenz. |
| H1 | Nur wenn Aufgabe 3 mitläuft: 0 Faktenänderungen in jedem Lauf. |

`grade-ab.mjs report --reference <Arm> --margin <Anteil> --max-cost-factor <Faktor>` rechnet QI und KI aus. L, R1 und H1 stehen im selben Bericht.

## Entscheidungsregel

1. Empfohlen wird ein Kandidat nur, wenn er QI mindestens mit „nicht schlechter“ besteht und KI, L und R1 besteht.
2. Bestehen mehrere, entscheidet die Differenz in den neuen Aufgaben; bei überlappenden Intervallen die Gesamtdauer.
3. Steht QI auf „unklar“, wird nicht nachgemessen, bis es passt. Die Empfehlung lautet dann: Referenz behalten, Unterschied nicht nachweisbar. Der Bericht nennt die Runden, die für eine Klärung nötig wären.
4. Besteht keiner, bleibt die Referenz.

Die Empfehlung gibt das Labbook. Entscheiden tut der Mensch.
