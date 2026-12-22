# Lane protocol: work and close a wayfinder ticket

Updated: 2026-12-21. This protocol tells a session how to work a wayfinder ticket from claim to close: read the ticket, build the smallest slice that satisfies it, verify, and record the result. It covers two cases: a dispatched lane in a herdr worktree, and a cold session that takes a ticket from the frontier.

Acceptance criteria used to live in per-dispatch prompts, and a dispatch prompt dies with its session. The criteria now live in the ticket and in this protocol. If a line would have to appear in a dispatch prompt, put it in the ticket body or here.

## Read the ticket as a contract

A ticket on this map carries six sections:

| Section | What it holds |
|---|---|
| `## Ziel` | What this ticket decides or builds. |
| `## Erwartung` | The measurable end state, in one or two sentences. |
| `## Zu messen / Zu verifizieren` | The acceptance list: tests, smoke commands, negative controls. |
| `## Bewusst offen` | Non-goals, declared at charting time. Done provably excludes them. |
| `## Vereinbarungen` | Shared contracts: what this ticket may change, what is frozen, and the base branch. |
| `## Abhängigkeiten` | Decisions from other tickets that apply here. |

The section headings are the charting terms of this map and stay in German.

If a section is missing, derive the acceptance criteria from the sources the ticket links (RFC chapters, research documents) and record the derivation as a comment on the ticket.

## Gates

Run the gates from the tooling section in [AGENTS.md](../../AGENTS.md) before you close a ticket: format, compile with warnings as errors, credo strict, dialyzer, and tests. A red gate means the ticket stays open. Record what failed and what remains in a comment on the ticket.

## PR-Text: what changes, acceptance, gaps, review

