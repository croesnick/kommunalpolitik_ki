---
ratsprojekte: patch
---

# Sicherheitsupdates für den Web-Unterbau des Hubs

Der Hub bringt Phoenix, LiveView und Plug in Versionen mit, die bekannte
Schwachstellen schließen. Ein anderes Programm auf demselben Rechner kann den
Hub zum Beispiel nicht mehr mit einer einzigen großen Nachricht dazu bringen,
mehrere hundert Megabyte Speicher zu belegen.

Längengrenzen in Formularen zählen jetzt Unicode-Codepoints. Zusammengesetzte
Zeichen zählen dadurch mehrfach. Das betrifft manche Emojis und Umlaute, die
aus einem PDF kopiert sind.
