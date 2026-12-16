# Labbook: Sprachqualität messbar machen

Versuchsprotokoll zur Frage, wie Agenten selbst feststellen können, wie gut ein Text ist, den sie geschrieben haben. Ergebnis ist das Verfahren in [docs/agents/sprachqualitaet.md](../agents/sprachqualitaet.md) mit Bewertungsbogen und `scripts/prose_check.exs`. Ticket #687, Beginn 2026-11-29.

| Feld | Wert |
|---|---|
| Branch | `sprachqualitaet` |
| Prüfgegenstand | vier Fassungen von `apps/komki_policy/lean/README.md` aus PR #627: Original (`01e01e73`), v1 (`f6abdf73`), v2 (`ad2082de`), v3 (Probefassung, nicht im Repo) |
| Bekannte Rangfolge | Original < v1 < v2, festgestellt von der nutzenden Person und einem externen Review-Agenten vor diesem Versuch |
| Bewerter | frische Subagent-Sessions mit dem Standardmodell der Session (Opus 5.5) |
| Testleser | frische Subagent-Sessions mit `model: "haiku"`; welches Modell dahinter lief, ist bis L-012 nicht verifiziert, in L-013 laut Sitzungsprotokoll `claude-haiku-5-5` |
| Host | macOS (Darwin 27.2.0), Elixir 1.20.5, Erlang/OTP 27 |

Format je Eintrag: **Frage** · **Aufbau** · **Ergebnis** · **Erkenntnis** · **Folge**. Ein Ergebnis gilt nur, wenn es beobachtet wurde.

## Übersicht

Die Versuche in der Reihenfolge, in der sie liefen:

| ID | Thema | Ergebnis | Folge |
|---|---|---|---|
| L-001 | Grundlage aus der Verständlichkeitsforschung | Hamburger und Kremser Modell geprüft | sechs Dimensionen, Soll-Profil |
| L-002 | Oberflächenmetriken an den README-Fassungen | trennen die Fassungen nicht | Skript nur als Gate für Regeln |
| L-003 | Korridore an Repo-Dokumenten | trennen Erklärtext von Referenztext | Korridore aus der Doku-Site, `--referenz` |
| L-004 | Fehlalarme des Skripts im ganzen Repo | ein Regelfehler gefunden, behoben | eingeschränkte Fehlformen ausgenommen |
| L-005 | Testleser mit Wissensfragen | alle Fassungen fast fehlerfrei | Anwendungsfragen statt Wissensfragen |
| L-006 | Testleser mit Anwendungsfragen | 50 %, 67 %, 89 % | Anwendungsfragen und Stolperstellen zählen |
| L-007 | Zwei Bewerter blind | gleiche Rangfolge, 14 von 18 Urteilen gleich | Anker geschärft |
| L-008 | Zweite Runde mit geschärften Ankern | 11 von 12 Urteilen gleich; v3 „gut“, Prozessdokument „überarbeiten“ | Prozessdokument neu, Skript erkennt „ersetzen“-Zeilen |
| L-009 | Dritte Runde am Prozessdokument | Abstand 6 und 5, Testleser 89 %; Fehler in `--base` gefunden | Stufen umbenannt, `--base` prüft neue Dateien |
| L-010 | Vierte Runde am Prozessdokument | Abstand 3 und 4, „gut“; Testleser erfüllt „Ziel erreicht“ | letzte Korrekturen, nicht mehr nachgeprüft |
| L-011 | Benchmark an der Lean-README aus PR #627 | 5,5, 4,5, 4,5; Testleser ab Runde 2 bei „Ziel erreicht“ | Endfassung ohne Bewertung; Schwelle und Blindheit der Bewerter offen |
| L-012 | Unabhängige Prüfung des Verfahrens | 4 mittlere, 15 kleine Befunde; Rangfolge mit dem heutigen Bogen nur grob bestätigt | Skript prüft nur geänderte Zeilen und MDX, Vorlagen wie erprobt |
| L-013 | Weitere Runden nach Freigabe | Prozessdokument 4 und 4,5; README 3,5, 3,5 und 4; Testleser der README dreimal bei „Ziel erreicht“ | Befunde eingearbeitet, nicht mehr bewertet; Lücke im Skript als #692 |
| L-014 | Bewerter gegen ein Urteil der nutzenden Person | zwei README-Fassungen umgekehrt geordnet: 3,5 für die schwächere, 5 für die bessere | Anker für Gliederung und Kürze geschärft, Einordnungsfrage für den Testleser, Hinweise im Skript als #694 |

## L-001 Grundlage aus der Verständlichkeitsforschung

