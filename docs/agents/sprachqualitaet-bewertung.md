# Bewertungsbogen Sprachqualität

Dieser Bogen gehört zu [sprachqualitaet.md](sprachqualitaet.md). Er enthält die sechs Dimensionen mit ihren Ankern und die Vorlagen für Bewerter und Testleser. Die Dimensionen folgen dem Hamburger Verständlichkeitsmodell (Langer, Schulz von Thun und Tausch) und dem Kremser Modell für Fachkommunikation (Lutz 2017); Quellen am Ende.

## Skala

Jede Dimension bekommt einen Wert von −2 bis +2. Die Anker beschreiben die Werte; wo ein Anker fehlt, liegt der Wert zwischen seinen Nachbarn. Die Stufe eines Textes ergibt sich erst aus allen drei Prüfungen ([sprachqualitaet.md](sprachqualitaet.md#die-stufen)). Erfüllt ein Text das Kriterium eines Ankers nur zum Teil, zählt das schwächere Kriterium. Das Soll sagt, wohin ein Erklärtext zielt; maßgeblich ist der Abstand zum Soll, nicht die Zahl selbst.

| Dimension | Soll | Frage an den Text |
|---|---|---|
| Einfachheit | +2 | Versteht die Zielgruppe jeden Satz beim ersten Lesen? |
| Gliederung | +2 | Weiß man nach dem ersten Absatz, worum es geht und wozu, und führt jeder Abschnitt zum nächsten? |
| Kürze | +1 | Trägt jeder Satz etwas, ohne dass Zusammenhänge fehlen? |
| Anregung | +1 | Will man weiterlesen, ohne dass der Text um Aufmerksamkeit wirbt? |
| Präzision | +2 | Sagt jede Aussage genau so viel, wie belegt ist, mit den Begriffen des Glossars? |
| Gebrauchstauglichkeit | +2 | Findet man, was zu tun ist, und kommt man damit zum Ziel? |

Bei Kürze und Anregung ist +2 schlechter als +1: Ein sehr knapper Text lässt Zusammenhänge weg, ein sehr anregender lenkt ab. Im Hamburger Modell verstanden Leser Texte mit mittlerer Kürze und mittlerer Anregung am besten; nur ein sehr gut gegliederter Text verträgt auch mehr Anregung.

## Anker

### Einfachheit

Maßstab ist die Zielgruppe: Ein Begriff muss erklärt werden, wenn sie ihn nicht kennen kann. Als erklärt gilt er auch, wenn sein erstes Auftreten auf den passenden Glossareintrag verweist.

- **+2:** Jeder Begriff, jedes Kürzel und jedes Formelzeichen, das die Zielgruppe nicht kennt, ist beim ersten Auftreten erklärt. Die Sätze sind kurz, aktiv und konkret; Abstraktes bekommt ein Beispiel.
- **+1:** Höchstens zwei solche Begriffe bleiben unerklärt, und keiner davon trägt eine Kernaussage.
- **0:** Mehrere Begriffe bleiben unerklärt, oder einer, der eine Kernaussage trägt; einzelne Sätze sind verschachtelt oder im Nominalstil.
- **−2:** Der Text setzt Vorwissen voraus, das er nicht nennt. Kürzel, Formeln, interne Namen und selbst geprägte Wörter stehen ohne Erklärung; Metaphern muss man erraten.

### Gliederung

- **+2:** Der erste Satz nennt den Gegenstand, nicht den Anlass. Die ersten Sätze sagen, wozu er da ist und wer oder was ihn benutzt. Vorgeschichte, etwa ein Audit, steht erst als Beleg. Danach folgt eine erkennbare Ordnung, etwa vom Warum über das Was zum Wie. Überschriften sagen den Inhalt ihres Abschnitts, Wesentliches steht vor Details, und jeder Abschnitt knüpft an den vorigen an.
- **0:** Der Einstieg nennt den Gegenstand, aber nicht, wozu er da ist; oder einzelne Abschnitte stehen ohne Zusammenhang nebeneinander.
- **−2:** Der Leser muss sich den Zusammenhang selbst bauen. Kein Einstieg, der sagt, worum es geht; Wichtiges steckt zwischen Nebensachen.

Beispiel aus der Lean-README in PR #627 ([Labbook L-014](../research/2026-11-29-sprachqualitaet-labbook.md#l-014-bewerter-gegen-ein-urteil-der-nutzenden-person)): „In diesem Verzeichnis bilden wir `verify` aus `komki_policy` in Lean 4 nach und beweisen für dieses Modell, dass es nur Entscheidungen annimmt, die aus den Regeln folgen.“ beginnt beim Gegenstand. „Ein Audit fand drei Arten manipulierter Beweisbäume, die `verify` als gültig angenommen hatte (#477, #479, #480).“ beginnt beim Anlass und erreicht höchstens +1.

### Kürze

- **+2 (zu knapp):** Telegrammstil. Jedes Wort trägt, aber Begründungen und Übergänge fehlen, sodass man Lücken selbst füllen muss.
- **+1:** Knapp, mit der Redundanz, die das Verstehen braucht: ein Beispiel, eine Begründung, eine Rückbindung an das Ziel, ein Überblick in der Einleitung, den ein späterer Abschnitt ausführt, Nebentext im Sinne Jänichs ([Vorbilder](sprachqualitaet.md#vorbilder)). Höchstens zwei Sätze ließen sich ohne Verlust streichen.
- **0:** Ausgewogen bis etwas breit. Mehrere Sätze wiederholen, was schon gesagt ist, ohne etwas hinzuzufügen.
- **−2:** Weitschweifig. Wiederholungen, Abschweifungen, Zusammenfassungen ohne neuen Inhalt, Füllwörter.

### Anregung

- **+2 (zu viel):** Der Text wirbt um Aufmerksamkeit: Werbesprache, Superlative, viele Bilder und rhetorische Fragen, Effekte, die vom Inhalt ablenken.
- **+1:** Der Text beginnt bei einem echten Problem, zeigt ein konkretes Beispiel oder einen Fall aus der Praxis und spricht den Leser an, wo es passt. Er weckt eine Frage und beantwortet sie.
- **0:** Sachlich; ein Anlass ist genannt, aber es gibt kein Beispiel und keinen Fall, der ihn greifbar macht.
- **−2:** Farblos: kein Anlass, kein Beispiel, nur Aufzählung von Fakten.

### Präzision

- **+2:** Jede Aussage ist so groß, wie ihr Beleg reicht: Voraussetzungen und Grenzen stehen dabei, Zahlen und Verweise stimmen. Bei einer zentralen Aussage steht, in welche Richtung sie gilt, bei einer Lücke, ob sie grundsätzlich offen oder nur noch nicht versucht ist. Begriffe folgen GLOSSARY.md und docs/sprachinventur.md und bleiben im ganzen Text dieselben.
- **0:** Im Kern richtig, aber einzelne Aussagen sind zu pauschal oder zu vorsichtig, oder ein Begriff wechselt.
- **−2:** Der Text verspricht mehr, als belegt ist, widerspricht sich, benutzt Begriffe, die das Glossar anders belegt, oder ein Wort in einer Bedeutung, die nur sein englisches Gegenstück hat (falscher Freund, etwa „geschmiedet“ für forged).

Eine Übertreibung in den ersten 200 Wörtern wiegt schwerer als eine im Detail, weil dort Fehlvorstellungen entstehen: Sie begrenzt die Präzision auf höchstens 0.

### Gebrauchstauglichkeit

- **+2:** Wer handeln will, findet die Schritte, Befehle und Voraussetzungen und kommt damit ans Ziel, auf dem Hauptweg wie auf Nebenwegen. Anleitungen stehen als Schritte in der Reihenfolge, in der man sie ausführt. Verweise führen dorthin, wo die Antwort steht; Tabellen und Listen haben einen einleitenden Satz.
- **+1:** Der Hauptweg ist vollständig; auf einem Nebenweg fehlt ein Detail, oder eine Voraussetzung (Verzeichnis, Reihenfolge) steht nur zwischen den Zeilen.
- **0:** Die Informationen sind da, aber verstreut, oder auf dem Hauptweg fehlt ein Schritt.
- **−2:** Man weiß nach dem Lesen nicht, was man tun soll oder wo man weiterliest.

## Vorlage: Bewerter

Zwei Bewerter bewerten unabhängig voneinander, jeder in einer frischen Session, die den Text nicht geschrieben hat. Wie ihre Werte zusammengeführt werden, steht in [sprachqualitaet.md](sprachqualitaet.md#bewerter).

```text
Du bewertest die Sprachqualität eines Textes nach dem Bewertungsbogen
docs/agents/sprachqualitaet-bewertung.md (Abschnitte „Skala“ und „Anker“).
Lies den Bogen, dann den Text <PFAD>. Zielgruppe: <ZIELGRUPPE>.
Textsorte: <TEXTSORTE>.
Für die Präzision darfst du GLOSSARY.md, docs/sprachinventur.md, AGENTS.md
und alles lesen, was der Text beschreibt oder als Beleg nennt (Code, Tests,
Workflows, Verträge), und Befehle ausführen, die nichts verändern, etwa
Tests. Ändere nichts. Wirkt ein Wort wie eine wörtliche Übertragung aus dem
Englischen, schlage seine Bedeutung im DWDS nach
(https://www.dwds.de/wb/<wort>).

Gib für jede der sechs Dimensionen an:
- den Wert von −2 bis +2,
- eine Begründung mit einem wörtlichen Zitat aus dem Text,
- die wirksamste Änderung, die den Text näher an das Soll bringt, als
  konkrete Umformulierung.
Bewerte streng nach den Ankern. Ein Text, der in einer Dimension das Soll
erreicht, bekommt dort das Soll, auch wenn er woanders schwach ist.
Zum Schluss: die drei Änderungen mit der größten Wirkung, nach Wirkung
geordnet, und eine Tabelle mit Wert und Abstand zum Soll je Dimension.
```

## Vorlage: Testleser

Welche Fragen der Testleser bekommt und wie seine Antworten ausgewertet werden, steht in [sprachqualitaet.md](sprachqualitaet.md#testleser). Die Vorlage besteht aus zwei Nachrichten. Die zweite geht erst nach den Antworten auf die erste hinaus, etwa per SendMessage an denselben Subagent; stünde sie in derselben Nachricht, hätte der Testleser den Ausschnitt schon beim Raten vor Augen. Erste Nachricht:

```text
Du bist Testleser für einen Fachtext. Lies ausschließlich, was hier steht
bzw. die genannte Datei; öffne keine anderen Dateien, auch keine verlinkten,
und suche nichts. Wenn der Text eine Frage nicht beantwortet, schreibe
„steht nicht da“, statt zu raten.

Teil 0. Beantworte diese Fragen ohne Text, nur aus deinem Vorwissen.
Wenn du es nicht weißt, schreibe „weiß ich nicht“. Den Text bekommst du
danach.
<EINSTIEGSFRAGEN>
<ANWENDUNGSFRAGEN>
```

Zweite Nachricht, nach den Antworten:

```text
Teil 1. Hier sind die ersten 200 Wörter des Textes:
<AUSSCHNITT>
Beantworte allein daraus die Einstiegsfragen, bevor du weiterliest:
<EINSTIEGSFRAGEN>

Teil 2. Lies jetzt den ganzen Text <PFAD> und beantworte die
Anwendungsfragen knapp, jeweils mit kurzem Zitat der Stelle, auf die du
dich stützt:
<ANWENDUNGSFRAGEN>

Teil 3. Nenne die Stelle, an der du am längsten gebraucht oder etwas nicht
verstanden hast (mit Zitat), einen Begriff, der dir unerklärt vorkam, und
die Frage, die dir nach dem Lesen als erste offen bleibt.
```

Die auswertende Session bekommt den Schlüssel, die Fehlvorstellungen und die Antworten, nicht den Text, und vergibt je Frage 1, 0,5 oder 0 Punkte. Sie nennt auch falsche Annahmen, die nicht vorab festgelegt waren; sie zählen als Fehlvorstellung. Die Antworten aus Teil 0 bekommt sie mit: Eine Frage, die der Testleser schon dort richtig beantwortet, fällt aus der Wertung.

## Quellen

- Langer, Inghard; Schulz von Thun, Friedemann; Tausch, Reinhard (2011): *Sich verständlich ausdrücken.* München: Ernst Reinhardt, S. 21–28 (vier Merkmale). Zitiert nach Julia Brandt: *Wie wird mein Text leicht verständlich? Anregungen des Hamburger Verständlichkeitsmodells*, Universität Wien, <https://wishare.univie.ac.at/fileadmin/user_upload/p_wishare/Verstaendlichkeit_von_Texten.pdf>, abgerufen am 29.11.2026.
- Optimum je Merkmal, sinngemäß wiedergegeben: Einfachheit und Gliederung-Ordnung ++, Kürze-Prägnanz und anregende Zusätze +/0, bei den anregenden Zusätzen wörtlich „auch ++ wenn gut gegliedert“; dazu die Kritik an der Bewertung durch Versuchspersonen: Manfred Krifka, Vorlesung *Texte*, Kapitel Verständlichkeit, Folien 257–258, Humboldt-Universität zu Berlin, <https://amor.cms.hu-berlin.de/~h2816i3x/Lehre/2006_VL_Text/VL_Text_12_Verstaendlichkeit.pdf>, abgerufen am 29.11.2026.
- Albrecht Beutelspacher (2009): *„Das ist o. B. d. A. trivial!“ Tipps und Tricks zur Formulierung mathematischer Gedanken.* 9. Auflage. Wiesbaden: Vieweg+Teubner, S. 1–3. Leseprobe mit Inhaltsverzeichnis und den ersten zwei Kapiteln: <https://www.lehmanns.ch/media/121990979>, abgerufen am 01.12.2026.
- Klaus Jänich (1998): *Lineare Algebra.* 7. Auflage. Berlin: Springer. Rezension aus den Mathematisch-Physikalischen Semesterberichten, zitiert nach <https://www.schweitzer-online.de/en/buch/Jaenich/Lineare-Algebra/9783540645351/A26397643/>, abgerufen am 01.12.2026. Die Originalrezension haben wir nicht eingesehen.
- Benedikt Lutz (2017): Modelle für die verständliche Fachkommunikation. *trans-kom* 10 [3], S. 284–314, <https://www.trans-kom.eu/bd10nr03/trans-kom_10_03_02_Lutz_Verstaendlichkeit.20171221.pdf>, abgerufen am 29.11.2026. Daraus: acht Dimensionen (u. a. Deutlichkeit, Motivation, Usability, Korrektheit), fünfstufiges Expertenrating für Ist- und Soll-Profil, „zunächst Einzelbewertung und dann Konsolidierung der Einschätzungen in Gruppen“ (S. 309).
