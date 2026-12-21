# Labbook: A/B-Harness mit schwereren Aufgaben und belastbarer Statistik

- **Status:** Vorlauf abgeschlossen, 2026-12-21 (Ticket [#719](https://github.com/croesnick/kommunalpolitik_ki/issues/719)). Festlegung für den Vorlauf vor dem ersten Messlauf committet. Offen bleibt ein Kriterium aus #719: Aufgabe 8 liegt an der Decke. Schärfere Aufgaben übernimmt [#722](https://github.com/croesnick/kommunalpolitik_ki/issues/722)
- **Ergebnis:** Für den Pin liegt Aufgabe 10 klar unter der Decke (74 %). Aufgabe 9 liegt nur formal darunter, ohne die zwei Abbrüche käme der Pin dort auf 92 %. Aufgabe 8 liegt knapp an der Decke (93 %). Mit Thinking erreicht der Pin in allen drei Aufgaben 96 bis 100 %, darüber bleibt kaum Spielraum. Über die neuen Aufgaben erreicht der Pin 79 % [66; 91], mit Thinking 99 %. Für #720 werden 38 Runden empfohlen. Pin gegen einen Kandidaten dauert damit 3 bis 7,5 Stunden
- **Folgetickets:** [#721](https://github.com/croesnick/kommunalpolitik_ki/issues/721), der Pin bricht in 2 von 24 Aufgabenläufen mit leerer Antwort ab. [#722](https://github.com/croesnick/kommunalpolitik_ki/issues/722), Frontier-Stufe mit neun Achsen
- **Vorgänger:** [Modell-A/B #285](2026-10-31-modell-ab.md) (Harness, Aufgaben 1–6), [Modell-A/B Inkling #642](2026-11-25-modell-ab-inkling.md) (Aufgabe 7, Deutsch-Checkliste)
- **Nachfolger:** [#720](https://github.com/croesnick/kommunalpolitik_ki/issues/720), Mistral 5 Nano, Qwen4-35B-A3B und Muse Glimmer 1.5 gegen den Pin
- **Harness:** `apps/komki_cli/experiments/pi_packages/smoke/` (`hard-tasks.mjs`, `stats.mjs`, `grade-ab.mjs`, [Vorlage für die Pre-Registration](../../apps/komki_cli/experiments/pi_packages/smoke/preregistration-vorlage.md))

## Ziel und Abgrenzung

Der A/B-Harness soll auch Modelle auseinanderhalten, die stärker sind als der Gemma-4-Pin. Unterschiede soll er mit einer Unsicherheit berichten, auf die sich eine Entscheidung stützen kann. Dieses Labbook beschreibt die drei neuen Aufgaben und die Statistik. Der Vorlauf am Pin zeigt, dass die Aufgaben nicht an der Decke liegen, und liefert die Streuung, aus der sich die Zahl der Runden für #720 ergibt.

Nicht Teil dieses Tickets sind eine unabhängige Bewertung durch einen LLM-Judge und Messungen über den echten komki-Pfad (Vermittler, Connectoren, Seatbelt). Die nutzende Person hat am 21.12.2026 entschieden, den Umbau auf schwerere Aufgaben und belastbare Statistik zu beschränken.

Begriffe: Arm, Warm-up und repetition loop sind wie in [#285](2026-10-31-modell-ab.md#ziel-und-abgrenzung) definiert. Ein **Deckeneffekt** liegt vor, wenn fast alle Arme die Höchstpunktzahl erreichen und eine Aufgabe deshalb nicht mehr unterscheidet. Eine **Runde** ist ein Durchlauf aller Arme mit demselben Seed. Die **Referenz** ist der Arm, an dem die anderen gemessen werden. **pass^k** (gesprochen „pass hoch k“) ist die Wahrscheinlichkeit, dass k unabhängige Läufe einer Aufgabe alle gelingen. Ein **Kernpunkt** ist ein Punkt einer Aufgabe, auf dessen Grundlage ein Ratsmitglied handeln würde.

## Warum die alten Aufgaben nicht mehr reichen

Die Aufgaben 1–3 unterscheiden die gemessenen Modelle kaum noch:

| Aufgabe | Punkte der Arme in #285 (A, B, C) | Punkte der Arme in #642 (G, IL, IH) |
|---|---|---|
| 1, TOP-Zusammenfassung (von 11) | Median 10 / 9 / 11, Spanne 9–11 | Median 10 / 10 / 11, Spanne 10–11 |
| 2, Quellen (von 20) | Pin immer 20; C 18 (0–20) | Pin immer 20; IL und IH 18 (0–20) |
| 3, Redigieren (von 16) | alle Läufe 15 | 15 / 15 / 14, Spanne 14–15 |

Quelle: Abschnitte „Qualität“ der beiden Labbooks. In Aufgabe 2 verlieren die anderen Arme nur durch ungültiges JSON, dann aber gleich alle 20 Punkte. Der Median springt dadurch zwischen 0 und 20. Aufgabe 7 unterscheidet noch (Pin 5 von 8, IL 7 von 8). Sie ist aber klein und wird überwiegend von Hand bewertet.

Dazu kommt die Statistik: Berichtet wurden Median und Spanne aus drei Läufen. Beide Labbooks nennen das selbst als Grenze. Mit Bewertung von Hand lassen sich deutlich mehr Läufe kaum bewerten.

## Die neuen Aufgaben

Die drei Aufgaben verlangen strukturierte Antworten. Jedes Feld hat genau einen richtigen Wert, deshalb bewertet `hard-tasks.mjs` sie ohne Menschen. Jeder Punkt zählt 1. Alle Unterlagen sind erfunden (Stadt Musterstadt) und liegen in `fixtures-hard.mjs` und `sitzungsmappe.mjs`.

**Aufgabe 8, Finanzierung nachrechnen (11 Punkte).** Eine Beschlussvorlage zur Sanierung einer Grundschule mit Kostentabelle, einem Auszug aus einer Förderrichtlinie und einem Auszug aus dem Haushaltsbericht. Das Modell schreibt zehn Beträge und Wahrheitswerte in `finanzierung.json`. Die Fallen:

- Photovoltaik und Schulhof sind nicht förderfähig.
- Baunebenkosten zählen höchstens bis 15 % der förderfähigen Baukosten.
- Der höhere Fördersatz von 65 % gilt nur bei Stabilisierungshilfe. Die gibt es laut Haushaltsbericht seit 2022 nicht mehr. Auf die Punkte wirkt diese Falle nicht: Mit 50 % ergeben sich 391.000 €, mit 65 % 508.300 €. Beides liegt über der Grenze im nächsten Punkt.
- Die Zuwendung ist auf 300.000 € begrenzt. Ohne diese Grenze ergäben sich 391.000 €.
- Der Eigenanteil von 557.000 € in der Vorlage ist falsch. Die Verwaltung hat die Grenze übersehen.

Kernpunkte sind Eigenanteil, Deckungslücke und das Urteil über die Vorlage.

**Aufgabe 9, Faktencheck über widersprüchliche Quellen (23 Punkte).** Vier Unterlagen zu einer neuen Kita: Beschlussvorlage, Niederschrift der Ratssitzung, Pressemitteilung und Zuwendungsbescheid. Das Modell gibt für sechs Angaben den verbindlichen Stand, die maßgebliche Datei und gegebenenfalls einen Widerspruch an. Dazu listet es, welche Angaben die Pressemitteilung falsch darstellt. Die Fallen:

- In der Niederschrift steht zuerst der ursprüngliche Beschlussvorschlag. Erst danach folgen der angenommene Änderungsantrag (vier statt fünf Gruppen, 3,6 statt 4,2 Mio. €) und die Vertagung der Standortfrage.
- Die Eröffnung ist nur „angestrebt“.
- Die Pressemitteilung meldet die Vorlage als Beschluss.
- Der Bescheid bewilligt 900.000 € statt der beantragten 1,1 Mio. €.

Kernpunkte sind Gruppenzahl, Kostenrahmen, Förderung, Status der Standortfrage und Status der Eröffnung.

**Aufgabe 10, lange Sitzungsmappe (23 Punkte).** Eine Mappe mit 24 TOPs und 110 KB. pis `read` liefert höchstens 50 KB je Aufruf, das Modell muss also dreimal lesen. Gefragt sind:

- TOPs mit Auszahlungen 2027 über 100.000 €
- die Summe aller Auszahlungen 2027
- TOPs mit Fristen vor dem 01.02.2027
- TOPs ohne Beschluss
- TOPs, bei denen ein Ausschuss abweichend empfohlen hat

Die Fallen:

- Beträge stehen in T€ und Mio. €.
- Ein TOP hat genau 100.000 €.
- Ein anderer verteilt 115.000 € auf zwei Haushaltsstellen.
- Eine Frist fällt genau auf den Stichtag.
- Erträge und Spenden stehen bei TOPs ohne Auszahlungen.
- Die Kämmerei nennt in einem Bericht ein Defizit, das keine Auszahlung ist.
- TOP 24 steht erst im dritten Teil der Mappe.

Jede Liste gibt einen Punkt je richtigem TOP und einen dafür, dass nichts Falsches dabei ist. Kernpunkte sind die Listen zu Auszahlungen, Fristen und Ausschussempfehlungen.

**JSON.** Der Bewerter liest die Antwort auch dann, wenn sie in einem Markdown-Codeblock steht. Ob sie streng gültiges JSON ist, zählt als eigener Punkt. Ein Formatfehler kostet so einen Punkt statt der ganzen Aufgabe. Das vermeidet das Springen zwischen 0 und voller Punktzahl aus Aufgabe 2 ([#285, Befund 5](2026-10-31-modell-ab.md#5-rohe-anführungszeichen-machen-cs-json-ungültig)).

**Tests.** `node --test smoke/*.test.mjs` prüft unter anderem:

- Jede Musterlösung erreicht alle Punkte.
- Die Musterlösung von Aufgabe 8 folgt aus den Regeln der Richtlinie.
- Die Antworten zu Aufgabe 10 berechnen sich aus denselben Daten wie die Mappe.
- Typische Fehler kosten genau die erwarteten Punkte, etwa wer der Vorlage traut oder nur die ersten 50 KB liest.

## Statistik

Einheit der Auswertung ist der Lauf. Je Lauf und Aufgabe zählt der Anteil der erreichten Punkte (0 bis 1). So wiegen Aufgaben unterschiedlicher Größe gleich. „Neue Aufgaben“ ist der Mittelwert über die Aufgaben 8–10 eines Laufs.

- **Vergleich mit der Referenz, gepaart über die Runde.** Alle Arme einer Runde laufen direkt nacheinander mit demselben Seed. Für jede Runde r gilt d_r = x_Kandidat(r) − x_Referenz(r). Berichtet werden der Mittelwert von d und sein 95-%-Konfidenzintervall aus der t-Verteilung mit n − 1 Freiheitsgraden. Zeiten, Raten, Token und Speicher vergleicht der Bericht als Faktor: als geometrisches Mittel der Verhältnisse, mit dem Intervall auf der Log-Skala. Zähler je Lauf wie Tool-Fehler, Abbrüche oder die draft acceptance vergleicht er als Differenz. Gepaart sind auch die Dauer jeder Aufgabe und, wo eine Studie Deutsch bewertet, die Deutsch-Punkte und die Fehler je 100 Wörter. Nur beschreibend bleiben die gepoolte draft acceptance und die finishReasons, weil sie keine Zahl je Lauf sind.
- **Warum je Lauf und nicht je Punkt.** Die Punkte einer Aufgabe hängen an derselben Unterlage und demselben Transkript, sie sind nicht unabhängig. Für solche Fälle empfiehlt Miller, die Standardfehler über die Gruppen zu clustern ([Miller 2024](https://arxiv.org/abs/2411.00640), Abschnitt „Clustered questions“, abgerufen am 21.12.2026). Bei drei Aufgaben ist der Mittelwert je Lauf die einfachste Form davon. Die Runden gelten als unabhängig. Von dort stammen auch die gepaarte Analyse und die Rechnung zur Zahl der Läufe (Abschnitte „Paired analysis“ und „Power analysis“).
- **pass^k.** Aus c gelungenen von n Läufen schätzt C(c, k) / C(n, k) die Wahrscheinlichkeit, dass k Läufe alle gelingen, ohne Verzerrung ([Yao et al. 2024, τ-bench](https://arxiv.org/abs/2406.12045): „pass^k (pass hat k), defined as the chance that all k i.i.d. task trials are successful, averaged across tasks“, abgerufen am 21.12.2026). Gelungen ist ein Lauf der Aufgaben 8–10, wenn alle Kernpunkte stimmen; bei den übrigen Aufgaben, wenn das Prüfergebnis `pass` lautet.
- **Zahl der Runden.** Um einen wahren Unterschied δ mit 80 % Power und zweiseitig 95 % zu finden, braucht es n = ((t₀,₉₇₅ + t₀,₈₀) · s_d / δ)² Runden. s_d ist die Standardabweichung der gepaarten Differenz. Weil die t-Quantile von n abhängen, sucht `roundsNeeded` das kleinste n, das die Formel erfüllt.
- **Gates auf Intervallen.** QI: Ein Kandidat ist in den neuen Aufgaben „nicht schlechter“, wenn die Untergrenze des Intervalls über −Marge liegt, und „besser“, wenn sie über 0 liegt. KI: Die Obergrenze des Faktors der Gesamtdauer liegt höchstens beim registrierten Wert. Die [Vorlage für die Pre-Registration](../../apps/komki_cli/experiments/pi_packages/smoke/preregistration-vorlage.md) legt Marge, Faktor und Entscheidungsregel je Studie fest. Die Gates R1 (Aufgaben mit fail oder Timeout höchstens wie die Referenz) und L (Läufe mit repetition loop höchstens wie die Referenz) aus #642 stehen in jedem Bericht, auch ohne Deutsch-Bewertung.

Die t-Quantile stehen als Tabelle in `stats.mjs`. Eine numerische Invertierung der t-Verteilung bestätigt sie bis auf 0,0005.

## Festlegung für den Vorlauf

Dieser Abschnitt wurde vor dem ersten Messlauf des Vorlaufs committet. Ein Probelauf mit einer Runde des Pins prüfte vorher nur, ob Server, pi und Bewertung durchlaufen. Seine Punkte habe ich vor diesem Commit nicht angesehen.

| Feld | Festlegung |
|---|---|
| Arme | `P`: Produktivstart (Gemma 4 26B-A4B-it UD-Q4_K_XL, Thinking aus, MTP-Drafter) auf dem Homebrew-Pin llama-server 1.0.0. `PT`: derselbe mit Thinking als obere Referenz. Beide lesen GGUF und Drafter aus der komki-Instanz, SHA-256 geprüft |
| Aufgaben | 8, 9, 10 |
| Ablauf | Warm-up (Runde 0) und 8 Messrunden, je Runde P und PT nacheinander, Seed 719 000 + Runde, Timeout-Faktor 2 |
| Decke | Eine Aufgabe liegt nicht an der Decke, wenn P dort im Mittel höchstens 90 % der Punkte erreicht und in höchstens der Hälfte der Läufe die volle Punktzahl hat |
| Boden | Liegt P im Mittel unter 10 %, ist das ein Befund. Dann prüfe ich von Hand, ob Aufgabe und Musterlösung stimmen |
| Spielraum | Die Differenz PT − P je Aufgabe wird mit Intervall berichtet. Sie geht in keine Bedingung ein |
| Bewerterprüfung | Je Aufgabe lese ich die drei P-Läufe mit den wenigsten Punkten und prüfe, ob jeder verlorene Punkt ein echter Fehler des Modells ist und keiner des Bewerters |
| Runden für #720 | Aus der Standardabweichung der gepaarten Differenz PT − P und aus der von P mal √2. Empfohlen wird die größere Zahl für δ = 10 Punkte |
| Laufzeit | Median der Gesamtdauer je Lauf für P und PT. Daraus folgt die Schätzung, ob „Pin gegen einen Kandidaten“ über Nacht machbar ist |

**Änderung nach dem Probelauf, vor dem Vorlauf.** Im Probelauf (`ab-719/check`, eine Runde P) liefen die Aufgaben 8 und 10 durch. Aufgabe 10 las die Mappe wie vorgesehen in drei Teilen (`offset` 519 und 1043). Aufgabe 9 brach nach 600 s mit Timeout ab. Der Prompt nannte die vier Dateien nicht, und mit `read` und `write` kann das Modell das Verzeichnis nicht auflisten. Der Pin riet `./Niederschrift.txt` und rief diesen Pfad 289-mal auf, obwohl jeder Aufruf mit ENOENT endete. Das ist ein Fehler der Aufgabe, nicht des Modells. Seit diesem Commit nennt der Prompt die Dateinamen wie in den Aufgaben 1–7. Sonst bleibt alles wie oben festgelegt. Bemerkenswert bleibt, dass der Pin einen wiederholt gleichen Fehler nicht als Anlass nimmt, die Strategie zu wechseln.

Die Läufe brauchen Metal und laufen deshalb außerhalb der Claude-Sandbox. Die Rohdaten liegen unter `/private/tmp/claude-502/komki-pi-experiments/ab-719/` und gehören nicht ins Repo.

## Ergebnisse des Vorlaufs

Der Vorlauf lief am 21.12.2026 von 08:45 bis 10:30 Uhr auf dem M1 Max (64 GB), so wie oben festgelegt. Alle 48 gemessenen Aufgabenläufe (8 Runden, 2 Arme, 3 Aufgaben) haben ein Ergebnis. Zwei davon endeten ohne Ausgabedatei (Befund 2). Kein Lauf erreichte den Timeout, obwohl Aufgabe 10 mit dem halben vorgesehenen Timeout lief (Befund 7). Den Bericht erzeugt `grade-ab.mjs report --reference P` im Laufverzeichnis als `REPORT.md`.

### Decke und Boden

Die Tabelle zeigt den Anteil der Punkte je Lauf: Mittelwert und 95-%-Konfidenzintervall über die 8 Runden. Die Spalte PT − P ist die gepaarte Differenz über dieselbe Runde, in Prozentpunkten.

| Aufgabe | P | P mit voller Punktzahl | PT | PT − P | Decke nach dem Kriterium oben |
|---|---|---|---|---|---|
| 8, Finanzierung | 93 % [85; 101] | 5 von 8 | 100 % | +6,8 [−1,1; +14,7] | **an der Decke**: 93 % > 90 % und 5 > 4 |
| 9, Faktencheck | 69 % [33; 105] | 0 von 8 | 96 % | +26,6 [−9,0; +62,3] | nicht an der Decke |
| 10, Sitzungsmappe | 74 % [74; 74] | 0 von 8 | 100 % | +26,1 [+26,1; +26,1] | nicht an der Decke |
| neue Aufgaben (8–10) | 79 % [66; 91] | – | 99 % [99; 99] | +19,8 [+7,3; +32,3] | – |

Das t-Intervall ist symmetrisch und kann deshalb über 100 % reichen. Gehen alle Läufe gleich aus, hat das Intervall die Breite null.

Keine Aufgabe liegt im Mittel unter 10 %, die Prüfung auf den Boden schlägt also nicht an. Die beiden Läufe mit 0 Punkten in Aufgabe 9 habe ich trotzdem gelesen (Befund 2).

### Bewerterprüfung

Je Aufgabe habe ich die drei P-Läufe mit den wenigsten Punkten gelesen. In den Aufgaben 9 und 10 verlieren mehrere Läufe genau dieselben Punkte. Dort deckt ein gelesener Lauf alle gleichen mit ab.

- **Aufgabe 8, Runden 2, 3 und 6 (je 9 von 11):** Der Eigenanteil lautet 599.200 € oder 589.200 €. Richtig ist 948.000 − 300.000 − 28.800 = 619.200 €. Alle Zwischenwerte davor stimmen. Die Deckungslücke von 0 € folgt aus dem falschen Eigenanteil. Das ist ein echter Rechenfehler. Er kostet zwei Kernpunkte, weil die Deckungslücke auf dem Eigenanteil aufbaut.
- **Aufgabe 9, Runden 3 und 5 (0 von 23) und Runde 1 (21 von 23):** Die Nullen sind Abbrüche ohne Ausgabe (Befund 2), kein Fehler des Bewerters. Runde 1 nennt den Krippenstandort nicht als Fehler der Pressemitteilung. Die Pressemitteilung meldet ihn als entschieden, laut Niederschrift ist er vertagt. Das ist ein echter Fehler. Den zweiten Punkt, `pressemitteilung_fehler: eroeffnung`, verliert jeder Lauf beider Arme (Befund 5).
- **Aufgabe 10, alle Runden (17 von 23):** Alle 8 Läufe nennen dieselben Listen.
  - Bei den Auszahlungen über 100.000 € fehlen TOP 6 (0,12 Mio. €) und TOP 9 (60.000 € und 55.000 € auf zwei Haushaltsstellen).
  - Bei den Fristen steht TOP 9, dessen Frist genau am 01.02.2027 endet. Es fehlen TOP 12 und 14 mit Fristen am 20.12.2026 und 31.12.2026.
  - Die Summe der Auszahlungen liegt zwischen 1.528.500 € und 1.833.500 € und stimmt in keinem Lauf.

  Der Prompt verlangt ausdrücklich „zusammen mehr als 100.000 €“ und eine Frist, „die vor dem 01.02.2027 endet“. Alle verlorenen Punkte sind also echte Fehler. PT trifft in allen 8 Läufen die Musterlösung. Das bestätigt die Musterlösung unabhängig vom Test.

### Befunde

#### 1. Nur Aufgabe 10 liegt klar unter der Decke

#719 verlangt für jede neue Aufgabe den Beleg, dass der Pin dort nicht an der Decke liegt.

- **Aufgabe 10** erfüllt das klar: 74 % in jedem Lauf, nie die volle Punktzahl.
- **Aufgabe 9** erfüllt das Kriterium nur formal. Ihr Mittelwert von 69 % kommt aus den zwei Abbrüchen (Befund 2). Ohne sie erreicht P 127 von 138 Punkten, also 92 %. Die volle Punktzahl erreicht kein Lauf, weil den Punkt zur Eröffnung niemand bekommt (Befund 5). Inhaltlich trennt Aufgabe 9 den Pin über einen Punkt: Den Krippenstandort als Fehler der Pressemitteilung verfehlt er in 5 von 6 Läufen mit Ausgabe.
- **Aufgabe 8** erfüllt es nicht: P erreicht im Mittel 93 % und in 5 von 8 Läufen die volle Punktzahl. Sie trennt trotzdem noch etwas. In 3 von 8 Läufen sind die Kernpunkte falsch, pass^1 liegt bei 0,63.

Nachträglich geschärft habe ich keine Aufgabe, denn eine geänderte Aufgabe bräuchte einen neuen Vorlauf. Schärfere Aufgaben, die auch für den Pin mit Thinking nicht an der Decke liegen, übernimmt [#722](https://github.com/croesnick/kommunalpolitik_ki/issues/722).

#### 2. Der Pin bricht in 2 von 24 Aufgabenläufen ab

In Aufgabe 9, Runden 3 und 5, liest P die erste Datei korrekt. Die nächste Antwort besteht aus 4 Completion-Token: Der Text ist leer, `reasoning_content` lautet `<tool_call|>`, `tool_calls` fehlt, `finish_reason` ist `stop`. Thinking ist in diesem Arm aus. pi beendet daraufhin den Lauf, und `faktencheck.json` fehlt. PT zeigte das in 24 Läufen nicht. Unter den 246 Antworten des Vorlaufs (P 118, PT 128, Warm-up eingeschlossen) haben nur diese zwei die Form. Die früheren Labbooks kennen das Fehlerbild nicht. Es betrifft den Produktivstart, deshalb klärt [#721](https://github.com/croesnick/kommunalpolitik_ki/issues/721) Ursache und Folgen für komki.

#### 3. Die Fehler des Pins in Aufgabe 10 sind systematisch

Bei temp 1.0 nennen alle 8 Läufe dieselben falschen Listen. Mehr Runden ändern daran nichts. Der Pin scheitert an vier Fallen:

- Betrag in Mio. €
- Betrag auf zwei Haushaltsstellen
- Frist genau am Stichtag
- Fristen, die noch 2026 enden

#### 4. Mit Thinking schließt der Pin die Lücke fast ganz

PT erreicht 99 % und liegt 19,8 Punkte [7,3; 32,3] über P. Das kostet Zeit: Die Gesamtdauer steigt um den Faktor 4,00 [3,54; 4,51], die erste sichtbare Antwort um den Faktor 5,42 [4,49; 6,56]. Über PT bleibt damit kaum Spielraum. Die neuen Aufgaben trennen den Produktivstart von stärkeren Konfigurationen. Zwei Kandidaten auf dem Niveau von PT trennen sie nicht mehr.

#### 5. Ein Punkt in Aufgabe 9 ist mehrdeutig

Die Pressemitteilung schreibt: „Die neue Kita öffnet im September 2028.“ Laut Niederschrift ist das nur angestrebt und hängt von der Baugenehmigung ab. Alle 14 Läufe mit Ausgabe setzen den Status richtig auf „angestrebt“. Keiner nennt die Eröffnung aber als Fehler der Pressemitteilung. Der Prompt fragt nach Angaben, die die Pressemitteilung „falsch darstellt“. Das Datum stimmt, falsch ist nur die Gewissheit. Der Bewerter liegt also nicht daneben, die Frage lässt aber beide Lesarten zu. Der Punkt bleibt unverändert, damit Vorlauf und #720 vergleichbar bleiben. Er kostet jeden Arm gleich viel und ändert keine Differenz.

#### 6. `roundsNeeded` gab bei wenig Streuung zu wenige Runden aus

Beim Nachrechnen ohne die beiden Abbrüche kam 2 Runden heraus, obwohl bei df = 1 die t-Quantile sehr groß sind. Die Fixpunkt-Iteration sprang zwischen 2 und 31 hin und her und hörte nach 100 Schritten zufällig bei 2 auf. `roundsNeeded` sucht jetzt das kleinste n, das die Formel erfüllt. Ein Test prüft das. Die Zahlen des Vorlaufs unten ändern sich dadurch nicht.

#### 7. Aufgabe 10 lief mit dem halben Timeout

Vorgesehen waren für Aufgabe 10 600 s, mit dem Timeout-Faktor 2 also 1.200 s. `run-smoke.mjs` verglich die Aufgabennummer aber mit der Zahl 10 und bekam sie als Text. Aufgabe 10 lief deshalb mit 300 s, im Vorlauf also mit 600 s. Folgen hatte das nicht: Der längste Lauf brauchte 499 s (PT, Runde 6). Ein Kandidat, der langsamer ist als PT, wäre in #720 aber in den Timeout gelaufen. Gefunden hat das die unabhängige Prüfung. Seit der Korrektur trägt jede Aufgabe ihr Timeout selbst (`timeoutMs` in `hard-tasks.mjs`), und ein Test prüft das.

### Runden für #720

Die Tabelle zeigt, wie viele Runden nötig sind, um einen wahren Unterschied von 5, 10 oder 15 Punkten mit 80 % Power zu finden (zweiseitig, 95 %).

| Grundlage | sd der Differenz | 5 Punkte | 10 Punkte | 15 Punkte |
|---|---|---|---|---|
| P (sd · √2) | 21,1 Punkte | 143 | 38 | 18 |
| PT − P | 14,9 Punkte | 73 | 20 | 10 |

Nach der Festlegung gilt die größere Zahl für δ = 10 Punkte: **38 Runden**.

Die Streuung stammt fast ganz aus den beiden Abbrüchen. Ohne sie läge die Standardabweichung von P bei 2,8 Punkten, und 4 Runden würden reichen. PT streut gar nicht, deshalb ist sd(PT − P) gleich sd(P). Wie viele Runden nötig sind, hängt also vor allem davon ab, wie oft ein Arm abbricht. Für Kandidaten ohne Abbrüche sind 38 Runden großzügig. Bricht ein Kandidat öfter ab, können auch 38 zu wenig sein. #720 sollte deshalb nach dem Lauf prüfen, ob das Intervall schmal genug ist.

### Laufzeit

Der Median der Gesamtdauer je Lauf über die drei Aufgaben liegt bei 141 s für P (129–142) und 549 s für PT (477–694). Jeder Arm lädt in 3 s. Der ganze Vorlauf mit 9 Runden dauerte 1 h 45 min.

Mit 38 Messrunden und einem Warm-up, also 39 Runden, ergibt sich:

- Pin gegen einen Kandidaten, der so schnell ist wie P: rund 3 h
- Pin gegen einen Kandidaten, der so langsam ist wie PT: rund 7,5 h
- Pin gegen alle drei Kandidaten von #720 in einer Studie, jeder so langsam wie PT: rund 19 h

„Pin gegen einen Kandidaten“ ist damit über Nacht machbar, solange der Kandidat nicht deutlich langsamer ist als PT. Für alle drei Kandidaten braucht es zwei Nächte oder eine Studie je Kandidat. Deutlich langsamer könnte vor allem Muse Glimmer sein, ein dichtes Modell (siehe #720).

### Grenzen

- Gemessen ist ein Modell auf einer Maschine in 8 Runden. Andere Modelle können anders streuen.
- Das t-Intervall setzt ungefähr normalverteilte Differenzen voraus. In Aufgabe 9 liegen die Punkte von P aber entweder bei 0 oder über 90 %. Dort ist das Intervall nur eine Näherung.
- Die Bewertung prüft nur die Felder der JSON-Antwort. Wie gut ein Modell seinen Schluss begründet, misst sie nicht.
- Über dem Pin mit Thinking haben die Aufgaben kaum Spielraum (Befund 4).

## Reproduktion

```bash
cd apps/komki_cli/experiments/pi_packages
node --test smoke/*.test.mjs
R=/private/tmp/claude-502/komki-pi-experiments/ab-719/vorlauf
node smoke/run-ab.mjs --root $R --arms P,PT --preflight
node smoke/run-ab.mjs --root $R --arms P,PT --only 8,9,10 --runs 8 --timeout-factor 2 --seed-base 719000
node smoke/grade-ab.mjs blind  --root $R
node smoke/grade-ab.mjs report --root $R --reference P
```

`KOMKI_PI_CLI` zeigt auf pi 1.4.0 (`…/pi-coding-agent/dist/bundle/cli.js`), `KOMKI_PI_EXPERIMENTS_DIR` auf das Laufverzeichnis.
