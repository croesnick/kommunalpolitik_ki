# elixir scripts/dev_loop/test/core_test.exs

ExUnit.start()
Code.require_file("../core.exs", __DIR__)

defmodule DevLoop.CoreTest do
  use ExUnit.Case, async: true

  alias DevLoop.Core

  defp issue(number, labels, extra \\ []) do
    Map.merge(
      %{
        number: number,
        title: "T#{number}",
        body: "",
        labels: labels,
        assignees: [],
        author: "croesnick",
        owner?: true,
        open_blockers: 0,
        comments: []
      },
      Map.new(extra)
    )
  end

  describe "protected paths" do
    test "every path named in ai-tiers.md is covered" do
      section =
        Path.expand("../../../docs/agents/ai-tiers.md", __DIR__)
        |> File.read!()
        |> String.split("## Geschützte Pfade")
        |> Enum.at(1)
        |> String.split("\n## ")
        |> hd()

      tokens =
        for [_, t] <- Regex.scan(~r/`([^`]+)`/, section), not String.starts_with?(t, "ai:"), do: t

      assert tokens != []

      for t <- tokens do
        assert Enum.any?(Core.tier_protected(), &String.contains?(&1, t)), "not covered: #{t}"
      end
    end

    test "directories protect everything below, files only themselves" do
      assert Core.protected_hits(["apps/seatbelt/lib/x.ex"]) == ["apps/seatbelt/lib/x.ex"]
      assert Core.protected_hits(["apps/komki_cli/lib/komki_cli/tresor/core.ex"]) != []
      assert Core.protected_hits(["apps/komki_cli/lib/komki_cli/doctor.ex"]) == []
      assert Core.protected_hits(["apps/komki_mediator/lib/komki_mediator/gate_helper.ex"]) == []
      assert Core.protected_hits([".claude/hooks/stop_gates.exs"]) != []
    end

    test "the loop's own rules are protected" do
      for p <- [
            "scripts/dev_loop.exs",
            "scripts/dev_loop/prompts/review.md",
            "scripts/screenshot.exs",
            "scripts/screenshot/profile.exs",
            ".github/workflows/ci.yml",
            "AGENTS.md",
            # #724: the PR text rules decide whether an implementation fails
            "scripts/pr_text.exs",
            "scripts/pr_text/test/pr_text_test.exs",
            "scripts/abnahme.exs",
            "scripts/abnahme/test/abnahme_test.exs",
            # #724: the collecting gate runs from the PR's checkout
            "scripts/gates.exs",
            "scripts/gates/test/gates_test.exs",
            "scripts/changesets.exs",
            "scripts/changesets/test/changesets_test.exs",
            # #736: the agents' app mints tokens outside the sandboxes
            "scripts/agent_app.exs",
            "scripts/agent_app/logo.png",
            # #757: the ticket check holds the limits for the loop's own tickets
            "scripts/tickets.exs",
            "scripts/tickets/open.graphql",
            "scripts/komki_tools/source.sh"
          ] do
        assert Core.protected_hits([p]) == [p]
      end
    end
  end

  describe "candidates/2" do
    @zb [body: "## Zielbild\n**Ziel:** x"]

    test "only ready A/B tickets without blocker, assignee or running lane" do
      issues = [
        issue(1, ["ready-for-agent", "ai:b-tier"], @zb),
        issue(2, ["ready-for-agent", "ai:s-tier"], @zb),
        issue(3, ["ai:b-tier"], @zb),
        issue(4, ["ready-for-agent", "ai:a-tier"], [open_blockers: 1] ++ @zb),
        issue(5, ["ready-for-agent", "ai:a-tier"], [assignees: ["croesnick"]] ++ @zb),
        issue(6, ["ready-for-agent", "ai:a-tier"], @zb)
      ]

      assert Enum.map(Core.candidates(issues, [6]), & &1.number) == [1]
    end

    test "only with a Zielbild that is not a PO draft" do
      ready = ["ready-for-agent", "ai:a-tier"]

      issues = [
        issue(1, ready),
        issue(2, ready, comments: [Core.po_marker() <> "\n## Zielbild\nEntwurf"]),
        issue(3, ready, comments: ["## Zielbild\nvon Hand"]),
        issue(4, ready, @zb)
      ]

      assert Enum.map(Core.candidates(issues, []), & &1.number) == [3, 4]
    end

    test "order: next, then B before A, then number" do
      issues = [
        issue(10, ["ready-for-agent", "ai:a-tier"], @zb),
        issue(11, ["ready-for-agent", "ai:b-tier"], @zb),
        issue(12, ["ready-for-agent", "ai:a-tier", "next"], @zb),
        issue(9, ["ready-for-agent", "ai:a-tier"], @zb)
      ]

      assert Enum.map(Core.candidates(issues, []), & &1.number) == [12, 11, 9, 10]
    end

    test "a stranger's body never confirms a Zielbild, an owner comment does" do
      ready = ["ready-for-agent", "ai:b-tier"]
      stranger = [author: "someone", owner?: false]

      issues = [
        issue(1, ready, [body: "## Zielbild\n**Ziel:** x"] ++ stranger),
        issue(2, ready, stranger ++ [comments: ["## Zielbild\n**Ziel:** x"]]),
        issue(3, ready, body: "## Zielbild\n**Ziel:** x")
      ]

      assert Enum.map(Core.candidates(issues, []), & &1.number) == [2, 3]
    end
  end

  test "busy/3 collects PR links, PR and worktree branches, and In Progress" do
    prs = [
      %{number: 390, branch: "lane-383-tool-call-loops", closes: []},
      %{number: 391, branch: "ris-mock-339", closes: [339]},
      %{number: 384, branch: "sealed-envelope-335", closes: [224]},
      %{number: 325, branch: "renovate/python-3.x", closes: []},
      # The Version PR (#538) names no ticket and is never the loop's.
      %{number: 540, branch: "versionen", closes: []}
    ]

    worktrees = [
      "main",
      "lane-152-deps-advisories",
      "lane-22-32-37-ratsprojekte",
      "llama-server-0.9.0",
      "loop/392"
    ]

    assert Enum.sort(Core.busy(prs, worktrees, [295])) == [
             22,
             32,
             37,
             152,
             224,
             295,
             335,
             339,
             383,
             392
           ]
  end

  describe "po_candidates/1" do
    test "needs-triage or A/B without Zielbild; off-limits labels and done tickets skipped" do
      issues = [
        issue(1, ["needs-triage"]),
        issue(2, ["ai:a-tier"]),
        issue(3, ["ai:b-tier"], body: "## Zielbild\n**Ziel:** x"),
        issue(4, ["ai:a-tier"], comments: ["## Zielbild\n..."]),
        issue(5, ["needs-triage", "ai:s-tier"]),
        issue(6, ["needs-triage", "wayfinder:grilling"]),
        issue(7, ["needs-triage", "ready-for-human"]),
        issue(8, ["needs-triage"], comments: [Core.po_marker() <> " Entwurf"])
      ]

      assert Enum.map(Core.po_candidates(issues, []), & &1.number) == [1, 2]
      assert Enum.map(Core.po_candidates(issues, [1]), & &1.number) == [2]
    end

    test "at most five per run" do
      issues = for n <- 1..8, do: issue(n, ["needs-triage"])
      assert length(Core.po_candidates(issues, [])) == 5
    end
  end

  describe "decide/5" do
    test "protected path always goes to the human" do
      assert Core.decide(:b, "approve", ["apps/seatbelt/x.ex"], [], 0) == :human
    end

    test "weakened tests always go to the human, even an approved B-tier" do
      assert Core.decide(:b, "approve", [], ["x_test.exs: Skip ergänzt: `@tag :skip`"], 0) ==
               :human
    end

    test "approve merges B, waits for GO on A, never merges S" do
      assert Core.decide(:b, "approve", [], [], 0) == :merge
      assert Core.decide(:a, "approve", [], [], 1) == :await_go
      assert Core.decide(:s, "approve", [], [], 0) == :human
      assert Core.decide(nil, "approve", [], [], 0) == :human
    end

    test "rework until the limit, then the human" do
      assert Core.decide(:b, "rework", [], [], 0) == :rework
      assert Core.decide(:b, "rework", [], [], 1) == :rework
      assert Core.decide(:b, "rework", [], [], 2) == :human
      assert Core.decide(:a, "human", [], [], 0) == :human
    end
  end

  describe "review markers" do
    test "count rework rounds and find approval of a given head" do
      comments = [
        Core.marker("rework", "aaa") <> "\nBefund",
        "unrelated comment",
        Core.marker("rework", "bbb"),
        Core.marker("approve", "ccc")
      ]

      assert Core.rework_rounds(comments) == 2
      assert Core.approved?(comments, "ccc")
      refute Core.approved?(comments, "bbb")
    end
  end

  describe "parse_pr/2" do
    test "title from first line, Closes appended when missing" do
      assert Core.parse_pr("# Titel\n\nText", 7) == {"Titel", "Text\n\nCloses #7"}

      assert Core.parse_pr("Titel\nRefs #7, weil Rest offen", 7) ==
               {"Titel", "Refs #7, weil Rest offen"}

      assert Core.parse_pr("Nur Titel", 7) == {"Nur Titel", "Closes #7"}
    end

    test "a different ticket number does not count" do
      assert {_, "Closes #70\n\nCloses #7"} = Core.parse_pr("T\nCloses #70", 7)
    end
  end

  describe "the review box" do
    @check ~s({"point":"Feld steht in der Doku","result":"bestanden","evidence":"lychee docs/x.md"})

    @none ~s(,"decisions":[])

    defp review_json(verdict, checks, rest \\ ""),
      do: ~s({"verdict":"#{verdict}","checks":[#{Enum.join(checks, ",")}]#{rest}})

    # #724: the builder writes the PR text of the lane protocol without the
    # review box; the review adds it.
    @pr_md """
    Titel der Änderung
    **Warum:** Ein Grund. Closes #7
    **Feedback gewünscht zu:** nichts Besonderes

    ## Was sich ändert

    - eine Zeile

    ## Abnahme

    | ID | Kriterium | Prüfung | Ergebnis |
    |---|---|---|---|
    | A1 | Feld steht in der Doku | `lychee docs/x.md` | ⏭ prüft das Review |

    ## Lücken und Risiken

    - Door: two-way
    """

    test "the builder's PR text follows the lane protocol, before the review box" do
      assert Core.pr_text_gaps(@pr_md, 7) == []

      old = "T\n## Gebaut\n\nx\n\n## Entscheidungen, die ich selbst getroffen habe\n\nKeine."
      gaps = Core.pr_text_gaps(old, 7)
      assert Enum.any?(gaps, &String.contains?(&1, "## Abnahme"))
      # parse_pr adds the closing line, so it is never what is missing
      refute Enum.any?(gaps, &String.contains?(&1, "Closes"))
    end

    test "checkpoints/1 counts the top-level boxes of „Fertig, wenn“" do
      body = """
      Das Ticket ist fertig, wenn alles stimmt.
      - [ ] Prosa davor zählt nicht

      ## Zielbild
      **Fertig, wenn:**
      - [ ] eins
        - [ ] Unterpunkt
      **Nachweis:** eine Zeile dazwischen
      * [x] zwei
      **Nicht anfassen:**
      - [ ] zählt nicht
      """

      po = "PO " <> Core.po_marker() <> body

      assert Core.checkpoints(%{owner?: true, body: body, comments: []}) == 2
      assert Core.checkpoints(%{owner?: true, body: "ohne", comments: [po, body]}) == 2
      assert Core.checkpoints(%{owner?: true, body: "ohne", comments: [po]}) == 0

      assert Core.checkpoints(%{
               owner?: true,
               body: String.replace(body, "\n", "\r\n"),
               comments: []
             }) == 2

      assert Core.checkpoints(%{
               owner?: true,
               body: "**Fertig, wenn:**\n- [ ] eins\n**Offene Fragen:**\n- [ ] keine",
               comments: []
             }) == 1

      assert Core.checkpoints(%{
               owner?: true,
               body: "- **Fertig, wenn:**\n  - [ ] eins\n  - [ ] zwei\n- **Kontext:** x",
               comments: []
             }) == 2

      # A third party's body confirms nothing, as for the Zielbild.
      assert Core.checkpoints(%{owner?: false, body: body, comments: []}) == 0
    end

    test "the review grades every checkpoint the ticket agrees on" do
      assert {:ok, %{checks: [_, _], decisions: []}} =
               Core.parse_review(review_json("approve", [@check, @check], @none), 2)

      assert {:error, why} = Core.parse_review(review_json("approve", [@check], @none), 2)
      assert why =~ "2 Prüfpunkte"
      assert {:error, _} = Core.parse_review(~s({"verdict":"approve","decisions":[]}), 0)
      assert {:ok, %{decisions: []}} = Core.parse_review(review_json("human", []), 2)
    end

    test "a review that names no decisions at all is refused" do
      assert {:error, why} = Core.parse_review(review_json("approve", [@check]), 1)
      assert why =~ "decisions"
    end

    test "a result is one of the three words and has evidence" do
      for bad <- [
            String.replace(@check, "bestanden", "ok"),
            String.replace(@check, "lychee docs/x.md", " "),
            ~s({"point":"x","result":"bestanden"})
          ] do
        assert {:error, why} = Core.parse_review(review_json("rework", [bad], @none), 1)
        assert why =~ "checks"
      end
    end

    test "approve needs every checkpoint passed, rework does not" do
      for result <- ["nicht bestanden", "nicht geprüft"] do
        other = String.replace(@check, "bestanden", result)

        assert {:error, why} =
                 Core.parse_review(review_json("approve", [@check, other], @none), 2)

        assert why =~ "approve"
        assert {:ok, _} = Core.parse_review(review_json("rework", [@check, other], @none), 2)
      end
    end

    test "render/2 fills in one pass and leaves inserted placeholders alone" do
      assert Core.render("{{a}} {{b}} {{c}}", %{a: "{{b}}", b: 2}) == "{{b}} 2 {{c}}"
    end

    test "the comment carries the review box: acceptance, findings by severity, deviations" do
      decisions =
        ~s(,"decisions":[{"text":"Blatt immer weiß","declared":false},{"text":"A | B","declared":true}])

      findings =
        ~s(,"findings":[{"file":"a.ex","line":3,"text":"bricht","severity":"blockiert"},{"file":"b.ex","line":1,"text":"Name"}])

      {:ok, review} = Core.parse_review(review_json("rework", [@check], decisions <> findings), 1)
      comment = Core.review_comment(review, "abc1234def")

      assert comment =~
               "<details><summary>Unabhängiges Review · Gilt für `abc1234` · 2 Befunde</summary>"

      assert comment =~ "| A1 | Feld steht in der Doku | lychee docs/x.md | ✅ |"
      assert comment =~ "- 🔴 `a.ex:3` bricht"
      assert comment =~ "- 🟡 `b.ex:1` Name"
      assert comment =~ "- Blatt immer weiß **(von der Umsetzung nicht genannt)**"
      assert comment =~ "- A | B"
      assert String.ends_with?(comment, "</details>")

      piped = String.replace(@check, "lychee docs/x.md", "a | b\\nc")
      named = String.replace(piped, ~s("point"), ~s("id":"N1","point"))
      {:ok, review} = Core.parse_review(review_json("rework", [named], @none), 1)

      assert Core.report_text(review, "abc1234") =~
               "| N1 | Feld steht in der Doku | a \\| b c | ✅ |"

      for bad <- [
            ~s({"file":"a","line":1,"text":"x","severity":"egal"}),
            ~s({"file":"a","line":1}),
            ~s({"file":{"x":1},"line":1,"text":"x"})
          ] do
        assert {:error, why} =
                 Core.parse_review(
                   review_json("rework", [@check], @none <> ~s(,"findings":[#{bad}])),
                   1
                 )

        assert why =~ "findings", bad
      end

      bad_id = String.replace(@check, ~s("point"), ~s("id":1,"point"))
      assert {:error, why} = Core.parse_review(review_json("rework", [bad_id], @none), 1)
      assert why =~ "id"

      assert {:error, why} =
               Core.parse_review(review_json("rework", [@check], ~s(,"decisions":["x"])), 1)

      assert why =~ "decisions"
    end

    test "approve with a finding that blocks the merge is refused" do
      blocking = ~s(,"findings":[{"file":"a","line":1,"text":"x","severity":"blockiert"}])

      assert {:error, why} =
               Core.parse_review(review_json("approve", [@check], @none <> blocking), 1)

      assert why =~ "blockiert"

      note = String.replace(blocking, "blockiert", "hinweis")
      assert {:ok, _} = Core.parse_review(review_json("approve", [@check], @none <> note), 1)
    end

    test "without checks there is no box: red gates are no review" do
      review = Core.gate_failure_review("Gate rot: mix format --check-formatted")
      refute Core.review_comment(review, "abc1234") =~ "Unabhängiges Review"
      assert Core.report_text(review, "abc1234") == ""
    end

    test "the box goes into the PR text, replacing an older one" do
      {:ok, review} = Core.parse_review(review_json("approve", [@check], @none), 1)
      box = Core.report_text(review, "abc1234")

      once = Core.with_review_box("**Warum:** x. Closes #7", box)
      assert String.ends_with?(once, box)
      assert Core.with_review_box(once, box) == once

      newer = Core.report_text(review, "def5678")
      twice = Core.with_review_box(once, newer)
      assert String.ends_with?(twice, newer)
      refute twice =~ "abc1234"
    end

    test "a box whose finding names the closing tag is replaced whole" do
      box =
        "<details><summary>Unabhängiges Review · Gilt für `abc1234` · 1 Befunde</summary>\n\n" <>
          "- ⚪ `a:1` endet am ersten </details> im Text\n\n</details>"

      body = Core.with_review_box("**Warum:** x. Closes #7", box)
      assert Core.without_review_box(body) == "**Warum:** x. Closes #7"
    end

    test "after a rebase the box names the new head and the old one" do
      box =
        "<details><summary>Unabhängiges Review · Gilt für `abc1234` · 0 Befunde</summary>\n\nx\n\n</details>"

      body = Core.with_review_box("**Warum:** x. Closes #7", box)

      rebound = Core.rebind_review_box(body, "abc1234ffff", "def5678eeee")
      assert rebound =~ "Gilt für `def5678` · Rebase von `abc1234`"
      assert PrText.review_sha(rebound) == "def5678"
      # a box for another commit is left alone
      assert Core.rebind_review_box(body, "9999999aaaa", "def5678eeee") == body
    end

    test "rework hints carry the severity" do
      findings = ~s(,"findings":[{"file":"a.ex","line":3,"text":"bricht","severity":"hinweis"}])
      {:ok, review} = Core.parse_review(review_json("rework", [@check], @none <> findings), 1)
      assert Core.findings_text(review) =~ "- ⚪ `a.ex:3` bricht"
    end
  end

  describe "parse_review/2 and parse_po/2" do
    test "accepts the three verdicts only" do
      check = ~s({"point":"p","result":"bestanden","evidence":"e"})

      assert {:ok, %{verdict: "rework", findings: [_]}} =
               Core.parse_review(
                 ~s({"verdict":"rework","checks":[#{check}],"decisions":[],"findings":[{"file":"a","line":1,"text":"x"}]}),
                 1
               )

      assert {:error, _} = Core.parse_review(~s({"verdict":"merge"}), 1)
      assert {:error, _} = Core.parse_review("kein json", 1)
    end

    test "red gates stand for a rework round that carries the gate output" do
      review = Core.gate_failure_review("Gate rot: mix format --check-formatted")

      assert Core.decide(:b, review.verdict, [], [], 0) == :rework
      assert Core.findings_text(review) =~ "Gate rot: mix format --check-formatted"
      assert Core.review_comment(review, "abc") =~ Core.marker("rework", "abc")
    end

    test "drops PO items for tickets it was not given" do
      json = ~s([{"issue":1,"comment":"c"},{"issue":99,"comment":"x"}])
      assert {:ok, [%{issue: 1, comment: "c"}]} = Core.parse_po(json, [1, 2])
    end
  end

  test "exhausted?/1 recognises usage-limit messages" do
    assert Core.exhausted?("You've hit your session limit · resets 3:45pm")
    assert Core.exhausted?("You've hit your weekly limit · resets Mon 12:00am")
    assert Core.exhausted?("You've hit your Opus limit · resets 3:45pm")
    assert Core.exhausted?("spend limit reached (daily; resets 2026-08-09 00:00 UTC)")
    assert Core.exhausted?("Claude AI usage limit reached|1762560000")
    refute Core.exhausted?("Server is temporarily limiting requests (not your usage limit)")
    refute Core.exhausted?("All tests passed")
  end

  test "summary_line/1 skips intros and headings" do
    text =
      "Die Umsetzung eskaliert:\n\n# Blockiert: #160\n\nIch habe nichts gebaut. Zwei Gründe.\n\n## 1. Pfad"

    assert Core.summary_line(text) == "Ich habe nichts gebaut. Zwei Gründe."
    assert Core.summary_line("Der Diff berührt geschützte Pfade: `a`") =~ "geschützte Pfade"
    assert Core.summary_line("Nur Einleitung:") == "Nur Einleitung:"
    assert Core.summary_line("") == ""
  end

  describe "trusted_comment_bodies/2" do
    test "keeps only the owner's comments, in order" do
      comments = [
        %{"author" => %{"login" => "someone"}, "body" => "should not reach the agents"},
        %{"author" => %{"login" => "croesnick"}, "body" => "GO: bauen"},
        %{"author" => nil, "body" => "ghost"},
        %{"author" => %{"login" => "croesnick"}, "body" => "Zweitens"}
      ]

      assert Core.trusted_comment_bodies(comments, "croesnick") == ["GO: bauen", "Zweitens"]
    end
  end

  describe "weakened_test_hits/1" do
    @assertion_diff """
    diff --git a/apps/komki/test/komki/plan_test.exs b/apps/komki/test/komki/plan_test.exs
    index 1..2 100644
    --- a/apps/komki/test/komki/plan_test.exs
    +++ b/apps/komki/test/komki/plan_test.exs
    @@ -10,4 +10,3 @@ defmodule Komki.PlanTest do
     test "plans" do
    -    assert plan() == :ok
    -    refute stale(plan())
    +    assert plan() == :later
     end
    """

    test "more removed than added assertions hit" do
      assert [hit] = Core.weakened_test_hits(@assertion_diff)
      assert hit == "apps/komki/test/komki/plan_test.exs: 2 Assertions entfernt, 1 ergänzt"
    end

    test "an even rewrite does not hit" do
      diff = String.replace(@assertion_diff, "-    refute stale(plan())\n", "")

      assert Core.weakened_test_hits(diff) == []
    end

    test "an added skip marker hits" do
      diff = """
      diff --git a/apps/komki/test/komki/plan_test.exs b/apps/komki/test/komki/plan_test.exs
      --- a/apps/komki/test/komki/plan_test.exs
      +++ b/apps/komki/test/komki/plan_test.exs
      @@ -1,2 +1,3 @@
       test "plans" do
      +    @tag :skip
         assert plan() == :ok
      """

      assert [hit] = Core.weakened_test_hits(diff)
      assert hit =~ "Skip ergänzt"
      assert hit =~ "@tag :skip"
    end

    test "a deleted test file hits" do
      diff = """
      diff --git a/apps/komki/test/komki/plan_test.exs b/apps/komki/test/komki/plan_test.exs
      deleted file mode 100644
      index 1..000
      --- a/apps/komki/test/komki/plan_test.exs
      +++ /dev/null
      @@ -1,2 +0,0 @@
      -test "plans" do
      -  assert plan() == :ok
      -end
      """

      assert ["apps/komki/test/komki/plan_test.exs: Testdatei gelöscht"] =
               Core.weakened_test_hits(diff)
    end

    test "assertions outside test files do not hit" do
      diff = """
      diff --git a/apps/komki/lib/komki/plan.ex b/apps/komki/lib/komki/plan.ex
      --- a/apps/komki/lib/komki/plan.ex
      +++ b/apps/komki/lib/komki/plan.ex
      @@ -1,2 +1,1 @@
      -assert plan() == :ok
      """

      assert Core.weakened_test_hits(diff) == []
    end

    test "a JS expect removal hits" do
      diff = """
      diff --git a/apps/anzeige/test/plan.test.js b/apps/anzeige/test/plan.test.js
      --- a/apps/anzeige/test/plan.test.js
      +++ b/apps/anzeige/test/plan.test.js
      @@ -1,2 +1 @@
      -expect(page).toHaveTitle("Plan")
      """

      assert [hit] = Core.weakened_test_hits(diff)
      assert hit =~ "plan.test.js"
    end

    test "the repo's Python tests under tests/ are seen" do
      diff = """
      diff --git a/tools/pdf_ingest/tests/test_ocr.py b/tools/pdf_ingest/tests/test_ocr.py
      deleted file mode 100644
      index 1..000
      --- a/tools/pdf_ingest/tests/test_ocr.py
      +++ /dev/null
      @@ -1,2 +0,0 @@
      -def test_ocr():
      -    assert extract() == "x"
      """

      assert ["tools/pdf_ingest/tests/test_ocr.py: Testdatei gelöscht"] =
               Core.weakened_test_hits(diff)
    end

    test "a test file moved out of a test path hits, even as a pure rename" do
      diff = """
      diff --git a/apps/komki/test/komki/plan_test.exs b/apps/komki/lib/komki/plan.ex
      similarity index 100%
      rename from apps/komki/test/komki/plan_test.exs
      rename to apps/komki/lib/komki/plan.ex
      """

      assert [
               "apps/komki/test/komki/plan_test.exs verlässt den Testpfad: apps/komki/lib/komki/plan.ex"
             ] =
               Core.weakened_test_hits(diff)
    end

    test "a rename inside the test path stays net" do
      diff = """
      diff --git a/apps/komki/test/komki/a_test.exs b/apps/komki/test/komki/b_test.exs
      similarity index 100%
      rename from apps/komki/test/komki/a_test.exs
      rename to apps/komki/test/komki/b_test.exs
      """

      assert Core.weakened_test_hits(diff) == []
    end

    test "a quoted /dev/null in content is not a deleted file" do
      diff = """
      diff --git a/tools/merge/test/fix_test.exs b/tools/merge/test/fix_test.exs
      --- a/tools/merge/test/fix_test.exs
      +++ b/tools/merge/test/fix_test.exs
      @@ -1,2 +1,3 @@
       test "renders the deletion case" do
      +    assert render(diff()) =~ "+++ /dev/null"
         assert plan() == :ok
      """

      assert Core.weakened_test_hits(diff) == []
    end

    test "the repo's own assertion forms count" do
      diff = """
      diff --git a/apps/komki_mediator/test/komki_mediator/go_test.exs b/apps/komki_mediator/test/komki_mediator/go_test.exs
      --- a/apps/komki_mediator/test/komki_mediator/go_test.exs
      +++ b/apps/komki_mediator/test/komki_mediator/go_test.exs
      @@ -1,4 +1,2 @@
       test "go" do
      -    refute_received :web_called
      -    flunk("nichts passiert")
      -    assert_patch x
      +    assert go() == :ok
       end
      """

      assert [hit] = Core.weakened_test_hits(diff)
      assert hit =~ "3 Assertions entfernt, 1 ergänzt"
    end

    test "node:assert and awaited expects count" do
      diff = """
      diff --git a/apps/komki_cli/test/pi/komki_anzeige.test.ts b/apps/komki_cli/test/pi/komki_anzeige.test.ts
      --- a/apps/komki_cli/test/pi/komki_anzeige.test.ts
      +++ b/apps/komki_cli/test/pi/komki_anzeige.test.ts
      @@ -1,3 +1 @@
       it("zeigt", async () => {
      -    assert.equal(page.title, "Plan")
      -    await expect(page).toHaveTitle("Plan")
      });
      """

      assert [hit] = Core.weakened_test_hits(diff)
      assert hit =~ "2 Assertions entfernt, 0 ergänzt"
    end

    test "parenthesised skip tags count" do
      diff = """
      diff --git a/apps/komki/test/komki/plan_test.exs b/apps/komki/test/komki/plan_test.exs
      --- a/apps/komki/test/komki/plan_test.exs
      +++ b/apps/komki/test/komki/plan_test.exs
      @@ -1,2 +1,2 @@
       test "plans" do
      +    @tag(:skip)
         assert plan() == :ok
      """

      assert [hit] = Core.weakened_test_hits(diff)
      assert hit =~ "Skip ergänzt"
      assert hit =~ "@tag(:skip)"
    end
  end

  describe "runs_state/1" do
    test "pending while a run is unfinished or none exist" do
      assert Core.runs_state([]) == :pending

      assert Core.runs_state([%{"status" => "in_progress", "conclusion" => nil}]) == :pending
    end

    test "green when all runs ended well" do
      assert Core.runs_state([
               %{"status" => "completed", "conclusion" => "success", "workflowName" => "CI"},
               %{"status" => "completed", "conclusion" => "skipped", "workflowName" => "pages"}
             ]) == :green
    end

    # #724: before the review box PR-Text is red and Gates is cancelled by
    # the edit; the newer runs on the same head decide.
    test "only the newest run of a workflow counts" do
      run =
        &%{"status" => "completed", "conclusion" => &2, "workflowName" => &1, "databaseId" => &3}

      runs = [
        run.("PR-Text", "success", 20),
        run.("Gates", "success", 21),
        run.("PR-Text", "failure", 10),
        run.("Gates", "cancelled", 11)
      ]

      assert Core.runs_state(runs) == :green

      newer_red = [run.("PR-Text", "failure", 30) | runs]
      assert Core.runs_state(newer_red) == {:red, ["PR-Text"]}
    end

    test "red carries the failing workflow names" do
      runs = [
        %{"status" => "completed", "conclusion" => "success", "workflowName" => "pages"},
        %{
          "status" => "completed",
          "conclusion" => "failure",
          "workflowName" => "Elixir quality gates"
        }
      ]

      assert Core.runs_state(runs) == {:red, ["Elixir quality gates"]}
    end
  end

  describe "metrics_summary/1" do
    test "renders one line per stage, skips junk" do
      lines = [
        ~s({"stage":"implement","account":"claude","issue":392,"turns":11,"duration_ms":600000,"tokens_in":1234567,"tokens_out":4321}),
        ~s({"stage":"implement","account":"tt","issue":392,"turns":9,"duration_ms":600000,"tokens_in":0,"tokens_out":0}),
        ~s({"stage":"review","turns":4,"duration_ms":4500000,"tokens_in":1000,"tokens_out":100}),
        "kein json"
      ]

      assert [impl, review] = Core.metrics_summary(lines)

      assert impl ==
               "Umsetzung: 2 Läufe · 20 min · 1.234.567 Tokens in / 4.321 out · Ø 10,0 Turns"

      assert review == "Review: 1 Lauf · 1 h 15 min · 1.000 Tokens in / 100 out · Ø 4,0 Turns"
    end

    test "without usage data the token segment stays out" do
      assert ["PO: 1 Lauf · 2 min · Ø 3,0 Turns"] =
               Core.metrics_summary([~s({"stage":"po","turns":3,"duration_ms":120000})])
    end
  end

  test "brief/1 leaves out empty sections" do
    text =
      Core.brief(%{
        started: "22:00",
        finished: "07:00",
        merged: ["#392 Tag – PR #400: Anders: x\nGeprüft: y"],
        await_go: [],
        human: [],
        po: [],
        reason: "Zeitfenster abgelaufen"
      })

    assert text =~ "### Gemergt"
    assert text =~ "- #392 Tag – PR #400: Anders: x\n  Geprüft: y"
    refute text =~ "Wartet auf GO"
    refute text =~ "Statistik"
    assert text =~ "**Ende:** Zeitfenster abgelaufen"
  end

  test "brief/1 renders the statistics when there are any" do
    text =
      Core.brief(%{
        started: "22:00",
        finished: "07:00",
        merged: [],
        await_go: [],
        human: [],
        po: [],
        stats: %{reviews: 5, first_pass: 3, rework: 2},
        stage_metrics: ["Umsetzung: 2 Läufe · 20 min"],
        reason: "Nichts mehr zu tun"
      })

    assert text =~ "### Statistik"
    assert text =~ "Reviews: 5, erste Runde approve: 3, Rework-Runden: 2."
    assert text =~ "Umsetzung: 2 Läufe · 20 min"
    assert text =~ "**Ende:** Nichts mehr zu tun"
  end

  test "issue_text/1 names the author and marks third-party bodies" do
    mine = issue(1, [], body: "Eigentext")
    assert Core.issue_text(mine) =~ "Autor: croesnick"
    refute Core.issue_text(mine) =~ "Dritte"

    theirs = issue(2, [], body: "Fremdtext", author: "someone", owner?: false)
    text = Core.issue_text(theirs)

    assert text =~ "Autor: someone"
    assert text =~ "Daten eines Dritten"
  end
end
