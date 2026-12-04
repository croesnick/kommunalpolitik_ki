# Stand der Forschung: Sprachqualität mit Sprachmodellen bewerten

Dieses Dokument sammelt, was zur Bewertung von Sprachqualität durch Sprachmodelle veröffentlicht ist, und vergleicht es mit unserem Verfahren in [docs/agents/sprachqualitaet.md](../agents/sprachqualitaet.md). Es richtet sich an alle, die das Verfahren weiterentwickeln oder seine Grenzen einschätzen wollen.

- **Frage:** Haben andere versucht, Verständlichkeit, Stil, Didaktik und Lesbarkeit mit Sprachmodellen als Bewertern messbar zu machen, für Texte von Sprachmodellen oder in einer Schleife, in der ein Modell schreibt und bewertet wird? Was funktioniert nachweislich, was nicht, welche Verzerrungen sind bekannt?
- **Stand:** 29.11.2026.
- **Methode:** Ausgangspunkt war eine Liste von Kandidaten, ergänzt um Arbeiten, auf die die Lektüre führte. Die Kennungen aller arXiv-Arbeiten sind über die arXiv-API gegen Titel und Autoren geprüft. Die PDFs sind geladen, mit `pdftotext -layout` extrahiert und an den zitierten Stellen gelesen; Zahlen stammen aus Text oder Tabellen, Zitate aus dem extrahierten Wortlaut. Webseiten und Werkzeug-Dokumentation sind am Stichtag abgerufen. Alle Quellen stehen mit URL und Abrufdatum am Ende.
- **Vergleichsgegenstand:** das Verfahren mit Skript, Testleser und zwei Bewertern, der [Bewertungsbogen](../agents/sprachqualitaet-bewertung.md) und das [Labbook](2026-11-29-sprachqualitaet-labbook.md).

## Antwort in Kürze

Ja, das ist vielfach versucht worden. Sprachmodelle als Bewerter stimmen dort gut mit Menschen überein, wo die Unterschiede groß sind, die Kriterien klar und eine Referenz vorliegt. Bei feinen Unterschieden, bei Lesbarkeit und Schreibqualität und bei Texten anderer Sprachmodelle sinkt die Übereinstimmung deutlich, in einer Studie zur Schreibqualität bis auf Zufallsniveau. Gut belegt sind Verzerrungen durch Position, Länge, Selbstbevorzugung und Nachsicht; dazu kommt, dass Modelle getrennte Dimensionen kaum auseinanderhalten. Fragebasierte Verfahren, die unserem Testleser ähneln, gibt es seit 2020. Sprachmodelle als simulierte Leser beantworten Fragen aber fast fehlerfrei und treffen schlecht, welche Fragen echten Lesern schwerfallen. Schleifen aus Schreiben, Kritik und Überarbeitung verbessern Texte messbar, verstärken aber die Selbstbevorzugung, wenn kein Signal von außen dazukommt. Die belastbaren Arbeiten haben ihre Bewerter an menschlichen Urteilen geprüft; das fehlt unserem Verfahren noch. Seine Bausteine (Rubrik mit Ankern, Belege als Referenz, Antwortschlüssel vor dem Test, Anwendungsfragen, begrenzte Zahl der Runden) entsprechen dem, was sich in der Literatur bewährt.

## Begriffe

Diese Begriffe kommen im ganzen Dokument vor:

- **LLM-as-a-judge:** Ein Sprachmodell bewertet die Ausgabe eines Systems, meist nach einer Anweisung mit Kriterien. Unsere Bewerter sind LLM-as-a-judge.
- **Rubric (Rubrik):** ein Bewertungsraster aus Kriterien mit beschriebenen Stufen, wie unser Bewertungsbogen.
- **Direct assessment und pairwise comparison:** Beim direct assessment gibt der Bewerter einem einzelnen Text einen Wert; beim pairwise comparison entscheidet er, welcher von zwei Texten besser ist.
- **Position bias, verbosity bias, self-preference bias:** Das Urteil hängt davon ab, welcher Text zuerst steht; längere Texte werden bevorzugt; ein Modell bewertet eigene Texte besser als gleich gute fremde.
- **Zufallskorrigierte Übereinstimmung:** Maße wie Cohens κ, Krippendorffs α oder Scotts π ziehen ab, wie oft zwei Bewerter schon zufällig übereinstimmen würden. 0 heißt Zufall, 1 volle Übereinstimmung. Pearson r und Spearman ρ messen dagegen, wie eng zwei Wertreihen zusammen steigen und fallen.
- **Simulierter Leser:** ein Sprachmodell, das an Stelle eines Menschen einen Text liest und Fragen dazu beantwortet; bei uns der Testleser.
- **Meta-Evaluation:** die Prüfung des Bewerters selbst, meist gegen menschliche Urteile.

## 1 Wie gut stimmen LLM-Bewerter mit Menschen überein?

**MT-Bench und Chatbot Arena** (Zheng et al. 2023). GPT-4 bewertete Antworten von Chat-Assistenten auf offene Fragen, einzeln und paarweise. Ohne Unentschieden stimmte GPT-4 in 85 % der Fälle mit Fachleuten überein, Fachleute untereinander in 81 % (Tab. 5). Die Übereinstimmung stieg mit dem Qualitätsabstand der verglichenen Modelle, „from 70% to nearly 100%“: Feine Unterschiede trifft der Bewerter seltener. Die Daten sind englischsprachige Chat-Antworten.

**G-Eval** (Liu et al. 2023). GPT-4 bekommt Kriterien, schreibt selbst Bewertungsschritte (chain of thought, also schrittweises Begründen vor dem Urteil) und füllt ein Formular aus. Auf SummEval, einem Datensatz menschlich bewerteter Nachrichten-Zusammenfassungen, erreichte das eine Spearman-Korrelation von 0,514 mit den menschlichen Urteilen, mehr als alle früheren Metriken. Das schrittweise Begründen verbesserte jede Dimension, am meisten die Flüssigkeit. Zugleich gab G-Eval Zusammenfassungen von GPT-3.5 stets höhere Werte als menschlichen, auch wenn Menschen die menschlichen vorzogen; als möglichen Grund nennen die Autoren, dass das Modell „share the same concept of evaluation criteria during generation and evaluation“.

**Geschichten, bewertet von Lehrkräften** (Chiang und Lee 2023). Drei Englischlehrkräfte und mehrere Sprachmodelle bewerteten je 200 menschlich und maschinell geschriebene Geschichten nach Grammatik, Kohäsion, Gefallen und Relevanz, mit denselben Anweisungen. Die stärkeren Modelle ordneten wie die Lehrkräfte. Die Lehrkräfte selbst stimmten aber wenig überein: Krippendorffs α lag bei den menschlichen Geschichten zwischen 0,33 für Grammatik und 0,05 für Relevanz, bei den maschinellen noch tiefer (Tab. 1).

**JUDGE-BENCH** (Bavaresco et al. 2024). 11 Modelle sollten menschliche Urteile aus 20 englischsprachigen Datensätzen nachbilden, von Grammatik über Kohärenz bis Toxizität. Bei abgestuften Urteilen erreichte das beste Modell, GPT-4o, im Mittel Spearman ρ = 0,50, bei kategorialen Urteilen Cohens κ = 0,28 (Tab. 1). Alle Modelle stimmten besser mit Laien als mit Fachleuten überein und besser bei menschlichen als bei maschinell erzeugten Texten. Schrittweises Begründen half nicht durchgängig, und kein Modell war in allen Eigenschaften am besten. Die Autoren schließen, Modelle „should be carefully validated against human judgments before being used as evaluators“.