- **Frage:** Gibt es ein belastbares Modell dafür, was einen Fachtext verständlich macht, das sich auf eine Skala bringen lässt?
- **Aufbau:** Websuche, dann die Primär- und Lehrtexte selbst gelesen (PDFs lokal mit `pdftotext` extrahiert): das Handout von Julia Brandt (Universität Wien) zum Hamburger Verständlichkeitsmodell, die Vorlesungsfolien von Manfred Krifka (HU Berlin) und Benedikt Lutz (2017) in *trans-kom* 10 [3]. Quellen mit URL und Abrufdatum im [Bewertungsbogen](../agents/sprachqualitaet-bewertung.md#quellen).
- **Ergebnis:** Das Hamburger Modell (Langer, Schulz von Thun und Tausch) nennt vier Merkmale: Einfachheit, Gliederung/Ordnung, Kürze/Prägnanz und anregende Zusätze. Krifka gibt als Optimum für Einfachheit und Gliederung-Ordnung ++ an, für Kürze-Prägnanz und anregende Zusätze +/0, bei den anregenden Zusätzen „auch ++ wenn gut gegliedert“ (sinngemäß nach Folie 258, nur der letzte Teil wörtlich). Er kritisiert, dass die Bewertung durch Versuchspersonen „selbst wiederum sprachlich ausgedrückt wird“. Lutz hält das Modell für „theoretisch relativ schwach begründet“, aber für praktisch erfolgreich; sein Kremser Modell ergänzt für Fachkommunikation unter anderem Usability und Korrektheit und empfiehlt „zunächst Einzelbewertung und dann Konsolidierung der Einschätzungen in Gruppen“ (S. 309).
- **Erkenntnis:** Die Wünsche der nutzenden Person („präzise, kurz, aber mit Lesefreude, kein Roman“) entsprechen genau dem Optimum des Hamburger Modells: maximale Einfachheit und Gliederung, mittlere Kürze und mittlere Anregung. Was dem Hamburger Modell für Fachdoku fehlt, Präzision und Gebrauchstauglichkeit, liefert Lutz.
- **Folge:** sechs Dimensionen mit Soll +2, +2, +1, +1, +2, +2; zwei unabhängige Bewerter, bei Abweichung ein dritter.

## L-002 Oberflächenmetriken an den README-Fassungen

- **Frage:** Unterscheiden klassische Lesbarkeitsmaße die Fassungen, deren Rangfolge wir kennen?
- **Aufbau:** Prototyp von `scripts/prose_check.exs`: Satzlänge, Anteil langer Sätze, Nominalstil (Wörter auf -ung, -heit, -keit, -ität, -tion, -ismus), Passiv (Hilfsverb plus Partizip), Fettungen, Wiener Sachtextformel 1. Die Koeffizienten der Formel stammen aus der Dokumentation des R-Pakets koRpus und einer Rechner-Seite; die Vorzeichen stehen dort nur in der Rechner-Seite, nicht in der Primärquelle (Bamberger/Vanecek 1984), daher experimentell.
- **Ergebnis:**

  Die Messwerte der drei Fassungen aus dem Repo:

  | Fassung | Sätze | Ø Wörter | über 25 Wörter | Nominalstil | Passiv | Wiener Sachtextformel |
  |---|---|---|---|---|---|---|
  | Original | 37 | 11,2 | 2,7 % | 2,7 % | 2,7 % | 7,2 |
  | v1 | 116 | 11,2 | 0,0 % | 2,8 % | 1,7 % | 6,2 |
  | v2 | 140 | 11,4 | 0,7 % | 3,1 % | 0,0 % | 6,6 |

- **Erkenntnis:** Was das Original schwer macht, sehen die Maße nicht: undefinierte Begriffe, erfundene Metaphern („Pin“, „Prüforakel“, „geschmiedet“), ein fehlendes „Wozu“. Lesbarkeitsformeln messen Wort- und Satzlänge, nicht Verständlichkeit.
- **Folge:** Das Skript prüft Regeln (Fehler) und meldet Ausreißer (Hinweise); über die Didaktik urteilen Testleser und Bewerter.

## L-003 Korridore an Repo-Dokumenten

- **Frage:** Welche Werte haben gute Erklärtexte im Repo, und unterscheiden sie sich von Referenztexten?
- **Aufbau:** dasselbe Skript über die sieben Seiten der Doku-Site (`docs/site/src/content/docs/`, von der nutzenden Person kuratiert), AGENTS.md, drei Prozessdokumente, GLOSSARY.md, CONTRACT.md, RFC 0003 und docs/sprachinventur.md.
- **Ergebnis:** Die Doku-Site liegt bei 9,1 bis 13,6 Wörtern je Satz, 0 bis 14 % langen Sätzen, höchstens 3,2 % Nominalstil, höchstens 9,5 % Passiv und 4,4 bis 7,4 auf der Wiener Sachtextformel. CONTRACT.md hat 12 % lange Sätze und 15,8 Code-Stellen je 100 Wörter; RFC 0003 und die Sprachinventur liegen bei 13,9 und 14,5 auf der Wiener Sachtextformel. Fettungen reichen auf der Doku-Site bis 31,8 je 1000 Wörter.
- **Erkenntnis:** Die Maße trennen Textsorten, nicht gute von schlechten Erklärtexten. Fettungen sind kein Qualitätssignal, die Doku-Site setzt sie bewusst für Optionen ein.
- **Folge:** Korridore für Erklärtexte (Ø 8–16 Wörter, höchstens 10 % lange Sätze, 5 % Nominalstil, 15 % Passiv, Wiener Sachtextformel bis 9); Fettungen ohne Korridor; `--referenz` schaltet die Korridore für Referenztexte ab. Die Grenzen sind Richtwerte aus dieser einen Messung.

## L-004 Fehlalarme des Skripts im ganzen Repo

- **Frage:** Wie oft schlägt das Skript an, und sind die Treffer echt?
- **Aufbau:** `elixir scripts/prose_check.exs` über alle 570 Markdown-, Elixir- und Lean-Dateien außerhalb von `priv/` und `fixtures/`; Stichproben je Fehlerart mit der Quellzeile.
- **Ergebnis:** 1 764 Fehler: 1 444 deutsche Kommentare in englischem Code, 163 Tabellen ohne einleitenden Satz, 133 gerade Anführungszeichen, 24 Fehlformen. Die Stichprobe der Anführungszeichen war fast durchweg echt, etwa `„n"` mit geradem Schlusszeichen. 21 der 24 Fehlformen waren „Kanal“ in Bedeutungen wie „WhatsApp-Kanal“; die Sprachinventur verbietet „Kanal“ nur für die Verbindung pi → Vermittler. Ein deutscher Kommentar im eigenen Test war eine Testvorlage in einem String.
- **Erkenntnis:** Der Altbestand an deutschen Kommentaren ist bekannt und soll nicht nebenbei umgeschrieben werden; ein Gate kann nur geänderte Zeilen prüfen. Ein Verbot mit Bedeutungseinschränkung lässt sich nicht per Muster prüfen.
- **Folge:** `--base` prüft nur geänderte Zeilen. Begriffe mit Einschränkung in Klammern prüft das Skript nicht mehr; Zeilen in Heredocs zählen nicht als Kommentar. Danach: 1 743 Fehler, davon 3 Fehlformen, alle echt („Wandzeit“).

## L-005 Testleser mit Wissensfragen

- **Frage:** Überträgt ein Text sein Wissen, gemessen an einem schwächeren Modell, das nur den Text liest?
- **Aufbau:** je Fassung (Original, v1, v2; anonymisiert als text-a/b/c) ein Testleser. Vier Fragen aus den ersten 200 Wörtern, sechs Wissensfragen zum ganzen Text, dann die Stelle, an der er am längsten gebraucht hat.
- **Ergebnis:** Alle drei Leser beantworteten fast alle Fragen richtig, auch beim Original. Die Stolperstellen trafen aber genau die bekannten Schwächen: bei v1 der Widerspruch zwischen „beweisen wir, dass `verify` keinen gefälschten Beweisbaum durchlässt“ und „Bewiesen ist das Modell“, bei v2 die undefinierte „Lockerung“, beim Original der Satz zu `komki-spec constants`.
- **Erkenntnis:** Wissensfragen sind für Sprachmodelle zu leicht, auch für kleine; der Punktwert sättigt. Die Stolperstellen sind das eigentliche Signal.
- **Folge:** Anwendungsfragen ergänzen (L-006); die Stolperstelle ist Pflichtteil jedes Lesertests.

## L-006 Testleser mit Anwendungsfragen

- **Frage:** Trennen Fragen, die Wissen aus mehreren Abschnitten verbinden, die Fassungen?
- **Aufbau:** eine Einstiegsfrage aus den ersten 100 Wörtern, acht Anwendungsfragen („Du änderst `validations.ex`. Schlägt ein Test fehl?“, „Du lässt einen Beweis mit `sorry` offen. Was passiert lokal, was in der CI?“), Antwortschlüssel vorher aus Code und Tests. Original und v2 zuerst; aus den Stolperstellen von v2 dann v3 geschrieben (fünf Änderungen) und ebenso getestet. Bewertet je Frage mit 1, 0,5 oder 0, von dieser Session nach dem festen Schlüssel, also vom Autor von v2 und v3.
- **Ergebnis:**

  Punkte je Fassung (neun Fragen):

  | Fassung | Punkte | Anteil | Fehlvorstellungen |
  |---|---|---|---|
  | Original | 4,5 | 50 % | keine |
  | v2 | 6 | 67 % | eine: `sorry` sei lokal nur eine Warnung |
  | v3 | 8 | 89 % | keine |

  Die Fehlvorstellung bei v2 entstand aus der Gliederung: „Jede Warnung gilt als Fehler“ stand nur im Abschnitt „CI“. Beim Original fehlten die Definitionen von „Lockerung“ und R_Γ(L) ganz, die Leser schrieben „steht nicht da“.
- **Erkenntnis:** Anwendungsfragen trennen die Fassungen und decken Fehlvorstellungen auf, die ein Bewerter nicht sieht. Eine Runde Überarbeitung nach den Stolperstellen hob den Wert um 22 Prozentpunkte. Die Wertung durch den Autor ist ein Schwachpunkt; der Schlüssel stand vor dem Test fest.
- **Folge:** Lesertest im Verfahren mit Einstiegs- und Anwendungsfragen, Fehlvorstellungen als Ausschlusskriterium für die beiden oberen Stufen.

## L-007 Zwei Bewerter blind

- **Frage:** Kommen zwei unabhängige Bewerter mit demselben Bogen zu denselben Urteilen, und treffen sie die bekannte Rangfolge?
- **Aufbau:** zwei frische Sessions, dieselben drei anonymisierten Fassungen in verschiedener Reihenfolge, Bogen in der ersten Fassung, keine anderen Dateien.
- **Ergebnis:**

  Werte je Dimension (Bewerter 1 / Bewerter 2) und Abstand zum Soll:

  | Fassung | Einfachheit | Gliederung | Kürze | Anregung | Präzision | Gebrauch | Abstand |
  |---|---|---|---|---|---|---|---|
  | Original | −2 / −2 | 0 / 0 | +2 / +2 | −1 / −1 | −1 / 0 | +1 / +1 | 13 / 12 |
  | v1 | +1 / +1 | +1 / +2 | +1 / +1 | +1 / +1 | 0 / +1 | +2 / +2 | 4 / 2 |
  | v2 | +1 / +1 | +2 / +2 | 0 / 0 | +1 / +1 | +1 / +2 | +2 / +2 | 3 / 2 |

  14 der 18 Urteile sind gleich, die übrigen vier liegen eine Stufe auseinander. Bewerter 1 ordnet v2 vor v1 vor dem Original. Bewerter 2 setzt beide vor das Original, gibt v1 und v2 aber denselben Abstand (2 und 2); eine Rangangabe hat er nicht gemacht (nachgetragen nach dem Prüfbericht, siehe L-012). Unabhängig voneinander fanden sie dieselben Mängel: im Original die undefinierten Begriffe und das fehlende „Wozu“, in v1 die Übertreibung im Einstieg, in v2 die undefinierte „Lockerung“ und Wiederholungen. Bewerter 1 fand zusätzlich einen Widerspruch in v2: „zwei unabhängig geschriebene Implementierungen“ neben „Schritt für Schritt nachgebildet“.
- **Erkenntnis:** Der Bogen trennt einen schwachen Text klar von guten, und die Bewerter liefern konkrete Umformulierungen. Beide meldeten dieselben unscharfen Anker: Einfachheit +2 verlangte jeden Begriff ohne Bezug zur Zielgruppe; bei Kürze und Anregung ist +2 schlechter als +1, ohne dass die Tabelle das zeigt; der Anker Anregung −2 bündelte zwei entgegengesetzte Fehler; Gliederung und Präzision überschnitten sich beim „was er nicht leistet“; eine Übertreibung im Einstieg zählte nicht mehr als eine im Detail; Gebrauchstauglichkeit trennte Haupt- und Nebenweg nicht.
- **Folge:** Anker geschärft (Zielgruppe als Maßstab, Glossarverweis zählt als Erklärung, Zwischenstufen für Einfachheit, Kürze und Gebrauchstauglichkeit, Übertreibung in den ersten 200 Wörtern begrenzt Präzision auf 0, Abstand zum Soll statt Rohwert). Bewerter dürfen für die Präzision GLOSSARY.md, die Sprachinventur und die zitierten Belege lesen.

## L-008 Zweite Runde mit geschärften Ankern

- **Frage:** Stimmen die Bewerter mit dem geschärften Bogen besser überein, und wo stehen v3 und das neue Prozessdokument?
- **Aufbau:** zwei frische Bewerter, je zwei Texte in verschiedener Reihenfolge: v3 und `docs/agents/sprachqualitaet.md` in seiner ersten Fassung. Für die Präzision durften sie GLOSSARY.md und die Sprachinventur lesen. Dazu ein Testleser mit acht Anwendungsfragen zum Prozessdokument.
- **Ergebnis:**

  Werte je Dimension (Bewerter 3 / Bewerter 4) und Abstand zum Soll:

  | Text | Einfachheit | Gliederung | Kürze | Anregung | Präzision | Gebrauch | Abstand |
  |---|---|---|---|---|---|---|---|
  | v3 | +1 / +1 | +2 / +2 | 0 / 0 | +1 / +1 | +1 / +1 | +1 / +1 | 4 / 4 |
  | Prozessdokument | +1 / +1 | +2 / +1 | +1 / +1 | +1 / +1 | −1 / −1 | +1 / +1 | 5 / 6 |

  11 der 12 Urteile sind gleich, eines liegt einen Punkt daneben. Beide Bewerter fanden in v3 „Prüflabel“, das die Sprachinventur durch „Validierungslabel“ ersetzt, und erneut den Widerspruch „unabhängig geschriebene Implementierungen“. Im Prozessdokument fanden beide dieselben Mängel: „Stufe“ stand für den Wert je Dimension und für A bis C; Referenztexte sollten die mittlere Stufe (damals „B“) erreichen, die einen Testleser verlangt, den sie nicht bekommen; die Fragenzahlen widersprachen dem Bogen; der Einstieg versprach mehr als der Schluss. Bewerter 3 fand zusätzlich einen Regelverstoß: „über seine Form entscheidet der Skill `sprachinventur`“, wo AGENTS.md §7 ein GO verlangt. Der Testleser erreichte 8 von 9 Punkten ohne Fehlvorstellung und nannte als unerklärt „Korridor“, „Nominalstil“ und „Ist-Profil“.
- **Erkenntnis:** Die geschärften Anker heben die Übereinstimmung von 14 gleichen Urteilen in 18 auf 11 in 12. Der Abstand hängt aber an den Ankern: v2 lag mit den alten bei 2,5, v3 liegt mit den neuen bei 4, obwohl v3 die Mängel von v2 behebt. Abstände sind nur innerhalb einer Runde vergleichbar. Das Skript übersah „Prüflabel“, weil es nur Fehlformen und die Tabelle der verbotenen Formulierungen las.
- **Folge:** Prozessdokument neu geschrieben (Wert statt Stufe je Dimension, Stufen mit Anwendungsfragen, eigene Spalte entfällt ohne Testleser, Einstieg mit Grenze, Begriffe erklärt, GO für neue Begriffe). Das Skript liest zusätzlich Zeilen, deren Entscheidung mit „ersetzen“ oder „nie verwenden“ beginnt.

## L-009 Dritte Runde am Prozessdokument

- **Frage:** Erreicht die zweite Fassung des Prozessdokuments ihr eigenes Ziel?
- **Aufbau:** zwei frische Bewerter, die zusätzlich AGENTS.md, das Labbook und das Skript lesen und die Befehle ausführen durften; ein Testleser mit denselben neun Fragen wie in L-008; die Antworten wertete diesmal eine weitere frische Session aus, die nur Schlüssel und Antworten sah.
- **Ergebnis:** Abstand 6 und 5; fünf der sechs Werte gleich, Präzision −1 und 0. Der Testleser erreichte 8 von 9 Punkten ohne Fehlvorstellung; die Einstiegsfrage bekam einen halben Punkt, und er stolperte über die Zeile der Stufe C, die wie eine Bedingung aussah statt wie die Folge verfehlter Bedingungen. Beide Bewerter belegten Übertreibungen am Labbook: „dieselbe Satzlänge und denselben Lesbarkeitswert“, wo es 11,2 zu 11,4 Wörter und 7,2 zu 6,6 sind, und eine Kalibrierung an Fassungspaaren, die es noch nicht gibt. Bewerter 6 fand einen Fehler im Skript: `--base` ohne Dateiliste übersah neue, nicht eingecheckte Dateien und meldete trotzdem „0 Fehler“. Er fand außerdem, dass „Stufe A/B“ mit den AI-Stufen aus AGENTS.md kollidiert, dass die Sprachinventur „Repo-Root“ statt „Wurzelverzeichnis“ festgelegt hat und „Labbook“ statt „Laborbuch“ führt.
- **Erkenntnis:** Bewerter, die Belege lesen und Befehle ausführen dürfen, prüfen Präzision am Gegenstand statt am Text allein und finden dabei auch Fehler im Werkzeug. Ein Text über Messung muss seine eigenen Zahlen so genau nennen wie jeder andere.
- **Folge:** Stufen heißen jetzt „Ziel erreicht“, „gut“ und „überarbeiten“; die Regel lautet „sonst …, sonst …“. Einstieg mit den echten Zahlen und dem Hinweis, dass Kurztexte nur das Skript brauchen. `--base` nimmt neue Dateien mit und wertet unveränderte eingecheckte Dateien als ohne Änderung. Stolperstelle und Fehlvorstellung sind definiert, Wege für Referenz- und Kurztexte beschrieben.

## L-010 Vierte Runde am Prozessdokument

- **Frage:** Erreicht die dritte Fassung des Prozessdokuments ihr Ziel, und was bringen drei Runden insgesamt?
- **Aufbau:** wie L-009, mit zwei neuen Bewertern, einem neuen Testleser und einer neuen auswertenden Session.
- **Ergebnis:** Abstand 3 und 4, im Mittel 3,5: Stufe „gut“. Fünf der sechs Werte sind gleich, Präzision liegt bei +1 und 0. Der Testleser erreichte 8 von 9 Punkten, die Einstiegsfrage voll, ohne Fehlvorstellung; als unerklärt nannte er „Hamburger Verständlichkeitsmodell“ und „Gebrauchstauglichkeit“. Bewerter 7 fand, dass das Skript außerhalb des Repo-Roots die Sprachinventur nicht findet und die Begriffsprüfung ohne Warnung auslässt. Bewerter 8 fand, dass der Bewertungsbogen Krifkas Aussage zur Anregung ins Gegenteil verkehrt hatte und dass das Dokument deutschen Kurztexten den humanizer-de-Durchgang erließ, den die Sprachinventur als Repo-Regel führt. Er fand außerdem viermal „Prüflabel“ in `apps/komki_policy/CONTRACT.md`, obwohl die Sprachinventur die Ersetzung als erledigt meldet.

  Verlauf des Prozessdokuments über die drei Runden:

  | Runde | Abstand der Bewerter | Mittel | Stufe der Bewerter | Testleser |
  |---|---|---|---|---|
  | L-008 | 5 und 6 | 5,5 | überarbeiten | 8 von 9, vom Autor gewertet |
  | L-009 | 6 und 5 | 5,5 | überarbeiten | 8 von 9, Stolperstelle bei den Stufen |
  | L-010 | 3 und 4 | 3,5 | gut | 8 von 9, Einstieg voll |

- **Erkenntnis:** In jeder Runde fanden die Bewerter neben sprachlichen Mängeln auch sachliche: im Skript, im Bogen und im Altbestand. Das Verfahren verbessert damit Text und Werkzeug zugleich. Die Abstände der Runden L-008 und L-009 sind gleich, obwohl die zweite Fassung viele Mängel der ersten behob: Bewerter, die mehr Belege lesen dürfen, finden mehr. Nach drei Runden liegt das Dokument eine Stufe unter seinem Ziel; Präzision und Einfachheit stehen je einen Punkt unter dem Soll.
- **Folge:** Letzte Korrekturen eingearbeitet (Kurztexte ohne Stufe, Stil vor Skript, Aussage zu Krifka berichtigt, Pfad der Sprachinventur aus dem Skript heraus aufgelöst). Nach der Regel des Verfahrens endet die Arbeit nach drei Runden; diese Fassung ist nicht mehr bewertet. „Prüflabel“ in CONTRACT.md steht als Befund im Ticket.

## L-011 Benchmark an der Lean-README aus PR #627

- **Frage:** Bringt das Verfahren einen echten Erklärtext in drei Runden auf „Ziel erreicht“, und was findet es dabei?
- **Aufbau:** `apps/komki_policy/lean/README.md` im Branch `625-lean-verify`, Zielstufe „Ziel erreicht“. Vor dem Schreiben festgelegt: fünf Kernaussagen mit Beleg im Code, zwei Einstiegsfragen, sechs Anwendungsfragen und vier Fehlvorstellungen. Je Runde ein Testleser (`model: "haiku"`), eine frische Session, die seine Antworten gegen den Schlüssel wertet, und zwei neue Bewerter. Die Bewerter durften Code, Tests, CONTRACT.md, den Workflow und die Sprachinventur lesen und Befehle ausführen. In Runde 3 beantwortete der Testleser die Fragen zuerst ohne Text, allerdings im selben Prompt wie der Ausschnitt; erst der Prüfbericht in L-012 machte darauf aufmerksam. Bewertet wurden die Fassungen v4 (Entwurf, nicht im Repo), v5 (`9d2a87be`) und v6 (`f0f3f578`); die Endfassung `d28065d3` enthält die Befunde der dritten Runde und ist nicht mehr bewertet.
- **Ergebnis:**

  Werte je Dimension (erster / zweiter Bewerter der Runde) und Abstand zum Soll; für Runde 1 liegen nur die Summen vor:

  | Runde | Einfachheit | Gliederung | Kürze | Anregung | Präzision | Gebrauch | Abstand | Mittel | Testleser |
  |---|---|---|---|---|---|---|---|---|---|
  | 1 (v4) | | | | | | | 6 / 5 | 5,5 | 7 von 8, eine Fehlvorstellung |
  | 2 (v5) | +1 / +1 | +1 / +1 | +1 / +1 | 0 / +1 | +1 / +1 | +1 / +1 | 5 / 4 | 4,5 | 8 von 8 |
  | 3 (v6) | +1 / 0 | +1 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | 4 / 5 | 4,5 | 7,5 von 8 |

  Alle drei Runden enden bei „überarbeiten“; „gut“ verlangt einen Abstand von höchstens 4. Der Testleser erfüllt ab Runde 2 die Bedingungen von „Ziel erreicht“. In der Kontrollrunde ohne Text antwortete er „weiß ich nicht“. Die Bewerter fanden in jeder Runde auch sachliche Fehler, nicht nur sprachliche:
  - „Nur das Urteil. Bewiesen ist, wann `verify` `valid` sagt“ klang nach beiden Richtungen, bewiesen ist nur eine (Runde 2, beide Bewerter);
  - der Satz zum gemeinsamen Fehler von Modell und `verify.ex` versprach Schutz durch den Beweis auch dort, wo er nicht greift (Runde 3, beide Bewerter);
  - der Abgleich von B_W lief nicht über `komki-spec constants`, sondern über ein eigenes Assert (Runde 3, beide Bewerter);
  - die Auslöser des Workflows waren unvollständig, die Grenze „mit deutlich weniger als 8 000 Szenarien“ war vage; gemessen sind es mit 500 Szenarien 59 `valid` bei einer Schwelle von 600.

  Zwei Störungen traten auf. Beim Umbau des Einstiegs rutschte die Antwort auf die Einstiegsfrage E2 hinter die ersten 200 Wörter; die Probe vor dem Lesertest fand das. Und dem Testleser hängte die Umgebung beim Lesen der README die AGENTS.md des Worktrees an. Ihr Abschnitt zu Lean nennt die Pflicht bei geänderten Modulen und kann die Antwort auf A2 gestützt haben.
- **Erkenntnis:** Jede Runde behob echte Mängel, das Mittel blieb trotzdem bei 4,5. Neue Bewerter mit Leserecht auf den Code finden neue Mängel, und ein Bewerter weicht vom anderen um bis zu einen Punkt in einer Dimension ab. Die Grenze zwischen „gut“ und „überarbeiten“ liegt damit innerhalb der Streuung zweier Bewerter. Der Testleser trennt bei einem schon guten Text kaum noch; sein halber Punktabzug in Runde 3 kam aus einem Zusatz im Schlüssel, den die auswertende Session strenger las, als der Text es hergibt. Zusätze zum Schlüssel brauchen dieselbe Prüfung am Text wie der Schlüssel selbst.
- **Folge:** Die Endfassung `d28065d3` trägt alle Befunde der dritten Runde. Offen und von der nutzenden Person zu entscheiden: ob Bewerter späterer Runden die Befunde der vorigen sehen sollen und ob an der Grenze zu „gut“ ein dritter Bewerter entscheidet.

## L-012 Unabhängige Prüfung des Verfahrens

- **Frage:** Hält das Verfahren einer Prüfung durch eine Session stand, die es nicht gebaut hat, und ordnen zwei Bewerter mit dem heutigen Bogen die bekannten Fassungen richtig?
- **Aufbau:** Eine frische Session prüfte den Branch auf `4b2f34a9` gegen die „Fertig, wenn“-Punkte von #687, mit roten und grünen Proben je Fehlerart, einem Wegwerf-Repo für den Pre-Commit-Hook und zwölf abgerufenen Quellen. Danach bewerteten zwei frische Bewerter die drei Fassungen aus L-007 (Original `01e01e73`, v1 `f6abdf73`, v2 `ad2082de`) mit dem heutigen Bogen, anonymisiert und in verschiedener Reihenfolge. Sie durften den Code lesen und Befehle ausführen und sollten eine ausdrückliche Rangfolge angeben.
- **Ergebnis:**
  - **Befunde der Prüfung:**
    - Das Skript übersah `.mdx`, also die ganze Doku-Site.
    - Mit `--base` meldete es Fehler auf unveränderten Zeilen eines berührten Blocks, etwa einen ganzen deutschen Alt-Docblock, wenn darin eine englische Zeile dazukam.
    - L-007 behauptete eine Rangfolge, die die Werte von Bewerter 2 nicht hergeben.
    - Die Vorlagen wichen vom erprobten Aufbau ab.
    - Dazu kamen 15 kleinere Befunde, darunter Abstürze von `--base` außerhalb des Repo-Roots und ungültiges JSON.
  - **Altbestand neu gezählt:** Nach den Korrekturen findet das Skript über 581 Dateien 1 849 Fehler: 1 444 deutsche Kommentare in englischem Code, 212 gerade Anführungszeichen, 171 Tabellen ohne Einleitung, 22 Fehlformen. Gegenüber L-004 kommen Anführungszeichen in Tabellen dazu, Treffer je Zeile statt je Block und die MDX-Seiten. Die Korridore aus L-003 stammen aus `.md`-Kopien der Doku-Site; liest das Skript die `.mdx`-Dateien selbst, weichen einzelne Werte ab, etwa 17 % statt 14,3 % lange Sätze bei `sicherheitsgrenze.mdx`. Für die Korridore ist das ohne Folge.
  - **Rangfolge mit dem heutigen Bogen:**

    | Fassung | Abstand, erster Bewerter | Abstand, zweiter Bewerter | Rang, erster | Rang, zweiter |
    |---|---|---|---|---|
    | Original | 13 | 14 | 3 | 3 |
    | v1 | 3 | 3 | 1 | 2 |
    | v2 | 4 | 3 | 2 | 1 |

    Beide setzen das Original weit ab. Zwischen v1 und v2 entscheiden sie verschieden: Der erste zieht v1 vor, weil v2 breiter ist und im Einstieg „komki selbst läuft weiterhin vollständig in Elixir“ behauptet, obwohl komki auch pi und `komki-tresor` startet. Der zweite gibt beiden denselben Abstand und setzt v2 nach der Regel für die ersten 200 Wörter vorn, weil v1 dort einen Beweis über `verify` selbst verspricht.
- **Erkenntnis:** Ein unabhängiger Prüfer mit echten Proben fand Fehler, die zehn Runden Bewertung nicht gefunden hatten, weil die Bewerter Texte bewerten und nicht das Werkzeug benutzen. Der Bogen trennt einen schwachen Text sicher von guten. Den feinen Unterschied zwischen zwei guten Fassungen, den die nutzende Person und ein Review-Agent gesehen haben, trennt er nicht verlässlich. Beide Bewerter fanden sachliche Fehler, die damals niemand bemerkt hatte; einer davon stand noch in der Endfassung aus L-011: Gegen `ed7c4574^` finden die erzeugten Bäume mit dem festen Seed keinen Angriff wie in #477, nur das Startkorpus enthält alle drei Arten (nachgemessen: 100 Abweichungen, davon 81 aus #626, 11 wie in #479, mindestens 2 wie in #480). Korrigiert in `4fdc2f90` im Branch `625-lean-verify`.
- **Zwischenfall:** Die ersten CLI-Tests riefen `git` in einem Wegwerf-Repo auf. Im Pre-Commit-Hook erbten sie dessen Umgebung (`GIT_DIR`, `GIT_INDEX_FILE`) und trafen das echte Repo: ein Commit mit nur der Testdatei auf dem Branch, Testidentität und `core.hooksPath=/dev/null` in der gemeinsamen `.git/config` und `core.bare=true`, weil `git init` ein Worktree-Gitverzeichnis für ein Bare-Repo hält. Nichts davon wurde gepusht; Commit und Konfiguration sind zurückgesetzt. Seitdem entfernen die Tests alle `GIT_*`-Variablen, prüfen vor `git init`, dass `git` im Wegwerf-Verzeichnis noch kein Repo sieht, und danach, dass es dort arbeitet. Nachgewiesen mit einem Köder-Repo: Mit nachgestellter Hook-Umgebung bleibt es unverändert, ohne Bereinigung setzt `git init` dort `core.bare=true`.
- **Folge:** Das Skript prüft mit `--base` nur geänderte Zeilen, liest MDX, unterscheidet Testvorlagen in Heredocs von Doc-Blöcken und läuft aus jedem Verzeichnis. Die Vorlagen enthalten die Kontrollrunde des Testlesers und die erprobten Leserechte der Bewerter. Das Ticketkriterium „zwei Bewerter ordnen in der bekannten Reihenfolge“ gilt damit nur für den groben Unterschied.

## L-013 Weitere Runden nach Freigabe

- **Frage:** Was bringen weitere Runden, nachdem die nutzende Person bis zu sechs Runden je Text freigegeben hat?
- **Aufbau:** Je Runde wie in L-011 ein Testleser (`model: "haiku"`), eine frische Session, die seine Antworten gegen den unveränderten Schlüssel wertet, und zwei neue Bewerter mit Leserecht auf Code, Tests und Belege. Neu ist der Testleser in zwei Nachrichten: Teil 0 ohne Text kommt als eigene erste Nachricht, Ausschnitt und Text erst nach seinen Antworten. Bewertet wurden das Prozessdokument in der fünften (`4caf71c2`) und sechsten Runde (`0d465e03`) und die Lean-README aus PR #627 in der vierten bis sechsten Runde (`4fdc2f90`, `87db42e3`, `8b9cfea3`). Die Bewerter der fünften README-Runde brachen am Sitzungslimit der API ab und machten nach dessen Rücksetzung weiter. Laut Sitzungsprotokoll liefen alle Testleser als `claude-haiku-5-5`, Bewerter und Auswertung als `claude-opus-5-5`; Testleser und Bewerter stammten also aus derselben Modellfamilie.
- **Ergebnis:**

  Werte je Dimension (erster / zweiter Bewerter) und Abstand zum Soll:

  | Text, Runde | Einfachheit | Gliederung | Kürze | Anregung | Präzision | Gebrauch | Abstand | Mittel | Testleser |
  |---|---|---|---|---|---|---|---|---|---|
  | Prozessdokument, 5 | +1 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | 4 / 4 | 4 | 7,5 von 9, Einstieg halb |
  | Prozessdokument, 6 | +1 / +1 | +1 / +2 | +1 / +1 | +1 / +1 | 0 / 0 | +1 / +1 | 5 / 4 | 4,5 | 8 von 9, Einstieg halb, eine nicht vorab festgelegte Fehlvorstellung |
  | README, 4 | +1 / +1 | +2 / +2 | 0 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | 4 / 3 | 3,5 | 8 von 8 |
  | README, 5 | +1 / +1 | +2 / +2 | +1 / 0 | +1 / +1 | +1 / +1 | +1 / +1 | 3 / 4 | 3,5 | 7,5 von 8 |
  | README, 6 | +1 / +1 | +2 / +2 | +1 / 0 | +1 / +1 | +1 / 0 | +1 / +1 | 3 / 5 | 4 | 8 von 8 |

  Das Prozessdokument kam in Runde 5 auf „gut“ und fiel in Runde 6 auf „überarbeiten“, bei den Bewertern um einen halben Punkt. Dazu kam eine falsche Annahme des Testlesers, die nicht unter den vorab festgelegten Fehlvorstellungen stand: Er hielt auch das Skript für eine Sprachmodell-Session. Das Verfahren zählt auch sie als Fehlvorstellung. Seine Einstiegsfrage bekam nur einen halben Punkt, weil der Satz, dass die Befunde zeigen, wo man nachbessern muss, nach Runde 5 gestrichen worden war; der Schlüssel blieb unverändert. Die README blieb dreimal bei „gut“, der Testleser erfüllte jedes Mal „Ziel erreicht“. Über alle sechs Runden lag sie bei 5,5, 4,5, 4,5, 3,5, 3,5 und 4. „Ziel erreicht“ verlangt einen Abstand von höchstens 2; keiner der beiden Texte kam dorthin.

  Auch in diesen Runden fanden die Bewerter sachliche Fehler, nicht nur sprachliche:
  - Satz und Überschrift zu A.3 versprachen, einen verbotenen Empfänger erreiche nichts; bewiesen ist nur, dass keine solche Verarbeitung erlaubt ist (README, Runde 4).
  - Ein neuer Hauptsatz brauche zwei Einträge, um in die Axiom-Prüfung zu kommen; einer genügt, der zweite verhindert nur, dass er unbemerkt herausfällt (README, Runde 4).
  - Dass Modell und `verify.ex` keinen nicht ableitbaren Baum gemeinsam annehmen, gilt nur, wenn `Bridge.lean` richtig einliest (README, Runde 5).
  - Den Baum prüft `validate_proof/1` in `verify.ex`, nicht `validations.ex`. Der falsche Satz kam mit der Überarbeitung nach Runde 2 (`f0f3f578`) in die README und stand in den Fassungen der Runden 3 bis 5; die Überarbeitung nach Runde 5 trug ihn auf Anregung der Bewerter an eine zweite Stelle (README, Runde 6).
  - Dass `model: "haiku"` aus einer anderen Modellfamilie stammt, war nicht belegt (Prozessdokument, Runde 5).
  - Die Überarbeitung nach Runde 5 führte „Wurzel des Repos“ ein, obwohl die Sprachinventur „Wurzel“ durch „Root“ ersetzt hat. Das Skript meldete es nicht, weil es die Ersetzungen aus den Sweeps nicht liest (Prozessdokument, Runde 6).

  In den Kontrollrunden ohne Text antworteten die Testleser meist „weiß ich nicht“. Einmal stützte einer seine Vermutungen ausdrücklich auf Verzeichnisnamen und Commit-Titel, die ihm die Umgebung in den Kontext gelegt hatte (README, Runde 5); ein zweiter bemerkte die Commit-Titel ebenfalls (Prozessdokument, Runde 5). Vier Bewerter merkten an, dass GLOSSARY.md „Fakt“ nur für ratsprojekte führt, die README das Wort aber wie CONTRACT.md für einen Fakt im Snapshot verwendet.
- **Erkenntnis:** Weitere Runden verbessern den Text, senken den Abstand aber nicht verlässlich. Jede Runde behebt die gefundenen Mängel, neue Bewerter finden neue, und jede Überarbeitung kann selbst Fehler einführen. Auch Bewerter übersehen Fehler über mehrere Runden und schreiben sie fort. Der Abstand schwankt um einen halben bis einen Punkt, also innerhalb der Streuung zweier Bewerter (L-011). Den größten Ertrag der späten Runden bringen die sachlichen Befunde der Bewerter, die Code und Tests lesen. Der Testleser trennt bei beiden Texten nicht mehr. Dass das Skript die Ersetzungen aus den Sweeps nicht prüft, fangen nur Bewerter auf; bei Kurztexten und Kommentaren fängt es niemand auf.
- **Folge:** Die Befunde der jeweils letzten Runde sind eingearbeitet, aber nicht mehr bewertet: im Prozessdokument nach `0d465e03`, in der README in `dc557579`. Das Prozessdokument beschreibt jetzt genau, was das Skript aus der Sprachinventur liest. Für die Kontrollrunde gilt: Eine Frage, die der Testleser schon ohne Text richtig beantwortet, fällt aus der Wertung. Dass eine Subagent-Session Commit-Titel sieht, steht unter „Was die Prüfungen nicht leisten“. Die Lücke im Skript ist #692. Ob GLOSSARY.md „Fakt“ um die Bedeutung aus CONTRACT.md erweitert, entscheidet die nutzende Person.

## L-014 Bewerter gegen ein Urteil der nutzenden Person

- **Frage:** Ordnen die Bewerter zwei Fassungen so wie die nutzende Person? Das ist die Frage aus #691.
- **Aufbau:** Zwei Fassungen der Lean-README aus PR #627.
  - Fassung A (`dc557579`, 3 134 Wörter) beginnt beim Audit: „Ein Audit fand drei Arten manipulierter Beweisbäume, die `verify` als gültig angenommen hatte (#477, #479, #480).“ Die nutzende Person fragte dazu: „Warum startet die README mit einer Art Historie?“ Aus der Fassung verstand sie nicht, wie `derive`, `verify` und `permit` zusammenhängen.
  - Fassung B (`c6f292a0`, 4 139 Wörter) beginnt beim Gegenstand und erklärt danach an einem Beispiel mit Blackbox-Tabelle und Ablaufdiagramm, wie `derive` und `verify` zusammenarbeiten. Sie entstand aus den Fragen der nutzenden Person. Deren Einleitung nannte sie in der Fassung `67fcaf38` „richtig gut vom Stil“. `c6f292a0` teilt darin nur einen Satz.

  Je Fassung bewerteten zwei neue Bewerter (`opus`), jeder in einer frischen Session mit einer Kopie des Bewertungsbogens im Stand `42273149` und Leserecht auf Code und Belege. Keiner sah die andere Fassung oder das Urteil der nutzenden Person. Die Dateien hießen „fassung-a“ und „fassung-b“, ohne Hinweis auf die Reihenfolge.
- **Ergebnis:**

  Werte je Dimension (erster / zweiter Bewerter) und Abstand zum Soll:

  | Fassung | Einfachheit | Gliederung | Kürze | Anregung | Präzision | Gebrauch | Abstand | Mittel |
  |---|---|---|---|---|---|---|---|---|
  | A, Einstieg beim Audit | +1 / +1 | +2 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | +1 / +1 | 3 / 4 | 3,5 |
  | B, Einstieg beim Gegenstand | +1 / +1 | +1 / +1 | 0 / 0 | +1 / +1 | +1 / +1 | +1 / +1 | 5 / 5 | 5 |

  Die Bewerter ordneten die Fassungen umgekehrt zur nutzenden Person. Der Unterschied liegt in zwei Dimensionen:
  - **Kürze:** Beide Bewerter von B werteten den Überblick in der Einleitung, den spätere Abschnitte ausführen, als Wiederholung. Beispiele sind „Bei `permit` legt `derive` einen Beweisbaum bei, also die Begründung“ in Einleitung und Abschnitt und die eine Beweisrichtung an drei Stellen. A bekam beide Male das Soll.
  - **Gliederung:** Für B bemängelten beide, dass der erste Satz `verify` vor seiner Erklärung benutzt und die Einleitung schon Einzelheiten bringt. Für A gab einer +2 („Der erste Absatz nennt Anlass, Gegenstand und Zweck“), der andere +1, weil der Einstieg bei der Vorgeschichte beginnt.

  Was B für die nutzende Person besser machte, kommt in keiner Dimension als Plus vor: das durchgehende Beispiel, die Blackbox-Sicht, das Diagramm und wer `verify` aufruft.

  Wie in L-013 fanden die Bewerter auch sachliche Fehler:
  - „Ihn finden weder Test noch Beweis“ war in beiden Fassungen zu pauschal. Beispieltests wie „Kopplung A.7“ in `cli_test.exs` schicken Bäume von `derive` durch `verify` (drei der vier Bewerter).
  - Was bei einer Abweichung „Elixir `invalid`, Lean `valid`“ zu tun ist, sagte keine Fassung (drei der vier).
  - B schrieb „Das Audit“, GLOSSARY.md legt „der Audit“ fest. Das Skript prüft die Genus-Regeln des Glossars nicht.
  - B begründete, dass `verify` klein bleibt, mit „Prüfen ist einfacher als Lösen“. Dabei rechnet `verify` jede Prämisse selbst nach, und `verify.ex` ist mit 812 Zeilen nicht viel kürzer als `derive.ex` mit 1 096 (beide Bewerter von B).
  - B schrieb, eine verletzte Prämisse ergebe `deny`. Sind die Beobachter des Raums unklar, ergibt sich nach CONTRACT.md § 4.3 Nr. 6 aber `indeterminate`.
- **Erkenntnis:** Ein Paar mit zwei Bewertern je Fassung, alle aus derselben Modellfamilie wie der Autor: Das ist ein Datenpunkt für #691, kein Beweis. Er zeigt aber, dass ein kleinerer Abstand nicht heißt, dass ein Text besser verstanden wird. Die Anker belohnten Knappheit und einen Einstieg, der den Gegenstand irgendwo in den ersten Sätzen nennt. Die nutzende Person wollte den Gegenstand im ersten Satz und die Einordnung ins System vor den Einzelheiten, auch auf Kosten der Länge. Wer nur nach dem Abstand überarbeitet, hätte B wieder in Richtung A gekürzt. Auch der Testleser hatte in L-011 und L-013 keine Frage zur Einordnung bekommen. Deshalb fiel dort nicht auf, was die nutzende Person nicht verstand.
- **Folge:**
  - Für Gliederung +2 nennt der erste Satz jetzt den Gegenstand, nicht den Anlass, und die Einordnung kommt vor den Einzelheiten. Ein Überblick, den ein späterer Abschnitt ausführt, zählt bei der Kürze nicht als Wiederholung.
  - Der Testleser bekommt eine Frage zur Einordnung und nennt die Frage, die ihm nach dem Lesen offen bleibt.
  - In Schritt 6 arbeiten wir sachliche Befunde immer ein, sprachliche Kürzungen nur, wenn sie keinen Überblick und kein Beispiel streichen.
  - Die sachlichen Befunde sind in der README eingearbeitet (`617f55eb`).
  - Ob die geschärften Anker die Ordnung treffen, ist nicht gemessen. Mit A und B geht das nicht mehr, weil ihre ersten Sätze jetzt als Beispiel im Bogen stehen. Dafür braucht #691 neue Paare.
  - Drei Stilmuster, die die nutzende Person an der README von Hand korrigiert hat, soll das Skript als Hinweis melden (#694).

## Offene Fragen

- **Menschliche Kalibrierung.** Die bekannte Rangfolge stammt von der nutzenden Person und einem Review-Agenten. Das erste Fassungspaar, das die nutzende Person selbst geordnet hat, ordneten die Bewerter umgekehrt (L-014). Ob die geschärften Anker solche Paare richtig ordnen, braucht neue Paare (#691).
- **Nähe der Modelle.** Bewerter und Autor waren dasselbe Modell. Ob Bewerter Texte des eigenen Modells zu gut bewerten, ist nicht gemessen; ein Bewerter aus einer anderen Modellfamilie würde das zeigen.
- **Aufwand.** Für Erklärtexte ist eine Runde vertretbar, für jeden PR-Text nicht; deshalb prüfen Kurztexte nur das Skript.
- **Gate.** Die nutzende Person hat am 2026-11-29 entschieden: Das Skript läuft als Pre-Commit-Hook über die gestagten Zeilen, seine Unit-Tests ebenfalls, wenn sich das Skript ändert; einen CI-Schritt gibt es nicht. Probe: Eine gestagte Datei mit Tabelle ohne Einleitung und geraden Anführungszeichen ergab 2 Fehler, nach der Korrektur „Passed“.
- **Aufwand einer Runde.** Bewerter, die Belege lesen und Befehle ausführen, brauchten sieben bis zehn Minuten, Testleser und Auswertung zusammen gut eine Minute.
