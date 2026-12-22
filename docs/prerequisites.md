# Externe Abhängigkeiten

> **Zweck:** Dieses Dokument listet alle externen (nicht ins Repo geclonten)
> Abhängigkeiten, die für bestimmte Skills oder Workflows Voraussetzung sind.
> Es ist die **Single Source of Truth für Voraussetzungen**: Skills referenzieren
> dieses Dokument, statt die Installationsanleitungen zu duplizieren.
>
> **Prinzip:** Jeder Skill, der eine externe Abhängigkeit hat, muss sie hier
> eintragen. Bei Änderungen an Abhängigkeiten wird zuerst dieses Dokument
> aktualisiert, analog zu den kanonischen Workflow-Dokumenten.

---

## `obsidian` CLI

**Zweck:** Vault-Read (`search`, `read`) und Vault-Write (`create`, `append`,
`eval`). Obsidian-App muss laufen.

**Install:**

```bash
brew install obsidian-cli
# oder via Obsidian Community Plugin (siehe https://help.obsidian.md/cli)
```

**Konfiguration:** Vault-Name in `config.local.yml` (nicht-getrackt, Repo-Root):

```yaml
obsidian:
  vault: "MeinVaultName"
```

**Benötigt von:**

| Skill / Workflow | Read | Write | Anmerkung |
|---|---|---|---|
| `vault_suche` | ✅ | — | Read-only, kein Vault-Write |
| `sitzungsvorbereitung` | ✅ | ✅ | Sitzungsmappe im Vault erstellen |
| `ratsprojekt_proposal` | ✅ | ✅ | Konsolidierte Notiz in Vault schreiben |
| `foerdermittel_recherche` | — | ✅ | Report an Vault-Notiz anhängen (WF 6, #36) |
| Bürgeranliegen (geplant, WF 8) | ✅ | ✅ | Anliegen im Vault erfassen |

**Fallback (wenn `obsidian` CLI nicht verfügbar):**

Skills, die Vault-Write benötigen, degradieren gracefully: sie emitieren die
Notiz als Markdown-Artifact im Verzeichnis `artifacts/vault-staging/`. Die
nutzende Person kopiert die Datei manuell in den Vault.

**Bekannte Limitierungen:**

- `obsidian create` legt keine Parent-Folder automatisch an. Vorab `fs.mkdirSync(dir, {recursive: true})` via `obsidian eval` aufrufen. Siehe Issue #43.
- `obsidian read path="..."` ist unzuverlässig bei Pfaden aus `search`-Ergebnissen. Stattdessen `read file="<name>"` (Wikilink-Auflösung) verwenden.
- `obsidian create path="..." content="..."` ist für kurze Inhalte mit `\n`-Escapes gedacht. Für lange Inhalte (z.B. Sitzungsmappen): `obsidian eval` mit `fs.readFileSync` + `app.vault.create` verwenden.

**Skill-Referenz:** `~/.agents/skills/obsidian-cli/SKILL.md` (global installiert,
nicht im Repo). Dokumentiert alle CLI-Befehle und Syntax.

---

## `nextcloud-mcp-server` (Nextcloud-Kollaborationsplattform)

**Zweck:** Eine eigene Nextcloud-Instanz als Kollaborationsplattform an
OpenCode anbinden. Liefert MCP-Tools für Files/WebDAV (lesen, schreiben,
listen, suchen), Calendar (CalDAV), Contacts, Notes, Deck, Tables, Talk,
Collectives, Cookbook, Mail. 110+ Tools insgesamt.

**Repo:** https://github.com/cbcoutinho/nextcloud-mcp-server (AGPL-3.0-only).

### Lizenz-Einordnung

Der Server läuft als **Subprocess via `uvx`**: kein Linking, keine
Modifikation, keine Verteilung. AGPL-Copyleft berührt den eigenen Code nicht.
PyMuPDF (AGPL-3.0, kommerziell Artifex) ist transitive Dependency, wird aber
nur bei aktiviertem Document-Processing-Pfad (`ENABLE_DOCUMENT_PROCESSING=true`,
Default `false`) ausgeführt.

### Installation

Keine persistente Installation nötig: `uvx` holt das Paket von PyPI und baut
einen ephemeren venv. Voraussetzung: `uv` installiert (bereits für
`tools/allgaeuer_zeitung_mcp` und `tools/pdf_ingest` erforderlich).

Cold-Start beim ersten Aufruf: 10–30s. Abhilfe: `uvx nextcloud-mcp-server --help`
einmalig laufen lassen, um den Cache zu füllen.

### Konfiguration

Umgebungsvariablen (lokal setzen, z.B. in `~/.zshrc`; **nicht ins Repo
committen!**):

```bash
export NEXTCLOUD_HOST="https://cloud.example.org"
export NEXTCLOUD_USERNAME="stadtrat"
export NEXTCLOUD_PASSWORD="<app-password>"  # App-Password, nicht Login-Passwort
```

`opencode.json` nutzt `${VAR}`-Platzhalter, die aus der lokalen Umgebung
aufgelöst werden:

```json
{
  "mcp": {
    "nextcloud": {
      "type": "local",
      "command": [
        "uvx", "nextcloud-mcp-server",
        "run", "--transport", "stdio"
      ],
      "environment": {
        "NEXTCLOUD_HOST": "${NEXTCLOUD_HOST}",
        "NEXTCLOUD_USERNAME": "${NEXTCLOUD_USERNAME}",
        "NEXTCLOUD_PASSWORD": "${NEXTCLOUD_PASSWORD}",
        "MCP_DEPLOYMENT_MODE": "single_user_basic"
      }
    }
  }
}
```

### Auth: App-Password statt Login-Passwort

Nextcloud blockt Basic-Auth mit dem regulären Login-Passwort meist ab, sobald
2FA aktiv ist. App-Password generieren unter **Settings → Security → Devices &
sessions**.

Login Flow v2 (OAuth-Alternative) ist für Multi-User/Hosted-Setups gedacht,
nicht für den Subprocess-Use-Case: der bräuchte Token-Storage-DB, Fernet-Key,
öffentliche URL und OIDC-Client. Overengineering für diese Einbindung.

### Wichtigste Tools (Auswahl)

| Tool | Scope | Operation |
|---|---|---|
| `nc_webdav_list_directory` | `files.read` | Dateien in Verzeichnis listen |
| `nc_webdav_read_file` | `files.read` | Datei lesen (Base64 für Binär, Text für UTF-8) |
| `nc_webdav_write_file` | `files.write` | Datei schreiben (z.B. Sitzungsmappe hochladen) |
| `nc_webdav_search_files` | `files.read` | WebDAV-Suche (Name, MIME, Favoriten) |
| `nc_calendar_list_events` | `calendar.read` | Kalender-Termine auflisten |
| `nc_calendar_get_upcoming_events` | `calendar.read` | Kommende Termine |
| `nc_calendar_create_event` | `calendar.write` | Termin anlegen |

### Fallstricke

- **Self-Signed-Cert:** Default ist `NEXTCLOUD_VERIFY_SSL=true`. Bei
  Self-Signed bricht die Verbindung. Besser `NEXTCLOUD_CA_BUNDLE=/pfad/ca.pem`
  setzen als `NEXTCLOUD_VERIFY_SSL=false`.
- **`ENABLE_DOCUMENT_PROCESSING=false` (Default):** Wer PDF-Inhalte via
  `nc_webdav_read_file` semantisch verarbeiten will, muss den Schalter
  explizit setzen, sonst kommt base64 zurück.
- **Nextcloud-Apps müssen aktiviert sein:** Calendar/Notes/Deck/etc.
  funktionieren nur, wenn die jeweilige App in der Nextcloud-Instanz aktiv
  ist. Vor Aktivierung des MCP-Eintrags prüfen, welche Apps aktiv sind.
- **Tag-basiertes File-Exclusion:** Sensible Vault-Dateien lassen sich über
  `EXCLUDED_TAGS`-Systemtag vor den MCP-Tools verstecken. Relevant für den
  Vault-Workflow, weil der AI-Harness sonst private Notizinhalte lesen
  könnte.
- **Version-Pinning möglich:** Das Projekt ist sehr aktiv. Für Stabilität kann
  `uvx --from 'nextcloud-mcp-server==<version>'` verwendet werden.

**Benötigt von:**

| Skill / Workflow | Read | Write | Anmerkung |
|---|---|---|---|
| WF 9 (Nextcloud) | ✅ | ✅ | Dateien, Kalender, Tabellen, ODS via `nextcloud_ods_mcp` |
| `ratsprojekt_delta` | ✅ | — | Nextcloud-Kondensat gegen ratsprojekte halten |
| `sitzungsvorbereitung` | ✅ | ✅ | Ggf. Sitzungsmappe direkt in Nextcloud hochladen |

**Quellen:** [README](https://github.com/cbcoutinho/nextcloud-mcp-server/blob/master/README.md),
[authentication.md](https://github.com/cbcoutinho/nextcloud-mcp-server/blob/master/docs/authentication.md),
[configuration.md](https://github.com/cbcoutinho/nextcloud-mcp-server/blob/master/docs/configuration.md),
[env.sample.single-user](https://github.com/cbcoutinho/nextcloud-mcp-server/blob/master/env.sample.single-user).

---

## `nextcloud_ods_mcp` (ODS-Reader, lokal im Repo)

**Zweck:** ODS-Dateien (OpenDocument Spreadsheet) strukturiert lesen: Sheets
auflisten, Ranges/Zellen lesen, suchen. Orthogonal zum Nextcloud-Server: nimmt
einen **lokalen Dateipfad**, gibt strukturierte Daten zurück. Keine Kenntnis
von Nextcloud-URLs oder Auth.

**Repo-intern:** `tools/nextcloud_ods_mcp/` (MIT, odfpy Apache-2.0).

### Setup

```bash
cd tools/nextcloud_ods_mcp
uv sync
```

### Tools

| Tool | Beschreibung |
|---|---|
| `list_sheets(path)` | Sheet-Namen einer ODS-Datei auflisten |
| `read_sheet(path, sheet_name, range?)` | Sheet als 2D-Liste, optional A1-Range (z.B. `A1:C10`) |
| `read_cell(path, sheet_name, cell)` | Einzelne Zelle (z.B. `B7`) |
| `search_sheet(path, sheet_name, query)` | Lineare Suche, case-insensitive, liefert `CellMatch[]` |

### opencode.json

```json
{
  "mcp": {
    "nextcloud_ods_mcp": {
      "type": "local",
      "command": [
        "uv", "run", "--directory", "tools/nextcloud_ods_mcp",
        "python", "-m", "nextcloud_ods_mcp"
      ]
    }
  }
}
```

### Lizenz-Einordnung

`odfpy` (Apache-2.0) ist kompatibel mit dem Repo (MIT). Keine AGPL-Abhängigkeit:
dieses Tool ist vollständig MIT-kompatibel und hat keine transitive AGPL-Last.

**Benötigt von:**

| Skill / Workflow | Anmerkung |
|---|---|
| WF 9 (Nextcloud) | ODS-Dateien aus Nextcloud lokal lesen (nach Download via Nextcloud-MCP) |
| `ratsprojekt_delta` | Projekt-Kondensat aus ODS-Sheet einlesen |

---

## Pre-commit-Hooks (gitleaks)

**Zweck:** Pre-Commit-Secret-Scan. Blockiert jeden `git commit`, der
versehentlich Credentials, API-Keys, Private Keys, Tokens oder Passwörter
enthalten würde, **bevor** sie ins Git-History gelangen. Sicherheitsnetz für
alle Entwickler:innen am Repo.

**Lizenz-Einordnung:** gitleaks (MIT) ist kompatibel mit dem Repo. pre-commit
(MIT) ebenso.

### Installation

```bash
brew install gitleaks          # Secret-Scanner
brew install pre-commit         # Hook-Runner (optional: pip install pre-commit)
pre-commit install             # aktiviert den pre-commit-Hook im lokalen .git/hooks/
```

Danach läuft der Hook automatisch bei jedem `git commit`. Ohne aktiven Hook
werden Secrets nicht abgefangen. Die lokale Installation ist also Pflicht für
jede:n Entwickler:in am Repo.

### Konfigurationsdateien (im Repo versioniert)

| Datei | Zweck |
|---|---|
| `.pre-commit-config.yaml` | Hook-Definition: gitleaks `gitleaks-system` (nutzt die lokal installierte Binary) |
| `.gitleaks.toml` | Projektspezifische Rules + Allowlist |

Die `.gitleaks.toml` blendet das gitleaks-Default-Ruleset (~850 Patterns:
AWS, GitHub, GitLab, Slack, OpenAI, Anthropic, Private Keys, JWT, DB-URLs)
via `useDefault = true` ein und ergänzt projektspezifische Patterns:

- `RIS_PASSWORD` (Ratsinfo-System)
- `AZ_PASSWORD` (Allgäuer Zeitung)
- `NEXTCLOUD_PASSWORD`
- `GRIBS_PASSWORD`

Die Allowlist erlaubt explizit `.env.example`/`.env.template`/`.env.dist` und
leere Platzhalter (z.B. `RIS_PASSWORD=` ohne Wert). Platzhalter-Dateien
werden also nicht fälschlich blockiert.

### Manuelles Prüfen

```bash
# Ganzer Repo-Stand (unabhängig von git staging):
pre-commit run --all-files

# Nur gestagte Änderungen (wie beim Commit):
pre-commit run

# gitleaks direkt über eine Datei oder Range:
gitleaks detect --source . --no-git -v
```

### Im Notfall umgehen

```bash
git commit --no-verify -m "..."
```

Nur in begründeten Ausnahmefällen verwenden (z.B. Known-False-Positive ohne
Zeit zur Config-Anpassung). Der Bypass hinterlässt keine Spur. Idealerweise
im Nachhinein die `.gitleaks.toml`-Allowlist pflegen, damit es beim nächsten
Commit nicht wieder knallt.

### Bekannte Limitierungen

- **Nur Pre-Commit, nicht Pre-Push:** Secrets, die via `git commit --no-verify`
  umgangen wurden, werden auch nicht vor dem Push abgefangen. Wer den Hook
  umgeht, trägt die Verantwortung selbst.
- **Kein Push-Schutz auf Remote-Seite:** GitHub selbst hat keinen
  Secret-Scanner aktiv (privates Repo ohne GitHub Advanced Security). Der
  Pre-Commit-Hook ist die einzige Verteidigungslinie.
- **Keine Erkennung von bereits committeden Secrets:** Der Hook scannt nur
  neue/geänderte Zeilen im Staging. Historische Secrets müssen via
  `gitleaks detect --source . -v` manuell suchen (siehe Security-Scan).
- **False Positives:** Dokumentations-Strings, die Secret-Patterns erwähnen
  (z.B. dieser Absatz hier), können gemeldet werden. Solche Fälle in die
  `.gitleaks.toml`-Allowlist aufnehmen, nicht mit `--no-verify` umgehen.

**Benötigt von:**

| Skill / Workflow | Anmerkung |
|---|---|
| Alle Commits | Hook läuft automatisch vor jedem Commit |

---

## `chrome-headless-shell` (Screenshot-Werkzeug)

**Zweck:** Headless-Browser für `scripts/screenshot.exs` (#510), das Prüfpunkte
der Hub-Oberfläche mit Screenshots belegt. Das Werkzeug steuert ihn über das
DevTools-Protokoll und startet ihn nur unter seinem eigenen Seatbelt-Profil.

**Install:** über Playwright, mit pnpm (nie plain npm). `--only-shell` lädt für
Chromium nur die Headless-Shell (https://playwright.dev/docs/browsers, Abschnitt
„Chromium: headless shell“, abgerufen am 2026-11-13; dort mit `npx` und
`--with-deps`, das nur unter Linux Systempakete nachzieht):

```bash
pnpm dlx playwright install --only-shell
```

Der Browser landet unter `~/Library/Caches/ms-playwright/chromium_headless_shell-<Revision>/`.
`scripts/screenshot/pins.json` pinnt Pfad und Prüfsumme des Paketordners. Eine
andere Revision weist das Werkzeug ab und nennt die neue Prüfsumme. Wer das
Update geprüft hat, trägt sie dort ein.

Interaktive Sessions starten eine installierte Kopie des Werkzeugs
(`make screenshot-install`, siehe
[interaktive-sessions.md](agents/interaktive-sessions.md#screenshots-der-hub-oberfläche)).
Eine neue Prüfsumme gilt dort erst nach Merge und neuer Installation. Die
Installation holt den Stand über `gh api` von GitHub und braucht dafür ein
angemeldetes `gh`.

**Benötigt von:**

| Skill / Workflow | Anmerkung |
|---|---|
| `scripts/screenshot.exs` | interaktive Sessions und Dev-Loop (Review von UI-Tickets) |

esbuild und tailwind für die Assets des Hubs lädt das Werkzeug selbst (gepinnt in
derselben Datei, Cache `~/.local/share/komki-tools/cache/`).

**Fallback:** Ohne Browser keine Screenshots. Der Prüfpunkt „Light und Dark,
ab Handybreite“ steht dann auf `nicht geprüft`.

---

## `lychee` CLI (Markdown-Link-Check)

**Zweck:** Offline-Link-Check für Markdown-Dateien: verifiziert lokale
Dateireferenzen (relative Pfade, Bilder, Repo-Dateien) ohne Netz-Requests.
Config: [`lychee.toml`](../lychee.toml) am Repo-Root.

**Install:**

```bash
brew install lychee
```

**Benötigt von:**

| Skill / Workflow | Anmerkung |
|---|---|
| `docs-links`-Check aus der AGENTS.md-CI-Kurzfassung | Lokales Vorab-Prüfen vor dem Push (`lychee './**/*.md'`) |
| Pre-commit-Hook `lychee-markdown-links` | Läuft vor jedem Commit automatisch über die gestagten Markdown-Dateien |

CI (`.github/workflows/docs-links.yml`) nutzt die lychee-Action mit eigener
Binary; der CLI ist nur für lokale Läufe nötig.

**Fallback (wenn `lychee` CLI nicht verfügbar):**

Kein lokaler Check. Committen, pushen und den `docs-links`-Workflow laufen
lassen. Der Offline-Modus macht den Job deterministisch — Flakiness durch
externe URLs gibt es nicht.

---

## `shfmt` (Shell-Parser für den PR-Hook)

**Zweck:** Der PreToolUse-Hook vor `gh pr create` liest damit den Befehl
als Syntaxbaum (`shfmt --to-json`), um `--head` so zu verstehen wie die
Shell und gh. Erwähnungen in Titel, Body oder Heredoc zählen dann nicht
als Flag ([#540](https://github.com/croesnick/kommunalpolitik_ki/issues/540)).
shfmt (BSD-3-Clause) führt nichts aus, es parst nur.

**Install:**

```bash
brew install shfmt
```

**Benötigt von:**

| Skill / Workflow | Anmerkung |
|---|---|
| `.claude/hooks/pr_report.exs` | Liest `--head` aus dem Aufruf von `gh pr create` |
| CI-Schritt „Tests (Hooks)“ | Installiert eine gepinnte Binary (Version und SHA-256 in `.github/workflows/ci.yml`) |

**Fallback (wenn `shfmt` nicht verfügbar):** Der Hook liest wie vor #540
den ersten `--head` im ganzen Befehl. Eine Erwähnung im Body-Text kann dann
zu einer Ablehnung führen; Ausweg ist `--body-file`.

---

## KomKI-CLI (`apps/komki_cli`)

**Zweck:** Lokal gesandboxter KI-Arbeitsraum (`komki`): Seatbelt-Profil,
llama-server, pi-Session, tmux. Läuft nur unter macOS (Seatbelt). Details:
[`apps/komki_cli/README.md`](../apps/komki_cli/README.md).

**Install:**

```bash
brew install llama.cpp tmux pnpm # Inferenz-Server, Session-Host, Paketmanager
brew install fd ripgrep          # optional: pi's Such-Tools (aktiviert find/grep)
# node via asdf, Homebrew oder nvm; pi-Bundle global über pnpm (nie plain npm:
# pnpm führt Install-Skripte fremder Pakete nur nach Freigabe aus):
pnpm setup                       # einmalig, legt PNPM_HOME an
pnpm add -g @earendil-works/pi-coding-agent
xcode-select --install           # swiftc für komki-tresor (nur zum Bauen aus dem Repo)
```

**Instanzpfad:** Die Basis (`~/.local/share/komki`, überschreibbar mit
`KOMKI_HOME`) muss kurz sein, weil macOS Unix-Socket-Pfade auf 103 Byte
begrenzt. `komki setup` prüft das als Erstes und schlägt einen kürzeren
Pfad vor, etwa `/private/tmp/komki-test` für eine Wegwerf-Instanz (#246).

**komki-tresor (Secure Enclave):** `mix compile` baut das kleine Swift-Programm
`komki-tresor` (`apps/komki_cli/native/komki-tresor/main.swift`) nach
`apps/komki_cli/priv/`; `make komki` kopiert es neben das Escript.
Es hält den Schlüssel der Secure Enclave, mit dem komki Geheimnisse wie den
Brave-Key versiegelt; das Siegel selbst baut und öffnet `apps/sealed_envelope`
in Elixir, das Programm sieht keinen Klartext. Öffnen geht nur mit Touch ID
oder dem Passwort des Macs. Erlang
erreicht die Secure Enclave nicht, deshalb Swift (Apple-Frameworks CryptoKit,
LocalAuthentication, Security; keine Fremdbibliothek). Bauen braucht `swiftc`
aus den Xcode Command Line Tools; das Homebrew-Paket bringt das fertige
Programm mit. Ohne Secure Enclave (Intel-Mac ohne T2) gibt es keine
versiegelten Geheimnisse, die Websuche bleibt dann aus.

Dieselbe Binary hält auch den Schlüssel, mit dem der Schlüssel der RIS-Kassetten
versiegelt ist:
`apps/komki_connector_ris/priv/ris_cassettes.exs` ruft `komki-tresor` über den
PATH auf (Override mit `--tresor <pfad>`, aus dem Checkout gebaut liegt es in
`apps/komki_cli/priv/`). `init` und jedes `seal`/`unseal` brauchen Touch ID auf
diesem Mac; Details im Connector-README, Abschnitt „Kassetten verschlüsseln“.

**Programm-Pins:** `komki setup` hält die SHA-256 der gestarteten Programme
fest (komki, escript, node, llama-server, komki-tresor, das pi-Paket);
`komki up` startet nur mit denselben Bytes. Ein Update von llama.cpp, node
oder pi ist damit eine bewusste Änderung: danach einmal `komki setup`.

**Versionen (llama-server, pi): keine exakten Pins.** komki läuft gegen die
jeweils installierte Version, Tendenz zur neuesten (GOs aus #103 und #117).
Ein Versionswechsel gilt als Fassungswechsel: `komki init` pinnt die
aufgelösten Pfade in die config.json; die Experimentbelege für llama-server
(Ticket #100) beziehen sich auf 0.6.0 (build 11429). Empfohlen: `komki doctor`
meldet die installierte Version.

**Vermittler (`komki-mediator`, Ticket #102):** `komki up` startet zusätzlich
den MCP-Vermittler auf dem Unix-Socket `<komki-base>/run/mediator.sock`
mit Bearer-Token (Ticket #143) und schreibt pi-seitig die zugehörige
`mcp.json` (Server `komki` über `komki-relay.js`, nur die festgelegten
MCP-Werkzeuge `ping` und `admit_document`). Das Relay läuft mit demselben
Node wie pi; zusätzliche Abhängigkeiten braucht es nicht. Das Binary ist ein
Repo-eigenes Escript:

```bash
cd apps/komki_mediator && mix escript.build
# danach im PATH oder nach <komki-base>/bin/ kopieren — init entdeckt beides
```

Fehlt das Escript, verweigert `komki up` den Vermittler-Start mit klarer
Meldung; `komki doctor` meldet den fehlenden Fund. pi selbst wird bewusst
nicht gepinnt (Issue #103): `komki doctor` meldet die installierte
pi-Version und die daraus erwartbare Flag-Oberfläche.

**Modell:** Das gepinnte GGUF (Gemma 4 26B-A4B-it, unsloth UD-Q4_K_XL) wird
nicht heruntergeladen. `komki init` übernimmt es SHA-256-geprüft aus dem
Staging-Verzeichnis (`~/.local/share/komki/models-staging/`).

**Benötigt von:**

| Tool / Workflow | Anmerkung |
|---|---|
| `komki init/doctor/up/down/status/run/session` | `init` entdeckt node/pi/llama-server selbst und pinnt die aufgelösten Pfade und ihre SHA-256 in die config.json |
| `komki secret set`, `komki up` (Websuche) | `komki-tresor` neben komki; Mac mit Secure Enclave |

**Fallback:** Fehlt ein Pflicht-Werkzeug (node, pi-Bundle, llama-server),
verweigert `init` mit klarer Meldung. Fehlen fd/ripgrep, verzichtet pi auf
Dateisuche (Start-Warnung; `find`/`grep` bleiben weg).

---

## Standalone-Bau der komki-Binary (Burrito, Ticket #75)

**Zweck:** Die komki-CLI als EINE ausführbare Datei bauen (mit eingebettetem
Erlang-Runtime, kein Elixir/OTP auf dem Zielsystem nötig). Nur für den
Release-Bau; der Dev-Weg (`mix escript.build`) braucht keine dieser
Werkzeuge.

**Install:**

```bash
# zig EXAKT 0.16.0 — Burrito prüft die Version auf Gleichheit und bricht sonst ab.
# Homebrew liefert eine neuere Version, deshalb der offizielle Tarball:
curl -sO https://ziglang.org/download/0.16.0/zig-aarch64-macos-0.16.0.tar.xz
tar -xJf zig-aarch64-macos-0.16.0.tar.xz -C ~/.local/opt/

brew install xz      # xz ist im PATH nötig (ist es über Homebrew meist schon)
```

**Bau** (Repo-Root; die Datei enthält alle Rollen, Ticket #181):

```bash
make komki-burrito
# → dist/komki-<version>-macos-arm64-einzeldatei
```

Burrito hat für die aktuelle OTP-Version (29.1.2) noch keine vorgebaute
Laufzeit; `make komki-burrito` packt deshalb die laufende Erlang-Installation
als `custom_erts` ein (Variable `KOMKI_CUSTOM_ERTS` in `apps/komki_cli/mix.exs`).

**Hinweise:**

- `MIX_ENV=prod` ist Pflicht: nur prod-Builds nutzen das einmal entpackte
  Payload wieder, dev-Builds entpacken bei jedem Lauf neu.
- 7z/7zz wird nur für Windows-Ziele gebraucht (Burrito warnt, baut darwin
  aber ohne weiter).
- Beim Testen von Rebuilds derselben Version: zuerst
  `./komki_macos_silicon maintenance uninstall` ausführen — der Wrapper
  überspringt das Entpacken, wenn der Payload schon liegt, und man misst
  sonst den alten Stand.
- Gatekeeper: lokal gebaute Dateien laufen direkt; heruntergeladene tragen
  Quarantäne und brauchen einmalig
  `xattr -d com.apple.quarantine <datei>` (Details:
  `docs/research/2026-10-11-komki-burrito-pilot.md`).

**Benötigt von:**

| Tool / Workflow | Anmerkung |
|---|---|
| komki-Standalone-Release (Ticket #75) | Nur der Release-Bau; die verteilte Datei selbst hat keine Runtime-Abhängigkeiten |

---

## `sqlcipher` (Verschlüsselung für die SQLite-NIF)

**Zweck:** Der Workspace baut exqlite gegen die SQLCipher-Systembibliothek
(ADR 0004 „Betrieb‟, Ticket #435). Betroffen sind alle drei exqlite-Apps:
`ratsprojekte` (Hub, eigene Datenbankdatei), `ratsinfo` (Volltextsuche) und
`komki_cli` (Label-Registry). Ohne Schlüssel verhält sich SQLCipher wie
normales SQLite — nichts ändert sich für Bestandsdatenbanken, erst mit
Schlüssel wird verschlüsselt (Schreibweg im Release: Ticket #440).

**Install (macOS):**

```bash
brew install sqlcipher
```

**Wie der Build greift:** In `config/config.exs` der drei Apps steht

```elixir
config :exqlite,
  force_build: true,
  make_env: %{
    "EXQLITE_USE_SYSTEM" => "1",
    "EXQLITE_SYSTEM_CFLAGS" => "-I#{prefix}/include/sqlcipher",
    "EXQLITE_SYSTEM_LDFLAGS" => "-L#{prefix}/lib -lsqlcipher"
  }
```

`force_build` verhindert die vorcompilierten cc_precompiler-Artefakte (sie
enthalten ein ungepatchtes SQLite), `make_env` reicht die Variablen an den
make-Prozess durch. `SQLCIPHER_PREFIX` überschreibt den pro OS ermittelten
Präfix (macOS: Homebrew, Linux: `/usr`). Ändern sich die Flags, muss exqlite
erneut kompiliert werden:

```bash
cd apps/<app> && mix deps.compile exqlite --force
```

**Prüfung:** `Ratsprojekte.SqlcipherTest` schlägt fehl, wenn exqlite doch
ungepatcht gebaut wurde (`PRAGMA cipher_version` liefert dann keine Zeile);
`otool -L _build/<env>/lib/exqlite/priv/sqlite3_nif.so` (macOS) zeigt die
Verlinkung gegen `libsqlcipher.dylib`.

**CI:** GitHub Actions (ubuntu-latest, 24.04) baut SQLCipher v4.20.0 aus der
Quelle mit den Configure-Flags der Homebrew-Formel (das apt-Paket 4.5.6
dort hätte kein FTS5 — ratsinfos Volltextsuche bräche). Der Schritt steht
in [`.github/workflows/ci.yml`](../.github/workflows/ci.yml).

**Konsequenz für komki:** Die gepackte exqlite-NIF im Homebrew-Paket verlinkt
`libsqlcipher.dylib` — die Formel
([`packaging/homebrew/komki.rb.in`](../packaging/homebrew/komki.rb.in)) hängt
`sqlcipher` als Abhängigkeit ein.

**Lizenz:** SQLCipher steht unter BSD 3-Clause (ZETETIC); die Homebrew-Formel
deklariert zusätzlich das SQLite-Blessing für die enthaltene SQLite-Basis.

**Fallback:** Keiner, und das ist beabsichtigt — ohne die Systembibliothek
bricht der exqlite-Bau beim Kompilieren ab (force_build schaltet die
vorcompilierten Artefakte bewusst ab) und `Ratsprojekte.SqlcipherTest` schlägt
fehl. Wer die Datenbank der drei Apps ohne Verschlüsselungsbau weiter nutzen
will, bleibt auf einem Stand vor #435.

---

## Lean 4 und elan

**Zweck:** Lean prüft die Beweise im Lean-Modell von `komki_policy`
(`apps/komki_policy/lean/`, [#625](https://github.com/croesnick/kommunalpolitik_ki/issues/625))
und baut daraus den Prüfer `komki-spec`. Der Differenztest vergleicht die
Urteile des Elixir-Prüfers mit denen von `komki-spec`. elan ist die
Versionsverwaltung von Lean und installiert die Version, die
`apps/komki_policy/lean/lean-toolchain` festlegt. Lean 4 steht unter
Apache-2.0, elan unter Apache-2.0 und MIT. Die Toolchain belegt rund 2,8 GB.

Die Beweise bauen auf Mathlib auf, der Mathematik-Bibliothek von Lean
(Tag `v4.35.0` passend zur Toolchain, gepinnt in
`apps/komki_policy/lean/lake-manifest.json`). Mathlib bringt acht weitere
Lean-Pakete mit. Mathlib und sieben dieser Pakete stehen unter Apache-2.0,
das Paket `Cli` unter MIT (geprüft am 2026-12-05 an den `LICENSE`-Dateien
der Pakete). Lake legt Mathlib und die acht Pakete samt vorgebauter Dateien
unter `apps/komki_policy/lean/.lake/packages` ab, rund 7,2 GB je Checkout,
davon 6,8 GB Mathlib. Das Programm `komki-spec` importiert Mathlib nicht.

**Install** (macOS mit Apple Silicon; dieselbe elan-Version wie die CI, mit
Prüfsumme, nach `~/.cache/elan`, ohne Änderung an Shell-Profilen):

```bash
curl -fsSL -o /tmp/elan.tar.gz \
  https://github.com/leanprover/elan/releases/download/v4.2.4/elan-aarch64-apple-darwin.tar.gz
echo "7ad829861392c718dfebde3a83b5c8508df47be02af68894b094b0b3952616e5  /tmp/elan.tar.gz" | shasum -a 256 -c -
tar -xzf /tmp/elan.tar.gz -C /tmp
ELAN_HOME=~/.cache/elan /tmp/elan-init -y --default-toolchain none --no-modify-path
```

Jede neue Shell braucht vor `lake` die Umgebung:

```bash
export ELAN_HOME=~/.cache/elan PATH=~/.cache/elan/bin:$PATH
```

Der erste Aufruf von `lake` in `apps/komki_policy/lean` holt die gepinnte
Lean-Version. Vor dem ersten `lake build` die vorgebauten Mathlib-Dateien
holen, sonst baut Lake Mathlib aus den Quellen:

```bash
lake exe cache get   # klont die Pakete und holt rund 450 MB von cache.mathlib.org nach ~/.cache/mathlib
lake build
```

Weitere Worktrees können die Pakete eines ersten Checkouts mitbenutzen,
statt je 7,2 GB anzulegen: `mkdir -p .lake && ln -s <erster
Checkout>/apps/komki_policy/lean/.lake/packages .lake/packages` in
`apps/komki_policy/lean`. Das setzt denselben Stand von
`lake-manifest.json` voraus.

Entfernen: `rm -rf ~/.cache/elan ~/.cache/mathlib` und
`apps/komki_policy/lean/.lake` in jedem Checkout.

**Benötigt von:**

| Skill / Workflow | Anmerkung |
|---|---|
| `mix test --only lean_spec` in `apps/komki_policy` | Differenztest, braucht `lean/.lake/build/bin/komki-spec` |
| Workflow `Lean` (`.github/workflows/lean.yml`) | Installiert elan als gepinnte Release-Datei (Version und SHA-256 im Workflow), holt die vorgebauten Mathlib-Dateien mit `lake exe cache get` |

**Fallback (wenn Lean nicht verfügbar):** Der normale `mix test` schließt
den Differenztest aus und prüft nur die Prüfsummen in `lean/SYNC.sha256`.
Die Beweise und der Differenztest laufen dann im Workflow `Lean` auf GitHub.

---

## Hinzufügen einer neuen Abhängigkeit

1. Abhängigkeit in diesem Dokument eintragen (Zweck, Install, Konfiguration,
   benötigt von, Fallback).
2. Im betroffenen Skill eine `## Prerequisites`-Sektion ergänzen, die auf dieses
   Dokument verweist.
3. Bei Bedarf: `config.local.yml.example` um Einträge ergänzen.
4. Wenn die Abhängigkeit ein neues Secret-Pattern einführt (z.B. neue
   `FOO_PASSWORD`-Env-Var): Pattern in `.gitleaks.toml` ergänzen, damit der
   Pre-Commit-Hook es erkennt. Leere Platzhalter-Variante ggf. in die
   Allowlist aufnehmen.

---

## Renovate-PAT (self-hosted Dependency-Updates)

**Zweck:** `.github/workflows/renovate.yml` betreibt Renovate self-hosted
(renovatebot GitHub-Action, alle 6 Stunden). Authentifizierung gegen die
GitHub-API über einen Fine-grained Personal Access Token, der im
Actions-Secret `RENOVATE_TOKEN` liegt (Repo-Settings → Secrets and
variables → Actions).

**Erforderliche Rechte** (Fine-grained PAT, Repository Access nur auf
`croesnick/kommunalpolitik_ki`):

| Recht | Stufe | Wofür |
|---|---|---|
| Contents | Read and write | `renovate/*`-Branches pushen |
| Workflows | Read and write | Commits auf `.github/workflows/*` (Actions-Bumps); GitHub lehnt solche Pushes ohne dieses Recht ab |
| Pull requests | Read and write | Update-PRs erstellen und pflegen |
| Issues | Read and write | Dependency-Dashboard pflegen |
| Metadata | Read-only | Pflichtrecht, GitHub setzt es automatisch |
| Administration | Read-only, optional | Branch-Protection-Regeln lesen; ohne dieses Recht nur ein 403 im Log, nicht fatal |

**Fehlerbild:** Fehlt ein Schreibrecht, bricht der Workflow nicht ab. Der
Lauf ist grün, Renovate pusht Branches, aber PR-Erstellung und
Dashboard-Pflege schlagen still mit HTTP 403 fehl. Symptom: `renovate/*`-
Branches im Remote, nie ein PR. So geschehen vom 16.07. bis 07.09.2026:
„Pull requests“ und „Issues“ hatten nur Leserechte.

**Verifikation nach Setup oder Token-Änderung:**

```bash
gh workflow run Renovate --repo croesnick/kommunalpolitik_ki -f log_level=debug
# Lauf abwarten, dann im Log nach "statusCode=403" suchen
gh pr list --repo croesnick/kommunalpolitik_ki --state open
```

**Token pflegen:** GitHub → Settings → Developer settings → Personal access
tokens → Fine-grained tokens. Rechte am bestehenden Token ändern wirkt
sofort, das Secret bleibt unverändert. Bei einem neuen Token `RENOVATE_TOKEN`
im Secret aktualisieren.

**Quelle:** Empirisch verifiziert am 2026-09-07, Debug-Lauf 34079212967
(`git push` erfolgreich, `POST /pulls` und `PATCH /issues/49` mit 403
abgewiesen).

---

## GitHub App der Agenten (`komki-agent`, #736)

**Zweck:** Agenten öffnen PRs unter einer eigenen GitHub App statt unter
dem Konto der nutzenden Person. Erst dann kann die nutzende Person diese
PRs freigeben, und CODEOWNERS kann ihre Freigabe verlangen (G3 aus #724).
Die App gehört dem Konto `croesnick`, ist privat und nur an
`croesnick/kommunalpolitik_ki` installiert. Werkzeug:
[`scripts/agent_app.exs`](../scripts/agent_app.exs).

**Rechte:**

| Recht | Stufe | Wofür |
|---|---|---|
| Contents | Read and write | Branches pushen, PRs mergen |
| Pull requests | Read and write | PRs anlegen und pflegen, Kommentare und Labels an PRs |
| Checks, Actions, Commit statuses | Read-only | CI-Stand lesen |
| Metadata | Read-only | Pflichtrecht |

Absichtlich fehlen „Issues“ (Tickets und Board bleiben beim Konto der
nutzenden Person), „Workflows“ (keine Änderungen unter
`.github/workflows`) und „Administration“ (keine Repo-Einstellungen).

**Schlüssel:** Der private Schlüssel liegt nur im Schlüsselbund, Dienst
`komki-agent-app`, Account ist die App-ID. Er steht nie in einer
Befehlszeile. Die Agenten-Sandboxen sperren das Verzeichnis des
Schlüsselbunds (`~/Library/Keychains`). Als Datei gibt es ihn nur kurz beim
Schlüsseltausch, siehe unten.

**Anlegen, prüfen, Token** (im eigenen Terminal, nicht in einer Sandbox):

```bash
elixir scripts/agent_app.exs create   # Manifest-Flow im Browser, dann installieren
elixir scripts/agent_app.exs check    # Rechte und Installation gegen das Manifest, Token
elixir scripts/agent_app.exs token    # Installations-Token, eine Stunde gültig
make komki-pr-install                 # Starter, mit dem Sessions PRs als App öffnen
```

`make komki-pr-install` läuft im Haupt-Checkout, nach dem Merge und nach
jeder Änderung an `scripts/agent_app.exs`, `scripts/pr_text.exs`,
`scripts/agent_app/install.sh`, `scripts/komki_tools/source.sh` oder den
Versionen in `.tool-versions`. Was der Starter darf, steht in
[interaktive-sessions.md](agents/interaktive-sessions.md#prs-als-app-öffnen).
Der Dev-Loop nutzt dieselbe Installation über einen eigenen Starter. Er
startet nicht, solange sie fehlt oder `agent_app.exs` und `pr_text.exs` darin
anders sind als in seinem Checkout. Die übrigen Dateien vergleicht er nicht.

Das Logo (`scripts/agent_app/logo.png`, Hintergrund `#1f5c9e`) lädt die
nutzende Person in den App-Einstellungen unter „Display information“ hoch.
Dafür hat GitHub keine API.

**Rechte ändern:** App-Einstellungen → „Permissions & events“. Das Manifest
in `scripts/agent_app.exs` gilt nur beim Anlegen und wird im selben Zug
angepasst. `check` meldet jede Abweichung zwischen beiden und eine
Installation für alle Repositories statt nur für dieses.

**Schlüssel tauschen:** App-Einstellungen → „Private keys“ → „Generate a
private key“. GitHub lädt den Schlüssel als Datei herunter. Für Agenten
sind `.pem`-Dateien direkt in `~/Downloads` gesperrt, interaktiv wie im
Dev-Loop. Liegt die Datei woanders, gilt die Sperre nicht. Deshalb gleich:

```bash
elixir scripts/agent_app.exs import ~/Downloads/<datei>.pem   # auf einem neuen Rechner: … <datei>.pem <app-id>
```

`import` prüft den Schlüssel gegen GitHub, legt ihn in den Schlüsselbund und
löscht die Datei. Danach den alten Schlüssel auf GitHub löschen.

**Entfernen:** App-Einstellungen → „Advanced“ → „Delete GitHub App“, dann
den Eintrag löschen: `security delete-generic-password -s komki-agent-app`.

---

## Querverweise

- [`AGENTS.md`](../AGENTS.md) § „Externe Abhängigkeiten“, Tabellen-Referenz
- [`docs/workflows.md`](./workflows.md): Workflows mit Lücken, die externe
  Abhängigkeiten betreffen (WF 1, 2, 6, 8)
- [`GLOSSARY.md`](../GLOSSARY.md): Vault-Begriff