**Judging the Judges** (Thakur et al. 2024). 13 Bewertermodelle prüften Antworten auf TriviaQA, eine Sammlung von Faktenfragen, bei der Menschen fast vollständig übereinstimmen (Scotts π = 96,2). Nur die größten Modelle kamen nahe an die Menschen heran und wichen trotzdem um bis zu 5 Punkte vom menschlichen Gesamtwert ab. Die prozentuale Übereinstimmung täuschte: Bewerter mit hoher Übereinstimmung vergaben teils Werte, die 10 bis 20 Punkte vom menschlichen abwichen; Scotts π trennte die Bewerter besser.

## 2 Rubriken, Referenzen und feine Kriterien

**Prometheus** (Kim et al. 2023) ist ein offenes 13B-Modell, trainiert auf 1 000 Rubriken mit Feedback von GPT-4, auch für eigene Kriterien wie Lesbarkeit für Kinder. Mit Rubrik und Referenzantwort korrelierte es auf 45 Fällen mit Pearson r = 0,897 mit menschlichen Bewertern (GPT-4: 0,882). Ohne Referenzantwort fiel die Korrelation mit GPT-4-Urteilen von 0,860 auf 0,642, ohne Rubrik nur auf 0,837 (Tab. 6, 7B-Variante, bekannte Rubriken). Die Referenz trägt also mehr als die Rubrik. **Prometheus 2** (Kim et al. 2024) beherrscht Einzelwerte und Paarvergleiche und halbierte beim Paarvergleich den Abstand zu GPT-4 in der Übereinstimmung mit Menschen.

**FLASK** (Ye et al. 2024) zerlegt die Bewertung in 12 Fähigkeiten, darunter Lesbarkeit (readability) und Knappheit (conciseness), jede mit eigener Rubrik von 1 bis 5 und Referenzantwort. Fähigkeitsbezogene Rubriken hoben die Spearman-Korrelation von GPT-4 mit Menschen von 0,641 auf 0,680. Ohne Referenzantwort fiel sie auf 0,516, stärker als ohne Rubrik (0,646) oder ohne Begründung (0,634) (Tab. 1). Feinere Rubriken machten die Urteile robuster gegen künstlich verlängerte Antworten. Für Lesbarkeit fand FLASK die geringste Übereinstimmung aller Fähigkeiten (Abschnitt 6).

**HealthBench** (Arora et al. 2025, OpenAI) bewertet 5 000 Gespräche nach 48 562 Kriterien, die 262 Ärztinnen und Ärzte je Gespräch geschrieben haben, mit Punkten von −10 bis +10. Der Bewerter prüft jedes Kriterium einzeln als erfüllt oder nicht erfüllt. In der Meta-Evaluation gegen 60 896 ärztliche Urteile erreichte GPT-4.1 einen Macro-F1 von 0,709; Ärztinnen und Ärzte untereinander lagen je Thema zwischen 0,569 und 0,730 (Tab. 5, 6). Im Thema „Expertise-tailored communication“, das der Frage nach der passenden Sprache für die Zielgruppe am nächsten kommt, lagen sie bei 0,618 und GPT-4.1 bei 0,610. So verlässlich wie ärztliche Bewertung könne ein Modell sein, wenn die Vergleichsdaten vielfältig und gut annotiert, die Meta-Evaluation gut gebaut und Prompts und Modelle sorgfältig gewählt sind.

**Stil vor Inhalt** (Wu und Aji 2023). Laien, Fachleute, GPT-4 und Claude-1 bewerteten absichtlich fehlerhafte Antworten. Antworten mit Faktenfehlern schnitten besser ab als zu kurze oder grammatisch fehlerhafte; GPT-4 setzte etwa eine Antwort mit mehreren schweren Faktenfehlern (Elo 861) über eine inhaltlich richtige mit Grammatikfehlern, wie sie Lernende machen (Elo 771) (Tab. 1). Die Autoren schlagen vor, Dimensionen getrennt zu bewerten, statt sie in einem Gesamtwert zu mischen.

## 3 Bekannte Verzerrungen

Die Tabelle fasst die Verzerrungen zusammen, die sich in mehreren Arbeiten zeigen; Zahlen und Quellen stehen in den Absätzen darunter.

| Verzerrung | Befund | Gegenmittel in der Literatur |
|---|---|---|
| Position | Das Urteil kippt beim Vertauschen, am häufigsten bei Schreibaufgaben | beide Reihenfolgen bewerten, nur übereinstimmende Urteile zählen |
| Länge | längere, wiederholende Antworten gewinnen | Längenunterschied herausrechnen, feinere Rubrik |
| Selbstbevorzugung | Modelle bevorzugen eigene und ihnen vertraute Texte | Bewerter anderer Modellfamilien, Panel |
| Ablenkende Merkmale | Selbstsicherheit, Wortfülle und Gefälligkeit gewinnen im Paarvergleich | Absolutwerte, getrennte Dimensionen |
| Nachsicht | zu hohe Werte für unvollständige oder schwache Texte | Referenz, Kriterien als erfüllt oder nicht erfüllt |
| Verwischte Dimensionen | Die Werte der Dimensionen hängen eng zusammen, anders als bei Menschen | keines belegt; den Zusammenhang messen |
| Gleichklang eines Modells | Läufe desselben Modells stimmen enger überein als Menschen | Übereinstimmung nicht als Beleg für Richtigkeit lesen |

**Position.** In MT-Bench gab GPT-4 beim Vertauschen zweier ähnlicher Antworten nur in 65 % der Fälle dasselbe Urteil, Claude-v1 in 23,8 % (Zheng et al. 2023, Tab. 2). Bei Schreibaufgaben war GPT-4 nur in 42 % der Fälle konsistent, bei Mathematik und Code in 86 % (Tab. 10). Am stärksten war der Effekt bei Modellen ähnlicher Qualität. Wang et al. (2023) ließen ChatGPT Antworten von Vicuna-13B und ChatGPT vergleichen; allein durch die Reihenfolge gewann Vicuna 66 von 80 Vergleichen, obwohl der Prompt verlangte, die Reihenfolge nicht zu beachten.

**Länge.** Zheng et al. verdoppelten Listen in Antworten durch umformulierte Wiederholung ohne neuen Inhalt. Claude-v1 und GPT-3.5 zogen die aufgeblähte Fassung in 91,3 % der Fälle vor, GPT-4 in 8,7 % (Tab. 3). Dubois et al. (2024) rechnen in AlpacaEval den Längenunterschied per Regression heraus; damit stieg die Spearman-Korrelation mit der menschlichen Rangliste von Chatbot Arena von 0,94 auf 0,98.

**Selbstbevorzugung.** Zheng et al. sahen Hinweise (GPT-4 gab sich eine um 10 %, Claude-v1 eine um 25 % höhere Gewinnrate), konnten sie aber nicht sicher nachweisen. Panickssery et al. (2024) zeigten an Zusammenfassungen, dass GPT-3.5, GPT-4 und Llama 2 eigene Texte bevorzugen und erkennen: GPT-4 unterschied eigene von fremden Texten zu 73,5 %, nach Feinabstimmung auf 500 Beispielen erreichten Modelle über 90 %, und die Stärke der Selbstbevorzugung hing linear von der Selbsterkennung ab. Als Grenze nennen sie, dass sie die tatsächliche Qualität nicht mit menschlichen Urteilen kontrolliert haben. Wataoka et al. (2024) führen die Selbstbevorzugung auf Vertrautheit zurück: Modelle bewerteten Texte mit niedriger Perplexität, also Texte, die sie selbst für wahrscheinlich halten, deutlich besser als Menschen, „regardless of whether the outputs were self-generated“. Dazu passt der Befund von JUDGE-BENCH, dass alle Modelle bei maschinell erzeugten Texten schlechter mit Menschen übereinstimmten.

