# Formales Modell von `derive` und `verify` in Lean

In diesem Verzeichnis bilden wir `derive` und `verify` aus `komki_policy` in Lean 4 nach. Für dieses Modell beweisen wir, dass `verify` nur Entscheidungen annimmt, die aus den Regeln folgen, und dass `derive` genau diese Entscheidungen trifft. Für den Elixir-Code gilt der Beweis nicht. Was das Modell für ihn bringt, steht am Ende dieser Einleitung. Lean 4 ist eine Programmiersprache, in der man Sätze über die eigenen Funktionen beweist und maschinell prüfen lässt. Wir verwenden es nur in der Entwicklung und in der CI. Wer komki benutzt, braucht kein Lean.

`komki_policy` entscheidet, ob eine Operation erlaubt ist, etwa ob ein Dokument in einen Arbeitsraum aufgenommen werden darf. Die Entscheidung trifft `derive`. Ihr Ergebnis ist `permit` („erlaubt“), `deny` („verboten“) oder `indeterminate` („Fakten fehlen“). Bei `permit` legt `derive` einen Beweisbaum bei, also die Begründung. `verify` prüft diese Begründung unabhängig nach (ein Beispiel steht unter [Wie `derive` und `verify` zusammenarbeiten](#wie-derive-und-verify-zusammenarbeiten)). Ein manipulierter Baum soll so kein `permit` durchsetzen können, das die Regeln nicht hergeben. Das gilt aber nur, wenn `verify` selbst richtig prüft.

Um das zu beweisen, bilden wir in Lean dreierlei nach:

1. die Eingaben: die Registry mit den Regeln, den Snapshot mit den Fakten, den Intent mit der Anfrage und den Beweisbaum,
2. `verify` selbst, Schritt für Schritt, und `derive` im normalen Zweig,
3. die Regeln aus RFC 0003 und CONTRACT.md, die festlegen, wann eine Entscheidung ableitbar ist.

Für dieses Modell beweisen wir: **Nimmt `verify` einen Beweisbaum an, dann folgt die behauptete Entscheidung tatsächlich aus Registry und Snapshot.** Auch die Umkehrung ist bewiesen, für Eingaben, wie die Eingabeprüfung in Elixir sie durchlässt: Folgt eine Entscheidung aus Registry und Snapshot, erlaubt `derive` sie, und `verify` nimmt den Baum an, den `derive` beilegt. `verify` blockiert im Modell also keine erlaubte Operation (mehr unter [Was bewiesen ist](#was-bewiesen-ist)).

Für jede Art von Operation legt CONTRACT.md eine eigene Regel mit eigenen Prämissen fest, einen Regelzweig. Die vier Zweige für Operationen sind:

- `admit` nimmt ein Objekt in einen Arbeitsraum auf,
- `emit` erzeugt im Raum eine Ausgabe,
- `store` legt eine Ausgabe in einen dauerhaften Speicher,
- `transfer` übergibt eine Ausgabe an ein Ziel außerhalb des Raums, etwa als Anfrage an einen externen Dienst.

Modell und Beweis decken alle vier Zweige ab. Von `derive` bilden wir außerdem die beiden Freigabe-Zweige nach (#629). Legt die Person eine [Aktions- oder Offenlegungsfreigabe](../../../GLOSSARY.md#aktionsfreigabe-und-offenlegungsfreigabe) vor, entscheidet `derive` über `emit`, `store` oder `transfer` in einem eigenen Zweig und ohne Beweisbaum (CONTRACT.md § 4.6, § 4.9). Dazu kommen der Remedy-Katalog, also welche Fortsetzungen eine Ablehnung anbietet, darunter welche Freigabe (§ 2.8), und `advance`, das den Verbrauch einer Freigabe im Offenlegungsstand festschreibt (§ 2.7).

Der Gewinn gegenüber Tests: Ein Test mit Beispielbäumen findet nur Fälle, an die jemand gedacht hat. So nahm `verify` drei Arten manipulierter Bäume an, bis ein Audit sie fand (#477, #479, #480). Der Beweis gilt dagegen für jeden Baum, solange die Voraussetzungen des Modells erfüllt sind. Die Arbeit am Beweis deckte selbst eine weitere Lücke auf: `verify` nahm Bäume für `emit`, `store` und `transfer` auch dann an, wenn das Objekt in Quarantäne lag oder der Digest fehlte, also die Prüfsumme, über die komki eine Ausgabe identifiziert. `derive` entscheidet in diesem Fall gar nicht, sondern meldet einen Eingabefehler. Ohne dieselbe Prüfung in `verify` ließ sich der Satz nicht beweisen (#628).

Bewiesen ist damit das Modell, nicht der Elixir-Code in `verify.ex` und `derive.ex`. Für ihn bringt das Modell eine Referenz mit bewiesenen Eigenschaften: Was das Modell von `verify` annimmt, ist ableitbar, und das Modell von `derive` erlaubt genau, was ableitbar ist. Gegen diese Referenz prüfen Differenztests (differential testing) `verify.ex`, `derive.ex` und die nachgebildeten Teile von `remedies.ex` und `stand.ex`. Sie legen Code und Modell dieselben Fälle vor und scheitern, sobald ein Ergebnis abweicht. Für `verify` sind das neben den Beispieldaten rund 83 000 Fälle aus Bäumen, die `derive` zu zufällig erzeugten Szenarien ableitet, für `derive` rund 80 000 Entscheidungen im normalen Zweig und rund 54 000 in den Freigabe-Zweigen. Ein fester Seed hält diese Fälle von Lauf zu Lauf gleich. So fiel ein Fehler beim Vergleich von Zahlen auf: `verify.ex` nahm im Beweisbaum `3.0` an, wo die Registry `3` enthält (#626). Damit Modell und Code nicht auseinanderlaufen, halten Prüfsummen in `SYNC.sha256` den Stand der nachgebildeten Elixir-Module fest. Ändert sich eines, scheitert der reguläre `mix test`, bis jemand das Modell gegen die Änderung geprüft und die Prüfsummen erneuert hat. Wie die Teile zusammenspielen, steht unter [Wie Modell und Elixir-Code zusammenhängen](#wie-modell-und-elixir-code-zusammenhängen).

## Wie `derive` und `verify` zusammenarbeiten

Ein Beispiel: Der Agent pi ruft ein Werkzeug auf, das Dokument X liest. Damit der Inhalt in den Arbeitsraum W gelangt, in dem pi arbeitet, muss X dort aufgenommen werden. Vorher fragt der [Vermittler](../../../GLOSSARY.md#vermittler-und-inferenz-engine), die Komponente zwischen Agent und Daten, bei `komki_policy` an. Er übergibt drei Dinge:

- die **Registry** mit den geltenden Regeln, etwa eine [Bindung](../../../GLOSSARY.md#bindung-und-kennung) B mit der Regel „Daten unter B darf nur Alice sehen“,
- den **Snapshot** mit den Fakten der Situation, etwa welches [Label](../../../GLOSSARY.md#label) X trägt, also unter welchen Bindungen X steht, ob W gültig ist und ob das Recht zur Operation besteht,
- den **Intent**, also die Anfrage „X in W aufnehmen“.

### `derive` entscheidet

`derive` arbeitet eine feste Liste von Prämissen ab (CONTRACT.md § 4.3), unter anderem: X ist nicht in [Quarantäne](../../../GLOSSARY.md#quarantäne), W ist gültig, die Rechte bestehen, das Label von X passt zu W, und wer W beobachten kann, darf die Daten sehen. Sind alle Prämissen erfüllt, lautet das Ergebnis `permit`. Ist eine verletzt, lautet es `deny`. Fehlt ein Fakt oder ist unklar, wer W beobachten kann, lautet es `indeterminate`. Der Beweisbaum, den `derive` bei `permit` beilegt, enthält jede Prämisse mit ihrem Wert, etwa „Recht zur Operation: wahr“. Ohne Baum kommt nur ein `permit` aus, das auf einer [Aktions- oder Offenlegungsfreigabe](../../../GLOSSARY.md#aktionsfreigabe-und-offenlegungsfreigabe) beruht, also auf einer ausdrücklichen Freigabe für genau diesen Aufruf ([CONTRACT.md](../CONTRACT.md) § 2.4, § 4.9).

### `verify` prüft die Begründung nach

`verify` bekommt dieselben drei Eingaben und den Beweisbaum. Dem Baum glaubt es nichts, und `derive` ruft es nicht auf. Stattdessen rechnet es jede Prämisse selbst aus Registry, Snapshot und Intent nach. Das Ergebnis ist `valid` oder `invalid`, im zweiten Fall mit Befunden (CONTRACT.md § 5).

Als Blackboxes betrachtet, haben beide diese Ein- und Ausgaben:

| Funktion | Eingabe | Ausgabe |
|---|---|---|
| `derive` | Registry, Snapshot, Intent | `permit` mit Beweisbaum, `deny` oder `indeterminate`. Die beiden letzten bringen einen [Remedy-Plan](../../../GLOSSARY.md#remedy-plan) mit, der die zulässigen nächsten Schritte nennt, etwa einen fehlenden Fakt nachzureichen |
| `verify` | Registry, Snapshot, Intent und Beweisbaum | `valid` oder `invalid` mit Befunden |

### Wer die beiden aufruft

Zusammengesteckt werden `derive` und `verify` im Vermittler (`apps/komki_mediator`, Modul `Gate`). Für das Beispiel läuft es so:

```mermaid
flowchart TD
  A["pi: Werkzeug liest Dokument X"] --> B["Vermittler baut Intent und Snapshot"]
  B --> D["derive"]
  D -->|"deny oder indeterminate"| N["X wird nicht geholt.<br/>pi bekommt den Remedy-Plan."]
  D -->|"permit mit Beweisbaum"| E["Connector holt X"]
  E --> V["verify prüft den Beweisbaum"]
  V -->|"valid, und das Ergebnis ist X"| OK["Inhalt mit Labels an pi"]
  V -->|"invalid, oder das Ergebnis ist nicht X"| R["Der Inhalt bleibt zurück.<br/>pi sieht ihn nie."]
```

Den Beweisbaum reicht der Vermittler also selbst von `derive` an `verify` weiter. Jeden Ablauf hält er im [Audit-Journal](../../../GLOSSARY.md#audit-journal) fest, bei `permit` zusätzlich schon bevor der Connector X holt.

Schickt pi dagegen eine Anfrage nach außen, etwa eine RIS-Abfrage oder eine Websuche über einen [Connector](../../../GLOSSARY.md#connector), verlässt eine Ausgabe den Raum. Dann entscheidet das Modul `ConnectorGate` bis zu dreimal nacheinander:

1. `emit`: Darf der Raum die Anfrage erzeugen?
2. `transfer`: Darf sie an den Connector gehen? Bei schreibenden Aufrufen entscheidet stattdessen `store`, ob sie in den Speicher des Connectors darf.
3. `admit`: Darf das Ergebnis in den Raum? Hier prüft `verify` den Beweisbaum, wie im Beispiel oben.

Die Bäume zu `emit`, `store` und `transfer` prüft der Vermittler nicht mit `verify` nach. Von Hand lässt sich `verify` für jeden der vier Zweige über die Kommandozeile `komki-policy verify` aufrufen (siehe [README von komki_policy](../README.md)).

### Warum zwei Schritte

Eine Begründung kann falsch sein, weil `derive` einen Fehler hat oder weil jemand einen Baum eigens baut, um `verify` zu täuschen. Deshalb ist `verify` unabhängig von `derive` gebaut: „Der Prüfer ruft `derive` niemals auf und glaubt kein `permit`“ (CONTRACT.md § 5). Das erinnert an redundante Rechner im Flugzeug, unterscheidet sich aber in einem Punkt: `verify` sucht keine Entscheidung, sondern prüft eine vorgelegte. Es rechnet die Prämissen nach, die der Baum nennt, Schritt für Schritt, so wie man in einer Klassenarbeit den Rechenweg nachprüft, statt die Aufgabe neu zu lösen. Was bei `deny` oder `indeterminate` fehlt und welcher Remedy-Plan passt, muss `verify` nicht ermitteln. Lean arbeitet nach demselben Prinzip: Ein kleiner Kernel prüft jeden Beweis (siehe [Was Lean ist](#was-lean-ist)).

Unabhängigkeit allein genügt aber nicht. Der Audit hat `verify` mit eigens gebauten Bäumen getäuscht. In einem davon verwies die Prämisse `has_operation_right` auf den Fakt `has_object_access_right`, der wahr war. Dass das Recht zur Operation fehlte, fiel `verify` damals nicht auf (#479). `verify` darf also auch nichts annehmen, was nicht aus den Regeln folgt. Das beweisen wir für unser Lean-Modell von `verify`. Es verwirft auch den Baum aus #479, ebenso die übrigen Bäume aus dem Audit (`KomkiSpec/Examples.lean`).

## Was Lean ist

Lean ist eine funktionale Programmiersprache und zugleich ein Beweisassistent. Wir schreiben darin Funktionen und Sätze über diese Funktionen, etwa „liefert `verify` `valid`, dann ist `admit` ableitbar“. Aus dem Beweis, den wir schreiben, erzeugt Lean einen formalen Beweisterm, eine maschinell prüfbare Fassung des Beweises, und den prüft der Lean-Kernel. Vertrauen müssen wir nur diesem kleinen, bewusst einfach gehaltenen Programmteil, nicht dem Beweistext.

Den Kalkül aus RFC 0003 (R.5: Labels, Empfängerkreise und wann eine Verarbeitung erlaubt ist) schreiben wir mit Mathlib, der Mathematik-Bibliothek von Lean. Mathlib liefert Mengen mit ⊆, ∩ und ⋂ und Begriffe wie „antiton“ (eine Abbildung, die Inklusionen umkehrt) oder „nach unten abgeschlossen“ (eine Menge von Labels, die mit jedem Label auch dessen Teilmengen enthält). So lesen sich Definitionen und Sätze wie die Formeln im RFC. Das Programm `komki-spec`, das die Differenztests aufrufen, importiert Mathlib nicht.

Zwei Wege, einen Satz ohne Beweis durchzubringen, schließen wir aus. Das Schlüsselwort `sorry` steht anstelle eines Beweises, ähnlich einem TODO. Lean nimmt den Satz dann hin und warnt nur. Unser Build behandelt jede Warnung des Lean-Compilers als Fehler, lokal wie in der CI. Ein `sorry` lässt ihn also scheitern. Mit `axiom` lässt sich eine beliebige Aussage als wahr annehmen, und der Build warnt dabei nicht. Dagegen prüft `check-axioms.sh`, dass die Hauptsätze, also die Sätze, die unter [Was bewiesen ist](#was-bewiesen-ist) genannt sind, nur auf Leans Standardaxiomen beruhen. Was das genau abdeckt, steht unter [CI](#ci).

## Was modelliert ist

`KomkiSpec/Verify.lean` bildet `Verify.check/4` aus `lib/komki_policy/verify.ex` Schritt für Schritt nach, für Bäume aller vier Regelzweige. Dazu gehört die Prüfung aus #628, die vor Schritt 1 läuft: Fehlt in einem Snapshot für `emit`, `store` oder `transfer` der Digest oder liegt das Objekt in Quarantäne, meldet das Modell wie `verify.ex` einen Eingabefehler. `KomkiSpec/VerifyReasons.lean` bildet außerdem den Bericht von `verify.ex` nach: die Befunde in der Reihenfolge der Prüfschritte, mit dem Abbruch nach den strukturellen Schritten 1 bis 3. `KomkiSpec/ProofInput.lean` bildet die Eingabeprüfung des Beweisbaums nach (`validate_proof/1`, `proofError`), die vor Schritt 1 läuft.

`KomkiSpec/Derive.lean` bildet `Derive.decide/3` im normalen Zweig nach: die Prämissen jedes Zweigs in ihrer festen Reihenfolge, je Prämisse einen Blocker, wenn sie bekannt falsch ist, oder einen fehlenden Beleg, wenn ein Fakt fehlt, die Entscheidung nach CONTRACT.md § 4.4 und bei `permit` den Beweisbaum aus § 2.5. Vor den Prämissen prüft es wie `derive.ex`, ob die Operation unterstützt ist, ob die Umgebung bekannt ist und, für die Ausgaben, die Voraussetzung aus #628.

`KomkiSpec/Release.lean` bildet die Freigabe-Zweige aus `Derive.decide_with_release/5` nach (CONTRACT.md § 4.6, § 4.9): die Prüfungen in fester Reihenfolge, je verletzter Prüfung einen Blocker und bei `permit` den geplanten Verbrauch der Freigabe. Dazu kommen `Stand.advance/2` (§ 2.7) und aus `Remedies.catalog/3` die GO-Angebote je Befund (§ 2.8), über die die Sätze zum Katalog sprechen. `KomkiSpec/Remedies.lean` bildet den übrigen Katalog nach: `fakt_nachreichen` mit dem Fakt, `registrierte_transformation` und `neuer_raum` mit den nötigen Bindungen und Empfängern, in der Ordnung aus § 2.8, mit der GO-Planung über die ganze Entscheidung und einem `neuer_raum` überall dort, wo sonst nichts bleibt. Den Call-Hash, eine SHA-256-Prüfsumme über den Aufruf (§ 2.6), nehmen die Sätze als Eingabe.

Ausführbar bilden drei weitere Dateien die JSON-Schicht nach: `KomkiSpec/Json.lean` den strengen Parser und den kanonischen Encoder aus `json.ex` (CONTRACT.md § 6), `KomkiSpec/Sha256.lean` SHA-256 nach FIPS 180-4 und `KomkiSpec/CallHash.lean` den Call-Hash aus `Release.call_hash/4` (`callHashOf`). Mit `callHashOf` rechnet die Brücke den Call-Hash selbst. Sätze über die JSON-Schicht gibt es nur zum kanonischen Encoder, zum Parser, zum Call-Hash und, auf festen Eingaben, zu SHA-256.

Die Dateien und was sie enthalten:

| Datei | Inhalt |
|---|---|
| `KomkiSpec/JVal.lean` | JSON-Werte, wie `verify.ex` sie vergleicht |
| `KomkiSpec/Model.lean` | Registry, Snapshot, Intent und Beweisbaum nach der Eingabeprüfung |
| `KomkiSpec/Evaluator.lean` | der dreiwertige Auswerter für Bedingungen (CONTRACT.md § 3) |
| `KomkiSpec/Calculus.lean` | der Kalkül aus RFC 0003 auf Mathlib: Empfängerkreise (R.5.1), „Erlaubt“ (R.5.2), die Regeln für Aufnahme (R.5.4), Erzeugen (R.5.5) sowie Übergabe und Speicherung (R.5.6) und die Sätze zu A.2, A.3 und A.5 |
| `KomkiSpec/Verify.lean` | `verify` für alle vier Regelzweige |
| `KomkiSpec/VerifyReasons.lean` | der Bericht von `verify` mit Befunden und der Beweis, dass er zum Urteil passt |
| `KomkiSpec/VerifyReasonsSound.lean` | der Beweis, dass sich jeder Befund auf den Fall stützt |
| `KomkiSpec/ReleaseInput.lean` | die Schemaprüfung von Freigabe, Stand und Vorschlag wie in `release.ex` und `stand.ex`, ausführbar, ohne Sätze |
| `KomkiSpec/RegistryInput.lean`, `KomkiSpec/RegistryInputSound.lean` | `Registry.compile/1` mit Code und Pfad jedes Fehlers wie in `registry.ex`, und der Beweis, dass jede angenommene Registry im Wertebereich der Sätze liegt |
| `KomkiSpec/ContextInput.lean`, `KomkiSpec/ContextInputSound.lean` | die Eingabeprüfung von Intent und Snapshot und ihre Kohärenz wie in `context.ex`, und der Beweis, dass jeder angenommene Snapshot im Wertebereich der Sätze liegt |
| `KomkiSpec/ProofInput.lean`, `KomkiSpec/ProofInputSound.lean` | die Eingabeprüfung des Beweisbaums und der Beweis, dass jeder angenommene Baum im Modell liegt |
| `KomkiSpec/Soundness.lean` | der Beweis, dass `verify` nur Bäume annimmt, deren Operation ableitbar ist, entlang der Schritte aus CONTRACT.md § 5, und die Verbindung der Prämissen aus CONTRACT.md § 4 zu den Regeln des RFC |
| `KomkiSpec/PathSound.lean` | der Beweis von A.3 an der Engine über beliebig viele Räume: Wege aus Bäumen, die `verify` annimmt, sind Wege des Kalküls |
| `KomkiSpec/Derive.lean` | `derive` im normalen Zweig: Blocker, fehlende Belege, Entscheidung und Beweisbaum |
| `KomkiSpec/Domain.lean` | der Wertebereich nach der Eingabeprüfung (`Snapshot.WellFormed`) und dieselben Bedingungen als Prüfung, die `komki-spec` an jedem Fall ausführt |
| `KomkiSpec/DeriveSound.lean` | der Beweis, dass `derive` genau dann erlaubt, wenn die Operation ableitbar ist, und dass mehr Fakten kein `permit` und kein `deny` ändern |
| `KomkiSpec/DeriveVerify.lean` | der Beweis, dass `verify` jeden Baum von `derive` annimmt |
| `KomkiSpec/Release.lean` | die Freigabe-Zweige von `derive`, `advance` und die GO-Angebote des Remedy-Katalogs |
| `KomkiSpec/ReleaseSound.lean` | der Beweis, was eine Freigabe nicht überbrückt und dass sie nur einmal wirkt |
| `KomkiSpec/StandLedger.lean` | der Beweis, dass der Offenlegungsstand jede Nonce höchstens einmal als verbraucht führt |
| `KomkiSpec/ReleaseGap.lean` | die offenen Fragen #354, #638 und #673 zu Freigaben als Sätze mit Zeugen |
| `KomkiSpec/CatalogSound.lean` | der Beweis, dass jedes GO-Angebot des Katalogs zu einer Freigabe führt, die der Freigabe-Zweig erlaubt |
| `KomkiSpec/ReleaseCatalogSound.lean` | der Beweis, dass auch nach einer abgelehnten Freigabe jedes GO-Angebot des Katalogs zu einer Freigabe führt, die der Freigabe-Zweig erlaubt |
| `KomkiSpec/Remedies.lean` | der ganze Remedy-Katalog: alle Fortsetzungen samt Payload, ihre Ordnung und die GO-Planung |
| `KomkiSpec/RemediesSound.lean` | der Beweis, dass der Katalog geordnet ist und jeder Befund eine Fortsetzung bekommt |
| `KomkiSpec/CatalogAgree.lean` | der Beweis, dass der ganze Katalog dieselben GO-Angebote macht wie `catalogGos` |
| `KomkiSpec/RemediesPayload.lean` | der Beweis, dass die Fortsetzungen des Katalogs nach dem Richtigen fragen (§ 2.8) |
| `KomkiSpec/Input.lean` | die Eingabeprüfung als Prüfung (`Registry.compiledOk`, `Snapshot.validated`), die `komki-spec domain-batch` ausführt |
| `KomkiSpec/Json.lean`, `KomkiSpec/Sha256.lean`, `KomkiSpec/CallHash.lean` | JSON-Parser und kanonischer Encoder, SHA-256 und der Call-Hash, ausführbar |
| `KomkiSpec/JsonParseCanon.lean` | der Beweis, dass der Parser nur Objekte mit streng sortierten Schlüsseln liefert |
| `KomkiSpec/JsonRoundtrip.lean` | der Beweis, dass der Parser die kanonische Form zurückliest |
| `KomkiSpec/JsonFuel.lean` | der Beweis, dass dem Parser die Fuel nie ausgeht |
| `KomkiSpec/JsonFloat.lean` | der Beweis, dass der Parser nur endliche Gleitkommazahlen liefert |
| `KomkiSpec/JsonUtf8.lean` | der Beweis, dass der Parser nur gültiges UTF-8 annimmt |
| `KomkiSpec/JsonUtf8Check.lean` | der Beweis, wann der Parser `invalid_utf8` meldet, und nachgerechnete Surrogat-Escapes |
| `KomkiSpec/JsonPath.lean` | der Parser mit dem Pfad eines Fehlers wie `JSON.parse/1` (`parseP`, `errorPath`), ausführbar, und der Beweis, dass er dasselbe liefert wie `parse` |
| `KomkiSpec/Sha256Kat.lean` | feste Antworten von SHA-256, die der Kernel nachrechnet |
| `KomkiSpec/JsonCanonical.lean`, `KomkiSpec/CallHashSound.lean` | ein Leser für die kanonische Form, der nur dem Beweis dient, und die Beweise, dass der kanonische Encoder injektiv ist und der Call-Hash den Aufruf bindet |
| `KomkiSpec/Examples.lean` | je Regelzweig ein Baum, den `verify` annimmt, manipulierte Bäume, die es verwirft, darunter die aus dem Audit, dieselben Szenarien für `derive`, Freigaben, die der Freigabe-Zweig erlaubt oder ablehnt, und ein Beispiel, warum `verify_sound` `Registry.WellFormed` braucht |
| `KomkiSpec/Bridge.lean` | liest die JSON-Eingaben ins Modell ein und schreibt die Entscheidung von `derive` als JSON |
| `KomkiSpec/JsonBridgeSound.lean` | der Beweis, dass die kanonische Form ein Fixpunkt des JSON-Pfads der Brücke ist |
| `KomkiSpec/BridgeSound.lean` | der Beweis, dass die Brücke jeden angenommenen Fall von `derive`, der Freigabe-Zweige, `advance` und `verify` mit dem Modell beantwortet, die Eingabeprüfung in der Form des Differenztests ausgibt und dass sie die Transformationen sortiert hält |
| `Main.lean` | das Programm `komki-spec`, das die Differenztests aufrufen |
| `Axioms.lean`, `check-axioms.sh` | Axiom-Prüfung der Hauptsätze |
| `SYNC.sha256` | Prüfsummen der nachgebildeten Elixir-Module |

Der Kalkül (`KomkiSpec/Calculus.lean`) und die Kommentare verwenden die Schreibweise aus [RFC 0003](../../../docs/rfcs/0003-vertrauliche-ki-arbeitsraeume.md). Nur ⊑ stammt aus dem Modell (`KomkiSpec/Evaluator.lean`). Das ausführbare Modell benennt seine Objekte dagegen wie der Elixir-Code, etwa `verify registry snapshot intent proof`. Γ und S aus Γ;S ⊢ a heißen dort `registry` und `snapshot`, den Γ des Kalküls liefert `registry.rules`. Namen von Annahmen wie `hΓ` oder `hS` behalten den kurzen Buchstaben. Die Zeichen des RFC:

| Zeichen | Bedeutung |
|---|---|
| Γ | der geltende Regelstand: Bindungen, Beobachter und Umgebungen, wie die Registry sie enthält |
| λ(x) | das Label des Objekts x, also die Bindungen, unter denen x steht. Eine Bindung ist eine Regel, die zulässige Empfänger (`readers`) und Bedingungen nennt |
| B_W | die Bindungen des Arbeitsraums W. Ein Objekt darf nur hinein, wenn sein Label darin liegt |
| λ(y) | das Label einer Ausgabe y des Raums. Normalerweise ordnet der Vermittler ihr genau B_W zu (R.5.5) |
| R_Γ(L) | der Empfängerkreis des Labels L: wer Daten erhalten darf, die unter allen Bindungen in L stehen, also die Schnittmenge der zulässigen Empfänger dieser Bindungen |
| 𝒪 | alle Beobachter, die die Registry kennt, zugleich der Empfängerkreis des leeren Labels |
| ρ_Γ(c) | die Beobachter einer Verarbeitung c, also wer sie mitbekommen kann. Bei `admit` und `emit` sind das die Beobachter der [Umgebung](../../../GLOSSARY.md#betreiber--und-laufzeitumgebung), in der der Raum läuft, etwa Betreiber, Logs und Backups. Bei `store` und `transfer` sind es die Beobachter des Speichers oder des Ziels |
| Erlaubt_Γ(c, L) | die Verarbeitung c ist unter allen Bindungen in L erlaubt: Die Basis stimmt (bei `admit`: Objekt nicht in [Quarantäne](../../../GLOSSARY.md#quarantäne), Raum gültig, die [Basisfakten](../CONTRACT.md#42-basisfakten-durch-den-vertrag-festgelegt) wie das Recht zur Operation wahr, Umgebung bekannt. Bei den drei Ausgaben kommt der Digest hinzu, und das Objektzugriffsrecht entfällt), ρ_Γ(c) ⊆ R_Γ(L), und die Bedingung P_b(c) jeder Bindung b ist erfüllt (R.5.2) |
| Gültig_Γ(W) | der Vertrag des Arbeitsraums W ist gültig |
| Γ;S ⊢ a | die Operation a ist aus dem Regelstand Γ und dem Snapshot S ableitbar (A.7, dort mit einer beschriebenen Wirkung e, die das Modell nicht abbildet) |
| v ⊑ w | Informationsordnung: w weiß mindestens so viel wie v. Bei Ergebnissen von Bedingungen kann „unbekannt“ zu wahr oder falsch werden, ein bekanntes Ergebnis bleibt. Bei Fakten hat w jeden Fakt von v mit demselben Wert und womöglich weitere |

## Was bewiesen ist

Die ersten fünf Abschnitte betreffen `verify`, gemeint ist hier das Modell in `KomkiSpec/Verify.lean`. Der erste ist das Ziel dieses Verzeichnisses. Der zweite zeigt, dass stimmt, was ein angenommener Baum über sich selbst sagt. Der dritte verbindet den ersten mit den Regeln des RFC. Der vierte belegt, welches Label ein angenommener `emit`-Baum der Ausgabe gibt, der fünfte, dass der Bericht von `verify` zum Urteil passt. Die nächsten drei betreffen `derive` (`KomkiSpec/Derive.lean`) und wie es mit `verify` zusammenpasst, die fünf danach die Freigabe-Zweige, `advance` und den Remedy-Katalog (`KomkiSpec/Release.lean`, `KomkiSpec/Remedies.lean`). Die übrigen betreffen weder `verify` noch `derive` selbst, sondern die Regeln aus RFC 0003, wie das Modell sie umsetzt: wie Bedingungen ausgewertet werden und wie Bindungen den Empfängerkreis begrenzen.

### Was `verify` annimmt, ist ableitbar (`verify_sound`)

Liefert `verify` für einen Baum `valid`, dann ist die Operation des Intents allein aus Registry und Snapshot ableitbar. Was der Baum behauptet, spielt dafür keine Rolle. RFC 0003 schreibt dafür Γ;S ⊢ a (A.7), im Modell heißt es `Derivable`. Die Wirkung e, die A.7 dazuschreibt, bildet das Modell nicht ab. Bei `admit` ist sie die Aufnahme selbst. `Derivable` kennt die vier Regelzweige. Ableitbar heißt dort: Alle Prämissen des Zweigs aus CONTRACT.md sind erfüllt, § 4.3 für `admit`, § 4.5 für `emit`, § 4.7 für `store` und § 4.8 für `transfer`. Bei den drei Ausgaben gehört die Prüfung aus #628 dazu: Der Snapshot hat einen Digest, und das Objekt liegt nicht in Quarantäne. Jede andere Operation ist im Modell nicht ableitbar. Für sie sagt der Satz also, dass `verify` keinen Baum annimmt.

Der Beweis folgt den Schritten von `verify` aus CONTRACT.md § 5. Für jede Prämisse zeigt ein Hilfssatz, aus welchen Schritten sie folgt, etwa „§ 4.3.8, aus den Schritten 3 und 7“. Prämissen, die mehrere Zweige teilen, etwa der Empfängertest oder die Basisfakten, haben einen gemeinsamen Hilfssatz. Je Zweig setzt ein Satz die Hilfssätze nur noch zusammen: `verify_admitDerivable`, `verify_emitDerivable` und `verify_handoverDerivable` für `store` und `transfer`. `verify_sound` ergänzt aus Schritt 1, dass die Regel des Baums die Operation des Intents ist.

Der Satz setzt eine Registry voraus, wie `Registry.compile/1` sie liefert. Im Modell heißt diese Voraussetzung `Registry.WellFormed`: Alle zulässigen Empfänger einer Bindung stehen auch in 𝒪. `Registry.compile/1` setzt das durch und lehnt eine Registry mit unbekanntem Empfänger ab (`unknown_observer`). Ohne die Voraussetzung gilt der Satz nicht. Das zeigt `verify_sound_needs_wellFormed` an einem Beispiel: 𝒪 enthält nur Alice. Der Raum steht unter einer einzigen Bindung, die nur Bob als Empfänger nennt, und nur Bob beobachtet die Umgebung des Raums. Dann nimmt `verify` einen sonst korrekten Baum an, obwohl Bob nicht in 𝒪 liegt und `admit` deshalb nicht ableitbar ist.

### Was der Baum über sich sagt, stimmt (`verify_valid_tree`)

Nimmt `verify` einen Baum an, dann verweist der Baum auf genau die Registry, den Snapshot und den Intent, gegen die `verify` ihn geprüft hat. Seine Regel ist die Operation des Intents, er schließt auf `permit`, und sein geprüftes Label ist das Prüflabel dieser Operation: die Bindungen des Raums (B_W) bei `admit` und `emit`, das Label der Ausgabe (λ(y)) bei `store` und `transfer`.

### Was `verify` annimmt, erfüllt die Regeln des RFC (`verify_sound_rfc`)

Aus `verify_sound` folgt, dass für die Operation des Intents die Regel aus RFC 0003 erfüllt ist:

- **Aufnahme** (`admit`, R.5.4): Der Vertrag des Raums ist gültig (Gültig_Γ(W)), das Label des Objekts liegt in den Bindungen des Raums (λ(x) ⊆ B_W), und die Aufnahme ist unter allen Raumbindungen erlaubt. W darf x also aufnehmen.
- **Erzeugen** (`emit`, R.5.5): Für die normale Zuordnung λ(y) = B_W ist das Erzeugen unter allen Raumbindungen erlaubt. Diese Prämisse steht nicht in R.5.5, sondern in CONTRACT.md § 4.5. Dass ein angenommener Baum y genau B_W zuordnet, zeigt `verify_emit_assigns`.
- **Speicherung und Übergabe** (`store`, `transfer`, R.5.6): Die Ausgabe trägt mindestens die Bindungen des Raums (B_W ⊆ λ(y)), und die Übergabe ist unter allen Bindungen von λ(y) erlaubt. Das gilt auch für eine unveränderte Datei, denn mit ihr verlässt die Auswahl des Raums den Raum. Speichern hat dieselbe Form.

Im Modell heißen die drei Regeln `MayAdmit`, `MayEmit` und `MayHandover`. Dass die Prämissen aus CONTRACT.md § 4 und die Regeln des RFC im Modell dasselbe sagen, zeigt `derivable_iff_mayPerform`: Für jede Operation gilt die eine Seite genau dann, wenn die andere gilt. Für die Zweige einzeln zeigen das `admitDerivable_iff_mayAdmit`, `emitDerivable_iff_mayEmit` und `handoverDerivable_iff_mayHandover`. Viel zu beweisen ist dabei nicht. Die eigentliche Aussage steckt in den Definitionen `admitSituation` und `outputSituation`: Sie legen fest, was zur Basis gehört, welche Beobachter ρ_Γ(c) bilden und wann die Bedingung P_b(c) einer Bindung erfüllt ist. Ob diese Lesart R.5.2 trifft, prüft das Review.

### Ein angenommener `emit`-Baum gibt der Ausgabe B_W (`verify_emit_assigns`)

Nach R.5.5 ordnet der Vermittler jeder Ausgabe das Label des Raums zu. Der Agent darf kein Label vorschreiben und keines weglassen. Ein `emit`-Baum nennt das zugeordnete Label in der Prämisse `label_assignment`. Nimmt `verify` den Baum an, besteht dieses Label genau aus den Bindungen des Raums. Ob der Vermittler y dieses Label dann tatsächlich gibt, sagt der Satz nicht (siehe [Was nicht bewiesen ist](#was-nicht-bewiesen-ist)).

### Der Bericht von `verify` passt zum Urteil (`verifyReport_verdict`, `verifyReasons_grounded`, `proofError_decodes`)

`verify.ex` meldet neben dem Urteil Befunde, in der Reihenfolge der Prüfschritte, oder den Eingabefehler einer Ausgaberegel. Der Bericht des Modells ist genau dann ohne Befund, wenn das Urteil `valid` ist, und er meldet genau dann einen Eingabefehler, wenn `verify` einen meldet (`verifyReport_verdict`). Damit gelten die Sätze über `verify` auch für den Bericht.

Jeder Befund stützt sich außerdem auf den Fall (`verifyReasons_grounded`). Sein Code ist einer der Codes, die `verify.ex` meldet (`reasonCodes`): die aus CONTRACT.md § 5 und `premise_not_true` aus #480, den der Vertrag noch nicht nennt (#665). Dass die Liste zu `verify.ex` passt, hält der Differenztest. Nennt ein Befund eine Bindung, gehört sie zum Prüflabel oder ist die Bindung einer Prämisse des Baums. Nennt er einen Fakt, ist es der Fakt einer Prämisse.

Vor Schritt 1 prüft `verify.ex` die Form des Beweisbaums (`validate_proof/1`). Jeder Baum, den diese Prüfung annimmt, lässt sich ins Modell einlesen, und jede Prämisse hat eine der vier Arten aus CONTRACT.md § 2.5 (`proofError_decodes`). Kein angenommener Baum liegt also außerhalb dessen, worüber die Sätze sprechen.

### `derive` erlaubt genau, was ableitbar ist (`derive_sound`, `derive_complete`)

Erlaubt `derive` eine Operation, dann ist sie ableitbar, im selben Sinn wie bei `verify_sound` (`Derivable`). Der beigelegte Baum ist dann genau der, den das Modell für diese Lage baut (`buildProof`). Umgekehrt erlaubt `derive` jede ableitbare Operation. Nicht festgelegt ist, ob `derive` eine nicht ableitbare Operation mit `deny`, `indeterminate` oder einem Eingabefehler beantwortet und welche Befunde es nennt. Das prüft der Differenztest von `derive`.

Beide Sätze setzen neben `Registry.WellFormed` einen Snapshot voraus, wie das Modul `Context` ihn liefert (`Snapshot.WellFormed`): Die Klassifikation ist `classified` oder `quarantine`, jeder Basisfakt ist wahr, falsch oder fehlt, und B_W und λ(x) sind sortiert und ohne Doppelte. Die Beweise brauchen das, weil `derive.ex` und `verify.ex` Eingaben außerhalb dieses Bereichs verschieden lesen. Ein Beispiel: `derive.ex` nimmt einen Fakt als wahr, sobald er weder `false` noch `null` ist, `verify.ex` verlangt `true`. Nur wenn Basisfakten Wahrheitswerte sind, urteilen beide gleich. Dass λ(x) ohne Doppelte ist, braucht bisher kein Beweis. Die Differenztests prüfen beide Voraussetzungen an jedem Fall. `komki-spec` lehnt eine Eingabe außerhalb ab (`Registry.wellFormed_sound`, `Snapshot.wellFormed_sound`), der Test zählt das als Abweichung. Dass `Registry.compile/1` und `Context` die Voraussetzungen tatsächlich durchsetzen, prüft ein eigener Differenztest mit verdorbenen Eingaben (siehe [Differenztest](#differenztest)). Was er von Elixir verlangt, steht im Modell als Prüfung: `Registry.compiledOk` und `Snapshot.validated`. Wer sie besteht, erfüllt die Voraussetzungen aller Sätze (`Registry.compiledOk_sound`, `Snapshot.validated_sound`). Für den Snapshot gilt das sogar bewiesen: `KomkiSpec/ContextInput.lean` bildet die Eingabeprüfung von `Context` nach (`snapshotError`), und jeder Snapshot, den sie annimmt, lässt sich ins Modell einlesen und besteht `Snapshot.validated` (`snapshotError_validated`). Für die Registry ebenso: `KomkiSpec/RegistryInput.lean` bildet `Registry.compile/1` nach (`registryError`), und jede Registry, die es annimmt, lässt sich ins Modell einlesen und besteht `Registry.compiledOk` (`registryError_compiledOk`). Leser, Autoritäten und Beobachter der Umgebungen liegen dann in 𝒪 und sind nicht leer, die Fakttypen stammen aus dem geschlossenen Vokabular, jeder Ausdruck ist nach § 3 typgeprüft, und die Labels der Transformationen sind Bindungen.

### `verify` nimmt jeden Baum von `derive` an (`derive_verifies`, `verify_complete`)

Erlaubt `derive` eine Operation, nimmt `verify` den beigelegten Baum gegen dieselben Eingaben an. Zusammen mit `derive_complete` ergibt das die Umkehrung von `verify_sound`: Ist eine Operation ableitbar, nimmt `verify` den Baum an, den `derive` für sie baut (`verify_complete`). Im Modell sind die Bäume von `derive` also genau so stark, wie die Regeln es verlangen. Dass `derive.ex` denselben Baum baut wie das Modell, prüft der Differenztest von `derive`. Er vergleicht den ganzen Baum.

### Mehr Fakten ändern kein `permit` und kein `deny` (`derive_permit_stable`, `derive_deny_stable`)

Kennt ein Snapshot S' jeden Fakt von S mit demselben Wert und vielleicht weitere, und stimmt er sonst mit S überein, dann bleibt ein `permit` auf S ein `permit` auf S' und ein `deny` ein `deny`. Nur ein `indeterminate` kann sich durch nachgereichte Fakten auflösen. Ein fehlender Fakt wirkt also nie wie ein stiller Standardwert (R.5.2, B.4). Der Baum und die Blocker dürfen sich dabei ändern. Für `permit` müssen beide Snapshots die Voraussetzungen von `Context` erfüllen, für `deny` braucht es keine.

### Eine Freigabe überbrückt nur, was sie überbrücken darf (`aktion_permit`, `offenlegung_permit`)

Eine Aktionsfreigabe ersetzt die Erlaubnis für genau einen Aufruf. Sie überbrückt etwa ein fehlendes Recht zur Operation oder eine Bedingung, die nicht erfüllt ist. Einiges darf sie aber nicht überbrücken (CONTRACT.md § 4.6 Schritt 2). Erlaubt der Zweig mit Aktionsfreigabe, dann ist der Vertrag des Raums gültig, und bei `store` und `transfer` trägt die Ausgabe alle Bindungen des Raums (B_W ⊆ λ(y)). Bei `store` ist außerdem belegt, wer den Speicher beobachtet (#432), und diese Beobachter liegen im Empfängerkreis von λ(y) (#417). Dazu stimmen Call-Hash, Zeitfenster, Nonce, Geltungsbereich und Autorität der Freigabe (Schritt 3). Im Modell fasst `AktionDerivable` diese Prämissen zusammen.

Eine Offenlegungsfreigabe erlaubt zusätzlich eine [Lockerung](../../../GLOSSARY.md#lockerung-und-lockerungsbefugnis): Die gespeicherte Ausgabe steht danach unter einem Ziellabel statt unter λ(y) und darf an Beobachter gehen, die λ(y) nicht zulässt. Erlaubt der Zweig mit Offenlegungsfreigabe, dann ist die Operation `store`, und die Prämissen aus § 4.9 gelten (`OffenlegungDerivable`). Ausgabeart und Ziellabel folgen aus der Zielumgebung, und jede Bindung des Ziellabels ist registriert. Für jede Bindung von λ(y), deren Empfängerkreis die Beobachter des Speichers nicht abdeckt, hält die Autorität der Freigabe die Befugnis zur Lockerung. Die Beobachter des Speichers liegen im Empfängerkreis des Ziellabels.

Anders als bei `verify_sound_rfc` verbinden wir diese Prämissen nicht mit einer Regel des RFC. Eine Aktionsfreigabe überbrückt Basis und Bedingungen der Bindungen, bei `emit` und `transfer` auch den Empfängertest (CONTRACT.md § 4.6). Für sie hat RFC 0003 keine Regel mit Formel (R.6.1), und `Step` hat einen Fall je Regel. Eine Lockerung (R.5.7) ist kein regulärer Schritt, weil A.3 nur ohne sie gilt. `Step` kennt sie deshalb nicht. Ob R.5.7 die Befugnis für jede entfernte Bindung verlangt, ist offen (#638, siehe [Was nicht bewiesen ist](#was-nicht-bewiesen-ist)).

### Eine Freigabe wirkt nur einmal (`release_single_use`, `advance_cas`, `advances_ledger_decoded`)

Erlaubt ein Freigabe-Zweig, plant er den Verbrauch der Freigabe: Ihre Nonce soll in den Offenlegungsstand eingehen. Der Ausführer schreibt den Verbrauch mit `advance` fest, bevor die Wirkung eintritt (CONTRACT.md § 2.7, B.8). Danach erlaubt dieselbe Freigabe nie wieder, weder am nächsten Stand noch an einem, den weitere Übergänge mit `advance` erreichen (`release_single_use`). Bewerben sich zwei Vorschläge um denselben Stand, schreibt `advance` höchstens einen fest. Der zweite findet die Version schon erhöht (`advance_cas`).

`stand.ex` hält die verbrauchten Nonces (`consumed`) als `Map`, das Modell als Liste. Ein Stand, den die Brücke aus einem geparsten Wert liest (Stand-Datei oder Feld eines Falls), führt jede Nonce höchstens einmal, ebenso jeder Stand, den committete `advance`-Schritte daraus erreichen. `lookup` liest `consumed` dort als endliche Abbildung, unabhängig von der Reihenfolge (`advances_ledger_decoded`). Jede Entscheidung liest `consumed` nur so. Die Ausgabe eines Stands (`Stand.toJson`) deckt der Satz nicht ab, die hält der Differenztest.

### Der Call-Hash bindet den Aufruf (`Json.canonical_injective`, `callHashInput_isSome`, `callHashInput_injective`)

An ihren Aufruf bindet eine Freigabe allein der Call-Hash, SHA-256 über die kanonische JSON-Form des Aufrufs (CONTRACT.md § 2.6). Der kanonische Encoder ist injektiv auf Werten, deren Objekte ihre Schlüssel sortiert führen (`JVal.Canon`, `Json.canonical_injective`). Für jeden Snapshot, den die Eingabeprüfung annimmt (`Snapshot.validated`, siehe `snapshotError_validated`), lässt sich der Aufruf kodieren. `callHashOf` fällt also nie auf `""` zurück (`callHashInput_isSome`). Gleiche Eingabebytes für SHA-256 bedeuten denselben Aufruf: gleicher Digest (fehlend oder vorhanden), gleiches `object_id@version`, gleiche Operation, gleicher Arbeitsraum (`callHashInput_injective`). Bewiesen ist das für das Modell. Für `call_hash/4` in Elixir hält es der Differenztest, der die kanonische Form Byte für Byte vergleicht.

### Der Parser liefert streng sortierte Schlüssel (`Json.parse_strict`, `Json.parse_canon`, `Json.parse_canonical_injective`)

Jeder Wert, den der strenge Parser aus `Json.lean` liefert, führt die Schlüssel seiner Objekte streng sortiert, also ohne Doppelte (`JVal.Strict`, `Json.parse_strict`), und damit sortiert (`JVal.Canon`, `Json.parse_canon`). Eine solche Liste stellt eine Elixir-Map eindeutig dar. Listengleichheit in Lean entspricht so `===` auf den Maps aus `JSON.parse/1`. Zwei Dokumente, die der Parser zu verschiedenen Werten liest, haben verschiedene kanonische Formen, sofern sich beide kodieren lassen: ohne Gleitkommazahl und höchstens 128 Ebenen tief (`Json.parse_canonical_injective`). Das ist die Lean-Seite der Testmethode `canonical(parse(x)) == canonical(parse(y))` aus CONTRACT.md § 6. Kein anderer Satz stützt sich bisher darauf.

### Der Parser liest die kanonische Form zurück (`Json.parse_canonical`, `Json.parse_canonical_iff`)

Der strenge Parser liest die kanonische Form (CONTRACT.md § 6) jedes Werts mit streng sortierten Schlüsseln (`JVal.Strict`) zurück: `parse (canonical v).toUTF8 = v` (`Json.parse_canonical`). Bewiesen ist das auf Byte-Ebene, also mit UTF-8 (2 bis 4 Byte nach RFC 3629), allen Escapes, die der Encoder schreibt, Zahlen, Literalen, Einrückung und Fuel. Mit `Json.parse_strict` kehrt `parse` den kanonischen Encoder auf allen Werten des Parsers um, die sich kodieren lassen (keine Gleitkommazahl, Tiefe ≤ 128). `JVal.Strict` ist dafür genau die richtige Voraussetzung (`Json.parse_canonical_iff`).

### Dem Parser geht die Fuel nicht aus (`Json.parse_noFuel`)

Auf jeder Eingabe reicht die Fuel des Parsers (`4 · Größe + 4`): `parse` antwortet nie `fuel`, sondern immer nach der strengen Grammatik des Modells (CONTRACT.md § 6), wie `JSON.parse/1`, das keine Fuel kennt (`Json.parse_noFuel`). Dass die Antworten übereinstimmen, hält der Differenztest (siehe [Was nicht bewiesen ist](#was-nicht-bewiesen-ist)).

### Der Parser liefert nur endliche Gleitkommazahlen (`Json.finiteDouble_iff`, `Json.parse_floatsOk`)

Eine Gleitkommazahl, die als Double unendlich wäre, weist der Parser ab (CONTRACT.md § 6). Er entscheidet das über eine Abkürzung nach der Stellenzahl: ab 310 Stellen abweisen, bis 308 annehmen, dazwischen rechnen. Diese Abkürzung ist genau der Vergleich von `m · 10^e` mit `overflowBound`, per Definition der Mitte zwischen größtem Double und 2^1024 (`Json.finiteDouble_iff`). Jede Gleitkommazahl, die `parse` liefert, liegt darunter (`Json.parse_floatsOk`). Dass `binary_to_float/1` genau dort kippt, ist nicht bewiesen. Das hält der Differenztest (`@overflow_cases`: Grenze und eins darunter).

### Der Parser nimmt nur gültiges UTF-8 an (`Json.parse_validUTF8`, `Json.parse_invalid_utf8`, `Json.surrogate_answers`)

`parse` nimmt nur Eingaben an, die als Ganzes gültiges UTF-8 im Sinne von Leans `ByteArray.IsValidUTF8` sind (RFC 3629, CONTRACT.md § 6): keine Überlänge, kein Surrogat, nichts über U+10FFFF, keine abgeschnittene Folge, kein loses Folgebyte, in Strings wie außerhalb (`Json.parse_validUTF8`). Die Spezifikation ist die der Lean-Bibliothek, nicht die eigene Prüfung `utf8Len`.

`invalid_utf8` meldet `parse` nur, wenn die Eingabe bis zu einer Stelle gültiges UTF-8 ist und die Folge dort die Tabelle von `utf8_seq/2` (`utf8Len`) nicht besteht (`Json.parse_invalid_utf8`). Die zusätzliche Prüfung mit `String.fromUTF8?` am Ende eines Strings, die `json.ex` nicht hat, entscheidet nie. Von Surrogat-Escapes liest der Parser nur ein hohes, dem ein tiefes folgt. Jede andere Folge ist `invalid_string`. Das rechnet der Kernel an sechs Fällen nach (`Json.surrogate_answers`).

### Der Parser meldet den Pfad eines Fehlers (`Json.parseP_fst`, `Json.parseP_ok`, `Json.parseP_error`)

`parseP` ist `parse` mit dem Pfad, den `JSON.parse/1` zu einem Fehler meldet (CONTRACT.md § 6): `$`, dazu `.key` für jeden Objekt-Eintrag, dessen Wert gerade gelesen wird, und für einen doppelten Schlüssel. Array-Elemente behalten den Pfad des Arrays, Fehler im Schlüssel selbst den des Objekts. `parseP` liefert denselben Wert und Fehlercode wie `parse` (`Json.parseP_fst`). Aussagen über Wert und Fehlercode von `parse` übertragen sich so auf `parseP` (`Json.parseP_ok`). `errorPath` ist der Pfad genau des Fehlers, den `parse` meldet (`Json.parseP_error`). Dass es der Pfad von Elixir ist, hält der Differenztest.

### SHA-256 liefert die bekannten Digests (`Sha256.known_answers`)

Das SHA-256 des Modells, mit dem die Brücke den Call-Hash rechnet (CONTRACT.md § 2.6), liefert denselben Digest wie `shasum -a 256` auf den gängigen Testnachrichten (`""`, `"abc"`, 448 und 896 Bit), an den Padding-Grenzen (55, 56 und 64 Byte), auf einer UTF-8-Nachricht und auf einem Call-Hash-Eingang in kanonischer Form über vier Blöcke (`Sha256.known_answers`). Der Kernel rechnet nach (`decide +kernel`, ohne `native_decide`). Das prüft die Implementierung auf diesen Eingaben, nicht für jede.

### Die kanonische Form ist ein Fixpunkt der Brücke (`jsonCase_canonical`)

Der JSON-Pfad der Brücke (`json-batch`) parst die Bytes, maskiert Gleitkommazahlen, kodiert kanonisch (CONTRACT.md § 6) und hasht. Auf den Bytes der kanonischen Form eines Werts mit streng sortierten Schlüsseln antwortet er mit genau diesem Text und seinem SHA-256 (`jsonCase_canonical`). Die kanonische Form ist also ein Fixpunkt. Über andere Eingaben sagt der Satz nichts.

### Die Brücke antwortet mit dem Modell (`deriveCase_decides`, `deriveCase_unsupported`, `releaseCase_decides`, `advanceCase_decides`, `verifyCase_decides`, `verifyCase_verdict`, `verifyCase_outputError`, `cliCase_verify`, `cliCase_decide`, `cliCase_decide_release`, `cliCase_advance`, `cliCase_registry_parseError`, `cliCase_registry_rejected`, `cliCase_stand_parseError`, `cliCase_validate`, `cliCase_plan`, `domainCase_rejected`, `domainCase_accepted`)

Der Differenztest vergleicht Elixir mit der Brücke, die übrigen Sätze sprechen über das Modell. Für `derive`, die Freigabe-Zweige und `advance` verbinden diese Sätze beides. Nimmt `Registry.compile/1` die Registry an und die Eingabeprüfung den Fall, im Freigabe-Zweig auch Freigabe und Stand, bei `advance` Stand und Vorschlag, dann antwortet die Brücke, ohne abzubrechen. Sie gibt aus, was `derive`, `deriveWithRelease` oder `advance` auf der eingelesenen Eingabe liefern (`deriveCase_decides`, `releaseCase_decides`, `advanceCase_decides`). Das Modell selbst kann dabei auch `unsupported` oder einen Eingabefehler liefern. Registry und Snapshot liegen im validierten Bereich, und der Aufruf lässt sich immer kodieren. `callHashOf` fällt also auch hier nie auf `""` zurück (CONTRACT.md § 2.6). Eine nicht unterstützte Operation beantwortet die Brücke wie `decide_validated?/4` mit `unsupported`, bevor sie den Snapshot prüft (`deriveCase_unsupported`).

Für `verify` gilt dasselbe. Nimmt `Registry.compile/1` die Registry an und die Eingabeprüfung Kontext und Beweisbaum (`registryError`, `contextError`, `proofError`), antwortet die Brücke ohne Abbruch mit `verifyReport` auf der eingelesenen Eingabe, auch mit dem Eingabefehler einer Ausgaberegel (`verifyCase_decides`). Ihr Urteil ist damit das von `verify` auf dieser Eingabe (`verifyCase_verdict`). Die Sätze über `verify` gelten so für das, was der Differenztest vergleicht. Fehlt eine Ausgabe-Voraussetzung (§ 4.5), meldet die Brücke den Fehler wie `check/4` vor der Prüfung des Beweisbaums, unabhängig vom Baum (`verifyCase_outputError`). Mit `verify` auf solchen Dateien endet `cliCase` mit Exit 0 genau bei `valid`, mit 1 bei `invalid` und mit 2 beim Eingabefehler einer Ausgaberegel, wie in `cli.ex` (`cliCase_verify`). CONTRACT.md § 7 widerspricht sich an dieser Stelle (#648).

Für `decide` und `advance` auf Dateien, die sich parsen lassen und die Eingabeprüfung bestehen, endet `cliCase` ebenso wie `cli.ex`. `decide` ohne Freigabe und Stand (`cliCase_decide`) und mit beiden (`cliCase_decide_release`) endet mit Exit 0 bei einer Entscheidung, mit 2 beim Eingabefehler des Modells und mit 3 bei `unsupported`, wie in CONTRACT.md § 7. `advance` endet mit 0 und dem neuen Stand oder mit 1 bei `refused` (`cliCase_advance`). § 7 widerspricht sich bei `refused` (#648). Die Ausgabe ist jeweils die von `deriveCase`, `releaseCase` oder `advanceCase`.

Von abgewiesenen Dateien gilt das für die erste in der Reihenfolge der CLI, die Registry bei `validate`, `verify` und `decide`, den Stand bei `advance`. Lässt sie sich nicht parsen, endet `cliCase` mit Exit 2, dem Code des Parsers und dem Pfad des Fehlers (`errorPath`, `cliCase_registry_parseError`, `cliCase_stand_parseError`). Lehnt `Registry.compile/1` die Registry ab, endet `cliCase` mit Exit 2 und diesem Eingabefehler, wie `load_registry/1` direkt nach dem Parsen (`cliCase_registry_rejected`).

`validate` auf einer Registry, die sich parsen lässt und `Registry.compile/1` besteht, endet mit Exit 0, `valid` und ihrer Kennung, und die Registry liegt im Wertebereich der Sätze (`Registry.compiledOk`, `cliCase_validate`). Mit `cliCase_registry_parseError` und `cliCase_registry_rejected` endet `validate` so auf jeder Registry-Datei mit Exit 0 oder 2. `plan` ist `unsupported` mit Exit 3, gleich welche Dateien anliegen (`cliCase_plan`).

Die Eingabeprüfung (CONTRACT.md § 2.1–2.3) gibt die Brücke in der Form aus, die der Differenztest aus der Antwort von Elixir ableitet (`domain_case/1`). Bei abgewiesener Registry meldet sie nur deren Fehler (`domainCase_rejected`). Sonst meldet sie, wenn Snapshot und Intent vorliegen, `registry: true`, den Kontextfehler und `snapshot: true` genau dann, wenn der Snapshot angenommen ist, sonst `null` (`domainCase_accepted`). Dass Lean dieselben Fälle annimmt und dieselben Fehler mit Code und Pfad meldet wie Elixir, hält der Differenztest.

### Jedes GO-Angebot wirkt (`catalog_aktion_effective`, `catalog_offenlegung_effective`, `release_catalog_aktion_effective`, `release_catalog_offenlegung_effective`, `release_catalog_offenlegung_grantable`, `catalog_gos`, `remedies_aktion_effective`, `remedies_offenlegung_effective`, `release_remedies_aktion_effective`, `release_remedies_offenlegung_effective`)

Lehnt der normale Zweig ab, bietet der Remedy-Katalog je Befund Fortsetzungen an, darunter ein GO, also eine Freigabe für genau diesen Aufruf (CONTRACT.md § 2.8). Ein solches Angebot darf nicht leer sein. Stellt die Person die angebotene Freigabe aus, mit frischer Nonce, für den Geltungsbereich des Stands und gültig zu seinem Zeitpunkt, erlaubt der Freigabe-Zweig. Für eine Aktionsfreigabe genügt jede Autorität aus 𝒪. Für eine Offenlegungsfreigabe muss die Autorität die Befugnis für jede Bindung halten, die die Lockerung braucht. Ein Gegenbeispiel war #631: Der Katalog bot eine Offenlegungsfreigabe an, die nicht wirken konnte.

Der Satz zur Offenlegungsfreigabe braucht eine weitere Eigenschaft geprüfter Registries (`Registry.AuthoritiesKnown`): Jede Autorität, die eine Befugnis zur Lockerung hält, steht in 𝒪. `Registry.compile/1` setzt das durch, und `komki-spec` prüft es an jedem Fall (`Registry.wellFormed_authorities`).

Lehnt ein Freigabe-Zweig ab, bietet der Katalog erneut ein GO an. Auch dieses wirkt, an jedem Stand mit dort frischer Nonce, passendem Zeitfenster und einem Beobachter als Autorität, der jede nötige Befugnis hält (`release_catalog_aktion_effective`, `release_catalog_offenlegung_effective`). Bietet der Katalog nach einer abgelehnten Offenlegungsfreigabe ein GO an, gibt es auch jemanden, der es annehmen kann: einen Beobachter, dessen Freigabe der Zweig erlaubt (`release_catalog_offenlegung_grantable`). Dieser Satz setzt 𝒪 ≠ ∅ voraus, was `validate_observers/1` in `Registry.compile/1` durchsetzt.

Diese beiden Sätze sprechen über `catalogGos`, die GO-Angebote allein. Der ganze Katalog (`catalog`) bietet für jeden Befund, den `derive` meldet, Eintrag für Eintrag dieselben GOs an (`catalog_gos`). Damit wirkt auch jedes GO, das ein Eintrag des ganzen Katalogs anbietet, nach einer Ablehnung im normalen Zweig (`remedies_aktion_effective`, `remedies_offenlegung_effective`) wie im Freigabe-Zweig (`release_remedies_aktion_effective`, `release_remedies_offenlegung_effective`).

### Der Katalog ist geordnet und lässt keinen Befund ohne Fortsetzung (`catalog_ascending`, `decodeRegistry_transformations_sorted`, `matchingTransformations_sorted`, `derive_deny_remedied`, `derive_indeterminate_remedied`, `release_remedied`)

In jedem Eintrag des Katalogs stehen die Fortsetzungen in der Ordnung aus CONTRACT.md § 2.8: Kein GO steht vor einer Fortsetzung, die keine Regel verletzt, etwa vor dem Nachreichen eines Fakts (`catalog_ascending`). Das gilt für jeden Kontext, in dem der Katalog aufgerufen wird. Die Transformationen einer Registry hält die Brücke nach Kennung sortiert (`decodeRegistry_transformations_sorted`), und der Katalog bietet die passenden in dieser Reihenfolge an (`matchingTransformations_sorted`), wie `Remedies.matching_transformations/2` (CONTRACT.md § 2.1, § 2.8).

Außerdem bekommt jeder Befund mindestens eine Fortsetzung. Jeder Blocker eines `deny` und jeder fehlende Beleg eines `indeterminate` von `derive` erhält im Katalog einen Eintrag, der nicht leer ist (`derive_deny_remedied`, `derive_indeterminate_remedied`). Für eine Ablehnung im Freigabe-Zweig gilt dasselbe (`release_remedied`). Ein nacktes `deny` ohne zulässigen nächsten Schritt gibt es also nicht (§ 2.8, APPA Theorem 5).

### Die Fortsetzungen fragen nach dem Richtigen (`derive_fakt_deny`, `derive_fakt_indeterminate`, `derive_blockers_named`, `derive_evidence_named`, `derive_transformations_listed`, `remedies_transformation`, `catalog_neuerRaum`, `neuer_raum_necessary`, `neuer_raum_recipients_necessary`)

CONTRACT.md § 2.8 sagt zu jeder Fortsetzung, was sie enthält. Diese Zusagen beweisen wir für die Befunde, die `derive` meldet.

`fakt_nachreichen` fragt nach genau dem Feld, das sein Befund nennt, und nie nach keinem (`derive_fakt_deny`, `derive_fakt_indeterminate`). Was ein Befund nennt, ist das, was § 2.8 meint (`derive_blockers_named`, `derive_evidence_named`). Bei `missing_fact` ist es ein Fakt, der im Snapshot fehlt. Bei `recipients_unproven` ist es die Beobachterliste, die nicht `true` ist. Bei `basis_right_false` ist es ein Basisfakt der Regel, der `false` ist, bei `audit_path_not_ready` genau `audit_path_ready`. Bei `binding_condition_false` ist es ein Feld der falschen Bedingung. Keines nennt der Befund nur, wenn die Bedingung unabhängig von den Fakten `false` ist.

`registrierte_transformation` listet bei `label_not_included` genau die registrierten Transformationen, deren Eingabelabels in λ(x) und deren Ausgabelabels in B_W liegen, in der Reihenfolge der Registry (`derive_transformations_listed`). Ein Objekt mit den Ausgabelabels einer angebotenen Transformation besteht die Label-Inklusion (`remedies_transformation`).

`neuer_raum` nennt die Bindungen und Empfänger, die ein passender Raum braucht: bei `admit` λ(x) als `required_bindings`, sonst keine, und ρ_Γ(c) als `required_recipients` (`catalog_neuerRaum`). Beides ist notwendig. Jeder Raum, in dem `derive` x aufnimmt, hat alle `required_bindings` (`neuer_raum_necessary`). Jeder Raum in derselben Umgebung, in dem `derive` die Operation erlaubt, lässt alle `required_recipients` unter seinem Prüflabel zu (`neuer_raum_recipients_necessary`).

### Neue Fakten ändern kein bekanntes Ergebnis (`eval_mono`)

Der Auswerter für Bedingungen kennt drei Ergebnisse: wahr, falsch und unbekannt. Unbekannt heißt, dass ein benötigter Fakt im Snapshot fehlt. Kommen Fakten hinzu, kann aus „unbekannt“ noch wahr oder falsch werden. Ein bekanntes Ergebnis bleibt, wie es ist (R.5.2, CONTRACT.md § 3). Für ein `permit` heißt das: Eine Bedingung, die schon mit unvollständigen Fakten wahr ist, bleibt wahr, welche Fakten auch hinzukommen. Mit der Informationsordnung ⊑ geschrieben: Sind f und g die Fakten zweier Snapshots und gilt f ⊑ g, dann gilt `eval f e` ⊑ `eval g e` für jede Bedingung e. `eval` ist der Auswerter.

### Mehr Bindungen, kein größerer Empfängerkreis (`recipients_antitone`, `permitted_antitone`)

Kommen zu einem Label Bindungen hinzu, wird der Empfängerkreis nie größer. Beispiel: Bindung A erlaubt Alice und Bob als Empfänger, Bindung B nur Alice. Daten unter beiden Bindungen darf nur Alice erhalten (RFC 0003 A.2).

Daraus folgt `permitted_antitone`: Ist eine Verarbeitung unter einem Label erlaubt, dann auch unter jeder Teilmenge davon. Weniger Bindungen bedeuten weniger Einschränkungen, und weniger Einschränkungen machen nichts unzulässig.

### Ohne Lockerung keine Erlaubnis für verbotene Empfänger (`no_forbidden_recipient`, `handover_within_admitted`, `enginePath_preservation`, `enginePath_handover`, `enginePath_no_forbidden`, `emit_assignment`)

Gehört ein Beobachter nicht zum Empfängerkreis von λ(x), erlauben die Regeln keine Verarbeitung, die er mitbekommt, weder von x noch von Daten, die aus x hervorgehen. Ein Beispiel: Steht x unter einer Bindung, die nur Alice als Empfängerin nennt, ist keine Verarbeitung erlaubt, die Bob mitbekommt, auch nicht die einer Zusammenfassung von x. Das gilt, solange keine [Lockerung](../../../GLOSSARY.md#lockerung-und-lockerungsbefugnis) Bindungen entfernt (Kern von A.3). Eine Lockerung ist der einzige vorgesehene Weg dazu: Sie erzeugt aus einer Ausgabe eine neue mit weniger Bindungen und braucht eine Offenlegungsfreigabe, die Ausgabeart und Ziellabel der Lockerung nennt.

Die Verarbeitungsschritte modellieren wir dabei nur über ihre Wirkung auf Labels. Wird x in einen Raum W aufgenommen und erzeugt W eine Ausgabe y, trägt y mindestens die Bindungen des Raums (λ(x) ⊆ B_W ⊆ λ(y)). Speichern und Übergabe entfernen keine Bindung. Eine Lockerung kommt in `Step` bewusst nicht vor. Die Offenlegungsfreigabe bilden wir nur als Zweig von `derive` nach, die Aktionsfreigabe ebenso. Ein Weg mit einem Schritt, den erst eine Freigabe erlaubt, fällt deshalb nicht unter `preservation` und `no_forbidden_recipient`. Auf Labels betrachtet ist ein Schritt damit genau eine Inklusion: Das Label danach enthält das Label davor (`step_iff_subset`). Der eigentliche Gehalt von A.3 steckt deshalb in der Modellierung. `Step` bildet Aufnahme, Erzeugen sowie Speichern und Übergabe je durch einen eigenen Fall ab, und keiner davon entfernt eine Bindung. Jeder Fall verlangt die ganze Regel aus R.5.4, R.5.5 oder R.5.6. Eine Übergabe führt dabei von B_W zu λ(y), denn sie trägt mindestens die Bindungen des Raums. `no_forbidden_recipient` zeigt also, dass die Regeln des RFC keinen verbotenen Empfänger zulassen, nicht aber, dass komkis Operationen diese Regeln einhalten. Für das Modell von `verify` deckt `verify_step` einen Teil davon ab: Jede Operation, die `verify` annimmt, ist ein solcher Schritt. Ob `verify.ex` ebenso urteilt, prüft der Differenztest.

`handover_within_admitted` wendet das auf zwei Bäume an, die `verify` annimmt: einen für die Aufnahme von x in W und einen für eine Speicherung oder Übergabe aus demselben Raum. Zusammen ergeben sie einen Weg von λ(x) über B_W nach λ(y). Jeder Beobachter am Ziel liegt deshalb im Empfängerkreis von λ(x). Eine Verbindung zwischen x und y verlangt der Satz nicht: Jedes Objekt, das W aufgenommen hat, begrenzt jede Übergabe aus W. Vorausgesetzt ist, dass beide Snapshots dieselben Raumbindungen B_W nennen. B_W ist fest (RFC 4.1). Das durchzusetzen ist Sache des Vermittlers, nicht von `komki_policy`.

Über beliebig viele Räume gilt dasselbe an der Engine (`enginePath_preservation`, `enginePath_handover`, `enginePath_no_forbidden`). Ein Hop besteht aus zwei Bäumen, die `verify` annimmt: einem für die Aufnahme von x in einen Raum und einem für eine Ausgabe aus demselben Raum, durch `emit`, `store` oder `transfer`. Jeder angenommene Baum ist ein Schritt des Kalküls (`verify_step`). Ein Hop ist deshalb ein Weg aus zwei Schritten, von λ(x) über B_W zum Label der Ausgabe, und eine Folge von Hops ist ein Weg des Kalküls. Entlang des Wegs gilt λ(x) ⊆ λ(y), und ein angenommenes `store` oder `transfer` am Ende erreicht nur Beobachter in R_Γ(λ(x)). `handover_within_admitted` ist der Fall mit einem Raum. Vorausgesetzt ist, was der Vermittler zusichert: Der aufnehmende Snapshot nennt λ(x), B_W bleibt im Raum fest, und ein erzeugtes Objekt trägt das Label, das sein Baum zuweist. Jede Prämisse `label_assignment` eines angenommenen `emit`-Baums weist dasselbe Label zu, B_W (`emit_assignment`). Die Sätze gelten nur für den normalen Zweig mit Beweisbaum. Eine Aktionsfreigabe entscheidet ohne Baum und überbrückt bei `emit` und `transfer` weiter `recipient_not_allowed` (#354). Steuerungswege beim Start eines Raums (R.5.3) erfassen die Sätze nicht.

### Was Freigaben heute überbrücken (`ReleaseGap.aktion_bridges_recipient`, `ReleaseGap638.offenlegung_drops_without_befugnis`, `ReleaseGap673.release_any_environment`)

Drei Fragen zu Freigaben sind offen. Was der Vertrag heute erlaubt und RFC 0003 nicht, halten drei Sätze mit konkreten Zeugen fest, deren Registry und Snapshot im validierten Bereich liegen. Wird eine Frage im Sinn des RFC entschieden und umgesetzt, bricht ihr Satz.

- Die Grenze von `enginePath_handover`: Für `emit` und `transfer` gibt es Registry und Snapshot, bei denen der normale Zweig mit `recipient_not_allowed` ablehnt und eine Aktionsfreigabe für denselben Aufruf zulässt (CONTRACT.md § 2.8, § 4.6, `ReleaseGap.aktion_bridges_recipient`). Der Beobachter liegt außerhalb von R_Γ(λ(x)). RFC 0003 A.3 (Korollar) und R.5.7 verlangen anderes, und eine Aktionsfreigabe ist nach R.6.1 keine Lockerung. Entschieden wird in #354.
- Eine Offenlegungsfreigabe entfernt beim `store` eine Bindung aus dem Label, ohne dass ihre Stelle die Befugnis hat, weil die Leser der Bindung den Speicher ohnehin abdecken (CONTRACT.md § 4.9 Schritt 6, `ReleaseGap638.offenlegung_drops_without_befugnis`). Mit der Bindung entfallen auch ihre Operationsregeln (§ 4.9 Schritt 8). Die Fixture `case_offenlegung_permit` ist schon ein solcher Fall: `web-oeffentlich-fall@1` entfällt ohne Befugnis. R.5.7 verlangt die Befugnis für jede entfernte Bindung. Entschieden wird in #638.
- Der Call-Hash bindet die Zielumgebung nicht (CONTRACT.md § 2.6, `callHashOf_environment`), und der Freigabe-Zweig liest ihn nur als Vergleich (`permits_callHash`). Im validierten Bereich lehnt der normale Zweig das `emit` in zwei Umgebungen ab (`basis_right_false`). Eine Aktionsfreigabe, gebunden an das `emit` in die eine, lässt es in beide zu (`ReleaseGap673.release_any_environment`). Beide Umgebungen sind erlaubte Empfänger, der Satz hängt also nicht an #354. R.6.2 verlangt, dass eine Freigabe ihr Ziel festlegt. Entschieden wird in #673.

### Wer ein Label sehen darf, darf jedes kleinere sehen (`isLowerSet_visible`)

V_o sind die Labels, deren Daten der Beobachter o sehen darf. Mit jedem Label enthält V_o auch jede Teilmenge davon (RFC 0003 A.5). Ein Raum, dessen Label o sehen darf, nimmt deshalb nur Objekte auf, deren Label o ebenfalls sehen darf (`MayAdmit.visible`). Umgekehrt erzeugt ein Raum, dessen Label o nicht sehen darf, keine Ausgabe, die o sehen darf (`MayEmit.visible`). Für einen Beobachter aus 𝒪 lässt sich V_o genau angeben: Es sind alle Labels aus Bindungen, deren Empfängerkreis o enthält (`visible_eq_powerset`).

## Was nicht bewiesen ist

Was das Modell nicht abdeckt:

- **Freigaben ohne Regel des RFC.** Für die Freigabe-Zweige zeigen wir die Prämissen aus CONTRACT.md § 4.6 und § 4.9, aber keine Regel aus RFC 0003 (siehe [`aktion_permit`, `offenlegung_permit`](#eine-freigabe-überbrückt-nur-was-sie-überbrücken-darf-aktion_permit-offenlegung_permit)).
- **Lockerung nach dem Vertrag.** `BerechtigtZurLockerung` folgt CONTRACT.md § 4.9 Schritt 6: Eine Befugnis braucht nur eine Bindung, deren Empfängerkreis die Beobachter des Speichers nicht abdeckt. R.5.7 verlangt sie für jede entfernte Bindung (∀ b ∈ L∖L′). Die Abweichung liegt im Vertrag, nicht im Code. Entscheiden soll das #638.
- **Vom Remedy-Katalog nur, was § 2.8 zusagt.** Bewiesen sind Wirksamkeit, Ordnung, Vollständigkeit und die Zusagen zu den Payloads: das Feld von `fakt_nachreichen`, die Liste der Transformationen und die notwendigen Bindungen und Empfänger von `neuer_raum`. Dass die Registry ihre Transformationen nach Kennung sortiert hält, besorgt die Brücke, wie `Remedies.matching_transformations/2` in Elixir. Bewiesen ist das in `decodeRegistry_transformations_sorted` und `matchingTransformations_sorted`.
- **Call-Hash als Parameter der Sätze.** Die Sätze nehmen den Hash des entschiedenen Aufrufs als Parameter und gelten für jeden Wert, also auch für `callHashOf`, den die Brücke rechnet (SHA-256 über die kanonische Form, § 2.6). Dass verschiedene Aufrufe verschiedene Hashes haben, folgt aus zwei Schritten. Verschiedene Aufrufe ergeben verschiedene Eingabebytes für SHA-256 (`callHashInput_injective`, bewiesen für das Modell, für Elixir über den Byte-Vergleich des Differenztests). Verschiedene Eingaben ergeben verschiedene Hashes. Das ist die Kollisionsresistenz von SHA-256, und beweisen lässt sie sich nicht. Die vier beschreibenden Felder einer Freigabe (`operation`, `object`, `workspace`, `content_digest`) prüft auch Elixir nur auf ihre Form. An den Aufruf bindet allein `call_hash` (#655).
- **JSON-Schicht zum Teil bewiesen.** Vom kanonischen Encoder ist bewiesen, dass er injektiv ist (`Json.canonical_injective`). Der Leser dafür (`KomkiSpec/JsonCanonical.lean`) dient nur dem Beweis. Vom Parser in `Json.lean` ist bewiesen, dass er nur Werte mit streng sortierten Schlüsseln liefert (`Json.parse_strict`) und die kanonische Form jedes solchen Werts zurückliest (`Json.parse_canonical`). Bewiesen ist damit, dass Lean-Parser und Lean-Encoder zueinander passen. Dass sie `JSON.parse/1` und `JSON.canonical/1` entsprechen, auch auf der kanonischen Form, hält der Differenztest, ebenso bei `Sha256.lean` über die festen Antworten von `Sha256.known_answers` hinaus (Längen ab 8 KiB nur dort). Dass die Fuel auf beliebiger Eingabe reicht, ist bewiesen (`Json.parse_noFuel`). Dass der Parser nur gültiges UTF-8 annimmt, ist bewiesen (`Json.parse_validUTF8`), und `invalid_utf8` meldet er nur, wenn die Eingabe bis zu einer Stelle gültig ist und die Folge dort `utf8Len` nicht besteht (`Json.parse_invalid_utf8`). Surrogat-Escapes sind an sechs Fällen nachgerechnet (`Json.surrogate_answers`). Dass Elixir überall denselben Code meldet, hält der Differenztest. Den Pfad eines Parser-Fehlers (`$.a.b`) liefert `parseP` mit (`Json.parseP_fst`, `Json.parseP_error`). Dass er dem von `JSON.parse/1` gleicht, hält der Differenztest. Gleitkommazahlen druckt der Encoder nicht. Dass der Parser nur endliche liefert, ist bewiesen (`Json.parse_floatsOk`). Den gerundeten Wert bildet das Modell nicht nach. Der Differenztest maskiert Gleitkommazahlen und hält nur, welche Zahlen angenommen werden, an der Überlaufgrenze mit `@overflow_cases`.
- **Ohne Zielarbeitsraum.** Übergibt ein Raum eine Ausgabe an einen anderen Arbeitsraum, verlangt R.5.6 zusätzlich dessen Aufnahmeregel. CONTRACT.md § 4.8 klammert das aus (#270), das Modell auch.
- **Nur einzelne Entscheidungen.** Dass der Vermittler einer Ausgabe das Label gibt, das der `emit`-Baum nennt, und dass ein späteres `store` oder `transfer` genau dieses Label im Snapshot sieht, beweisen wir nicht. Die Sätze über Wege durch mehrere Räume (`enginePath_*`) setzen es voraus. Beim Speichern und Übergeben prüft `label_preservation` aber erneut, dass λ(y) alle Bindungen des Raums enthält.
- **Die Umkehrung nur für den Baum von `derive`.** `verify_complete` sagt, dass `verify` den Baum annimmt, den `derive` baut. Über andere korrekte Bäume sagt der Satz nichts.
- **Vom Bericht von `verify` nur Leere und Bezüge.** Bewiesen ist, dass es Befunde genau dann gibt, wenn eine Prüfung fehlschlägt (`verifyReport_verdict`), und dass keiner einen fremden Code, eine fremde Bindung oder einen fremden Fakt trägt (`verifyReasons_grounded`). Welcher Befund zu welcher fehlschlagenden Prüfung gehört, welche Bindung und welchen Fakt er genau nennt, die Reihenfolge der Befunde sowie Code und Pfad der Eingabefehler hält der Differenztest. Bei `derive` bildet das Modell Blocker und fehlende Belege samt Reihenfolge nach, die Sätze sagen über sie aber nichts.
- **Die Eingabeprüfung ist nur in ihrer Nachbildung bewiesen.** Das Modell setzt voraus, was die Eingabeprüfung in Elixir durchsetzt, `Registry.compile/1` für die Registry, das Modul `Context` für Snapshot und Intent und `validate_proof/1` in `verify.ex` für den Baum: sortierte, eindeutige Mengen, Fakten vom richtigen Typ, zulässige Empfänger ⊆ 𝒪. Dass `Registry.compile/1` und `Context` nur annehmen, was die Sätze voraussetzen, ist für ihre Nachbildung in Lean bewiesen (`registryError_compiledOk`, `snapshotError_validated`). Dass die Nachbildung dem Elixir-Code entspricht, Code und Pfad jedes Fehlers eingeschlossen, hält der Differenztest. Damit bildet das Modell jeden Eingabefehler von `verify`, `derive` (auch im Freigabe-Zweig) und `advance` nach. Die Beweise über `verify` brauchen davon nur die letzte Voraussetzung, `Registry.WellFormed`, die über `derive` zusätzlich `Snapshot.WellFormed`. Die übrigen braucht das Modell, damit es urteilt wie der Elixir-Code, und das prüfen die Differenztests. Wo Elixir außerhalb des Wertebereichs mit einer Ausnahme abbräche, etwa bei einem Ausdruck außerhalb von B.4, meldet das Modell `missing_operation_rule`.
- **Intent und Snapshot gehören zusammen.** Dass Objekt, Version und Raum des Intents zum Snapshot passen, prüft `Context.ensure_coherence/2`, bevor die nachgebildeten Schritte beginnen. Die Brücke bildet das nach (`coherenceError`), der Differenztest hält es an `context.ex`. Die Sätze kennen Objekt und Raum des Intents nicht, sie sprechen über Objekt und Raum des Snapshots.
- **Keine Nichtinterferenz.** Der Satz aus A.5 besagt: Ohne Lockerung kann geschützte Information nicht verändern, was ein unberechtigter Beobachter sieht. Davon beweisen wir nur einen Baustein: V_o ist nach unten abgeschlossen.
- **Das Einlesen ist zum Teil bewiesen.** Für `deriveCase`, `releaseCase`, `advanceCase` und `verifyCase` ist bewiesen, dass sie jeden angenommenen Fall mit dem Modell beantworten (siehe „Die Brücke antwortet mit dem Modell“ unter [Was bewiesen ist](#was-bewiesen-ist)). Für `jsonCase` ist der Fixpunkt auf kanonischer Eingabe bewiesen (`jsonCase_canonical`). Dass es auf anderer Eingabe, Fehlercodes und Pfade eingeschlossen, wie Elixir antwortet, hält der Differenztest. Für `domainCase`, das die Eingabeprüfung ausgibt, ist bewiesen, dass es bei angenommener Registry `registry: true` und bei angenommenem Snapshot `snapshot: true` meldet, sonst `null`, bei abgewiesener Registry nur deren Fehler (`domainCase_accepted`, `domainCase_rejected`). Die Felder `registry` und `snapshot` prüfen im Differenztest damit nur noch, ob Lean dieselben Fälle annimmt wie Elixir. An `cliCase` gelten `cliCase_validate`, `cliCase_verify`, `cliCase_decide`, `cliCase_decide_release` und `cliCase_advance` für angenommene Dateien, `cliCase_plan` für `plan`. Von abgewiesenen Dateien ist nur die erste in der Reihenfolge der CLI bewiesen (`cliCase_registry_parseError`, `cliCase_registry_rejected`, `cliCase_stand_parseError`): Sie endet mit Exit 2 und ihrem Fehler, bevor eine weitere Datei gelesen wird. Offen sind spätere Dateien und damit die Reihenfolge der Dateien. Die hält der Differenztest. Bedienfehler, Lesefehler (`read_error`) sowie überzählige oder fehlende Dateien bildet `cliCase` nicht nach. Offen sind außerdem der Batch-Dispatch in `Main.lean`, dass abgewiesene Eingaben denselben Fehler wie Elixir melden, die Reihenfolge der Prüfungen (bewiesen ist nur, dass die Ausgabe-Voraussetzung vor dem Beweisbaum kommt, `verifyCase_outputError`) und dass die JSON-Ausgabe der Elixir-Ausgabe gleicht. Das hält der Differenztest. Dass er die Reihenfolge der Prüfungen hält, haben wir für die Engine samt `cli.ex` gemessen, an allen Paaren benachbarter Klauseln: 133 Paare in `with`-Ketten, 22 Paare von `cond`-Zweigen, 188 Paare von Klauseln derselben Funktion, 128 Paare von Armen in `case` und `with … else` und ein Paar von `fn`-Armen. Der Differenztest fängt jede Vertauschung, die das Verhalten ändert, manche über eine Annahme des Tests, etwa dass eine Fixture-Registry kompiliert (#686). Ausgenommen sind die Bedienfehler der CLI, die er nicht erzeugt. Die eine Vertauschung dort (`unknown option` gegen `unexpected argument`) fangen die Beispieltests in `cli_test.exs`. Die übrigen Vertauschungen kompilieren nicht oder sind äquivalent:
  - Ihre Muster oder Bedingungen schließen einander aus, durch Literale oder durch eine vorher geprüfte Invariante. Ein Ausdrucksobjekt hat genau einen Schlüssel, ein Freigabefenster `valid_from <= valid_until`, und jede Bindung des Prüflabels steht in der Registry.
  - Beide Zweige liefern dasselbe.
  - Ein Zweig ist im Aufrufkontext unerreichbar, oder sein Ergebnis liest niemand.
  - Sie unterscheiden sich nur im Detailtext eines Fehlers, den der Differenztest nicht vergleicht.

  Auf der Lean-Seite brechen von 127 Vertauschungen in den `if … else if`-Ketten des Modells 54 einen Beweis, 9 fängt der Differenztest, die übrigen sind ebenso äquivalent (gemessen vor der Umstellung auf Mathlib). Es gibt 263 Paare benachbarter `match`-Arme außerhalb von Beweisen. 162 davon unterscheiden sich an einer Stelle in Konstruktor oder Literal. Bei den übrigen deckt der zweite Arm den ersten ab. Vertauscht weist Lean den Build ab (`redundant alternative`). Ebenso bei den 12 Paaren in `Main.lean` und den 8 in einzeiligen Armen wie `fun | .str _ => true | _ => false`.

  `KomkiSpec/Bridge.lean` liest die Fälle mit dem strengen Parser aus `Json.lean` ins Modell ein. `cli-batch` und `json-batch` lesen damit auch die Bytes der Dateien. Gleitkommazahlen hält es von Ganzzahlen getrennt (`3.0` ist nicht `3`), auch in e-Schreibweise wie `1.0e3`, so wie `JSON.parse/1`.

## Wie Modell und Elixir-Code zusammenhängen

Damit die Beweise für komki etwas bedeuten, müssen vier Verbindungen halten. Jede kann für sich versagen, deshalb sichern wir jede eigens ab:

```mermaid
flowchart LR
  Vertrag["RFC 0003 und CONTRACT.md<br/>(Prosa)"]
  Modell["Lean-Modell<br/>KomkiSpec/"]
  Saetze["bewiesene Sätze<br/>verify_sound, derive_sound …"]
  Elixir["verify.ex, derive.ex,<br/>remedies.ex, stand.ex,<br/>json.ex, release.ex, cli.ex"]
  Vertrag ---|"① Review"| Modell
  Modell -->|"② Lean-Kernel"| Saetze
  Modell ---|"③ Differenztests"| Elixir
  Elixir -.->|"④ SYNC.sha256 meldet Änderungen"| Modell
```

1. Ob das Modell RFC 0003 und CONTRACT.md richtig wiedergibt, lässt sich nicht beweisen. Das prüft das Review.
2. Die Beweise prüft der Lean-Kernel. Was die CI dazu verlangt, steht unter [CI](#ci).
3. Den Vergleich mit `verify.ex`, `derive.ex`, `remedies.ex`, `stand.ex`, `json.ex`, `release.ex` und `cli.ex` leisten die [Differenztests](#differenztest).
4. Änderungen am Elixir-Code meldet `SYNC.sha256` (siehe [Wenn sich der Elixir-Code ändert](#wenn-sich-der-elixir-code-ändert)).

### Differenztest

Der Differenztest von `verify` scheitert, sobald `verify.ex` und das Modell, das als Programm `komki-spec` läuft, auch nur einen Fall verschieden beurteilen. Am schwersten wiegt die Abweichung „Elixir `valid`, Lean `invalid`“: Dann nimmt `verify.ex` einen Baum an, den das Modell verwirft. Das Modell nimmt nachweislich nur Bäume an, deren Operation ableitbar ist. Verwirft es einen Baum, den `verify.ex` annimmt, lässt `verify.ex` womöglich einen Baum durch, der nicht aus den Regeln folgt, wie bei den Bäumen aus dem Audit.

Weil das Modell `verify.ex` Schritt für Schritt nachbildet, können beide denselben Fehler haben, und den findet ein Differenztest nie. Dass beide einen Baum annehmen, dessen Operation nicht ableitbar ist, schließt der Beweis aus, solange das Modell RFC 0003 und CONTRACT.md treu wiedergibt und `Bridge.lean` die Eingaben richtig einliest. Verwerfen dagegen beide einen Baum, den `derive` korrekt abgeleitet hat, meldet der Differenztest von `verify` keine Abweichung. Für den Baum, den das Modell von `derive` baut, schließt `verify_complete` diesen Fall aus. Dass `derive.ex` denselben Baum baut, prüft der Differenztest von `derive` an den erzeugten Szenarien und den Beispieldaten. Außerhalb dieser Fälle bleiben Beispieltests, die einen Baum von `derive` durch `verify.ex` schicken, etwa „Kopplung A.7“ in `cli_test.exs`.

Die Fälle stammen aus zwei Quellen. Die erste sind die Beispieldaten unter `priv/fixtures`, die manipulierten Bäume aus dem Audit, fünf Bäume dreier Arten, und die Ausgabebäume der Beispieldaten auf einem Snapshot, in dem das Objekt in Quarantäne liegt oder der Digest fehlt (#628). Die zweite sind 8 000 zufällig erzeugte Szenarien aus je einer Registry, einer Operation und zwei Snapshots. Zu jedem Szenario leitet `derive` bis zu drei Bäume ab:

- aus Registry und erstem Snapshot,
- aus einem abgewandelten Snapshot: Alle Basisfakten sind wahr, ein Digest liegt vor, der Raum ist gültig, das Objekt ist nicht in Quarantäne, und sein Label passt zur Operation (bei `admit` nur Bindungen des Raums, bei `store` und `transfer` alle Bindungen des Raums),
- aus dem abgewandelten Snapshot und einer Registry, in der jede Bindung eine Regel für jede Operation hat.

Ohne die Abwandlungen gäbe es zu wenige `permit`-Bäume. Jeden Baum prüfen wir gegen die ursprüngliche Registry in mehreren Fällen:

- unverändert gegen den ersten Snapshot,
- unverändert gegen den zweiten,
- zufällig verändert gegen den ersten,
- mit Gleitkomma- statt Ganzzahl-Literalen gegen den ersten (`3.0` statt `3`, #626), sofern der Baum Ganzzahl-Literale enthält,
- bei den Ausgaben gegen den ersten Snapshot mit Objekt in Quarantäne und ohne Digest (#628),
- bei `store` und `transfer` als Baum für die jeweils andere Operation,
- mit einer einzelnen geänderten Behauptung: je Feld wie `checked_label` oder `assigned_label` in umgekehrter Reihenfolge mit einem doppelten Eintrag oder durch einen fremden Wert ersetzt.

Dazu kommt je Snapshot ein Baum, der jede Behauptung aus dem Snapshot abschreibt, auch einen falschen Fakt als `false`, wie in #480. Prüfen wir einen Baum aus den Abwandlungen gegen den ersten Snapshot und die ursprüngliche Registry, stützt er sich auf Angaben aus dem abgewandelten Snapshot oder auf Regeln, die es dort nicht gibt. Er gleicht dann den manipulierten Bäumen aus dem Audit.

Verglichen wird der ganze Bericht: das Urteil und die Befunde in ihrer Reihenfolge samt Bindung und Fakt, oder Code und Pfad jedes Eingabefehlers nach einer kompilierten Registry. Das sind die Eingabeprüfung von Intent und Snapshot, ihre Kohärenz, die Prüfung aus #628 und die Eingabeprüfung des Beweisbaums. Für sie verändert der Test die Form der Bäume zusätzlich: Schema, fremde Felder, falsche Typen, fehlende Schlüssel. Jeder Befundcode aus `verify.ex` und jeder Code dieser Eingabefehler muss dabei vorkommen. Lehnt Elixir die Eingabe aus einem anderen Grund ab, lassen wir den Fall weg, weil das Modell geprüfte Eingaben voraussetzt. Mit dem festen Seed werden aus den erzeugten Szenarien rund 83 400 Fälle verglichen, davon rund 8 000 `valid`, 50 000 `invalid` und 25 500 Eingabefehler. Der Test verlangt mindestens 150 `valid` je Operation und 200 Eingabefehler, damit jede Regel oft genug verglichen wird. Für Beispieldaten und Audit-Bäume gelten eigene Mindestzahlen (6 `valid`, 500 `invalid`, 6 Eingabefehler).

Dass der Test Fehler findet, haben wir an älteren Ständen nachgewiesen. Gegen `verify.ex` vor den Audit-Fixes (Commit `ed7c4574^`) findet er unter den Beispieldaten und Audit-Bäumen alle drei Arten manipulierter Bäume wieder. Unter den erzeugten Bäumen findet er mit dem festen Seed manipulierte Bäume wie in #479 und #480, aber keinen wie in #477. Gegen `verify.ex` vor #628 (Commit `01e01e73`) meldete er mit den Szenarien von #630 6 Abweichungen unter den Beispieldaten und 9 617 unter den erzeugten Fällen. Abweichend sind genau die Ausgabebäume mit Objekt in Quarantäne oder ohne Digest: `verify.ex` fällte dort ein Urteil, statt einen Eingabefehler zu melden. Außerdem deckte er vor #626 einen Fehler auf, den bis dahin niemand bemerkt hatte: `verify.ex` hatte im Baum `3.0` angenommen, wo die Registry `3` enthält. Seitdem verwirft `verify.ex` einen solchen Baum mit `expression_mismatch`, weil CONTRACT.md § 5 verlangt, dass der Ausdruck im Baum exakt dem aus der Registry entspricht.

Der Differenztest von `derive` vergleicht die Entscheidungen von `derive.ex` und Modell über dieselben Szenarien und die Beispieldaten. Je Szenario entscheiden beide sechsmal: über den ersten, den zweiten und den abgewandelten Snapshot, je mit der ursprünglichen Registry und mit der, in der jede Bindung eine Regel für jede Operation hat. Dazu kommt die Operation `start`, für die `derive` keinen Zweig hat. Verglichen werden Urteil, Prüflabel, Blocker samt `condition` und `recipients_outside`, fehlende Belege, der ganze Beweisbaum, `assigned_label`, `content_digest`, `unsupported` und jeder Eingabefehler mit Code und Pfad. Dafür verdirbt der Test je Welt auch ein Feld in Snapshot oder Intent und entscheidet `start` mit verdorbenem Snapshot (#644). Dazu kommt der ganze Remedy-Katalog: je Befund alle Fortsetzungen in ihrer Ordnung samt Payload (Fakt, Transformation, `required_bindings`, `required_recipients`, Call-Hash). Nicht verglichen werden nur die Echos der Eingabe. Mit dem festen Seed sind das 80 000 Entscheidungen. Der Test verlangt je Operation mindestens 150 `permit`, `deny` und `indeterminate`. Unter den Beispieldaten muss jedes der fünf Ergebnisse mindestens einmal vorkommen.

Für die Freigabe-Zweige vergleicht ein weiterer Differenztest dasselbe samt geplantem Verbrauch der Freigabe. Die Fälle sind die Beispieldaten mit Freigabe und je erzeugter Welt drei Freigaben, gültig oder mit einem oder zwei falschen Feldern: falscher Call-Hash, fremder Geltungsbereich, Zeitfenster davor oder danach, verbrauchte Nonce, unbekannte Autorität, bei Offenlegungsfreigaben passende oder falsche Ausgabeart und Ziellabel. Mit dem festen Seed sind das rund 54 000 Entscheidungen, davon rund 3 200 `permit`. Der Test verlangt je Ausgabe mindestens 100 `permit` und 100 `deny` und mindestens 20 erlaubte Offenlegungsfreigaben. Für `advance` vergleicht ein eigener Test den nächsten Stand oder den Grund der Ablehnung, auch für die Wiederholung nach einem Commit, mit dem festen Seed rund 10 000 Fälle. Die Schemaprüfungen von Freigabe, Stand und Vorschlag (`KomkiSpec/ReleaseInput.lean`) vergleicht ein eigener Test an je einer Beispieldatei mit Aktions- und Offenlegungsfreigabe. Er verdirbt jedes Feld aus seinem Katalog allein, jedes geordnete Paar, Freigabe mit Stand, Intent mit Freigabe und Stand mit Vorschlag. Verglichen werden jeweils Code und Pfad des ersten Fehlers. Den Auswerter für Bedingungen vergleicht ein weiterer Test direkt, Urteil gegen Urteil: die Grenzfälle aus `priv/fixtures/expressions/evaluate_expectations.json` und 8 000 erzeugte Ausdrücke über erzeugten Fakten.

Die Eingabeprüfung vergleicht ein eigener Test mit verdorbenen Eingaben. Je Welt verdirbt er die Registry an einer Stelle: ein fremder Leser, eine fremde Autorität, ein fremder Beobachter einer Umgebung, leere oder doppelte Leser, ein unbekanntes Ein- oder Ausgabelabel einer Transformation, leere Eingabelabels, ein in `fact_fields` umdeklarierter Basisfakt, ein Ausdruck mit unbekanntem Feld, falschem Literaltyp, Gleitkommazahl, negativer Schranke, falschem Operator für den Feldtyp oder falscher Form. Ebenso verdirbt er den Snapshot: unsortierte oder doppelte Bindungen und Labels, eine unbekannte Bindung oder Umgebung, ein Fakt mit falschem Typ, auch ein Basisfakt als String, ein `string_set` mit einem Element, das kein String ist, ein nicht deklarierter Fakt, eine fremde Klassifikation. Dazu kommen dieselben Welten unverdorben. Was `Registry.compile/1` und `Context.validate_snapshot/2` annehmen, muss `Registry.compiledOk` beziehungsweise `Snapshot.validated` bestehen: die Voraussetzungen der Sätze und Ausdrücke und Fakten vom richtigen Typ nach § 3. Damit erreicht der Auswerter seine Zweige für falsch typisierte Werte nicht. Dazu verdirbt der Test je Code und Pfad von `validate_intent/1`, `validate_snapshot/2` und `ensure_coherence/2` ein Feld von Intent oder Snapshot, auch durch Weglassen oder durch Ersetzen des ganzen Datensatzes. An einer Welt verdirbt er außerdem jedes geordnete Paar zweier solcher Felder, damit die Reihenfolge der Prüfungen zählt. Den ersten Fehler vergleicht er mit `contextError` aus `KomkiSpec/ContextInput.lean`. Für `Registry.compile/1` verdirbt der Test zusätzlich eine Welt so, dass jeder Fehlercode auf jeder Ebene vorkommt (Soll-Liste `@registry_errors` im Test), an einer Welt auch jedes geordnete Paar. Den ersten Fehler vergleicht er mit `registryError` aus `KomkiSpec/RegistryInput.lean`. Mit dem festen Seed vergleicht der Test der Eingabeprüfung 16 075 Fälle. In 2 430 davon nimmt Elixir Registry und Snapshot an.

Die JSON-Schicht vergleicht ein weiterer Test Byte für Byte. Die Fälle sind die Beispieldaten, Randfälle der Grammatik und von UTF-8, Verschachtelung um die Tiefengrenze des Encoders (#473) und 8 000 erzeugte Dokumente mit wechselndem Leerraum und wechselnden Escapes, von denen vier von fünf um ein Byte verändert oder abgeschnitten sind. Dazu kommen die Überlaufgrenze der Gleitkommazahlen und je Klasse von UTF-8-Leitbytes eine gültige und eine kaputte Folge. Verglichen werden Fehlercode und Pfad von `JSON.parse/1` oder die kanonische Form samt SHA-256. Gleitkommazahlen liest das Modell, vergleicht sie aber nur als Marker, weil es `Float.to_string/1` nicht nachbildet. Den Call-Hash rechnet die Brücke selbst (`callHashOf`). So vergleicht jede Entscheidung und jeder Katalog, die ihn nennen, ihn mit `Release.call_hash/4`.

Die Kommandozeile `komki-policy` vergleicht ein weiterer Test auf den Bytes der Dateien. `validate`, `decide` (auch mit `--release` und `--stand`), `verify` und `advance` laufen über `CLI.run/1` auf Dateien aus den Welten der übrigen Tests, `plan` mit und ohne Datei. Jeder vierte Fall hat ein verändertes Byte in einer Datei. Jeder achte hat ab einer wechselnden Datei in jeder Datei einen eigenen Parserfehler. Dazu kommt `decide` mit unbekannter Umgebung, mit und ohne Freigabe, für die eigene Operation und für `start`, und ohne Freigabe `start` mit einem Snapshot ohne `object`, den nur die vorgezogene Prüfung auf `unsupported` in `decide_validated?/4` beantwortet (#644). Das Modell liest dieselben Bytes mit dem strengen Parser in der Reihenfolge der CLI und entscheidet. Verglichen werden der Exit-Code (§ 7), Fehlercode und Pfad des Parsers und die Felder der Ausgabe, die das Modell kennt: die Entscheidung ohne die Echos der Eingabe, der Bericht von `verify`, `result` bei `unsupported` und `refused`, der neue Stand. Bedienfehler, Lesefehler und Exit 4 deckt nur `cli_test.exs` ab.

Ein letzter Test prüft in Elixir, was `catalog_*_effective` und `release_catalog_*_effective` für das Modell beweisen: Aus jedem GO-Angebot für den exakten Aufruf, nach einer Ablehnung im normalen wie im Freigabe-Zweig, entsteht eine Freigabe mit frischer Nonce, und der Freigabe-Zweig muss sie erlauben. Mit dem festen Seed sind das nach einer Ablehnung im normalen Zweig 11 664 Angebote einer Aktionsfreigabe und 41 einer Offenlegungsfreigabe, nach einer Ablehnung im Freigabe-Zweig 5 683 und 50.

## Ausführen

Lokal laufen dieselben Prüfungen wie in der CI. Einmalig elan installieren, die Versionsverwaltung von Lean. Mit Lean kommt `lake`, das Build-Werkzeug von Lean, vergleichbar mit `mix`. Wie die Installation geht und welche Umgebung jede neue Shell vor `lake` braucht, steht in [docs/prerequisites.md](../../../docs/prerequisites.md#lean-4-und-elan). Danach:

1. Im Verzeichnis `apps/komki_policy/lean` das Modell bauen und die Beweise prüfen:

   ```bash
   lake exe cache get  # einmal je Checkout: holt die vorgebauten Mathlib-Dateien
   lake build          # prüft die Beweise und baut komki-spec, das die Differenztests brauchen
   ./check-axioms.sh   # zeigt, auf welchen Axiomen die Hauptsätze beruhen
   ```

   Ohne `lake exe cache get` baut Lake Mathlib aus den Quellen. Platzbedarf und wie mehrere Worktrees die Mathlib-Dateien teilen, steht in [docs/prerequisites.md](../../../docs/prerequisites.md#lean-4-und-elan).

2. Im Verzeichnis `apps/komki_policy` die Differenztests starten, in einem frischen Checkout vorher `mix deps.get`. Der reguläre `mix test` führt sie nicht aus.

   ```bash
   mix test --only lean_spec
   KOMKI_SPEC_SEED=42 KOMKI_SPEC_RUNS=20000 mix test --only lean_spec   # anderer Seed, mehr Szenarien
   KOMKI_SPEC_BIN=<pfad> mix test --only lean_spec                      # anderes komki-spec
   ```

   Die Mindestzahlen gelten unabhängig von `KOMKI_SPEC_RUNS`. Mit 500 Szenarien etwa entstehen nur 112 gültige `admit`-Bäume, und der Differenztest von `verify` scheitert.

3. Meldet ein Differenztest Abweichungen, die Fälle einzeln prüfen. Der Test schreibt sie als JSONL-Datei ins Temp-Verzeichnis. Die Fehlermeldung nennt den Pfad und für die ersten fünf Fälle beide Urteile. Die Datei im Verzeichnis `apps/komki_policy/lean` an `komki-spec` übergeben:

   ```bash
   .lake/build/bin/komki-spec verify-batch <datei>
   ```

   Das Programm gibt je Fall eine Zeile aus: `<id>` und den Bericht des Modells als JSON, mit Befunden und Ergebnis oder als `{"input_error": …}`. Bei einer Eingabe, die das Modell nicht einlesen kann oder die außerhalb des Wertebereichs liegt, lautet sie `<id> error <grund>`. Abweichungen von `derive` spielt `komki-spec derive-batch <datei>` nach, die der Freigabe-Zweige `release-batch`, die von `advance` `advance-batch`, die des Auswerters `eval-batch`, die der Eingabeprüfung `domain-batch`, die der JSON-Schicht `json-batch` und die der Kommandozeile `cli-batch`. Sie geben je Fall das Ergebnis des Modells als JSON aus, `derive-batch` in der Form von `Derive.decide/3` samt Remedies (Felder `gos` und `remedies`). Eine Zeile, die kein JSON ist, erscheint als `? error <grund>`. `<id>` ist die Fallnummer aus der Fehlermeldung. Die Datei enthält alle abweichenden Fälle, aber nur ihre Eingaben. Das Urteil von `verify.ex` zu einem Fall liefert das Escript `komki-policy verify` (siehe [README von komki_policy](../README.md)). Es erwartet die Felder `registry`, `snapshot`, `intent` und `proof` der Zeile als einzelne Dateien. Für Fall 7 geht das im Verzeichnis `apps/komki_policy` etwa so. Die Zeile lesen wir mit Elixir, damit Gleitkommazahlen wie `3.0` erhalten bleiben (#626):

   ```bash
   mix escript.build                     # erzeugt ./komki-policy
   d=$(mktemp -d)
   elixir -e '
     [datei, id, d] = System.argv()
     fall = datei |> File.stream!() |> Enum.map(&JSON.decode!/1) |> Enum.find(&(&1["id"] == String.to_integer(id)))
     for k <- ~w(registry snapshot intent proof), do: File.write!(Path.join(d, k <> ".json"), JSON.encode!(fall[k]))
   ' <datei> 7 "$d"
   ./komki-policy verify --registry "$d/registry.json" --snapshot "$d/snapshot.json" \
                         --intent "$d/intent.json" --proof "$d/proof.json"
   ```

   Eine Abweichung „Elixir `valid`, Lean `invalid`“ ist ein möglicher Sicherheitsbefund und gehört mit ihrer Zeile in ein Ticket. Bei der Gegenrichtung „Elixir `invalid`, Lean `valid`“ verwirft `verify.ex` einen Baum, den das Modell annimmt. Dann blockiert `verify.ex` eine erlaubte Operation, oder Modell und `Bridge.lean` bilden `verify.ex` nicht treu nach. Auch sie gehört ins Ticket, ebenso eine Abweichung bei einem Eingabefehler und ein Fall, für den `komki-spec` `error` meldet.

## CI

Der Workflow `Lean` (`.github/workflows/lean.yml`) läuft bei Änderungen unter `apps/komki_policy/`, an `apps/workspace.lock` und `.tool-versions` sowie am Workflow selbst:

1. `lake exe cache get` holt die vorgebauten Mathlib-Dateien. Toolchain und Pakete liegen im Actions-Cache, solange sich `lean-toolchain` und `lake-manifest.json` nicht ändern.
2. `lake build` prüft alle Beweise, mit denselben Einstellungen wie lokal.
3. `./check-axioms.sh` zeigt für jeden Hauptsatz aus [Was bewiesen ist](#was-bewiesen-ist), auf welchen Axiomen er beruht. Zugelassen sind nur Leans drei Standardaxiome, auf denen auch die Standardbibliothek aufbaut: `propext`, `Quot.sound` und `Classical.choice`. Ein `sorry` erscheint dort als `sorryAx`, ein eigenes `axiom` unter seinem Namen. Beides macht den Schritt rot, ebenso ein Hauptsatz, der in der Ausgabe fehlt. Ein eigenes `axiom`, auf dem kein Hauptsatz beruht, fällt hier nicht auf. Es stützt dann aber auch keinen der Sätze. Wie ein neuer Hauptsatz in diese Prüfung kommt, steht unter [Wenn ein Hauptsatz dazukommt](#wenn-ein-hauptsatz-dazukommt).
4. `mix test --only lean_spec` führt die Differenztests aus.

Die Prüfsummen in `SYNC.sha256` prüft der reguläre `mix test` im Workflow `CI`. Dafür braucht es kein Lean.

## Wenn sich der Elixir-Code ändert

Das Modell bildet zwölf Elixir-Module nach. `SYNC.sha256` hält ihre Prüfsummen von dem Stand fest, gegen den wir das Modell zuletzt geprüft haben. Ändert sich eines der Module, scheitert `lean_sync_test.exs` im regulären `mix test`. Die Prüfsummen zeigen nur, dass sich etwas geändert hat, nicht, ob das Modell danach noch stimmt.

Die Module und ihre Gegenstücke im Modell:

| Elixir-Modul | Gegenstück im Lean-Modell |
|---|---|
| `derive.ex` | `KomkiSpec/Derive.lean` (normaler Zweig), `KomkiSpec/Release.lean` (Freigabe-Zweige), `callPayload` in `KomkiSpec/CallHash.lean` (`output_call_hash/2`, fehlender Digest als `null`) |
| `remedies.ex` | `catalogGos` in `KomkiSpec/Release.lean` (GO-Angebote), `catalog` in `KomkiSpec/Remedies.lean` |
| `stand.ex` | `advance` in `KomkiSpec/Release.lean`, `standError` und `proposalError` in `KomkiSpec/ReleaseInput.lean` |
| `verify.ex` | `KomkiSpec/Verify.lean` (Urteil), `KomkiSpec/VerifyReasons.lean` (Befunde), `KomkiSpec/ProofInput.lean` (Eingabeprüfung des Beweisbaums) |
| `validations.ex` | `firstUnknown` in `KomkiSpec/ProofInput.lean` (`closed_fields/3`: das erste unbekannte Feld in Sortierreihenfolge), `kebabJ`, `objectRefJ` und `strIn knownOperations` in `KomkiSpec/ContextInput.lean` (`require_kebab/2`, `require_object_ref/2`, `require_operation/2`), `schemaError`, `closedError`, `hex64`, `natJ` und `intJ` in `KomkiSpec/ReleaseInput.lean` (`require_schema/3`, `closed_fields/3`, `require_hex64/3`, `require_nonneg_integer/3`, `require_integer/3`) |
| `evaluator.ex` | `KomkiSpec/Evaluator.lean` |
| `calculus.ex` | `allowedRecipients` in `KomkiSpec/Verify.lean`, `lockerungsbeduerftig` und `lockerungsbefugte` in `KomkiSpec/Release.lean` |
| `registry.ex` | `KomkiSpec/RegistryInput.lean` (`registryError`, Fehler von `compile/1` mit Code und Pfad), `kebab` in `KomkiSpec/ContextInput.lean` (`kebab_id?/1`), `refId` und `outputKinds` in `KomkiSpec/ReleaseInput.lean` (`reference_id?/1`, `output_kinds/0`), Sortierung in `KomkiSpec/Bridge.lean`, `Registry.WellFormed` in `KomkiSpec/Model.lean`, `Registry.AuthoritiesKnown` in `KomkiSpec/Release.lean`, `Expr.ofJVal` in `KomkiSpec/Evaluator.lean`, `Registry.compiledOk` und `Expr.typed` in `KomkiSpec/Input.lean` |
| `cli.ex` | `cliFiles` und `cliCase` in `KomkiSpec/Bridge.lean` (Lesereihenfolge der Dateien, Exit-Codes) |
| `json.ex` | `KomkiSpec/Json.lean` (Parser, kanonischer Encoder), `KomkiSpec/JsonPath.lean` (Pfad eines Parser-Fehlers) |
| `release.ex` | `callPayload` und `callHashInput` in `KomkiSpec/CallHash.lean` (`call_hash/4`), SHA-256 in `KomkiSpec/Sha256.lean`, `releaseError` in `KomkiSpec/ReleaseInput.lean` |
| `context.ex` | `KomkiSpec/ContextInput.lean` (Eingabeprüfung von Intent und Snapshot, Kohärenz), `KomkiSpec/Model.lean` und `KomkiSpec/Domain.lean` (Wertebereich nach der Eingabeprüfung), `Snapshot.validated` in `KomkiSpec/Input.lean`, `outputInputOk` in `KomkiSpec/Verify.lean` (#628) |

Wer eines dieser Module ändert:

1. das Gegenstück aus der Tabelle gegen die Änderung prüfen und bei Bedarf anpassen,
2. in `apps/komki_policy/lean` `lake build` und `./check-axioms.sh` laufen lassen,
3. in `apps/komki_policy` `mix test --only lean_spec` laufen lassen,
4. ebenda die Prüfsummen erneuern:

   ```bash
   shasum -a 256 lib/komki_policy/{calculus,cli,context,derive,evaluator,json,registry,release,remedies,stand,validations,verify}.ex > lean/SYNC.sha256
   ```

Ohne lokales Lean laufen die Schritte 2 und 3 im Workflow `Lean` des PR (siehe [docs/prerequisites.md](../../../docs/prerequisites.md#lean-4-und-elan)). Scheitert dort ein Beweis, nennt das Log Datei und Zeile. Wer ihn nicht selbst anpassen kann, erneuert die Prüfsummen nicht, damit `lean_sync_test.exs` rot bleibt, und hält im Ticket fest, welcher Beweis nach welcher Änderung scheitert.

Die festen Tabellen aus `derive.ex` (Prämissen je Regel, Regelzweige, Ausgabe- und Übergaberegeln) gleicht außerdem ein Test in `lean_spec_test.exs` direkt mit `komki-spec constants` ab. Derselbe Test prüft, dass `Derive.checked_label/3` das Prüflabel liefert, das das Modell annimmt: B_W für `admit` und `emit`, λ(y) für `store` und `transfer`. Die Tabellen der Freigabe-Zweige (`zielAusgabeart`, `ausgabeartZiellabel`, die Listen der Befund-Codes) gleicht er nicht ab. Ihr Verhalten prüfen die Differenztests.

## Wenn ein Hauptsatz dazukommt

Ein neuer Hauptsatz kommt erst in die Axiom-Prüfung, wenn `Axioms.lean` ihn ausgibt. Vorher prüft die CI seine Axiome nicht, und nichts wird rot. Steht sein Name außerdem in `check-axioms.sh`, fällt er später nicht unbemerkt heraus:

1. den Satz in `KomkiSpec/` beweisen und unter [Was bewiesen ist](#was-bewiesen-ist) in Worten beschreiben, bei einer neuen Datei diese in `KomkiSpec.lean` importieren,
2. in `Axioms.lean` die Zeile `#print axioms <name>` ergänzen,
3. den Namen in die Liste in `check-axioms.sh` eintragen,
4. in `apps/komki_policy/lean` `lake build` und `./check-axioms.sh` laufen lassen.

## Lizenzen

Lean 4: Apache-2.0. elan: Apache-2.0 und MIT (`LICENSE-APACHE`, `LICENSE-MIT`). Beide Angaben haben wir am 23.11.2026 über die GitHub-API geprüft. Mathlib und sieben der acht Pakete, die sie mitbringt, stehen unter Apache-2.0, das Paket `Cli` unter MIT. Das haben wir am 5.12.2026 an den `LICENSE`-Dateien der Pakete geprüft. Mathlib nutzen nur der Kalkül und die Beweise, `komki-spec` importiert sie nicht.
