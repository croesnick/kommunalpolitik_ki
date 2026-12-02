# elixir scripts/pr_triage/test/core_test.exs

ExUnit.start()
Code.require_file("../core.exs", __DIR__)

defmodule PrTriage.CoreTest do
  use ExUnit.Case, async: true

  alias PrTriage.Core

  # The 64 open PRs of 2026-12-02 as facts.exs gathered them, PR bodies left out.
  @fixture Path.expand("fixtures/snapshot-2026-12-02.json", __DIR__)

  defp snapshot do
    json = @fixture |> File.read!() |> JSON.decode!()

    %{
      repo: json["repo"],
      main_sha: json["main_sha"],
      fetched_at: json["fetched_at"],
      required: json["required"],
      prs: Enum.map(json["prs"], &Core.decode_pr/1)
    }
  end

  defp pr(number, extra \\ []) do
    Map.merge(
      %{
        number: number,
        title: "PR #{number}",
        url: "https://github.com/o/r/pull/#{number}",
        author: "croesnick",
        bot?: false,
        fork?: false,
        draft?: false,
        labels: [],
        base: "main",
        head: "branch-#{number}",
        head_sha: "sha#{number}",
        parent: nil,
        additions: 10,
        deletions: 2,
        files: ["README.md"],
        behind_main: 0,
        conflicts_main: [],
        conflicts_base: [],
        adds_nothing?: false,
        mergeable: "MERGEABLE",
        checks: [%{name: "Elixir quality gates", state: "SUCCESS", url: nil}],
        required: ["Elixir quality gates"],
        removed_lines: %{},
        report: %{sha: "abc", commits_after: 0},
        body: "",
        tickets: []
      },
      Map.new(extra)
    )
  end

  defp verdict_of(prs, number) do
    by = Map.new(prs, &{&1.number, &1})
    group = Enum.find(Core.groups(prs), &(number in &1.members))
    Core.rule_verdict(group, by, Core.superseded(prs))
  end

  describe "the recorded snapshot" do
    setup do
      s = snapshot()
      {:ok, s: s, by: Map.new(s.prs, &{&1.number, &1}), groups: Core.groups(s.prs)}
    end

    test "64 PRs fold into 27 groups, the Lean stack is one of them", %{groups: groups} do
      assert length(groups) == 27
      lean = Enum.find(groups, &(&1.root == 627))
      assert length(lean.members) == 34
      assert lean.tip == 686
      assert hd(lean.members) == 627
      assert Enum.at(lean.members, 1) == 630
    end

    test "a Renovate bump of the same pin supersedes the older one", %{s: s} do
      assert Core.superseded(s.prs) == %{637 => 672}
    end

    test "rule verdicts of known cases", %{s: s, by: by, groups: groups} do
      sup = Core.superseded(s.prs)
      verdict = fn root -> Core.rule_verdict(Enum.find(groups, &(&1.root == root)), by, sup) end

      assert %{verdict: :drop, hard?: true} = verdict.(637)
      # A red docs build is not a required check, the triage stops on it anyway.
      assert %{verdict: :pull, hard?: true, reasons: ["CI rot: build" <> _]} = verdict.(621)
      assert %{verdict: :go} = verdict.(652)
      # Node 26 and the Renovate action v48 are majors: a person runs them once.
      assert %{verdict: :read, reasons: ["Bot-PR mit neuer Hauptversion" <> _]} = verdict.(593)
      assert %{verdict: :read} = verdict.(672)
      assert %{verdict: :pull, reasons: ["Konflikt mit main in 2 Dateien"]} = verdict.(564)
      assert %{verdict: :ask, reasons: ["Version-PR" <> _]} = verdict.(559)
      assert %{verdict: :ask, reasons: ["Berührt 4 geschützte Dateien" <> _]} = verdict.(635)

      lean = verdict.(627)
      assert lean.verdict == :ask
      assert "Bricht an #630: Konflikt mit der eigenen Basis" in lean.reasons
      assert "Spitze konfliktfrei gegen main" in lean.reasons

      assert "CI rot bei #401, #571" in verdict.(401).reasons
    end

    test "the board has a card per group, sorted by step", %{s: s} do
      board = Core.board(s, %{}, %{}, %{s.main_sha => []}, MapSet.new())
      assert length(board.cards) == 27
      assert Enum.map(board.cards, & &1.step) == Enum.sort(Enum.map(board.cards, & &1.step))
      card = Enum.find(board.cards, &(&1.root == 637))
      assert card.actions.merge.blockers == ["Überholt durch #672"]
      # A stack offers its root, the PR based on main: #627 is clean on its own.
      lean = Enum.find(board.cards, &(&1.root == 627))
      assert lean.actions.merge == %{number: 627, blockers: []}
      assert card.source == :rule
      assert JSON.encode!(board) =~ ~s("repo":"croesnick/kommunalpolitik_ki")
    end

    test "every stack member is in exactly one group", %{s: s, groups: groups} do
      members = Enum.flat_map(groups, & &1.members)
      assert Enum.sort(members) == Enum.sort(Enum.map(s.prs, & &1.number))
    end
  end

  describe "ci/1" do
    test "a failed check that is not required still makes it red" do
      checks = [
        %{name: "Elixir quality gates", state: "SUCCESS"},
        %{name: "build", state: "FAILURE"}
      ]

      assert Core.ci(%{checks: checks, required: ["Elixir quality gates"]}) == :red
    end

    test "a required check that never reported is pending" do
      assert Core.ci(%{checks: [], required: ["Elixir quality gates"]}) == :pending
    end

    test "without branch protection every check counts" do
      assert Core.ci(%{checks: [%{name: "a", state: "SUCCESS"}], required: []}) == :green
      assert Core.ci(%{checks: [], required: []}) == :none
    end
  end

  describe "rule_verdict/3" do
    test "stacked PRs form one group named after the root" do
      prs = [pr(1), pr(2, base: "branch-1", parent: 1), pr(3, base: "branch-2", parent: 2)]
      assert [%{id: "pr-1", members: [1, 2, 3], tip: 3}] = Core.groups(prs)
    end

    test "a PR whose tree equals main adds nothing" do
      assert %{verdict: :drop, hard?: true} = verdict_of([pr(1, adds_nothing?: true)], 1)
    end

    test "red CI comes before a conflict" do
      prs = [
        pr(1,
          checks: [%{name: "Elixir quality gates", state: "FAILURE", url: nil}],
          conflicts_main: ["a"]
        )
      ]

      assert %{verdict: :fix, hard?: true} = verdict_of(prs, 1)
    end

    test "a protected path needs the person, a missing report needs rework" do
      assert %{verdict: :ask, hard?: false} =
               verdict_of([pr(1, files: ["apps/komki_policy/lib/x.ex"])], 1)

      assert %{verdict: :fix, hard?: false} = verdict_of([pr(1, report: nil)], 1)
    end

    test "a clean, green, reported PR is for reading; commits after the report are named" do
      assert %{verdict: :read, reasons: []} = verdict_of([pr(1)], 1)

      assert %{reasons: ["3 Commits nach dem Prüfbericht"]} =
               verdict_of([pr(1, report: %{sha: "a", commits_after: 3})], 1)
    end
  end

  describe "final_verdict/3" do
    test "an agent cannot loosen a hard verdict, but may propose to drop" do
      rule = %{verdict: :fix, hard?: true}
      assert Core.final_verdict(rule, :go, []) == {:fix, :rule}
      assert Core.final_verdict(rule, :ask, []) == {:ask, :agent}
      assert Core.final_verdict(rule, :drop, []) == {:drop, :agent}
    end

    test "an agent may replace a soft verdict, but :go on a protected path becomes :read" do
      rule = %{verdict: :ask, hard?: false}
      assert Core.final_verdict(rule, :read, ["apps/sidecar/x"]) == {:read, :agent}
      assert Core.final_verdict(rule, :go, ["apps/sidecar/x"]) == {:read, :agent}
      assert Core.final_verdict(rule, :go, []) == {:go, :agent}
      assert Core.final_verdict(rule, nil, []) == {:ask, :rule}
    end
  end

  describe "merge_blockers/3" do
    setup do
      {:ok,
       pr: pr(1),
       live: %{
         head_sha: "sha1",
         mergeable: "MERGEABLE",
         checks: [%{name: "Elixir quality gates", state: "SUCCESS"}]
       }}
    end

    test "nothing blocks a clean PR", %{pr: pr, live: live} do
      assert Core.merge_blockers(pr, live, false) == []
    end

    test "a new commit, a conflict, red CI and a stale assessment each block", %{
      pr: pr,
      live: live
    } do
      assert Core.merge_blockers(pr, %{live | head_sha: "other"}, false) == [
               "Neuer Commit seit dem letzten Abruf"
             ]

      assert Core.merge_blockers(pr, %{live | mergeable: "CONFLICTING"}, false) == [
               "GitHub meldet einen Konflikt mit der Basis"
             ]

      assert Core.merge_blockers(pr, %{live | checks: [%{name: "x", state: "FAILURE"}]}, false) ==
               ["CI nicht grün"]

      assert Core.merge_blockers(pr, live, true) == ["Bewertung veraltet, erst neu bewerten"]
    end

    test "a stacked PR is not merged into its parent from here", %{live: live} do
      assert ["Basis ist #7, nicht main"] =
               Core.merge_blockers(pr(1, base: "b", parent: 7), live, false)
    end
  end

  describe "staleness" do
    test "a new head or a changed file of the PR makes an assessment stale" do
      a = %{head_sha: "sha1", main_sha: "m1"}
      p = pr(1, files: ["a.ex", "b.ex"])
      refute Core.outdated?(a, p, %{"m1" => ["c.ex"]})
      assert Core.outdated?(a, p, %{"m1" => ["b.ex"]})
      assert Core.outdated?(%{a | head_sha: "new"}, p, %{"m1" => []})
      # An assessed main nobody measured against is not trusted.
      assert Core.outdated?(a, p, %{})
    end
  end

  describe "agent output" do
    @answer %{
      "verdict" => "read",
      "summary" => "Fix.",
      "why" => "Weil.",
      "next" => "Mergen.",
      "effort" => "keiner",
      "points" => [
        %{"file" => "a.ex", "line" => 3, "why" => "da"},
        %{"file" => "a.ex", "line" => 99, "why" => "gibt es nicht"},
        %{"file" => "gone.ex", "line" => 1, "why" => "Datei fehlt"},
        %{"file" => "a.ex", "line" => 3, "why" => "doppelt"}
      ],
      "elsewhere" => [],
      "confidence" => "hoch"
    }

    test "structured output is validated and grounded against the head" do
      assert {:ok, parsed} = Core.parse_assessment(@answer)
      assert parsed.verdict == :read
      {kept, dropped} = Core.ground(parsed.points, %{"a.ex" => 10})
      assert [%{file: "a.ex", line: 3, why: "da"}] = kept
      assert length(dropped) == 2
    end

    test "the text fallback reads the last json block" do
      text = "Erst Prosa.\n\n```json\n" <> JSON.encode!(@answer) <> "\n```\n"
      assert {:ok, %{verdict: :read}} = Core.parse_assessment(text)
      assert {:error, _} = Core.parse_assessment("keine Antwort")

      assert {:error, "unbekanntes Urteil" <> _} =
               Core.parse_assessment(%{@answer | "verdict" => "merge"})
    end

    test "points are capped" do
      many = for n <- 1..9, do: %{file: "a.ex", line: n, why: "x", check: :unchecked}
      {kept, _} = Core.ground(many, %{"a.ex" => 100})
      assert length(kept) == Core.max_points()
    end

    test "verification answers" do
      assert {:ok, {:refuted, "nein"}} =
               Core.parse_verification(%{"result" => "refuted", "note" => "nein"})

      assert {:error, _} = Core.parse_verification(%{"result" => "maybe"})
    end

    test "a stored assessment survives the JSON round trip" do
      {:ok, parsed} = Core.parse_assessment(@answer)

      stored =
        Map.merge(parsed, %{
          dropped: 1,
          head_sha: "h",
          main_sha: "m",
          at: "t",
          model: "x",
          cost_usd: 0.5
        })

      back = stored |> JSON.encode!() |> JSON.decode!() |> Core.decode_assessment()
      assert back.verdict == :read
      assert hd(back.points).check == :unchecked
      assert back.cost_usd == 0.5
    end
  end

  describe "prompts" do
    test "assigns name every member, its head and the rule verdict" do
      s = snapshot()
      by = Map.new(s.prs, &{&1.number, &1})
      group = Enum.find(Core.groups(s.prs), &(&1.root == 390))
      rule = Core.rule_verdict(group, by, %{})
      assigns = Core.assess_assigns(group, by, rule, [{401, ["x.ex"]}], s)
      assert assigns["members"] =~ "#390"
      assert assigns["members"] =~ "#395"
      assert assigns["members"] =~ by[395].head_sha
      assert assigns["rule_verdict"] == "ask"
      assert assigns["overlaps"] =~ "#401"
      assert assigns["texts"] =~ "<pr-text>"
    end

    test "the schema allows exactly the six verdicts" do
      assert Core.assessment_schema()["properties"]["verdict"]["enum"] ==
               ~w(go read pull fix ask drop)
    end
  end

  describe "allowed_request?/4" do
    @h [{"host", "127.0.0.1:4747"}]

    test "reads need a loopback host with our port" do
      assert Core.allowed_request?("GET", @h, 4747, "t")
      assert Core.allowed_request?("GET", [{"host", "localhost:4747"}], 4747, "t")
      refute Core.allowed_request?("GET", [{"host", "evil.example:4747"}], 4747, "t")
      refute Core.allowed_request?("GET", [{"host", "127.0.0.1:80"}], 4747, "t")
    end

    test "writes need the token and, if sent, our origin" do
      refute Core.allowed_request?("POST", @h, 4747, "t")
      assert Core.allowed_request?("POST", [{"x-triage-token", "t"} | @h], 4747, "t")
      refute Core.allowed_request?("POST", [{"x-triage-token", "x"} | @h], 4747, "t")

      refute Core.allowed_request?(
               "POST",
               [{"x-triage-token", "t"}, {"origin", "https://evil.example"} | @h],
               4747,
               "t"
             )

      assert Core.allowed_request?(
               "POST",
               [{"x-triage-token", "t"}, {"origin", "http://127.0.0.1:4747"} | @h],
               4747,
               "t"
             )
    end
  end

  test "run ids come from Actions URLs" do
    assert Core.run_id("https://github.com/o/r/actions/runs/46783301641/job/1") == "46783301641"
    assert Core.run_id("https://example.com/x") == nil
  end
end