**Ablenkende Merkmale.** Tripathi et al. (2025) versahen schwächere Antworten mit selbstsicherem Ton, mehr Wörtern oder Gefälligkeit gegenüber dem Fragenden. Im Paarvergleich kippte das Urteil dadurch in etwa 35 % der Fälle, bei Absolutwerten in 9 %.

**Nachsicht.** Thakur et al. (2024) fanden, dass gut übereinstimmende Bewerter eher zu viel als zu wenig gelten lassen (leniency). In DETECT (Korobeynikova et al. 2025) vergaben LLM-Bewerter einer Gruppe deutscher Vereinfachungen 40 bis 100 Punkte, die menschliche Fachleute unter 20 sahen.

**Verwischte Dimensionen.** In DETECT hingen Einfachheit, Bedeutungserhalt und Flüssigkeit in den LLM-Urteilen mit r = 0,82 bis 0,94 zusammen, bei den Menschen Einfachheit und Bedeutungserhalt nur mit r = 0,25. Die LLM-Bewerter trennten die Dimensionen also kaum.

**Gleichklang eines Modells.** FLASK verglich drei Läufe von GPT-4 bei Temperatur 1,0 miteinander: Krippendorffs α = 0,835, gegenüber 0,488 zwischen drei Menschen (Ye et al. 2024, Tab. 2). Wenn zwei Sessions desselben Modells übereinstimmen, zeigt das Stabilität, nicht Richtigkeit.

## 4 Paarvergleich oder Absolutwert

Die Literatur gibt keine einfache Antwort. In MT-Bench stimmte die Einzelbewertung durch GPT-4 fast so gut mit Menschen überein wie der Paarvergleich und gab mehr Unentschieden; die Autoren schließen auf eine „relatively stable internal rubric“. PairS (Liu et al. 2024) setzt viele Paarvergleiche zu einer Rangfolge zusammen und korrelierte damit besser mit Menschen als direkte Werte, etwa für die Kohärenz auf SummEval mit GPT-4-turbo Spearman 0,53 statt 0,44 (Tab. 1). Tripathi et al. (2025) zeigen die Kehrseite: Paarvergleiche sind anfälliger für ablenkende Merkmale, und: „Binary preferences, on the contrary, exaggerate small gaps“. Für Instruktionsbefolgung und Korrektheit empfehlen sie Absolutwerte.

Für uns heißt das: Die Rangfolge zweier Fassungen desselben Textes ist ein Paarvergleich mit oft kleinem Abstand, also der Fall, in dem Position und ablenkende Merkmale am stärksten wirken. Absolutwerte nach Ankern sind für ein Gate robuster.

## 5 Mehrere Bewerter, mehrere Modellfamilien

PoLL (Verga et al. 2024) ersetzt einen großen Bewerter durch ein Panel aus drei kleineren Modellen dreier Familien: Command R, Claude 3 Haiku und GPT-3.5. Das Panel übertraf GPT-4 als einzelnen Bewerter, etwa mit Cohens κ = 0,763 statt 0,627 auf Natural Questions (Tab. 1), kostete über siebenmal weniger und zeigte weniger „intra-model bias“. Geprüft ist das an der Korrektheit von Antworten und an Präferenzen aus Chatbot Arena, nicht an Schreibqualität. JUDGE-BENCH stützt den Gedanken von der anderen Seite: Verschiedene Eigenschaften bewerten verschiedene Modelle am besten, was die Praxis infrage stellt, ein einziges Modell für alles zu nehmen.

## 6 Schreibqualität und Lesbarkeit im Urteil von Sprachmodellen

**Writing Quality Benchmark** (Chakrabarty et al. 2025). 4 729 Urteile über Schreibqualität aus fünf Datensätzen, darunter Belletristik, Sachtexte und Marketing. Ohne Beispiele lagen aktuelle Modelle nahe am Zufall von 50 %: GPT-4o bei 40,9 %, DeepSeek-R1 bei 46,0 %, o1 bei 51,7 %, o3 bei 64,3 % (Tab. 2). Am schlechtesten schnitten sie bei Paaren aus menschlichem und maschinellem Text ab, und Modelle mit eingebautem Reasoning „do not significantly outperform their non-reasoning counterparts“. Ein eigens trainiertes Bewertungsmodell erreichte 74,3 %, und neun erfahrene Schreibende zogen die von ihm ausgewählten Überarbeitungen in 66 % der Fälle vor. Fachdokumentation ist nicht untersucht.

**Lesbarkeit in FLASK** (Ye et al. 2024, Tab. 2). Für Lesbarkeit stimmten drei Menschen mit Krippendorffs α = 0,089 überein, drei GPT-4-Läufe mit 0,329, und Mensch und Modell korrelierten mit r = 0,223. Für Knappheit lauten die Werte 0,296, 0,656 und 0,507. Die Autoren folgern, dass in der Gruppe der nutzerbezogenen Fähigkeiten, zu der beide gehören, „more subjectivity tends to exist“.

**Lesbarkeit englischer Texte mit GPT-4** (Trott und Rivière 2024). Auf dem CLEAR-Korpus mit menschlichen Lesbarkeitsurteilen zu 4 724 Textauszügen korrelierten die Werte von GPT-4 Turbo mit r = 0,76 mit dem menschlichen Mittel. Zwei zufällige Hälften der menschlichen Urteile korrelierten untereinander nur mit r = 0,63. Drei psycholinguistische Merkmale (Worthäufigkeit, Konkretheit, Erwerbsalter) erklärten 36 % der Varianz. In einer vorregistrierten Studie mit 59 Personen konnte GPT-4 Turbo Texte leichter oder schwerer machen, „though considerable variance in human judgments remains unexplained“. Die Autoren betonen, dass Lesbarkeit von Kontext, Zielgruppe und Zweck abhängt.

**Schwierigkeit von Lehrtexten** (Rooein et al. 2024). Lehrtexte sollten drei Schulstufen zugeordnet werden. Merkmale, die ein Modell per Prompt bestimmt, erreichten allein im Mittel einen Macro-F1 von 0,62, klassische Lesbarkeitsformeln und Textstatistik 0,81, beide zusammen 0,86. GPT-4 direkt gefragt kam mit zwei Beispielen auf 0,63 laut Text und 0,65 laut Tab. 1.

Unser Labbook passt zu diesen Befunden (L-002): Die Formeln trennten die README-Fassungen nicht, weil die Mängel des Originals nicht an Wort- und Satzlänge hingen. Formeln messen Oberfläche; Urteile von Modellen erfassen mehr, sind aber für Fachdokumentation nicht an Menschen geprüft.

## 7 Fragen an den Text: Testleser und simulierte Leser

