# Formales Modell von `verify` in Lean

Wir definieren in diesem Verzeichnis ein formales Modell von `verify` in Lean 4. `verify` ist der Teil von `komki_policy`, der Beweisbäume nachrechnet: Ein `permit`, das allein aus den Regeln folgt, trägt einen Baum aus den Prämissen, auf die es sich stützt. Bisher umfasst das Modell den Regelzweig `admit`, also die Entscheidung, ob ein Objekt in einen Arbeitsraum aufgenommen werden darf. Die Zweige `emit`, `store` und `transfer` folgen im selben Ticket (#625).

Die Registry enthält die geltenden Regeln, der Snapshot die Fakten der Situation. Für das Modell beweisen wir: Nimmt es einen Beweisbaum an, dann folgt die behauptete Entscheidung tatsächlich aus Registry und Snapshot. Ein manipulierter Beweisbaum kann also kein `permit` durchsetzen, das die Regeln nicht hergeben. Der Beweis gilt für das Modell, nicht für den Elixir-Code. Ob `verify.ex` genauso urteilt, prüft ein Differenztest mit vielen, aber nicht allen Eingaben.

Das Modell gehört nicht zur Anwendung. Wir verwenden es nur in der Entwicklung und in der CI; wer komki benutzt, braucht kein Lean.

## Wozu

`komki_policy` trennt zwei Aufgaben:

- `derive` entscheidet, ob eine Operation erlaubt ist, und liefert zu jedem solchen `permit` den Beweisbaum. Ein `permit` durch eine Aktions- oder Offenlegungsfreigabe trägt keinen (CONTRACT.md § 2.4).
- `verify` prüft so einen Baum unabhängig von `derive`. Der Intent nennt die beantragte Operation; `verify` rechnet jede Prämisse aus Registry, Snapshot und Intent nach, statt sie aus dem Baum zu übernehmen. CONTRACT.md § 5 nennt `verify` deshalb Ableitungsprüfer.

Nimmt `verify` einen manipulierten Baum an, kommt eine Entscheidung durch, die die Regeln nicht decken. Ein Audit fand drei Arten solcher Bäume, die der damalige Elixir-Prüfer annahm (#477, #479, #480). In einem prüfte die Prämisse `has_operation_right` in Wahrheit den Fakt `has_object_access_right`, der wahr war (#479). Tests mit Beispielbäumen decken nur die Fälle ab, an die jemand gedacht hat. Ein Beweis gilt für jeden Baum, solange die Voraussetzungen des Modells erfüllt sind.

## Was Lean ist

Lean ist eine funktionale Programmiersprache und zugleich ein Beweisassistent. Wir schreiben darin Funktionen und Sätze über diese Funktionen, etwa „liefert `verify` `valid`, dann ist `admit` ableitbar“. Aus dem Beweis, den wir schreiben, erzeugt Lean einen formalen Beweisterm, eine maschinell prüfbare Fassung des Beweises, und den prüft der Lean-Kernel. Vertrauen müssen wir nur diesem kleinen, bewusst einfach gehaltenen Programmteil, nicht dem Beweistext.

Zwei Wege, einen Satz ohne Beweis durchzubringen, schließen wir aus. Das Schlüsselwort `sorry` steht anstelle eines Beweises, ähnlich einem TODO; Lean nimmt den Satz dann hin und warnt nur. Unser Build behandelt jede Warnung als Fehler, lokal wie in der CI, ein `sorry` lässt ihn also scheitern. Mit `axiom` lässt sich eine beliebige Aussage als wahr annehmen. Dagegen prüft `check-axioms.sh`, dass die Hauptsätze nur auf Leans Standardaxiomen beruhen; was das genau abdeckt, steht unter [CI](#ci).

## Was modelliert ist

`KomkiSpec/Verify.lean` bildet `Verify.check/4` aus `lib/komki_policy/verify.ex` Schritt für Schritt nach, für Bäume des Regelzweigs `admit`. Für Bäume der übrigen Zweige antwortet das Modell vorerst mit `out_of_scope`.

Die Dateien und was sie enthalten:

| Datei | Inhalt |
|---|---|
| `KomkiSpec/JVal.lean` | JSON-Werte, wie `verify.ex` sie vergleicht |
| `KomkiSpec/Model.lean` | Registry, Snapshot, Intent und Beweisbaum nach der Eingabeprüfung |
| `KomkiSpec/Evaluator.lean` | der dreiwertige Auswerter für Bedingungen (CONTRACT.md § 3) |
| `KomkiSpec/Calculus.lean` | Empfängerkreise und „Erlaubt“ aus RFC 0003 R.5.1 und R.5.2, dazu die Sätze zu A.2 und A.3 |
| `KomkiSpec/Verify.lean` | `verify` für `admit` |
| `KomkiSpec/Soundness.lean` | der Beweis, dass `verify` nur ableitbare Entscheidungen annimmt |
| `KomkiSpec/Bridge.lean` | liest die JSON-Eingaben ins Modell ein (unbewiesen) |
| `Main.lean` | das Programm `komki-spec`, das der Differenztest aufruft |
| `Axioms.lean`, `check-axioms.sh` | Axiom-Prüfung der Hauptsätze |
| `SYNC.sha256` | Prüfsummen der nachgebildeten Elixir-Module |

Sätze und Kommentare verwenden die Schreibweise aus RFC 0003:

| Zeichen | Bedeutung |
|---|---|
| Γ | der geltende Regelstand: Bindungen, Beobachter und Umgebungen, wie die Registry sie enthält |
| λ(x) | das Label des Objekts x, also die Bindungen, unter denen x steht; eine Bindung ist eine Regel, die zulässige Empfänger (`readers`) und Bedingungen nennt |
| B_W | die Bindungen des Arbeitsraums W; ein Objekt darf nur hinein, wenn sein Label darin liegt |
| R_Γ(L) | der Empfängerkreis des Labels L: wer Daten erhalten darf, die unter allen Bindungen in L stehen, also die Schnittmenge der zulässigen Empfänger dieser Bindungen |
| 𝒪 | alle Beobachter, die die Registry kennt; zugleich der Empfängerkreis des leeren Labels |
| ρ_Γ(c) | die Beobachter einer Verarbeitung c, also wer sie mitbekommen kann; bei `admit` die Beobachter der Umgebung, in der der Raum läuft, etwa Betreiber, Logs und Backups |
| Erlaubt_Γ(c, L) | die Verarbeitung c ist unter allen Bindungen in L erlaubt: Die Grundlage stimmt (Objekt eingeordnet, Raum gültig, Basisfakten wie das Recht zur Operation wahr, Umgebung bekannt), ρ_Γ(c) ⊆ R_Γ(L), und die Bedingung jeder Bindung ist erfüllt (R.5.2) |

## Was bewiesen ist

### Was `verify` annimmt, ist ableitbar (`verify_sound`)

Liefert `verify` für einen Baum `valid`, dann ist `admit` allein aus Registry und Snapshot ableitbar, im Sinne von CONTRACT.md § 4.3. Was der Baum behauptet, spielt dafür keine Rolle.

Der Satz setzt eine Registry voraus, wie `Registry.compile/1` sie liefert; im Modell heißt diese Voraussetzung `Registry.WellFormed`: Alle zulässigen Empfänger einer Bindung stehen auch in 𝒪. `Registry.compile/1` setzt das durch und lehnt eine Registry mit unbekanntem Empfänger ab (`unknown_observer`).

### Daraus folgt die Aufnahmeregel des RFC (`verify_sound_rfc`)

Aus `verify_sound` folgt die Aufnahmeregel aus RFC 0003 R.5.4: Das Label des Objekts liegt in den Bindungen des Raums (λ(x) ⊆ B_W), und die Aufnahme ist unter allen Raumbindungen erlaubt. Damit verbinden wir den Vertrag (CONTRACT.md § 4.3) mit der Formel des RFC; den Zwischenschritt leistet `admitDerivable_permitted`.

### Neue Fakten ändern kein bekanntes Ergebnis (`eval_mono`)

Der Auswerter für Bedingungen kennt drei Ergebnisse: wahr, falsch und unbekannt. Unbekannt heißt, dass ein benötigter Fakt im Snapshot fehlt. Kommen Fakten hinzu, kann aus „unbekannt“ noch wahr oder falsch werden; ein bekanntes Ergebnis bleibt, wie es ist (R.5.2, CONTRACT.md § 3). Für ein `permit` heißt das: Eine Bedingung, die schon mit unvollständigen Fakten wahr ist, bleibt wahr, welche Fakten auch hinzukommen.

### Mehr Bindungen, kein größerer Empfängerkreis (`recipients_antitone`, `permitted_antitone`)

Kommen zu einem Label Bindungen hinzu, wird der Empfängerkreis nie größer. Beispiel: Bindung A erlaubt Alice und Bob als Empfänger, Bindung B nur Alice. Daten unter beiden Bindungen darf nur Alice erhalten (RFC 0003 A.2).

Daraus folgt `permitted_antitone`: Ist eine Verarbeitung unter einem Label erlaubt, dann auch unter jeder Teilmenge davon. Weniger Bindungen bedeuten weniger Einschränkungen, und weniger Einschränkungen machen nichts unzulässig.

### Ohne Lockerung kein verbotener Empfänger (`no_forbidden_recipient`)

Gehört ein Beobachter nicht zum Empfängerkreis von λ(x), erreicht ihn ohne Lockerung nichts, was aus x hervorgeht (Kern von A.3). Eine Lockerung ist der einzige vorgesehene Weg, Bindungen zu entfernen: Sie erzeugt aus einer Ausgabe eine neue mit weniger Bindungen und braucht eine Offenlegungsfreigabe, eine Freigabe, die Ausgabeart und Ziellabel der Lockerung nennt ([Glossar](../../../GLOSSARY.md#lockerung-und-lockerungsbefugnis)).

Die Verarbeitungsschritte modellieren wir dabei nur über ihre Wirkung auf Labels. Wird x in einen Raum W aufgenommen und erzeugt W eine Ausgabe y, trägt y mindestens die Bindungen des Raums (λ(x) ⊆ B_W ⊆ λ(y)); Speichern und Übergabe entfernen keine Bindung. Eine Lockerung kommt im Modell bewusst nicht vor. Der Satz zeigt also, dass die Regeln des RFC keinen verbotenen Empfänger zulassen, nicht aber, dass komkis Operationen diese Regeln einhalten. Einen Teil davon deckt `verify_sound_rfc` ab: `verify` nimmt nur Bäume an, die die Aufnahmeregel erfüllen.

## Wie Modell und Elixir-Code zusammenhängen

Damit die Beweise für komki etwas bedeuten, müssen vier Verbindungen halten, und jede kann für sich versagen. Ein korrekt bewiesenes Modell kann den Vertrag falsch wiedergeben, ein vertragstreues Modell kann anders urteilen als `verify.ex`, und eine geprüfte Übereinstimmung geht verloren, wenn sich der Elixir-Code später ändert. Deshalb sichern wir jede Verbindung eigens ab:

```mermaid
flowchart LR
  Vertrag["RFC 0003 und CONTRACT.md<br/>(Prosa)"]
  Modell["Lean-Modell<br/>KomkiSpec/"]
  Saetze["bewiesene Sätze<br/>verify_sound …"]
  Elixir["verify.ex"]
  Vertrag ---|"① Review"| Modell
  Modell -->|"② Lean-Kernel"| Saetze
  Modell ---|"③ Differenztest"| Elixir
  Elixir -.->|"④ SYNC.sha256 meldet Änderungen"| Modell
```

1. Ob das Modell RFC 0003 und CONTRACT.md richtig wiedergibt, lässt sich nicht beweisen. Das prüft das Review.
2. Der Lean-Kernel prüft die Beweise; die CI stellt sicher, dass keiner offen ist und keiner auf eigenen Axiomen beruht.
3. Der [Differenztest](#differenztest) legt Modell und `verify.ex` dieselben Fälle vor.
4. Die Prüfsummen in `SYNC.sha256` melden, dass sich ein nachgebildetes Elixir-Modul geändert hat (siehe [Wenn sich der Elixir-Code ändert](#wenn-sich-der-elixir-code-ändert)).

### Differenztest

Ein Differenztest (differential testing) legt zwei Implementierungen derselben Aufgabe dieselben Eingaben vor und vergleicht ihre Ergebnisse. Bei uns sind das `Verify.check/4` und der Lean-Prüfer `komki-spec`. Einen Fehler, den beide teilen, findet ein Differenztest nie, und weil das Modell `verify.ex` Schritt für Schritt nachbildet, ist ein gemeinsamer Fehler möglich. Gegen ihn sichert der Beweis, soweit das Modell den Vertrag treu wiedergibt. Weicht auch nur ein Urteil ab, scheitert der Test. Am schwersten wiegt die Abweichung „Elixir `valid`, Lean `invalid`“: Dann nimmt `verify.ex` einen Baum an, den das bewiesene Modell verwirft, wie bei den Bäumen aus dem Audit.

Die Fälle stammen aus zwei Quellen:

- den Beispieldaten unter `priv/fixtures` und den manipulierten Bäumen aus dem Audit, fünf Bäumen dreier Arten;
- 8 000 zufällig erzeugten Szenarien aus je einer Registry und zwei Snapshots. Zu jedem Szenario erzeugt `derive` Beweisbäume, auch nach Anpassungen an Snapshot und Registry, damit genug `permit`-Bäume entstehen. Jeden Baum prüfen wir gegen die ursprüngliche Registry in bis zu vier Fassungen: gegen den ersten Snapshot des Szenarios, gegen den zweiten, zufällig verändert und mit Gleitkomma- statt Ganzzahl-Literalen (`3.0` statt `3`, #626). Bäume aus einer angepassten Situation treffen so auf Fakten, die sie nicht hergeben, wie die Angriffe aus dem Audit.

Verglichen werden nur Fälle, in denen Elixir ein Urteil fällt. Lehnt Elixir die Eingabe als fehlerhaft ab, lassen wir den Fall weg, weil das Modell geprüfte Eingaben voraussetzt. Mit dem festen Seed bleiben rund 12 000 verglichene Fälle. Der Test verlangt darunter mindestens 600 `valid` und 7 000 `invalid`, damit er nicht nur Ablehnungen vergleicht.

Dass der Test Fehler findet, haben wir an älteren Ständen nachgewiesen. Gegen den Elixir-Prüfer vor den Audit-Fixes (Commit `ed7c4574^`) findet er Angriffe derselben drei Arten wieder, auch unter den erzeugten Bäumen. Vor #626 fand er außerdem eine bis dahin unbekannte Abweichung: `verify.ex` hatte im Baum `3.0` akzeptiert, wo die Registry `3` enthält. Seitdem verwirft `verify.ex` einen solchen Baum mit `expression_mismatch`, weil der Vertrag strukturelle Gleichheit verlangt (CONTRACT.md § 5).

## Ausführen

Einmalig elan installieren, die Versionsverwaltung von Lean (siehe [docs/prerequisites.md](../../../docs/prerequisites.md#lean-4-und-elan)). Danach:

1. Im Verzeichnis `apps/komki_policy/lean` das Modell bauen und die Beweise prüfen:

   ```bash
   lake build          # prüft die Beweise und baut komki-spec, das der Differenztest braucht
   ./check-axioms.sh   # zeigt, auf welchen Axiomen die Hauptsätze beruhen
   ```

2. Im Verzeichnis `apps/komki_policy` den Differenztest starten:

   ```bash
   mix test --only lean_spec
   KOMKI_SPEC_SEED=42 KOMKI_SPEC_RUNS=20000 mix test --only lean_spec   # anderer Seed, mehr Szenarien
   ```

   Die Mindestzahlen von 600 `valid` und 7 000 `invalid` gelten unabhängig von `KOMKI_SPEC_RUNS`; mit deutlich weniger als den voreingestellten 8 000 Szenarien scheitert der Test daran.

Der reguläre `mix test` führt den Differenztest nicht aus. Bei einer Abweichung schreibt er die Fälle als JSONL-Datei ins Temp-Verzeichnis und nennt den Pfad. Nachspielen lassen sie sich mit `.lake/build/bin/komki-spec verify-batch <datei>`, aufgerufen in `apps/komki_policy/lean`. Ein anderes `komki-spec` wählt man mit `KOMKI_SPEC_BIN=<pfad>`.

## CI

Der Workflow `Lean` (`.github/workflows/lean.yml`) läuft bei Änderungen unter `apps/komki_policy/`:

1. `lake build` prüft alle Beweise, mit denselben Einstellungen wie lokal.
2. `./check-axioms.sh` zeigt für jeden Hauptsatz aus [Was bewiesen ist](#was-bewiesen-ist), auf welchen Axiomen er beruht. Zugelassen sind nur Leans drei Standardaxiome, auf denen auch die Standardbibliothek aufbaut: `propext`, `Quot.sound` und `Classical.choice`. Ein `sorry` erscheint dort als `sorryAx`, ein eigenes `axiom` unter seinem Namen. Beides macht den Schritt rot, ebenso ein Hauptsatz, der in der Ausgabe fehlt. Ein eigenes `axiom`, auf dem kein Hauptsatz beruht, fällt hier nicht auf; es stützt dann aber auch keinen der Sätze. Wer einen Hauptsatz hinzufügt, trägt ihn in `Axioms.lean` (`#print axioms <name>`) und in die Liste in `check-axioms.sh` ein, sonst prüft die CI seine Axiome nicht.
3. `mix test --only lean_spec` führt den Differenztest aus.

Die Prüfsummen in `SYNC.sha256` prüft der reguläre `mix test` im Workflow `CI`; dafür braucht es kein Lean.

## Wenn sich der Elixir-Code ändert

Das Modell bildet fünf Elixir-Module nach. `SYNC.sha256` hält ihre Prüfsummen von dem Stand fest, gegen den wir das Modell zuletzt geprüft haben. Ändert sich eines der Module, scheitert `lean_sync_test.exs` im regulären `mix test`. Die Prüfsummen zeigen nur, dass sich etwas geändert hat, nicht, ob das Modell danach noch stimmt.

| Elixir-Modul | Gegenstück im Lean-Modell |
|---|---|
| `verify.ex` | `KomkiSpec/Verify.lean` |
| `evaluator.ex` | `KomkiSpec/Evaluator.lean` |
| `calculus.ex` | `allowedRecipients` in `KomkiSpec/Verify.lean` |
| `registry.ex` | Sortierung in `KomkiSpec/Bridge.lean`, `Registry.WellFormed` in `KomkiSpec/Model.lean`, `Expr.ofJVal` in `KomkiSpec/Evaluator.lean` |
| `context.ex` | `KomkiSpec/Model.lean` (Wertebereich nach der Eingabeprüfung) |

Wer eines dieser Module ändert:

1. das Gegenstück aus der Tabelle gegen die Änderung prüfen und bei Bedarf anpassen,
2. in `apps/komki_policy/lean` `lake build` und `./check-axioms.sh` laufen lassen,
3. in `apps/komki_policy` `mix test --only lean_spec` laufen lassen,
4. ebenda die Prüfsummen erneuern:

   ```bash
   shasum -a 256 lib/komki_policy/{calculus,context,evaluator,registry,verify}.ex > lean/SYNC.sha256
   ```

`derive.ex` steht nicht in der Liste. Seine festen Tabellen (Prämissen von `admit`, Regelzweige) gleicht der Differenztest direkt mit `komki-spec constants` ab, dazu das Validierungslabel von `admit` (B_W) aus `Derive.checked_label/3`.

## Grenzen

Was das Modell nicht abdeckt:

- **Nur `admit`.** Die übrigen Zweige folgen in #625.
- **Nur das Urteil.** Bewiesen ist, wann `verify` `valid` sagt. Welche Befundcodes `verify.ex` meldet und in welcher Reihenfolge, bildet das Modell nicht ab.
- **Nur geprüfte Eingaben.** Das Modell setzt voraus, was `Registry.compile/1` und `Context` durchsetzen: sortierte, eindeutige Mengen, Fakten vom richtigen Typ, zulässige Empfänger ⊆ 𝒪. Die Eingabeprüfung selbst ist nicht modelliert.
- **Nicht jede Abhängigkeit hat eine Prüfsumme.** `verify.ex` nutzt auch `validations.ex`, um den Beweisbaum vorab zu prüfen. Dieses Modul steht in diesem Stand nicht in `SYNC.sha256`; Änderungen dort meldet der reguläre `mix test` nicht. Soll es dazukommen, gehört es nach einem Abgleich mit dem Modell in den `shasum`-Befehl oben.
- **Intent und Snapshot gehören zusammen.** Dass Objekt, Version und Raum des Intents zum Snapshot passen, prüft `Verify.check/4` mit `Context.ensure_coherence/2`, bevor die nachgebildeten Schritte beginnen. Das Modell nimmt es an.
- **Das Einlesen ist unbewiesen.** `KomkiSpec/Bridge.lean` liest JSON ins Modell ein und gehört nicht zu den Beweisen. Gleitkommazahlen hält es von Ganzzahlen getrennt, so wie `verify.ex` behauptete Ausdrücke strikt vergleicht (#626).

## Lizenzen

Lean 4: Apache-2.0. elan: Apache-2.0 und MIT (`LICENSE-APACHE`, `LICENSE-MIT`). Beide über die GitHub-API am 23.11.2026 geprüft. Weitere Abhängigkeiten gibt es nicht, auch Mathlib, die große Mathematik-Bibliothek für Lean, wird nicht gebraucht.
