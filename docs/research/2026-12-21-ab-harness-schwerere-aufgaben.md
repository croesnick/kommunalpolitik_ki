# Labbook: A/B-Harness mit schwereren Aufgaben und belastbarer Statistik

- **Status:** in Arbeit, 2026-12-21 (Ticket [#719](https://github.com/croesnick/kommunalpolitik_ki/issues/719)). Festlegung für den Vorlauf vor dem ersten Messlauf committet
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
- Der höhere Fördersatz von 65 % gilt nur bei Stabilisierungshilfe. Die gibt es laut Haushaltsbericht seit 2022 nicht mehr.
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

- **Vergleich mit der Referenz, gepaart über die Runde.** Alle Arme einer Runde laufen direkt nacheinander mit demselben Seed. Für jede Runde r gilt d_r = x_Kandidat(r) − x_Referenz(r). Berichtet werden der Mittelwert von d und sein 95-%-Konfidenzintervall aus der t-Verteilung mit n − 1 Freiheitsgraden. Dauer und Geschwindigkeit vergleicht der Bericht als Faktor: als geometrisches Mittel der Verhältnisse, mit dem Intervall auf der Log-Skala.
- **Warum je Lauf und nicht je Punkt.** Die Punkte einer Aufgabe hängen an derselben Unterlage und demselben Transkript, sie sind nicht unabhängig. Für solche Fälle empfiehlt Miller, die Standardfehler über die Gruppen zu clustern ([Miller 2024](https://arxiv.org/abs/2411.00640), Abschnitt „Clustered questions“, abgerufen am 21.12.2026). Bei drei Aufgaben ist der Mittelwert je Lauf die einfachste Form davon. Die Runden gelten als unabhängig. Von dort stammen auch die gepaarte Analyse und die Rechnung zur Zahl der Läufe (Abschnitte „Paired analysis“ und „Power analysis“).
- **pass^k.** Aus c gelungenen von n Läufen schätzt C(c, k) / C(n, k) die Wahrscheinlichkeit, dass k Läufe alle gelingen, ohne Verzerrung ([Yao et al. 2024, τ-bench](https://arxiv.org/abs/2406.12045): „pass^k (pass hat k), defined as the chance that all k i.i.d. task trials are successful, averaged across tasks“, abgerufen am 21.12.2026). Gelungen ist ein Lauf der Aufgaben 8–10, wenn alle Kernpunkte stimmen; bei den übrigen Aufgaben, wenn das Prüfergebnis `pass` lautet.
- **Zahl der Runden.** Um einen wahren Unterschied δ mit 80 % Power und zweiseitig 95 % zu finden, braucht es n = ((t₀,₉₇₅ + t₀,₈₀) · s_d / δ)² Runden. s_d ist die Standardabweichung der gepaarten Differenz. Weil die t-Quantile von n abhängen, rechnet `roundsNeeded` iterativ.
- **Gates auf Intervallen.** QI: Ein Kandidat ist in den neuen Aufgaben „nicht schlechter“, wenn die Untergrenze des Intervalls über −Marge liegt, und „besser“, wenn sie über 0 liegt. KI: Die Obergrenze des Faktors der Gesamtdauer liegt höchstens beim registrierten Wert. Die [Vorlage für die Pre-Registration](../../apps/komki_cli/experiments/pi_packages/smoke/preregistration-vorlage.md) legt Marge, Faktor und Entscheidungsregel je Studie fest.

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

(folgt)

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