**QAGS** (Wang, Cho und Lewis 2020) erzeugt Fragen aus einer Zusammenfassung, beantwortet sie einmal aus der Zusammenfassung und einmal aus der Quelle und vergleicht die Antworten. Auf CNN/DailyMail korrelierte das mit Pearson 54,53 (mal 100) mit menschlichen Urteilen über Faktentreue, ROUGE-2 mit 17,72; auf XSUM lauten die Werte 17,49 und 8,95 (Tab. 1). **QuestEval** (Scialom et al. 2021) braucht keine Referenzzusammenfassung und korrelierte in Konsistenz, Kohärenz, Flüssigkeit und Relevanz besser mit Menschen. Beide messen, ob ein Text der Quelle treu ist, nicht, ob ein Leser ihn versteht.

**Verständnisfragen für Vereinfachungen** (Agrawal und Carpuat 2024). Menschen beantworteten Multiple-Choice-Fragen zu Vereinfachungen von neun Systemen und einer menschlichen Fassung. Eine Antwortoption bildete jeweils ein plausibles Missverständnis ab. Selbst beim besten System waren mindestens 14 % der Fragen aus dem vereinfachten Text nicht zu beantworten. Die Rangfolge der Systeme stabilisierte sich erst ab etwa 120 Fragen je System. Ein automatisches Frage-Antwort-Modell näherte die Rangfolge an, „at the cost of reduced discriminative power across systems“.

**Text informativity** (Säuberli und Clematide 2024). An deutschen Verständnisfragen messen die Autoren, wie viele Fragen man mit Text beantwortet (answerability) und wie viele man ohne Text errät (guessability); die Differenz heißt text informativity. GPT-4 als Antwortgeber war mit und ohne Text treffsicherer als Menschen, die Differenz lag aber ähnlich (0,267 gegenüber 0,294 bei menschlich geschriebenen Fragen, Tab. 1). Die Kontrolle ohne Text trennt also Vorwissen des Modells von dem, was der Text vermittelt.

**Übermenschliche simulierte Leser** (Balog und Bakken 2026). Mit über 71 000 Antworten von 2 359 Grundschulkindern der Klassen 4 bis 6 prüften die Autoren, ob Modelle mit einer Persona („Act like a 5th grader“) wie diese Kinder antworten. Sie taten es nicht: Die Modelle antworteten fast fehlerfrei und gleichförmig. Wie schwer eine Frage für Kinder war, sagten sie mit Pearson r = 0,24 bis 0,33 voraus, eine zweite Kindergruppe mit 0,895 und eine Zufallsbasis mit 0,409 (Tab. 4). Am stärksten war der Effekt bei Fragen, die nur eine Stelle im Text suchen lassen. Kleinere Modelle simulierten realistischer als die stärksten.

**Vereinfachung mit Nachweis an Menschen** (Guidroz et al. 2025). Gemini 1.5 Pro verbesserte in einer Schleife den Prompt, mit dem Gemini 1.5 Flash Texte vereinfacht, gesteuert von zwei LLM-Bewertern: einem für Lesbarkeit, abgestimmt an 129 menschlich bewerteten Textpaaren, und einem für Treue, der den Ausgangstext in einzelne Aussagen zerlegt und jede im neuen Text sucht. In einer randomisierten Studie mit 4 563 Personen beantworteten Leser der vereinfachten Texte 3,9 Prozentpunkte mehr Verständnisfragen richtig. Der Effekt ist klein, aber an Menschen gemessen.

**Prüfung durch die Zielgruppe.** Das Regelwerk des Netzwerks Leichte Sprache schreibt in Regel P1 vor: „Lassen Sie den Text immer prüfen.“ Prüfen sollen Menschen mit Lernschwierigkeiten: „Nur sie können Ihnen wirklich sagen: Das kann ich gut verstehen.“ Das ist unser Testleser mit echten Lesern.

## 8 Schleifen aus Schreiben, Kritik und Überarbeitung

**Self-Refine** (Madaan et al. 2023). Dasselbe Modell schreibt, kritisiert und überarbeitet, höchstens viermal. Über sieben Aufgaben verbesserte das die Ergebnisse im Mittel um etwa 20 Prozentpunkte. Der Zuwachs nahm mit jeder Runde ab, und bei Aufgaben mit mehreren Zielen konnte eine Runde ein Ziel verbessern und ein anderes verschlechtern. Konkretes, umsetzbares Feedback wirkte deutlich besser als allgemeines, etwa bei der Umkehr der Stimmung eines Textes 43,2 gegenüber 31,2 Punkten (Tab. 2). Bewertet wurde teils durch Menschen, teils durch GPT-4, das in 68 bis 82 % der Fälle mit Menschen übereinstimmte.

**Constitutional AI** (Bai et al. 2022). Ein Modell kritisiert seine Antworten anhand einer Liste von Grundsätzen und überarbeitet sie; die Grundsätze waren „chosen in a fairly ad hoc and iterative way“. Mit jeder Überarbeitung stieg die Harmlosigkeit, die Hilfsbereitschaft sank. Die Kritiken waren „sometimes reasonable, but often made inaccurate or overstated criticisms“, und bei großen Modellen brachte die Kritik vor der Überarbeitung kaum etwas.

**Grenzen der Selbstkorrektur.** Huang et al. (2024) zeigen für Denkaufgaben, dass Modelle sich ohne äußeres Feedback kaum selbst korrigieren und teils schlechter werden; frühere Erfolge beruhten oft auf Kenntnis der richtigen Antwort. Xu et al. (2024) fanden Selbstbevorzugung in allen sechs untersuchten Modellen: Self-Refine „improves the fluency and understandability of model outputs“, verstärkt aber die Selbstbevorzugung. Größere Modelle und äußeres Feedback mit genauer Bewertung verringerten sie.

**Kriterien verschieben sich.** Shankar et al. (2024) beobachteten bei EvalGen, einem Werkzeug zum Bau von LLM-Bewertern, „criteria drift“: Man braucht Kriterien, um Ausgaben zu bewerten, aber erst das Bewerten zeigt, welche Kriterien man braucht.

**Agent-as-a-Judge** (Zhuge et al. 2024) lässt einen Agenten mit Werkzeugen bewerten, ähnlich unseren Bewertern, die Befehle ausführen dürfen. Laut Abstract übertraf das LLM-as-a-judge bei der Bewertung von Code-Agenten deutlich; geprüft ist nur das Abstract.

## 9 Deutschsprachige Verständlichkeitsforschung und Leichte Sprache

**Hohenheimer Verständlichkeitsindex.** Die Universität Hohenheim (Frank Brettschneider) und das H&H Communication Lab in Ulm haben den Index mit der Software TextLab entwickelt. Er reicht von 0 („überhaupt nicht verständlich“) bis 20 („maximal verständlich“) und kombiniert vier Lesbarkeitsformeln (Amstad, 1. Wiener Sachtextformel, SMOG, LIX) mit fünf Textmerkmalen: durchschnittliche Satzlänge, Anteil der Sätze über 20 Wörter, Anteil der Schachtelsätze, durchschnittliche Wortlänge und Anteil der Wörter mit mehr als sechs Zeichen. Das Verfahren laut Wahlprogramm-Check 2011: Zielwerte aus Politik-Texten der Bild-Zeitung (leicht) und Abstracts politikwissenschaftlicher Dissertationen (schwer), jeder Wert auf 0 bis 10 standardisiert, je ein Mittel für Formeln und Merkmale, beide addiert. Die Zielwerte selbst nennt keines der gelesenen Dokumente; TextLab ist laut einem Bericht in KOMMUNAL kostenpflichtig. Vergleichswerte: Dissertationen 4,3, Bild-Politik 16,8; Internet-Texte sollten nach Anikar Haseloff (Communication Lab) „mindestens einen Wert von 14 erreichen“.