Updated 2026-12-21 (#724). The human reads the PR text instead of the diff (#460), so it has to make the review easy: short, the reason first, the evidence beside it, and no gap left out. The format follows what the large labs and tech companies do and what is measured about reviews ([labbook](../research/2026-12-21-pr-format-und-gates.md)). It replaces the Prüfbericht. The text is German because the human reads it. The dev loop uses the same format ([dev-loop.md](dev-loop.md)): the implementation writes the PR text without the review box, and the review session's box goes into its review comment and into the PR text.

The template is [`.github/pull_request_template.md`](../../.github/pull_request_template.md). The title is the summary in one line. The body has five parts:

| Part | Holds | Written by |
|---|---|---|
| `**Warum:**` | the reason in one to three sentences, with `Closes #<n>` or `Refs #<n>` | builder |
| `**Feedback gewünscht zu:**` | the one place the reviewer should look at, or „nichts Besonderes“ | builder |
| `## Was sich ändert` | three to five points or a diff sketch; only what the diff shows | builder |
| `## Abnahme` | one row per acceptance point: ID, criterion, check, result | builder, checked by the reviewer |
| `## Lücken und Risiken` | what is not met, not checked or left open, each with its reason and where it is kept: this ticket, its goal, or a follow-up ticket if it passes the three questions in [ticket-triage.md](ticket-triage.md#bevor-ein-ticket-entsteht); decisions for the human; `Door:`, blast radius, way back | builder |
| review box | `<details><summary>Unabhängiges Review · Gilt für \`<sha>\` · <n> Befunde</summary>` with the findings by severity and the deviations from existing behaviour | reviewer |

- **Acceptance rows.** One per point of `Fertig wenn` (IDs `A1`, `A2` … in ticket order) and of `Nicht anfassen` (`N1` …), plus one per checkpoint of every area the diff touches, as listed in [pruefpunkte.md](pruefpunkte.md). The check is a test, a command or a CI job, or „Urteil im Review“ where no machine decides. The result is one of three states: ✅ passed, ❌ failed, ⏭ not run with the reason. A result needs evidence someone has seen: the run, the test, the line of output.
- **Review box.** A session that did not build writes it: in the dev loop the review session, in an interactive session a fresh subagent that gets the ticket, the base ref, the checkpoints and the builder's claims. It checks whether each check really decides its criterion, whether the text matches the diff, and whether there are bugs or deviations from existing behaviour the text does not name. It reports findings by severity, each with its outcome: 🔴 blocks the merge, 🟡 should be fixed, ⚪ note; „behoben in `<sha>`“ or „verworfen“ with the reason. It reports only what matters. A trivial choice of the builder is no finding.
- **Deviations.** A deviation from how the existing product behaves is always a decision, even when a source backs it. Ask before you build one in an interactive session, and escalate in the dev loop if it belongs to the human. The reviewer lists the deviations it finds in the diff in the box. A decision that belongs to the human goes under `## Lücken und Risiken`.
- **Fixes after the review.** The box names the commit it holds for, and the CI checks on every push that this is the head. After a fix, run a short review of the fix diff, move the box to the new head and mark the findings „behoben in `<sha>`“. A rebase or a merge of `main` without changes of your own needs no new review: name the new head and the reviewed one, e.g. „Gilt für `<new>` · Rebase von `<old>`“, as the dev loop does.
- **What machines check.** Shared rules in [`scripts/pr_text.exs`](../../scripts/pr_text.exs): the parts above, a result in every acceptance row, `Door:` under the gaps, no placeholder „(AUSFÜLLEN)“ left, at most 250 words of visible prose (tables, code and the review box do not count), and a review box that holds for the head. In an interactive session a hook rejects `gh pr create` otherwise (#462, [interaktive-sessions.md](interaktive-sessions.md)), and the CI checks the same on every PR, also after an edit of the text (workflow `pr-text.yml`). Exempt are only PRs with a generated text: Dependabot, the version PR and Renovate (`PrText.exemption/4`). PRs of the agents' GitHub App are checked (#736). Both check the structure, not who reviewed or whether the evidence holds.
- **Abnahme in CI.** The check `Abnahme` ([`scripts/abnahme.exs`](../../scripts/abnahme.exs), workflow `abnahme.yml`) holds the text against ticket, diff and tests, and puts its own table, in the ticket's words, into the summary of the run. The PR text stays as written. It is red when
  - a point of a ticket the PR closes (`Closes`, `Fixes`, `Resolves`, not `Refs`) has no row. The IDs come from the ticket („A3: …“) or from the position of the point; the owner's latest `## Zielbild` comment replaces the ticket text. With several tickets the ID names its ticket: `#12 A1`. A ticket without „Fertig wenn“ gives a note only.
  - a ✅ row cites a test file in backticks under „Prüfung“ and that test is missing, fails, or runs no test on the merge commit. Write the path from the repository root, for `apps/` optionally with `:line`; a short name works if only one file has it. A test that cannot run in CI (macOS, a live system) is not cited there: name the local run instead, or mark the row ⏭.
  - a row is ❌, unless its check is „Urteil“ without any test or command in backticks: such a row is shown and the human decides.
  - „Was sich ändert“ names a repository path in backticks that the diff does not touch. A path that is only mentioned goes without backticks or into another section.
  - an `N…` row with „Diff“ as its check names a path in backticks that the diff touches. A path that only the ticket's point names is shown and does not block.
  - `## Abnahme` holds no table or more than one.
- **Opened as the app.** Agents open their PRs as the GitHub App `komki-agent`, so that the human can approve them (#736): in an interactive session with `komki-pr` ([interaktive-sessions.md](interaktive-sessions.md#prs-als-app-öffnen)), in the dev loop by the script.
- **One required check.** Branch protection requires only `Gates` ([`scripts/gates.exs`](../../scripts/gates.exs), workflow `gates.yml`). It waits for every check on the head and is red when one fails, is skipped or cancelled, or when an expected check never runs. A skipped job reports success to a required check on GitHub, so the single jobs are not required themselves. `Gates` turns red as soon as one check fails and then ends. After a re-run of that check, re-run `Gates` too (`gh run rerun <run-id>`).
- **What slipped through.** When a review or the human finds something that no checkpoint caught, propose a new checkpoint, ideally as an automatic check ([pruefpunkte.md](pruefpunkte.md#neue-prüfpunkte)). The human decides whether it goes in.

## Independent review before the PR is done

For `ai:s-tier` and `ai:a-tier` tickets, an interactive session runs an independent review before it reports the PR as done ([ai-tiers.md](ai-tiers.md#prüfung-vor-dem-merge)). The reviewer is a fresh subagent that has not seen the conversation, for example the skill `code-review` against `origin/main`. It gets the ticket, the base ref, the checkpoints of the touched areas, and the builder's acceptance rows and claims. It looks for deviations in the diff before it reads the claims.

- The result is the review box of the PR text.
- Fix each 🔴 before the merge. Fix each 🟡, or hand it to the human as a decision with your proposal under `## Lücken und Risiken`. Never drop a finding silently.

## Traps that cost failed attempts

- When you work in a herdr worktree, run every `gh` command with `--repo croesnick/kommunalpolitik_ki`. Without `--repo`, gh returns empty output without an error, even for `gh issue view`.
- The bash deny-list of this harness blocks `grep`, `cat`, `echo`, `sed`, `awk`, and `rm`. Read and change files with the Read, Grep, Edit, and Write tools. Produce shell output with `printf`.
- Treat `apps/komki_policy/CONTRACT.md` as the binding boundary for Γ consumption: schemas, base facts, and blocker codes live there. `KomkiPolicy.Registry.compile/1` is the only schema instance. A store writes no schema checks of its own.

## Close the ticket

1. Commit on the lane branch. Reference the ticket number in the commit message.
2. Open the PR with `Closes #<n>` in its body, in the format of the section „PR-Text“ above. The merge closes the ticket, and the board workflow moves it to Done. `(Ticket #<n>)` in the title or in commits does not close anything. If the PR deliberately covers only part of the ticket, write `Refs #<n>` and one sentence on what remains. Do not close the ticket by hand.
3. Post a resolution comment on the ticket with three parts. `Gebaut` states what you built, where, and in which commit. `Bewusst offen` states what you deliberately left out and where the follow-up lives. `Verifiziert` links the PR with its acceptance table and review box, or holds both if there is no PR.
4. Leave the map alone. The `wayfinder:map` issue is maintained by the orchestrator session that charted it.

## Escalate instead of reinterpreting

If the ticket's wording conflicts with what is implementable, comment on the ticket and leave it blocked. Decisions that belong to the human, such as pins, releases, and boundary raises, go into a comment as a proposal (GO-Prinzip, AGENTS.md). A lane proposes, the human decides.

If the ticket carries `ai:a-tier` or `ai:b-tier` and the work turns out to touch a protected path listed in [ai-tiers.md](ai-tiers.md), stop, comment on the ticket, and propose `ai:s-tier`. Read the `## Zielbild` comment as part of the contract.
