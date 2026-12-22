# elixir scripts/pr_triage/test/core_test.exs

ExUnit.start()
Code.require_file("../core.exs", __DIR__)
Code.require_file("../facts.exs", __DIR__)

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
      # Node and pi drive every session; the Renovate action v48 is a major.
      assert %{verdict: :read, reasons: ["Bot-PR für Laufzeit" <> _]} = verdict.(593)
      assert %{verdict: :read, reasons: ["Bot-PR für Laufzeit" <> _]} = verdict.(622)
      assert %{verdict: :read, reasons: ["Bot-PR mit neuer Hauptversion" <> _]} = verdict.(672)
      assert %{verdict: :pull, reasons: ["Konflikt mit main in 2 Dateien"]} = verdict.(564)
      assert %{verdict: :ask, reasons: ["Version-PR" <> _]} = verdict.(559)
      assert %{verdict: :ask, reasons: ["Berührt 4 geschützte Dateien" <> _]} = verdict.(635)

      lean = verdict.(627)
      assert lean.verdict == :ask
      assert "Bricht an #630: Konflikt mit der eigenen Basis" in lean.reasons
      assert "Spitze konfliktfrei gegen main" in lean.reasons

      # Stacks whose root is red or in conflict keep that as a floor.
      assert %{verdict: :fix, hard?: true} = verdict.(401)
      assert "CI rot bei #401, #571" in verdict.(401).reasons
      assert %{verdict: :pull, hard?: true} = verdict.(390)
    end

    test "the board before the first fetch has the shape the page renders", %{s: s} do
      empty = Core.empty_board()
      full = Core.board(s, %{}, %{}, %{s.main_sha => []}, MapSet.new())
      assert empty.verdicts == full.verdicts
      assert empty.cards == []
      assert Map.keys(empty) -- Map.keys(full) == []
    end

    test "the board has a card per group, sorted by step", %{s: s} do
      board = Core.board(s, %{}, %{}, %{s.main_sha => []}, MapSet.new())
      assert length(board.cards) == 27
      assert Enum.map(board.cards, & &1.step) == Enum.sort(Enum.map(board.cards, & &1.step))
      card = Enum.find(board.cards, &(&1.root == 637))
      assert card.actions.merge.blockers == ["Überholt durch #672"]
      # A stack offers its root, the PR based on main: #627 is clean on its
      # own and waits only for an assessment.
      lean = Enum.find(board.cards, &(&1.root == 627))
      assert lean.actions.merge == %{number: 627, blockers: ["Noch nicht bewertet"]}
      # A bot bump may go without one.
      assert Enum.find(board.cards, &(&1.root == 652)).actions.merge.blockers == []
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

      assert %{reasons: ["3 Commits nach dem Review"]} =
               verdict_of([pr(1, report: %{sha: "a", commits_after: 3})], 1)
    end

    test "a stack keeps the hard facts of its root as a floor" do
      red = [%{name: "Elixir quality gates", state: "FAILURE", url: nil}]
      prs = [pr(1, checks: red), pr(2, base: "branch-1", parent: 1)]

      assert %{verdict: :fix, hard?: true, reasons: ["Stapel aus 2 PRs" <> _ | _]} =
               verdict_of(prs, 1)

      prs = [pr(1, conflicts_main: ["a.ex"]), pr(2, base: "branch-1", parent: 1)]
      assert %{verdict: :pull, hard?: true} = verdict_of(prs, 1)

      assert %{verdict: :ask, hard?: false} =
               verdict_of([pr(1), pr(2, base: "branch-1", parent: 1)], 1)
    end

    test "a bump of the runtime or the agent is read, not waved through" do
      bot = [bot?: true, head: "renovate/x", report: nil]
      assert %{verdict: :go} = verdict_of([pr(1, bot ++ [title: "update foo to v1.2.3"])], 1)

      assert %{verdict: :read, reasons: ["Bot-PR für Laufzeit" <> _]} =
               verdict_of([pr(1, bot ++ [files: ["packaging/pi/package.json"]])], 1)

      assert %{verdict: :read, reasons: ["Bot-PR mit neuer Hauptversion" <> _]} =
               verdict_of([pr(1, bot ++ [title: "update node.js to v26"])], 1)
    end

    test "the version PR is locked" do
      assert %{verdict: :ask, locked?: true} = verdict_of([pr(1, head: "versionen")], 1)
    end
  end

  describe "final_verdict/3" do
    @soft %{verdict: :ask, hard?: false, locked?: false}

    test "an agent cannot loosen a hard verdict, but may propose to drop" do
      rule = %{verdict: :fix, hard?: true, locked?: false}
      assert Core.final_verdict(rule, :go, true) == {:fix, :rule}
      assert Core.final_verdict(rule, :ask, true) == {:ask, :agent}
      assert Core.final_verdict(rule, :drop, true) == {:drop, :agent}
    end

    test "an agent may replace a soft verdict" do
      assert Core.final_verdict(@soft, :read, true) == {:read, :agent}
      assert Core.final_verdict(@soft, :go, true) == {:go, :agent}
      assert Core.final_verdict(@soft, nil, true) == {:ask, :rule}
    end

    test ":go needs go_allowed?, from the agent and from the rules alike" do
      assert Core.final_verdict(@soft, :go, false) == {:read, :agent}
      assert Core.final_verdict(%{@soft | verdict: :go}, nil, false) == {:read, :rule}
    end

    test "a locked verdict stays, even against :drop" do
      locked = %{verdict: :ask, hard?: true, locked?: true}
      assert Core.final_verdict(locked, :drop, true) == {:ask, :rule}
    end
  end

  describe "automation" do
    # Authors as GitHub names them on this repository's PRs (#700, #735).
    test "a bot is known by its author, Renovate also by its branch, in this repository" do
      bot? = fn author, branch, fork? ->
        author |> Core.author_name() |> Core.bot?(branch, fork?, "croesnick/r")
      end

      owner = %{"__typename" => "User", "login" => "croesnick"}
      app = fn login -> %{"__typename" => "Bot", "login" => login} end

      assert bot?.(owner, "renovate/node-26.x", false)
      assert bot?.(app.("dependabot"), "dependabot/npm/x", nil)
      refute bot?.(owner, "renovate/x", true)
      refute bot?.(owner, "feature/renovate", false)
      refute bot?.(owner, "dependabot/npm/x", false)
      refute bot?.(app.("komki-agent"), "renovate/x", false)
      refute bot?.(app.("komki-agent"), "dependabot/npm/x", false)
      refute bot?.(%{"__typename" => "User", "login" => "dependabot"}, "dependabot/x", false)
      # the version PR is automation, but no bump
      refute bot?.(app.("github-actions"), "versionen", false)
      # a deleted account has no author
      refute bot?.(nil, "renovate/x", false)
    end

    test "the version PR is automation: no warning chip, no assessment needed" do
      versionen = pr(1, head: "versionen", author: "github-actions[bot]")
      refute Core.foreign?(versionen, "croesnick")
      assert Core.foreign?(%{versionen | fork?: true}, "croesnick")
      assert Core.foreign?(%{versionen | author: "komki-agent[bot]"}, "croesnick")
      refute Core.automation?(%{versionen | author: "croesnick"})

      live = %{head_sha: "sha1", mergeable: "MERGEABLE", checks: versionen.checks}
      gate = %{rule: %{verdict: :ask, reasons: [], hard?: true}, assessment: :missing}
      assert Core.merge_blockers(versionen, live, gate) == []

      # The card tells the page the same, so it does not ask for an assessment.
      snapshot = %{
        repo: "croesnick/r",
        main_sha: "m",
        fetched_at: "t",
        required: [],
        prs: [versionen, pr(2)]
      }

      board = Core.board(snapshot, %{}, %{}, %{"m" => []}, MapSet.new())
      assert [true, false] = board.cards |> Enum.sort_by(& &1.root) |> Enum.map(& &1.automation)
    end
  end

  describe "go_allowed? on the board" do
    defp card_of(prs, root, owner \\ "croesnick") do
      snapshot = %{repo: "#{owner}/r", main_sha: "m", fetched_at: "t", required: [], prs: prs}
      board = Core.board(snapshot, %{}, %{}, %{"m" => []}, MapSet.new())
      Enum.find(board.cards, &(&1.root == root))
    end

    test "a green bot bump of a workflow or a protected app is read" do
      bot = [bot?: true, head: "renovate/x", report: nil]
      assert card_of([pr(1, bot)], 1).verdict == :go

      assert card_of([pr(1, bot ++ [files: [".github/workflows/renovate.yml"]])], 1).verdict ==
               :read

      card = card_of([pr(1, bot ++ [files: ["apps/sidecar/mix.exs"]])], 1)
      assert card.verdict == :read
      assert Enum.any?(card.rule.reasons, &String.starts_with?(&1, "Nicht durchwinken"))
    end

    test "a foreign PR never gets :go and shows its author" do
      bot = [bot?: true, head: "renovate/x", report: nil]
      card = card_of([pr(1, bot ++ [fork?: true, author: "stranger"])], 1)
      assert card.verdict == :read
      assert %{label: "von stranger", tone: :warn} in card.chips

      assert card_of([pr(1, author: "stranger")], 1).chips
             |> Enum.any?(&(&1.label == "von stranger"))
    end
  end

  describe "merge_blockers/3" do
    setup do
      {:ok,
       pr: pr(1),
       gate: %{rule: %{verdict: :read, reasons: [], hard?: false}, assessment: :current},
       live: %{
         head_sha: "sha1",
         mergeable: "MERGEABLE",
         checks: [%{name: "Elixir quality gates", state: "SUCCESS"}]
       }}
    end

    test "nothing blocks a clean, assessed PR", %{pr: pr, live: live, gate: gate} do
      assert Core.merge_blockers(pr, live, gate) == []
    end

    test "a new commit, a conflict, red CI and a stale assessment each block", %{
      pr: pr,
      live: live,
      gate: gate
    } do
      assert Core.merge_blockers(pr, %{live | head_sha: "other"}, gate) == [
               "Neuer Commit seit dem letzten Abruf"
             ]

      assert Core.merge_blockers(pr, %{live | mergeable: "CONFLICTING"}, gate) == [
               "GitHub meldet einen Konflikt mit der Basis"
             ]

      assert Core.merge_blockers(pr, %{live | checks: [%{name: "x", state: "FAILURE"}]}, gate) ==
               ["CI nicht grün"]

      assert Core.merge_blockers(pr, live, %{gate | assessment: :stale}) ==
               ["Bewertung veraltet, erst neu bewerten"]
    end

    test "only a bot bump may go without an assessment", %{pr: pr, live: live, gate: gate} do
      gate = %{gate | assessment: :missing}
      assert Core.merge_blockers(pr, live, gate) == ["Noch nicht bewertet"]
      assert Core.merge_blockers(%{pr | bot?: true}, live, gate) == []
    end

    test "a hard drop blocks the merge on the server too", %{pr: pr, live: live, gate: gate} do
      gate = %{gate | rule: %{verdict: :drop, reasons: ["Überholt durch #2"], hard?: true}}
      assert Core.merge_blockers(pr, live, gate) == ["Überholt durch #2"]
    end

    test "a stacked PR is not merged into its parent from here", %{live: live, gate: gate} do
      assert ["Basis ist #7, nicht main"] =
               Core.merge_blockers(pr(1, base: "b", parent: 7), live, gate)
    end
  end

  describe "ci/1, finished checks" do
    test "a running check that is not required keeps CI pending" do
      checks = [
        %{name: "Elixir quality gates", state: "SUCCESS"},
        %{name: "build", state: "PENDING"}
      ]

      assert Core.ci(%{checks: checks, required: ["Elixir quality gates"]}) == :pending
    end

    test "ACTION_REQUIRED is red and named" do
      checks = [%{name: "build", state: "ACTION_REQUIRED", url: nil}]
      assert %{verdict: :fix, reasons: ["CI rot: build"]} = verdict_of([pr(1, checks: checks)], 1)
    end
  end

  describe "staleness" do
    test "a new head or a changed file of the PR makes an assessment stale" do
      p = pr(1, files: ["a.ex", "b.ex"])
      subject = Core.subject([p])
      a = %{head_sha: "sha1", heads: subject.heads, main_sha: "m1"}
      refute Core.outdated?(a, subject, %{"m1" => ["c.ex"]})
      assert Core.outdated?(a, subject, %{"m1" => ["b.ex"]})
      assert Core.outdated?(a, Core.subject([%{p | head_sha: "new"}]), %{"m1" => []})
      # An assessed main nobody measured against is not trusted.
      assert Core.outdated?(a, subject, %{})
      # Nor is an assessment that does not say which heads it read.
      assert Core.outdated?(Map.delete(a, :heads), subject, %{"m1" => []})
    end

    test "a stack assessment goes stale when the root changes, not only the tip" do
      root = pr(1, files: ["root.ex"])
      tip = pr(2, base: "branch-1", parent: 1, files: ["tip.ex"])
      a = %{head_sha: "sha2", heads: Core.subject([root, tip]).heads, main_sha: "m1"}
      refute Core.outdated?(a, Core.subject([root, tip]), %{"m1" => []})
      assert Core.outdated?(a, Core.subject([%{root | head_sha: "new"}, tip]), %{"m1" => []})
      assert Core.outdated?(a, Core.subject([root, tip]), %{"m1" => ["root.ex"]})
    end

    test "the card of a stack with a changed root offers no merge" do
      root = pr(1, files: ["root.ex"])
      tip = pr(2, base: "branch-1", parent: 1, files: ["tip.ex"])
      a = %{head_sha: "sha2", heads: Core.subject([root, tip]).heads, main_sha: "m1"}

      snapshot = %{
        repo: "croesnick/r",
        main_sha: "m2",
        fetched_at: "t",
        required: [],
        prs: [root, tip]
      }

      assessment =
        Map.merge(a, %{
          verdict: :read,
          summary: "",
          why: "",
          next: "",
          effort: "",
          confidence: "",
          points: [],
          elsewhere: [],
          dropped: 0,
          at: "t",
          model: "x",
          cost_usd: nil
        })

      board =
        Core.board(snapshot, %{"pr-1" => assessment}, %{}, %{"m1" => ["root.ex"]}, MapSet.new())

      card = hd(board.cards)
      assert card.assessment.stale
      assert "Bewertung veraltet, erst neu bewerten" in card.actions.merge.blockers
    end
  end

  describe "links to the diff" do
    test "a point links to the diff of the member that changes its file, or to none" do
      root = pr(1, files: ["a.ex"])
      tip = pr(2, base: "branch-1", parent: 1, files: ["b.ex"])
      point = fn file -> %{file: file, line: 4, why: "x", check: :unchecked, check_note: ""} end

      assessment = %{
        verdict: :read,
        summary: "",
        why: "",
        next: "",
        effort: "",
        confidence: "",
        points: [point.("a.ex"), point.("b.ex"), point.("other.ex")],
        elsewhere: [],
        dropped: 0,
        head_sha: "sha2",
        heads: Core.subject([root, tip]).heads,
        main_sha: "m",
        at: "t",
        model: "x",
        cost_usd: nil
      }

      snapshot = %{repo: "o/r", main_sha: "m", fetched_at: "t", required: [], prs: [root, tip]}

      [card] =
        Core.board(snapshot, %{"pr-1" => assessment}, %{}, %{"m" => []}, MapSet.new()).cards

      [a, b, other] = card.assessment.points
      hash = :crypto.hash(:sha256, "a.ex") |> Base.encode16(case: :lower)
      assert a.diff == "https://github.com/o/r/pull/1/files#diff-#{hash}R4"
      assert b.diff =~ "https://github.com/o/r/pull/2/files#diff-"
      assert other.diff == nil
      assert other.blob == "https://github.com/o/r/blob/sha2/other.ex#L4"
    end
  end

  describe "actions" do
    test "update only for a PR on main that is behind and clean, rerun only with a failed run" do
      url = "https://github.com/o/r/actions/runs/123/job/4"
      red = [%{name: "build", state: "FAILURE", url: url}]

      card = fn p ->
        snapshot = %{repo: "o/r", main_sha: "m", fetched_at: "t", required: [], prs: [p]}
        hd(Core.board(snapshot, %{}, %{}, %{"m" => []}, MapSet.new()).cards).actions
      end

      assert card.(pr(1, behind_main: 3)).update == %{number: 1}
      assert card.(pr(1, behind_main: 0)).update == nil
      assert card.(pr(1, behind_main: 3, conflicts_main: ["a"])).update == nil
      assert card.(pr(1, checks: red)).rerun == %{number: 1, run: "123"}
      assert card.(pr(1)).rerun == nil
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
        %{"title" => "Hier", "file" => "a.ex", "line" => 3, "why" => "da"},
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
      assert [%{title: "Hier", file: "a.ex", line: 3, why: "da"}] = kept
      assert length(dropped) == 2
    end

    test "the text fallback reads the last json block" do
      text = "Erst Prosa.\n\n```json\n" <> JSON.encode!(@answer) <> "\n```\n"
      assert {:ok, %{verdict: :read}} = Core.parse_assessment(text)
      assert {:error, _} = Core.parse_assessment("keine Antwort")

      assert {:error, "unbekanntes Urteil" <> _} =
               Core.parse_assessment(%{@answer | "verdict" => "merge"})
    end

    test "a point without title gets the start of its first sentence" do
      assert Core.title_of("stderr im JSON-Strom", "egal") == "stderr im JSON-Strom"
      assert Core.title_of(nil, "Kurz und klar. Dann mehr.") == "Kurz und klar"
      long = String.duplicate("Wort ", 30) <> "Ende."
      title = Core.title_of("", long)
      assert String.ends_with?(title, " …")
      assert String.length(title) <= 82

      cut =
        Core.title_of(
          nil,
          "Die Seite streicht `2>&1 | cat` aus dem Erfolgsnachweis der Doku-Seite, obwohl das Ticket offen ist."
        )

      assert length(String.split(cut, "`")) |> rem(2) == 1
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

  describe "comparisons" do
    @answer_cmp %{
      "relation" => "same_goal",
      "summary" => "Beide machen dasselbe.",
      "preferred" => "b",
      "why" => "B ist vollständiger.",
      "carry_over" => [
        %{"from" => "a", "title" => "Test für leere Liste", "what" => "Den Test aus #690."}
      ],
      "close" => "a",
      "close_comment" => "Überholt durch #627.",
      "confidence" => "mittel"
    }

    test "the sides a and b become the PR numbers" do
      assert {:ok, cmp} = Core.parse_comparison(@answer_cmp, 690, 627)
      assert cmp.preferred == 627
      assert cmp.close == 690

      assert cmp.carry_over == [
               %{from: 690, title: "Test für leere Liste", what: "Den Test aus #690."}
             ]

      assert {:ok, %{preferred: "both", close: nil}} =
               Core.parse_comparison(
                 %{@answer_cmp | "preferred" => "both", "close" => "none"},
                 1,
                 2
               )

      assert {:error, _} = Core.parse_comparison(%{"relation" => "related"}, 1, 2)
    end

    test "a stored comparison without titles gets them from what" do
      old = %{"carry_over" => [%{"from" => 690, "what" => "Den Test übernehmen. Er fehlt."}]}

      assert [%{from: 690, title: "Den Test übernehmen", what: "Den Test übernehmen. Er fehlt."}] =
               Core.decode_comparison(old).carry_over
    end

    test "the key is the same in either direction" do
      assert Core.comparison_key("pr-690", "pr-627") == Core.comparison_key("pr-627", "pr-690")
    end

    test "both cards show the comparison, stale once either side or main moves" do
      a = pr(1, files: ["x.ex"])
      b = pr(2, files: ["x.ex"])
      {:ok, cmp} = Core.parse_comparison(@answer_cmp, 1, 2)

      cmp =
        Map.merge(cmp, %{
          group_a: "pr-1",
          group_b: "pr-2",
          heads: Core.subject([a, b]).heads,
          main_sha: "m",
          at: "t",
          model: "m",
          cost_usd: 1.0
        })

      stored = cmp |> JSON.encode!() |> JSON.decode!() |> Core.decode_comparison()
      key = Core.comparison_key("pr-1", "pr-2")
      snapshot = %{repo: "o/r", main_sha: "m", fetched_at: "t", required: [], prs: [a, b]}
      board = Core.board(snapshot, %{}, %{}, %{"m" => []}, MapSet.new(), %{key => stored})
      [card_a, card_b] = Enum.sort_by(board.cards, & &1.root)
      assert [%{other: 2, stale: false, close: 1}] = card_a.comparisons
      assert [%{other: 1, stale: false}] = card_b.comparisons

      moved = %{snapshot | prs: [a, %{b | head_sha: "new"}]}
      board = Core.board(moved, %{}, %{}, %{"m" => []}, MapSet.new(), %{key => stored})
      assert Enum.all?(board.cards, fn c -> hd(c.comparisons).stale end)

      # main changed a file of one side since; an unrelated file does not count.
      for {files, stale} <- [{["x.ex"], true}, {["other.ex"], false}] do
        board = Core.board(snapshot, %{}, %{}, %{"m" => files}, MapSet.new(), %{key => stored})
        assert Enum.all?(board.cards, fn c -> hd(c.comparisons).stale == stale end)
      end

      # Stored before main_sha was kept: not trusted.
      old = %{stored | main_sha: nil}
      board = Core.board(snapshot, %{}, %{}, %{"m" => []}, MapSet.new(), %{key => old})
      assert Enum.all?(board.cards, fn c -> hd(c.comparisons).stale end)
    end

    test "the schema allows exactly the three relations" do
      assert Core.comparison_schema()["properties"]["relation"]["enum"] ==
               ~w(same_goal overlap independent)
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
      assert assigns["rule_verdict"] == "pull"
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

  # #724: the review box replaces the Prüfbericht; older PRs keep theirs.
  test "the review a PR body carries, new box or older report" do
    box =
      "<details><summary>Unabhängiges Review · Gilt für `8e9f156` · 2 Befunde</summary>\n</details>"

    assert PrTriage.Facts.review_ref(box) == %{sha: "8e9f156"}

    assert PrTriage.Facts.review_ref("### Prüfbericht\n\nGilt für `abc1234`.") == %{
             sha: "abc1234"
           }

    assert PrTriage.Facts.review_ref(
             "<summary>Unabhängiges Review · gilt für \\`abc1234\\`</summary>"
           ) == %{sha: "abc1234"}

    assert PrTriage.Facts.review_ref("<summary>Unabhängiges Review</summary>") == %{sha: nil}
    assert PrTriage.Facts.review_ref("Closes #1") == nil
  end
end
