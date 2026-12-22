# Triage-Labels

Die Skills sprechen in fünf kanonischen Triage-Rollen. Diese Datei ordnet sie den Labels dieses Repos zu. Wann welches Label gilt, steht in [ticket-triage.md](ticket-triage.md).

| Rolle in mattpocock/skills | Label hier | Bedeutung |
|---|---|---|
| `needs-triage` | `needs-triage` | Neu, noch nicht entschieden. Höchstens 14 Tage |
| `needs-info` | – | Solo gibt es keine fremden Meldenden. Fehlt etwas, bleibt das Ticket `needs-triage` |
| `ready-for-agent` | `ready-for-agent` | Eine Session kann bauen. Bei `ai:a-tier` und `ai:b-tier` hat die nutzende Person das Zielbild bestätigt, der Dev-Loop darf es nehmen. Ein `ai:s-tier`-Ticket startet sie selbst und bestätigt das Zielbild dabei |
| `ready-for-human` | `ready-for-human` | Die nutzende Person ist dran: entscheiden, ein Zielbild bestätigen oder etwas tun, das nur sie kann |
| `wontfix` | `wontfix` | Verworfen, geschlossen |

Dazu kommen drei eigene Labels:

| Label | Bedeutung |
|---|---|
| `ziel` | Ein Ziel. Seine Tickets sind Sub-Issues |
| `next` | Als Nächstes dran, höchstens fünf |
| `geparkt` | Geschlossen, aber nicht verworfen. Der Schlusskommentar nennt das Ereignis, das es zurückholt |
