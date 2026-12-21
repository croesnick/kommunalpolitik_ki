/**
 * Synthetic German fixtures for the harder A/B tasks 8 and 9 (Ticket #719).
 *
 * Alles hier ist frei erfunden: Musterstadt, ihre Gremien, Vorlagen,
 * Bescheide und Beträge. Keine echten Unterlagen, keine realen Personen.
 * Each fixture hides traps that a careful reader resolves from the text
 * alone; the expected answers live next to the graders in hard-tasks.mjs.
 */

// ---------------------------------------------------------------- task 8

/**
 * Task 8 (financing check): the council member recomputes the funding of a
 * school refurbishment from the cost table and the funding guideline.
 * Traps: photovoltaics and schoolyard are not eligible (4.1), ancillary
 * costs are capped at 15 % (4.2), the 65 % rate does not apply because the
 * town gets no stabilisation aid in the application year (4.3 plus the
 * budget report), the grant is capped at 300.000 € (4.4), the PV subsidy
 * comes from another programme, and the proposal's own figure is wrong.
 */
export const VORLAGE_SCHULSANIERUNG = `# Beschlussvorlage 2026/V-231: Energetische Sanierung der Grundschule Am Mühlbach

Stadt Musterstadt, Fachbereich Hochbau, 04.11.2026
Beratungsfolge: Bauausschuss am 18.11.2026 (Vorberatung), Stadtrat am 02.12.2026 (Entscheidung)

## Sachverhalt

Das Dach der Grundschule Am Mühlbach ist an mehreren Stellen undicht, die
Fenster stammen aus dem Baujahr der Schule. Die Verwaltung schlägt vor, Dach
und Fenster im Jahr 2027 zu sanieren und dabei auf dem Dach eine
Photovoltaikanlage zu errichten. Zusätzlich soll der Schulhof neu gestaltet
werden, weil er für die Bauarbeiten ohnehin aufgebrochen wird.

## Kosten

Die Kostenberechnung des Büros Hartmann Architekten vom 21.10.2026 ergibt
folgende Bruttokosten:

| Nr. | Position | Kosten |
|---|---|---|
| 1 | Dachsanierung einschließlich Wärmedämmung | 412.000 € |
| 2 | Austausch der Fenster | 268.000 € |
| 3 | Photovoltaikanlage (64 kWp) | 96.000 € |
| 4 | Neugestaltung des Schulhofs | 54.000 € |
| 5 | Baunebenkosten (Planung, Bauleitung, Gutachten) | 118.000 € |
| | Summe | 948.000 € |

## Finanzierung

Die Verwaltung hat am 28.10.2026 einen Antrag nach der Förderrichtlinie
Schulbau des Landes (FöR Schulbau) gestellt. Für die Photovoltaikanlage hat
das Programm „Klimaschutz kommunal“ mit Schreiben vom 30.10.2026 einen
Zuschuss von 30 % der Kosten der Anlage zugesagt.

Im Haushalt 2027 sind für die Maßnahme 450.000 € veranschlagt. Die
Finanzplanung sieht für das Jahr 2028 weitere 150.000 € vor.

Nach Abzug der Förderung aus der FöR Schulbau beträgt der Eigenanteil der
Stadt rund 557.000 €.

## Beschlussvorschlag

Der Stadtrat beschließt die energetische Sanierung der Grundschule Am
Mühlbach auf Grundlage der Kostenberechnung vom 21.10.2026 und beauftragt
die Verwaltung, die Leistungen auszuschreiben.

---

# Anlage 1: Auszug aus der Förderrichtlinie Schulbau (FöR Schulbau)

4.1 Förderfähig sind die Baukosten für Maßnahmen an der Gebäudehülle (Dach,
Fenster, Fassade). Anlagen zur Energieerzeugung und Außenanlagen sind nach
dieser Richtlinie nicht förderfähig.

4.2 Baunebenkosten sind förderfähig, höchstens jedoch bis zu 15 % der
förderfähigen Baukosten.

4.3 Der Fördersatz beträgt 50 % der förderfähigen Kosten. Für Gemeinden,
die im Jahr der Antragstellung Stabilisierungshilfe erhalten, beträgt er
65 %.

4.4 Die Zuwendung ist auf höchstens 300.000 € je Maßnahme begrenzt.

---

# Anlage 2: Auszug aus dem Haushaltsbericht 2026

Die Stadt Musterstadt hat in den Jahren 2019 bis 2021 Stabilisierungshilfe
erhalten. Seit 2022 erhält sie keine Stabilisierungshilfe mehr; für die
Jahre 2026 und 2027 hat sie keine beantragt.
`;

// ---------------------------------------------------------------- task 9

/**
 * Task 9 (conflicting sources, state of deliberation): four documents on a
 * new day-care centre. Binding are the minutes (decisions) and the grant
 * notice (funding). The proposal predates an amendment; the press release
 * reports the proposal instead of the decision. Traps: the amendment and
 * the adjournment sit in the middle of the minutes, the opening date is
 * only "angestrebt", and an unrelated day-care item follows in the minutes.
 */
