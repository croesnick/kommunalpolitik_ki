# Issue tracker: GitHub

Issues und Specs für dieses Repo leben als GitHub Issues in `croesnick/kommunalpolitik_ki`. Alle Operationen laufen über die `gh` CLI. Das Projects-Board (Auto-Add, Status-Führung, Bot-Ausnahme) ist in `AGENTS.md` unter „Projekt-Verwaltung“ geregelt — Issues bleiben die Quelle, das Board ist nur die Sicht darauf.

## Conventions

- **Create an issue**: only after the three questions in [ticket-triage.md](ticket-triage.md#bevor-ein-ticket-entsteht). `gh issue create --title "..." --body-file <file> --parent <goal> --label <state>,<tier>`.
- **Read an issue**: `gh issue view <number> --comments`, filtering comments by `jq` and also fetching labels.
- **List issues**: `gh issue list --state open --json number,title,body,labels,comments --jq '[.[] | {number, title, body, labels: [.labels[].name], comments: [.comments[].body]}]'` with appropriate `--label` and `--state` filters.
- **Comment on an issue**: `gh issue comment <number> --body "..."`
- **Apply / remove labels**: `gh issue edit <number> --add-label "..."` / `--remove-label "..."`
- **Close**: `gh issue close <number> --comment "..." --reason completed`, or `--duplicate-of <number>`, or `--reason "not planned"`. Which one, and what the comment has to prove: [ticket-triage.md](ticket-triage.md#schließen-ohne-die-historie-zu-verlieren)

Infer the repo from `git remote -v`; `gh` does this automatically when run inside a clone.

**Bot-Ausnahme:** Issues der Renovate Dependency Dashboard landen nicht auf dem Board und sind keine Tickets.

## Pull requests as a triage surface

**PRs as a request surface: no.** _(Set to `yes` if this repo treats external PRs as feature requests; `/triage` reads this flag.)_

## When a skill says "publish to the issue tracker"

Create a GitHub issue, following [ticket-triage.md](ticket-triage.md): one outcome, one PR, a parent goal.

## When a skill says "fetch the relevant ticket"

Run `gh issue view <number> --comments`.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single issue with **child** issues as tickets. Open questions stay a checklist in the map. A question becomes a child ticket only when the next step waits for its answer ([ticket-triage.md](ticket-triage.md#bevor-ein-ticket-entsteht)).

- **Map**: a single issue labelled `wayfinder:map`, holding the Notes / Decisions-so-far / Fog body. `gh issue create --label wayfinder:map`.
- **Child ticket**: an issue linked to the map as a GitHub sub-issue (`gh api` on the sub-issues endpoint). Where sub-issues aren't enabled, add the child to a task list in the map body and put `Part of #<map>` at the top of the child body. Labels: `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Once claimed, the ticket is assigned to the driving dev.
- **Blocking**: GitHub's **native issue dependencies**, the canonical, UI-visible representation. Add an edge with `gh api --method POST repos/<owner>/<repo>/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`, where `<blocker-db-id>` is the blocker's numeric **database id** (`gh api repos/<owner>/<repo>/issues/<n> --jq .id`, _not_ the `#number` or `node_id`). GitHub reports `issue_dependencies_summary.blocked_by` (open blockers only, the live gate). Where dependencies aren't available, fall back to a `Blocked by: #<n>, #<n>` line at the top of the child body. A ticket is unblocked when every blocker is closed.
- **Frontier query**: list the map's open children (`gh issue list --state open`, scoped to the map's sub-issues / task list), drop any with an open blocker (`issue_dependencies_summary.blocked_by > 0`, or an open issue in the `Blocked by` line) or an assignee; first in map order wins.
- **Claim**: `gh issue edit <n> --add-assignee @me`, the session's first write.
- **Resolve**: `gh issue comment <n> --body "<answer>"`, then `gh issue close <n>`, then append a context pointer (gist + link) to the map's Decisions-so-far.