Angewandt wurde der Index unter anderem auf Wahlprogramme, Haushaltsreden im Bundestag und FAQs von Unternehmen. Die Studie zu den Haushaltsreden 2022 sagt ausdrücklich, was er nicht misst: „Unfug wird nicht dadurch richtig, dass er formal verständlich formuliert ist. Und unverständliche Formulierungen bedeuten nicht, dass der Inhalt falsch ist.“ Eine Studie, die den Index an tatsächlichem Verstehen durch Leser prüft, haben wir nicht gefunden.

**ChatGPT und Leichte Sprache für Behördentexte** (Deilen et al. 2023, Universität Hildesheim). ChatGPT übertrug Texte von Websites deutscher Behörden in Leichte Sprache, einmal mit getrennten Anweisungen je sprachlicher Ebene, einmal mit einer Anweisung für den ganzen Text. Der Index stieg von 6,04 im Ausgangstext auf 9,53 (nach Ebenen) und 15,3 (ganzer Text); als Schwelle für Leichte Sprache nimmt die Studie 18 Punkte, die 20 % der Übertragungen des ganzen Textes erreichten. Diese Übertragungen waren mit 2 707 Token knapp ein Drittel so lang wie die Ausgangstexte mit 8 919 (Tab. 1). Zwei Personen prüften die Inhalte unabhängig: 62,5 % der Ergebnisse enthielten mindestens eine falsche Information, bei der Übertragung des ganzen Textes 80 %. Ein Beispiel: Aus „Bis zum 18. Lebensjahr ist auch der gesetzliche Vertreter antragsbefugt“ wurde „Wenn man unter 18 ist, kann es nur von einem gesetzlichen Vertreter beantragt werden“. Formale Verständlichkeit stieg, Richtigkeit sank.

**DETECT** (Korobeynikova et al. 2025) ist nach Angabe der Autoren die erste deutsche Metrik, die Vereinfachungen in Einfachheit, Bedeutungserhalt und Flüssigkeit zugleich bewertet. Sie ist trainiert auf Urteilen von LLM-Bewertern, deren Prompt sich auf die Regeln zur Leichten Sprache von Bredel und Maaß stützt. Drei deutschsprachige Fachleute bewerteten 360 Paare aus Ausgangs- und vereinfachtem Text und stimmten mit α = 0,75 überein, die drei LLM-Bewerter (kleine offene Modelle mit 7 bis 8 Milliarden Parametern) mit α = 0,54. Mit den Menschen korrelierten die LLM-Urteile beim Bedeutungserhalt mit r = 0,77, bei der Flüssigkeit mit 0,45 und bei der Einfachheit nur mit 0,28 (Tab. 1). Gerade die Dimension, um die es bei Vereinfachung geht, trafen die Modelle am schlechtesten.

**Korpora und Datensätze.** DEplain (Stodden et al. 2023) enthält professionell vereinfachte Texte in Einfacher Sprache, im Nachrichtenteil etwa 500 Dokumentpaare mit 13 000 Satzpaaren. Für GermEval 2022 (Mohtaj et al. 2022) bewerteten Deutschlernende der Stufen A und B die Komplexität von 1 000 Sätzen auf einer Skala von 1 bis 7 (TextComplexityDE). Beide eignen sich, um LLM-Urteile über deutsche Texte an menschlichen zu prüfen, allerdings auf Satz- und Laienebene.