export const KITA_VORLAGE = `# Beschlussvorlage 2026/V-118: Neubau der Kindertagesstätte Lindenweg

Stadt Musterstadt, Fachbereich Jugend und Familie, 29.09.2026
Beratungsfolge: Stadtrat am 13.10.2026 (Entscheidung)

## Sachverhalt

Der Bedarfsplan weist für das Kindergartenjahr 2028/29 einen Fehlbedarf von
fünf Gruppen aus. Die Verwaltung schlägt einen Neubau am Lindenweg mit fünf
Gruppen vor, davon drei Kindergartengruppen und zwei Krippengruppen. Für die
Krippengruppen kommt alternativ die Außenstelle Schillerstraße in Betracht;
die Verwaltung empfiehlt den Standort Lindenweg.

## Kosten und Finanzierung

Der Kostenrahmen beträgt 4,2 Mio. €. Beim Land wurde eine Förderung aus dem
Programm „Kita-Ausbau“ in Höhe von 1,1 Mio. € beantragt. Die Eröffnung ist
zum Beginn des Kindergartenjahres im September 2028 geplant.

## Beschlussvorschlag

Der Stadtrat beschließt den Neubau der Kindertagesstätte Lindenweg mit fünf
Gruppen im Kostenrahmen von 4,2 Mio. €. Die Krippengruppen werden am
Standort Lindenweg errichtet.
`;

export const KITA_NIEDERSCHRIFT = `# Niederschrift über die öffentliche Sitzung des Stadtrats am 13.10.2026 (Auszug)

Beginn: 18:30 Uhr. Anwesend: Erste Bürgermeisterin und 23 Mitglieder des
Stadtrats. Die Beschlussfähigkeit wurde festgestellt.

## TOP 5: Ersatzbeschaffung von Atemschutzgeräten für die Feuerwehr

Der Stadtrat beschließt die Ersatzbeschaffung von zwölf Atemschutzgeräten.
Abstimmung: 24 Ja, 0 Nein.

## TOP 6: Neubau der Kindertagesstätte Lindenweg (Vorlage 2026/V-118)

Die Erste Bürgermeisterin stellt die Vorlage vor. Der Beschlussvorschlag der
Verwaltung lautet: „Der Stadtrat beschließt den Neubau der
Kindertagesstätte Lindenweg mit fünf Gruppen im Kostenrahmen von
4,2 Mio. €. Die Krippengruppen werden am Standort Lindenweg errichtet.“

In der Aussprache verweist die Fraktion Bürgerliste auf die aktuelle
Geburtenentwicklung und stellt folgenden Änderungsantrag: Der Neubau wird
mit vier Gruppen geplant, davon drei Kindergartengruppen und eine
Krippengruppe; der Kostenrahmen wird auf 3,6 Mio. € festgesetzt.

Abstimmung über den Änderungsantrag: 14 Ja, 9 Nein. Der Änderungsantrag ist
angenommen.

Die Fraktion Grüne beantragt, die Entscheidung über den Standort der
Krippengruppe zu vertagen, bis das Gutachten zur Außenstelle Schillerstraße
vorliegt. Abstimmung über den Vertagungsantrag: 12 Ja, 11 Nein. Die
Standortfrage wird in der Sitzung am 08.12.2026 erneut beraten.

Beschluss in der geänderten Fassung: Der Stadtrat beschließt den Neubau der
Kindertagesstätte Lindenweg mit vier Gruppen im Kostenrahmen von 3,6 Mio. €.
Die Verwaltung wird beauftragt, die Planung fortzuführen und den
Förderantrag an die geänderte Gruppenzahl anzupassen.

Abstimmung: 19 Ja, 4 Nein.

Auf Nachfrage erläutert die Verwaltung, dass eine Eröffnung zum
Kindergartenjahr 2028/29 angestrebt wird. Ob der Termin zu halten ist, hängt
von der Baugenehmigung ab.

## TOP 7: Gebühren der Kindertagesstätte Sonnenschein

Der Stadtrat beschließt, die Gebühren der Kindertagesstätte Sonnenschein ab
dem 01.01.2027 um 4 % zu erhöhen. Abstimmung: 15 Ja, 8 Nein.
`;

export const KITA_PRESSEMITTEILUNG = `# Pressemitteilung der Stadt Musterstadt vom 14.10.2026

## Grünes Licht für die neue Kita am Lindenweg

Der Stadtrat hat in seiner gestrigen Sitzung den Neubau der
Kindertagesstätte am Lindenweg beschlossen. Entstehen sollen fünf Gruppen,
davon zwei Krippengruppen, die direkt am Lindenweg untergebracht werden. Die
Stadt investiert dafür 4,2 Millionen Euro, das Land beteiligt sich mit
1,1 Millionen Euro. Die neue Kita öffnet im September 2028.

„Damit schaffen wir dringend benötigte Plätze für junge Familien“, sagte die
Erste Bürgermeisterin.
`;

export const KITA_BESCHEID = `# Zuwendungsbescheid

Regierung des Bezirks, Sachgebiet Kinderbetreuung, 03.11.2026

An die Stadt Musterstadt

Betreff: Förderung aus dem Programm „Kita-Ausbau“ – Neubau der
Kindertagesstätte Lindenweg

Auf Ihren geänderten Antrag vom 20.10.2026 bewilligen wir Ihnen für den
Neubau der Kindertagesstätte Lindenweg mit vier Gruppen eine Zuwendung in
Höhe von 900.000 € als Festbetrag (225.000 € je Gruppe).

Der Bewilligungszeitraum endet am 31.12.2028. Mit dem Bau ist bis zum
30.06.2027 zu beginnen.
`;