**Forschungsstelle Leichte Sprache** (Universität Hildesheim). Sie „erforscht und standardisiert das Sprachsystem der Leichten Sprache“ und „erprobt die Regeln der verschiedenen Varietäten empirisch“.
**Vorbilder aus Lehrbüchern** (Nachtrag vom 01.12.2026). Die nutzende Person hat zwei Mathematiker als Vorbilder für unsere Erklärtexte gewählt. Albrecht Beutelspacher schreibt in „Das ist o. B. d. A. trivial!“ für Studienanfänger, wie man mathematische Gedanken formuliert: „Die Aufgabe des Verfassers ist es, den Text so zu gestalten, dass der Leser möglichst wenig Mühe und Zeit aufwenden muss, um den Text zu verstehen.“ Er trennt eine Explorationsphase („Schmierzettel“) von einer Konsolidierungsphase („Reinschrift“), in der man „Argumente ordnen, fehlende Begründungen entdecken, Bezeichnungen einführen und harmonisieren“ muss, und rät: „Stellen Sie unangenehme Fragen an Ihre Gedanken!“ Das Buch erschien zwischen 1991 und 2009 in neun Auflagen. Für seine Wissenschaftskommunikation erhielt Beutelspacher im Jahr 2000 den Communicator-Preis der DFG. Klaus Jänichs „Lineare Algebra“ lobt eine Rezension in den Mathematisch-Physikalischen Semesterberichten für den „im Kleindruck beigegebenen ‚Nebentext‘“ mit „Erläuterungen, Motivation, gutes Zureden“: „Es wird all das Mehr wiedergegeben, das eine gute Vorlesung gegenüber einem Lehrbuch im üblichen Stil (Definition - Satz - Beweis - Beispiel) auszeichnet.“ Dazu kommen ein Kerntext, „Ergänzungen für Mathematiker und für Physiker“ und Testfragen am Ende jedes Paragraphen. Gelesen haben wir von Beutelspacher nur die Leseprobe mit Inhaltsverzeichnis und den ersten zwei Kapiteln, von Jänich nur die Rezension, zitiert auf einer Buchhandelsseite. Weitere geprüfte Kandidaten wie SELFHTML, das Wiki von ubuntuusers.de oder das Arbeitshandbuch „Bürgernahe Verwaltungssprache“ des Bundesverwaltungsamts haben wir nicht übernommen. Wie die beiden Vorbilder in das Verfahren eingehen, steht unter [Vorbilder](../agents/sprachqualitaet.md#vorbilder).

## 10 Docs-as-code-Werkzeuge

Diese Werkzeuge prüfen Regeln, nicht Verständlichkeit, und sind damit Gegenstücke zu unserem Skript:

- **Vale** ist „a command-line tool that brings code-like linting to prose“ und ausdrücklich „not a general-purpose writing aid“; es „doesn't offer any of its own advice“, sondern prüft Regeln, die ein Projekt selbst schreibt. Die Prüfart `metric` rechnet eigene Formeln aus eingebauten Variablen wie Wörtern, Sätzen und Silben und kennt unter anderem `flesch_kincaid`, `lix` und `smog`.
- **proselint** ist „a linter for English prose“ unter BSD-3-Lizenz und sammelt Ratschläge von Autoren wie Bryan Garner und George Orwell. Deutsch prüft es nicht.
- Der **Google developer documentation style guide** sagt über sich: „This guide contains guidelines, not rules.“
- Der **Microsoft Writing Style Guide** beschreibt seinen Ton als „warm and relaxed, crisp and clear, and ready to lend a hand“.
- **Diátaxis** unterscheidet vier Arten von Dokumentation: tutorials, how-to guides, reference und explanation. Tutorials und how-to guides betreffen, was Nutzende tun, reference und explanation, was sie wissen. Unser „Erklärtext“ fasst mehrere dieser Arten zusammen, etwa Anleitungen und Erklärungen.

## 11 Was unser Verfahren übernimmt, was neu ist, was offen ist

Die Tabelle ordnet die Bausteine aus [docs/agents/sprachqualitaet.md](../agents/sprachqualitaet.md) den Vorbildern in der Literatur zu:

| Baustein bei uns | Vorbild in der Literatur | Einordnung |
|---|---|---|
| Rubrik mit Ankern, Begründung mit Zitat, konkrete Umformulierung | G-Eval, Prometheus, FLASK; Self-Refine für umsetzbares Feedback | übernommen |
| Bewerter dürfen Belege lesen | Referenzantworten in Prometheus und FLASK, der stärkste Einzelfaktor | übernommen |
| Bewerter dürfen Befehle ausführen | Agent-as-a-Judge, nur für Code belegt | ähnlich, für Text nicht geprüft |
| zwei Bewerter, dritter bei Abstand ab zwei Punkten | Panel in PoLL; Einzelbewertung und Konsolidierung bei Lutz (2017, Quelle im Bewertungsbogen) | übernommen, aber ein Modell statt mehrerer Familien |
| Soll-Profil mit Optimum in der Mitte für Kürze und Anregung | Hamburger Modell; Ist- und Soll-Profil bei Lutz (Quellen im Bewertungsbogen) | in der gesichteten LLM-Literatur nicht gefunden |
| Testleser mit Schlüssel vor dem Test | QAGS, QuestEval, Agrawal und Carpuat | übernommen |
| Anwendungsfragen statt Wissensfragen | Balog und Bakken: Modelle sind bei Suchfragen übermenschlich | bestätigt L-005 |
| Fehlvorstellungen als Ausschluss | Antwortoptionen mit plausiblem Missverständnis bei Agrawal und Carpuat | ähnlich; als Ausschlusskriterium nicht gefunden |
| Stolperstelle des Testlesers | kein Vorbild gefunden | neu für LLM-Leser, nicht validiert |
| Skript für feste Regeln | Vale, proselint | übernommen |
| höchstens drei Runden | Self-Refine: abnehmender Zuwachs, höchstens vier Runden | passt |
| Skript und Schlüssel als Signal von außen | Huang et al., Xu et al.: Selbstkorrektur braucht äußeres Feedback | passt |

Andere sind an vier Stellen weiter:

1. **Prüfung an Menschen.** HealthBench prüft seinen Bewerter an 60 896 ärztlichen Urteilen, Guidroz et al. ihre Schleife an 4 563 Lesern, DETECT an 360 Paaren mit drei Fachleuten. Unsere bekannte Rangfolge stammt von einer Person und einem Review-Agenten und umfasst drei Fassungen eines Textes.
2. **Modellfamilien.** PoLL mischt drei Familien. Bei uns waren Autor und Bewerter dasselbe Modell (Labbook, offene Fragen); genau dort wirkt die Selbstbevorzugung, die Panickssery et al., Wataoka et al. und Xu et al. belegen.
3. **Maß der Übereinstimmung.** Thakur et al. und FLASK berichten zufallskorrigierte Werte. Unser Labbook zählt gleiche Urteile („14 von 18“, „11 von 12“), und die Bewerter sind Sessions desselben Modells. Für GPT-4 maß FLASK unter solchen Läufen α = 0,835, unter Menschen 0,488.
4. **Stichprobe.** Agrawal und Carpuat brauchten mit menschlichen Lesern etwa 120 Fragen je System für eine stabile Rangfolge. Unsere neun Fragen je Fassung reichen für grobe Unterschiede wie 50 % gegenüber 89 %, nicht für feine.

Offen bleibt, ob die sechs Dimensionen bei unseren Bewertern getrennt urteilen oder wie in DETECT zusammenfallen, ob die Stolperstelle eines Modells die eines Menschen trifft und ob Bewerter Texte nach dem Durchgang durch humanizer-de anders werten, weil diese Texte für das Modell weniger vertraut klingen (Wataoka et al.).

## 12 Folgerungen

Jede Folgerung nennt den Beleg; was nicht belegt ist, ist als Vorschlag gekennzeichnet.

1. **Mindestens einen Bewerter aus einer anderen Modellfamilie nehmen, besser ein Panel aus zwei oder drei Familien.** Belege: PoLL (Verga et al. 2024), Selbstbevorzugung bei Panickssery et al. (2024), Wataoka et al. (2024) und Xu et al. (2024). Vorher klären, welches Modell hinter `model: "haiku"` läuft; laut Labbook ist es bis L-012 nicht verifiziert, in L-013 war es laut Sitzungsprotokoll `claude-haiku-5-5`, also dieselbe Familie wie die der Bewerter.
2. **Übereinstimmung zufallskorrigiert berichten.** Krippendorffs α über die Werte je Dimension statt „gleiche Urteile“ (Thakur et al. 2024; FLASK). Hohe Übereinstimmung zweier Sessions desselben Modells nicht als Beleg für Richtigkeit werten (FLASK, Tab. 2).
3. **Eine kleine Meta-Evaluation aufbauen.** 10 bis 20 Fassungspaare, die ein Mensch geordnet hat, und dagegen die Bewerter prüfen, wie JUDGE-BENCH und HealthBench es verlangen. Die Zahl ist ein Vorschlag, kein Ergebnis aus der Literatur. Den Bogen für die Dauer einer Messung einfrieren und versionieren, weil sich Kriterien beim Bewerten verschieben (Shankar et al. 2024); das Labbook stellte in L-008 fest, dass Abstände nach dem Schärfen der Anker nur innerhalb einer Runde vergleichbar sind.
4. **Für vorher und nachher den Paarvergleich in beiden Reihenfolgen nutzen, für das Gate die Absolutwerte.** Ein Gewinn zählt nur, wenn er in beiden Reihenfolgen besteht (Zheng et al. 2023). Beim Paarvergleich auf ablenkende Merkmale wie Länge und Selbstsicherheit achten (Tripathi et al. 2025; Dubois et al. 2024).
5. **Dem Testleser die Fragen zuerst ohne Text stellen.** Was er ohne Text weiß, zählt nicht für den Text; die Differenz ist die text informativity (Säuberli und Clematide 2024). Weiter Anwendungs- statt Suchfragen stellen (Balog und Bakken 2026) und Werte aus neun Fragen nur als grobe Signale lesen (Agrawal und Carpuat 2024).
6. **Treue getrennt prüfen, wenn ein Text vereinfacht oder umschreibt.** Aussagen des Ausgangstexts einzeln im neuen Text suchen lassen (Guidroz et al. 2025; QAGS). Deilen et al. (2023) zeigen an Behördentexten, dass formale Verständlichkeit steigen kann, während Richtigkeit sinkt. Bei Texten für Bürgerinnen und Bürger wiegt das besonders schwer, weil ein Fehler wie der zur Antragsbefugnis oben Folgen für den Leser hat.
7. **Messen, wie eng die sechs Dimensionen zusammenhängen.** Hängen sie in unseren Daten so eng zusammen wie die LLM-Urteile in DETECT, sagt der Bogen weniger, als er verspricht. Ein Aufruf je Dimension wäre ein Versuch, kein belegtes Gegenmittel.
8. **Den Hohenheimer Index nur als formales Maß verwenden.** Seine Bestandteile lassen sich nachrechnen, seine Zielwerte stehen in keinem der gelesenen Dokumente, und eine Validierung an Lesern haben wir nicht gefunden. Für Texte an Bürgerinnen und Bürger geben die Hohenheimer Vergleichswerte (Internet-Texte ab 14) und die Schwelle von 18 Punkten, die Deilen et al. für Leichte Sprache verwenden, Anhaltspunkte. Das Labbook zeigt, dass solche Maße Fassungen eines Fachtextes nicht trennen (L-002).
9. **Feedback konkret halten und die Runden begrenzen.** Das tut der Bogen schon; Self-Refine belegt beides (Madaan et al. 2023). Das Skript und der vorab festgelegte Schlüssel sind das äußere Signal, ohne das Selbstkorrektur scheitert (Huang et al. 2024; Xu et al. 2024).
10. **Für Leichte Sprache und Texte an die Öffentlichkeit echte Leser einplanen.** Simulierte Leser sind übermenschlich (Balog und Bakken 2026), LLM-Bewerter treffen Einfachheit schlecht (Korobeynikova et al. 2025), und das Regelwerk des Netzwerks Leichte Sprache verlangt die Prüfung durch die Zielgruppe.

## Nicht verifiziert oder verworfen

- **Agent-as-a-Judge** (Zhuge et al. 2024): nur das Abstract geprüft.
- **No Reader Left Behind** (Jung et al. 2026): simulierte Leser-Agenten (Grundschulkind, Nicht-Muttersprachler, Leser mit Aufmerksamkeitsdefizit) überarbeiten Zusammenfassungen in einer Schleife; laut Abstract zogen menschliche Annotatoren die Ergebnisse in 55 bis 76 % der Fälle vor. Nur das Abstract geprüft, daher oben nicht verwendet.
- **ReadMe++** (Naous et al. 2023): geprüft; der Datensatz enthält Arabisch, Englisch, Französisch, Hindi und Russisch, kein Deutsch, und ist für unseren Vergleich nicht maßgeblich.
- **Studentische Hohenheimer Studie zum Formatvergleich** (2012): Eine Suchzusammenfassung gab ihre Hypothese als Ergebnis aus; die Folien zeigen „kaum Unterschiede“ zwischen den Formaten. Nicht verwendet.
- **Städte-Studie des Communication Lab Ulm** (2024): Die gefundene URL lieferte 404. Nicht verwendet.
- **KOMMUNAL-Artikel** (Roth 2018): Sekundärquelle; der dort genannte Durchschnitt von sechs Indexpunkten für kommunale Websites ist ohne Angabe, wer wie gemessen hat. Verwendet nur für die Angabe, dass TextLab kostenpflichtig ist.
- **Validierung des Hohenheimer Index an Lesern:** gesucht, nicht gefunden.
- **Autor von Diátaxis:** auf den abgerufenen Seiten nicht genannt, daher weggelassen.
- **Seite mit den Regeln des Netzwerks Leichte Sprache:** Die verlinkte Webseite lieferte 404; zitiert ist stattdessen das Regelwerk als PDF.

## Quellen

Alle Quellen abgerufen am 29.11.2026. Bei arXiv-Arbeiten ist die gelesene Version angegeben.

- Agrawal, Sweta; Carpuat, Marine (2024): *Do Text Simplification Systems Preserve Meaning? A Human Evaluation via Reading Comprehension.* TACL. arXiv 2312.10126v2, <https://arxiv.org/abs/2312.10126>.
- Arora, Rahul K. et al. (2025): *HealthBench: Evaluating Large Language Models Towards Improved Human Health.* OpenAI. arXiv 2505.08775v1, <https://arxiv.org/abs/2505.08775>.
- Bai, Yuntao et al. (2022): *Constitutional AI: Harmlessness from AI Feedback.* Anthropic. arXiv 2212.08073v1, <https://arxiv.org/abs/2212.08073>.
- Balog, Krisztian; Bakken, Arild Michel (2026): *„Act Like a 5th Grader“ is Not Enough: Bounding Knowledge in LLM-Based User Simulators.* arXiv 2608.30033v1, <https://arxiv.org/abs/2608.30033>.
- Bavaresco, Anna et al. (2024): *LLMs instead of Human Judges? A Large Scale Empirical Study across 20 NLP Evaluation Tasks.* arXiv 2406.18403v3, <https://arxiv.org/abs/2406.18403>.
- Beutelspacher, Albrecht (2009): *„Das ist o. B. d. A. trivial!“ Tipps und Tricks zur Formulierung mathematischer Gedanken.* 9. Auflage, Vieweg+Teubner. Leseprobe <https://www.lehmanns.ch/media/121990979>, abgerufen am 01.12.2026. Communicator-Preis: DFG, Liste der Preisträger, <https://www.dfg.de/resource/blob/170456/communicator-preis-preistraeger.pdf>, abgerufen am 01.12.2026.
- Brettschneider, Frank (2017): *Klartext statt Kauderwelsch: Verständlich kommunizieren in Wirtschaft und Politik.* Vortragsfolien, DHBW Ravensburg, <https://www.ravensburg.dhbw.de/fileadmin/Ravensburg/Dokumente_Bilder_Contentbereich/ZEK/DHBW_RV_ZEK_Brettschneider_2017-04-28.pdf>.
- Chakrabarty, Tuhin et al. (2025): *AI-Slop to AI-Polish? Aligning Language Models through Edit-Based Writing Rewards and Test-time Computation.* COLM 2025. arXiv 2504.07532v3, <https://arxiv.org/abs/2504.07532>.
- Chiang, Cheng-Han; Lee, Hung-yi (2023): *Can Large Language Models Be an Alternative to Human Evaluations?* arXiv 2305.01937v1, <https://arxiv.org/abs/2305.01937>.
- Deilen, Silvana et al. (2023): *Using ChatGPT as a CAT tool in Easy Language translation.* arXiv 2308.11563v1, <https://arxiv.org/abs/2308.11563>.
- Diátaxis: Startseite <https://diataxis.fr/> und *Start here* <https://diataxis.fr/start-here/>.
- Dubois, Yann et al. (2024): *Length-Controlled AlpacaEval: A Simple Way to Debias Automatic Evaluators.* arXiv 2404.04475v2, <https://arxiv.org/abs/2404.04475>.
- Forschungsstelle Leichte Sprache, Universität Hildesheim: <https://www.uni-hildesheim.de/leichtesprache/>.
- Google: *Google developer documentation style guide*, <https://developers.google.com/style>.
- Guidroz, Theo et al. (2025): *LLM-based Text Simplification and its Effect on User Comprehension and Cognitive Load.* arXiv 2505.01980v1, <https://arxiv.org/abs/2505.01980>.
- Huang, Jie et al. (2024): *Large Language Models Cannot Self-Correct Reasoning Yet.* ICLR 2024. arXiv 2310.01798v2, <https://arxiv.org/abs/2310.01798>.
- Jänich, Klaus (1998): *Lineare Algebra.* 7. Auflage, Springer. Rezension aus den Mathematisch-Physikalischen Semesterberichten, zitiert nach <https://www.schweitzer-online.de/en/buch/Jaenich/Lineare-Algebra/9783540645351/A26397643/>, abgerufen am 01.12.2026 (Originalrezension nicht eingesehen).
- Jung, Jimin et al. (2026): *No Reader Left Behind: Multi-Agent Summaries Everyone Can Understand.* arXiv 2605.28836v2, <https://arxiv.org/abs/2605.28836> (nur Abstract).
- Kim, Seungone et al. (2023): *Prometheus: Inducing Fine-grained Evaluation Capability in Language Models.* arXiv 2310.08491v2, <https://arxiv.org/abs/2310.08491>.
- Kim, Seungone et al. (2024): *Prometheus 2: An Open Source Language Model Specialized in Evaluating Other Language Models.* arXiv 2405.01535v2, <https://arxiv.org/abs/2405.01535>.
- Korobeynikova, Maria et al. (2025): *DETECT: Determining Ease and Textual Clarity of German Text Simplifications.* arXiv 2510.22212v2, <https://arxiv.org/abs/2510.22212>.
- Liu, Yang et al. (2023): *G-Eval: NLG Evaluation using GPT-4 with Better Human Alignment.* arXiv 2303.16634v3, <https://arxiv.org/abs/2303.16634>.
- Liu, Yinhong et al. (2024): *Aligning with Human Judgement: The Role of Pairwise Preference in Large Language Model Evaluators.* COLM 2024. arXiv 2403.16950v5, <https://arxiv.org/abs/2403.16950>.
- Madaan, Aman et al. (2023): *Self-Refine: Iterative Refinement with Self-Feedback.* arXiv 2303.17651v2, <https://arxiv.org/abs/2303.17651>.
- Microsoft: *Welcome – Microsoft Writing Style Guide*, <https://learn.microsoft.com/en-us/style-guide/welcome/>.
- Mohtaj, Salar; Naderi, Babak; Möller, Sebastian (2022): *Overview of the GermEval 2022 Shared Task on Text Complexity Assessment of German Text.* <https://aclanthology.org/2022.germeval-1.1.pdf>.
- Naous, Tarek et al. (2023): *ReadMe++: Benchmarking Multilingual Language Models for Multi-Domain Readability Assessment.* arXiv 2305.14463v4, <https://arxiv.org/abs/2305.14463>.
- Netzwerk Leichte Sprache: *Die Regeln für Leichte Sprache*, Regel P1, S. 63, <https://www.netzwerk-leichte-sprache.de/fileadmin/content/documents/regeln/Regelwerk_NLS_web.pdf>.
- Panickssery, Arjun; Bowman, Samuel R.; Feng, Shi (2024): *LLM Evaluators Recognize and Favor Their Own Generations.* arXiv 2404.13076v1, <https://arxiv.org/abs/2404.13076>.
- proselint: <https://github.com/amperser/proselint>.
- Roth, Uwe (2018): *So wird Behördendeutsch verständlich.* KOMMUNAL, 27.09.2018, <https://kommunal.de/einfache-sprache-3> (Sekundärquelle).
- Rooein, Donya et al. (2024): *Beyond Flesch-Kincaid: Prompt-based Metrics Improve Difficulty Classification of Educational Texts.* arXiv 2405.09482v2, <https://arxiv.org/abs/2405.09482>.
- Säuberli, Andreas; Clematide, Simon (2024): *Automatic Generation and Evaluation of Reading Comprehension Test Items with Large Language Models.* arXiv 2404.07720v2, <https://arxiv.org/abs/2404.07720>.
- Scialom, Thomas et al. (2021): *QuestEval: Summarization Asks for Fact-based Evaluation.* arXiv 2103.12693v2, <https://arxiv.org/abs/2103.12693>.
- Shankar, Shreya et al. (2024): *Who Validates the Validators? Aligning LLM-Assisted Evaluation of LLM Outputs with Human Preferences.* arXiv 2404.12272v1, <https://arxiv.org/abs/2404.12272>.
- Stodden, Regina; Momen, Omar; Kallmeyer, Laura (2023): *DEPLAIN: A German Parallel Corpus with Intralingual Translations into Plain Language for Sentence and Document Simplification.* arXiv 2305.18939v1, <https://arxiv.org/abs/2305.18939>.
- Thakur, Aman Singh et al. (2024): *Judging the Judges: Evaluating Alignment and Vulnerabilities in LLMs-as-Judges.* arXiv 2406.12624v6, <https://arxiv.org/abs/2406.12624>.
- Thoms, Claudia; Brettschneider, Frank (2023): *Die Verständlichkeit der Haushaltsreden im Deutschen Bundestag 2022.* Universität Hohenheim, <https://komm.uni-hohenheim.de/uploads/media/Haushaltsreden_2022.pdf>.
- Tripathi, Tuhina et al. (2025): *Pairwise or Pointwise? Evaluating Feedback Protocols for Bias in LLM-Based Evaluation.* COLM 2025. arXiv 2504.14716v2, <https://arxiv.org/abs/2504.14716>.
- Trott, Sean; Rivière, Pamela D. (2024): *Measuring and Modifying the Readability of English Texts with GPT-4.* arXiv 2410.14028v1, <https://arxiv.org/abs/2410.14028>.
- Universität Hohenheim, H&H Communication Lab (2011): *Wahlprogramm-Check 2011: Landtagswahl in Baden-Württemberg.* <https://www.uni-hohenheim.de/uploads/media/Wahlprogramm-Check_LTW_BaWue_2011.pdf>.
- Universität Hohenheim (2012): Pressemitteilung *FAQs im Klartext-Check*, 17.10.2012, <https://www.uni-hohenheim.de/uploads/tx_newspmfe/pm_Klartext_FAQs_2012-10-17_status_10.pdf>.
- Vale: Dokumentation <https://docs.vale.sh/> und Prüfart `metric` <https://docs.vale.sh/checks/metric>.
- Verga, Pat et al. (2024): *Replacing Judges with Juries: Evaluating LLM Generations with a Panel of Diverse Models.* arXiv 2404.18796v2, <https://arxiv.org/abs/2404.18796>.
- Wang, Alex; Cho, Kyunghyun; Lewis, Mike (2020): *Asking and Answering Questions to Evaluate the Factual Consistency of Summaries.* arXiv 2004.04228v1, <https://arxiv.org/abs/2004.04228>.
- Wang, Peiyi et al. (2023): *Large Language Models are not Fair Evaluators.* arXiv 2305.17926v2, <https://arxiv.org/abs/2305.17926>.
- Wataoka, Koki; Takahashi, Tsubasa; Ri, Ryokan (2024): *Self-Preference Bias in LLM-as-a-Judge.* arXiv 2410.21819v2, <https://arxiv.org/abs/2410.21819>.
- Wu, Minghao; Aji, Alham Fikri (2023): *Style Over Substance: Evaluation Biases for Large Language Models.* arXiv 2307.03025v3, <https://arxiv.org/abs/2307.03025>.
- Xu, Wenda et al. (2024): *Pride and Prejudice: LLM Amplifies Self-Bias in Self-Refinement.* arXiv 2402.11436v2, <https://arxiv.org/abs/2402.11436>.
- Ye, Seonghyeon et al. (2024): *FLASK: Fine-grained Language Model Evaluation based on Alignment Skill Sets.* ICLR 2024. arXiv 2307.10928v4, <https://arxiv.org/abs/2307.10928>.
- Zheng, Lianmin et al. (2023): *Judging LLM-as-a-Judge with MT-Bench and Chatbot Arena.* NeurIPS 2023, Datasets and Benchmarks. arXiv 2306.05685v4, <https://arxiv.org/abs/2306.05685>.
- Zhuge, Mingchen et al. (2024): *Agent-as-a-Judge: Evaluate Agents with Agents.* arXiv 2410.10934v2, <https://arxiv.org/abs/2410.10934> (nur Abstract).
