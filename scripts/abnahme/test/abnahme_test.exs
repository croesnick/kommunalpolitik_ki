# elixir scripts/abnahme/test/abnahme_test.exs
#
# The check "Abnahme" (#724): what it reads from a ticket and a PR text, when
# a row is red, and one run of the script itself in a small repository. Each
# red case also shows that the gate can turn red.

ExUnit.start()
Code.require_file("../../abnahme.exs", __DIR__)

defmodule AbnahmeTest do
  use ExUnit.Case, async: true

  @script Path.expand("../../abnahme.exs", __DIR__)
  @top ~w(apps scripts docs AGENTS.md .github)

  defp row(fields),
    do:
      Map.merge(
        %{id: "A1", criterion: "", check: "", result: :passed, text: "✅"},
        Map.new(fields)
      )

  defp ids(ticket), do: ticket |> Abnahme.criteria() |> Enum.map(&elem(&1, 0))

  describe "ticket" do
    test "every keyword GitHub closes with counts, `Refs`, comments and code do not" do
      body = "Closes #1, fixes #2, Resolved: #3. Refs #4 <!-- Closes #5 --> `Closes #6`"
      assert Abnahme.closes(body, "o/r") == [1, 2, 3]
    end

    test "a ticket named with its repository or URL counts, one of another repository does not" do
      body =
        "Closes O/r#1, fixes https://github.com/o/r/issues/2, closes x/r#3, fixes https://github.com/x/r/issues/4"

      assert Abnahme.closes(body, "o/r") == [1, 2]
    end

    test "a Zielbild in the ticket goes before older sections, for each letter" do
      old = "## Zu messen\n- alt\n- älter\n## Nicht anfassen\n- Board\n"

      assert Abnahme.criteria(old <> "## Zielbild\n**Fertig, wenn:**\n- neu\n") ==
               [{"A1", "neu"}, {"N1", "Board"}]
    end

    test "code blocks hide nothing around them" do
      later = "\n```\nx\n```\n"
      assert ids("## Fertig wenn\n- ```sh\n  x\n  ```\n- zwei\n- drei" <> later) == ~w(A1 A2 A3)
      assert ids("## Fertig wenn\n- eins\n```mix x``` läuft\n- zwei" <> later) == ~w(A1 A2)
      assert ids("## Fertig wenn\n- eins\n~~~\n# x\n```\n~~~\n- zwei" <> later) == ~w(A1 A2)
      assert ids("## Fertig wenn\n- eins\n````\n```\n# x\n````\n- zwei") == ~w(A1 A2)
      assert ids("## Fertig wenn\n- eins\n```\n- zwei") == ~w(A1 A2)
    end

    test "a comment line in a code block ends no section" do
      assert ids("## Fertig wenn\n- eins\n  ```sh\n  x\n# kein Titel\n  ```\n- zwei") == ~w(A1 A2)
    end

    test "points get their own ID or their position; nested points belong to the parent" do
      ticket = """
      ## Ziel
      - kein Kriterium
      ## Fertig, wenn
      - [ ] ein Befehl gibt aus:
        - Zeile
      ### Zweiter Teil
      - [x] zweitens
      ## Zu messen / Zu verifizieren
      1. drittens
      ## Nicht anfassen
      - N1: Schlüssel
      - **N2**: Board
      ## Kontext
      - egal
      """

      assert Abnahme.criteria(ticket) == [
               {"A1", "ein Befehl gibt aus:"},
               {"A2", "zweitens"},
               {"A3", "drittens"},
               {"N1", "Schlüssel"},
               {"N2", "Board"}
             ]
    end

    # The form docs/agents/ai-tiers.md prescribes for a Zielbild.
    test "bold labels count like headings" do
      ticket = """
      ## Zielbild
      **Ziel:** etwas
      **Fertig, wenn:**
      - [ ] A1: eins. Prüfung: Test
      - [ ] A2: zwei
      **Nicht anfassen:** die Engine
      **Kontext:** egal
      - egal
      """

      assert Abnahme.criteria(ticket) == [
               {"A1", "eins. Prüfung: Test"},
               {"A2", "zwei"},
               {"N1", "die Engine"}
             ]
    end

    test "a bold label inside a section groups its points" do
      assert ids(
               "## Fertig wenn\n**Kern:**\n- eins\n**Rand:**\n- zwei\n**Nicht anfassen:**\n- drei"
             ) == ~w(A1 A2 N1)
    end

    test "a section without a list is one point, an empty one none" do
      assert ids("## Fertig wenn\n\n## Nicht anfassen\n\nDas Journal.\r\nMehr.") == ["N1"]
    end

    test "the owner's latest Zielbild with criteria replaces the ticket; others do not" do
      comment = fn author, body -> %{"author_association" => author, "body" => body} end
      zielbild = fn n -> "## Zielbild\n**Fertig, wenn:**\n" <> String.duplicate("- x\n", n) end

      text = fn comments ->
        "## Fertig wenn\n- eins" |> Abnahme.criteria_text(comments) |> ids()
      end

      assert text.([comment.("OWNER", zielbild.(3)), comment.("OWNER", zielbild.(2))]) ==
               ~w(A1 A2)

      assert text.([comment.("NONE", zielbild.(2))]) == ~w(A1)
      assert text.([comment.("OWNER", zielbild.(2) <> "<!-- dev-loop:po -->")]) == ~w(A1)
      assert text.([comment.("OWNER", "## Zielbild\nnur Prosa")]) == ~w(A1)
    end
  end

  describe "table" do
    @head "| ID | Kriterium | Prüfung | Ergebnis |\n|---|---|---|---|\n"

    test "only the visible table under „Abnahme“ counts" do
      decoy = @head <> "| A1 | x | Lauf | ✅ |\n"
      real = @head <> "| A1 | x | Lauf | ❌ |\n"

      assert {[%{result: :failed}], []} =
               Abnahme.table("<!--\n#{decoy}-->\n\n## Abnahme\n\n#{real}")

      assert {[%{result: :failed}], []} = Abnahme.table("#{decoy}\n## Abnahme\n\n#{real}")
      assert {_, [problem]} = Abnahme.table("## Abnahme\n\n#{decoy}\n#{real}")
      assert problem =~ "mehr als eine"
      assert {[], [_]} = Abnahme.table("## Abnahme\n\nfolgt")

      hidden = "## Abnahme\n\n#{decoy}\n- ```sh\n  x\n  ```\n\n#{real}\n```\nx\n```\n"
      assert {_, [problem]} = Abnahme.table(hidden)
      assert problem =~ "mehr als eine"
    end

    test "ranges, lists and prefixes in the ID cell" do
      assert Abnahme.row_ids("A4–A6") == [{nil, "A4"}, {nil, "A5"}, {nil, "A6"}]
      assert Abnahme.row_ids("A1, N2") == [{nil, "A1"}, {nil, "N2"}]
      assert Abnahme.row_ids("#12 A1, #13 A1") == [{12, "A1"}, {13, "A1"}]
      assert Abnahme.row_ids("Extra") == []
    end

    test "a point without a row is named" do
      ticket = [{7, [{"A1", "eins"}, {"A2", "zwei"}]}]

      assert Abnahme.uncovered([row(id: "A1")], ticket) == [
               "A2 aus #7 fehlt in der Tabelle: zwei"
             ]

      assert Abnahme.uncovered([row(id: "#7 A1–A2")], ticket) == []
    end

    test "with two tickets the row must say which one" do
      tickets = [{7, [{"A1", "x"}]}, {8, [{"A1", "y"}]}]
      assert Abnahme.uncovered([row(id: "#7 A1"), row(id: "#8 A1")], tickets) == []
      assert [_, _] = Abnahme.uncovered([row(id: "A1")], tickets)
    end

    test "the report shows the ticket's words, not the author's" do
      row = row(criterion: "weichgespült")
      {text, true} = Abnahme.report([row], [{:info, "x"}], [{7, [{"A1", "a | b"}]}], [])
      assert text =~ "| A1 | A1: a \\| b | ✅ | – x |"
      refute text =~ "weichgespült"
    end
  end

  describe "diff" do
    test "a named path must be touched; commands and foreign paths are no paths" do
      body =
        "## Was sich ändert\n\n- `scripts/a.exs:3`, `docs/x/`, `mix test`/`try/rescue`\n### Mehr\n- `apps/weg.ex`\n\n## Abnahme"

      assert [reason] = Abnahme.false_paths(body, ["scripts/a.exs", "docs/x/y.md"], @top)
      assert reason =~ "apps/weg.ex"
    end

    test "directories, patterns, lists and bare names" do
      assert Abnahme.paths("`scripts/{a,b}.exs` und `AGENTS.md`", @top) ==
               ~w(scripts/a.exs scripts/b.exs AGENTS.md)

      assert Abnahme.touched?("scripts/agent_app*", ["scripts/agent_app/logo.png"])
      assert Abnahme.touched?("scripts/agent_app*", ["scripts/agent_app.exs"])
      assert Abnahme.touched?("apps/**/x.ex", ["apps/a/lib/x.ex"])
      assert Abnahme.touched?("mix.exs", ["apps/a/mix.exs"])
      refute Abnahme.touched?("scripts/a", ["scripts/ab.exs"])
      refute Abnahme.touched?("docs/x.md", ["docs/xamd"])
    end
  end

  describe "tests" do
    @tracked ~w(apps/a/test/x_test.exs apps/a/test/z_test.exs apps/b/test/z_test.exs scripts/x/test/y_test.exs)

    test "cited alone, in a command, by a short name" do
      cited = &Abnahme.cited_tests(&1, @tracked)

      assert cited.("`apps/a/test/x_test.exs:12`, `mix test`, `lib/x.ex`") == [
               {"apps/a/test/x_test.exs", "12"}
             ]

      assert cited.("`mix test`/`cd apps/a && mix test test/x_test.exs`") == [
               {"apps/a/test/x_test.exs", nil}
             ]

      assert cited.("`y_test.exs:3`") == [{"scripts/x/test/y_test.exs", nil}]

      assert cited.("`z_test.exs`, `weg_test.exs`") == [
               {"z_test.exs", nil},
               {"weg_test.exs", nil}
             ]

      assert cited.("x_test.exs ohne Backticks") == []
    end

    test "each kind of test file has its command" do
      assert Abnahme.command({"apps/a/test/x_test.exs", "12"}) ==
               {"apps/a", "mix", ["test", "test/x_test.exs:12"]}

      assert Abnahme.command({"scripts/x/test/y_test.exs", nil}) ==
               {".", "elixir", ["scripts/x/test/y_test.exs"]}

      assert {".", "node", _} = Abnahme.command({"apps/a/test/pi/x.test.ts", nil})

      assert {"tools/t", "uv", ["run", "pytest", "tests/test_x.py"]} =
               Abnahme.command({"tools/t/tests/test_x.py", nil})

      assert {:none, _, _} = Abnahme.runner("skills/s/scripts/test_x.py")
    end

    # Summary lines as printed by ExUnit 1.20, node --test and pytest.
    test "a run without an executed test proves nothing" do
      ex = "apps/a/test/x_test.exs"
      assert Abnahme.outcome(ex, "x\nResult: 45 passed\n", 0) == {:passed, 45}
      assert Abnahme.outcome(ex, "Result: 0 tests, 45 excluded\n", 0) == :empty
      assert Abnahme.outcome(ex, "Result: 0 tests, 6 skipped\n", 0) == :empty
      assert Abnahme.outcome(ex, "Result: 5/6 passed\n", 2) == :failed
      assert Abnahme.outcome("a.test.mjs", "# tests 3\n# pass 3\n", 0) == {:passed, 3}
      assert Abnahme.outcome("a.test.mjs", "# tests 0\n# pass 0\n", 0) == :empty

      assert Abnahme.outcome("tools/t/tests/test_x.py", "== 4 passed in 0.1s ==", 0) ==
               {:passed, 4}

      assert Abnahme.outcome("tools/t/tests/test_x.py", "no tests ran", 5) == :empty
    end
  end

  describe "rows" do
    @y "scripts/x/test/y_test.exs"

    defp judge(fields, outcome \\ nil, changed \\ [], points \\ []) do
      ci = %{outcomes: %{{@y, nil} => outcome}, changed: changed, tracked: @tracked, top: @top}
      fields |> row() |> Abnahme.judge(points, ci) |> elem(0)
    end

    test "a claimed test holds only if CI saw it pass" do
      assert judge([check: "`#{@y}`"], {:passed, 1}) == :ok
      assert judge([check: "`#{@y}`"], :unsupported) == :info

      for outcome <- [:failed, :empty, :missing],
          do: assert(judge([check: "`#{@y}`"], outcome) == :red)
    end

    test "a failed row blocks, unless a human alone decides it" do
      assert judge(result: :failed, check: "Lauf") == :red
      assert judge(result: :failed, check: "Urteil im Review") == :info
      assert judge(result: :failed, check: "`#{@y}`, Urteil im Review") == :red
      assert judge(result: :failed, check: "`make x`, Urteil im Review") == :red
      assert judge(result: :not_run, check: "`#{@y}`") == :info
      assert judge(result: nil) == :red
    end

    test "„Nicht anfassen“ by the diff is red for a path of the row, a note for one of the ticket" do
      row = [id: "N1", criterion: "Policy bleibt", check: "Diff"]
      point = [{7, "N1", "`apps/a/` bleibt"}]
      ci = %{outcomes: %{}, changed: ["apps/a/config.ex"], tracked: [], top: @top}
      assert {:info, text} = Abnahme.judge(row(row), point, ci)
      assert text =~ "berührt `apps/a/` aus dem Ticket"

      with_test = row(row |> Keyword.put(:check, "Diff, `#{@y}`"))
      passed = %{ci | outcomes: %{{@y, nil} => {:passed, 1}}, tracked: @tracked}
      assert {:info, text} = Abnahme.judge(with_test, point, passed)
      assert text =~ "1 bestanden<br>der Diff berührt"

      assert {:info, "nicht" <> _} = Abnahme.judge(row(row), point, %{ci | changed: ["apps/b/x"]})

      assert judge([id: "N1", criterion: "`apps/a/` bleibt", check: "Diff"], nil, ["apps/a/x"]) ==
               :red
    end
  end

  describe "the script" do
    # Outside the checkout: git must never find the real repository.
    setup do
      dir =
        Path.join(
          System.tmp_dir!(),
          "abnahme-#{System.unique_integer([:positive])}-#{System.pid()}"
        )

      File.mkdir_p!(dir)
      on_exit(fn -> File.rm_rf!(dir) end)
      {:ok, tmp_dir: dir}
    end

    @body """
    **Warum:** x Closes #1

    ## Was sich ändert

    - `lib/neu.ex`

    ## Abnahme

    | ID | Kriterium | Prüfung | Ergebnis |
    |---|---|---|---|
    | A1 | läuft | `lib/gut_test.exs` | ✅ |

    ## Lücken und Risiken
    """

    # A merge commit whose second parent adds lib/, and a gh that knows ticket 1.
    defp repo(dir) do
      git = fn args ->
        env =
          for {name, _} <- System.get_env(), String.starts_with?(name, "GIT_"), do: {name, nil}

        opts = [
          "-c",
          "user.name=t",
          "-c",
          "user.email=t@example.org",
          "-c",
          "commit.gpgsign=false"
        ]

        {_, 0} = System.cmd("git", opts ++ args, cd: dir, env: env, stderr_to_stdout: true)
      end

      write = fn path, text ->
        path = Path.join(dir, path)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, text)
      end

      git.(["init", "-q", "--template=", "-b", "main"])
      write.("README.md", "x")
      write.("docs/alt.md", String.duplicate("zeile\n", 9))
      git.(["add", "README.md", "docs"])
      git.(["commit", "-qm", "base"])
      git.(["switch", "-qc", "pr"])
      write.("lib/neu.ex", "x")

      for {name, assertion} <- [
            gut: ~s[assert System.get_env("GH_TOKEN") == nil],
            schlecht: "assert false"
          ] do
        write.("lib/#{name}_test.exs", """
        ExUnit.start()
        defmodule T do
          use ExUnit.Case
          test("t", do: #{assertion})
        end
        """)
      end

      for path <- [
            "apps/a/test/x_test.exs",
            ".claude/hooks/test/h_test.exs",
            "tools/t/tests/test_x.py"
          ],
          do: write.(path, "")

      git.(["mv", "docs/alt.md", "docs/neu.md"])
      git.(["add", "lib", "apps", "tools", ".claude"])
      git.(["commit", "-qm", "pr"])
      git.(["switch", "-q", "main"])
      git.(["merge", "-q", "--no-ff", "-m", "merge", "pr"])

      write.("bin/gh", """
      #!/bin/sh
      case "$*" in
        *comments*) echo '[[]]' ;;
        *issues/1*) printf '%s' '{"body": "## Fertig wenn\\n- eins"}' ;;
        *issues/2*) printf '%s' '{"body": "frei"}' ;;
        *) exit 1 ;;
      esac
      """)

      File.chmod!(Path.join(dir, "bin/gh"), 0o755)
      dir
    end

    defp script(command, dir, body, author \\ "o") do
      git = for {name, _} <- System.get_env(), String.starts_with?(name, "GIT_"), do: {name, nil}

      env = [
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
        {"GH_TOKEN", "only-for-tickets"},
        {"BODY", body},
        {"AUTHOR", author},
        {"HEAD_REF", "x"},
        {"HEAD_REPO", "o/r"},
        {"GITHUB_REPOSITORY", "o/r"},
        {"GITHUB_STEP_SUMMARY", Path.join(dir, "summary.md")},
        {"GITHUB_OUTPUT", Path.join(dir, "output")}
      ]

      System.cmd("elixir", [@script, command], cd: dir, env: git ++ env, stderr_to_stdout: true)
    end

    test "a true text is green, with the table in the summary", %{tmp_dir: dir} do
      assert {out, 0} = script("run", repo(dir), @body)
      assert out =~ "Die Abnahme hält."
      summary = File.read!(Path.join(dir, "summary.md"))
      assert summary =~ "| A1 | A1: eins | ✅ | ✅ `lib/gut_test.exs`: 1 bestanden |"
    end

    test "a failing test, a path outside the diff and a missing point are red", %{tmp_dir: dir} do
      body =
        @body
        |> String.replace("gut_test", "schlecht_test")
        |> String.replace("`lib/neu.ex`", "`README.md`")
        |> String.replace("| A1 |", "| A2 |")

      assert {out, 1} = script("run", repo(dir), body)
      assert out =~ "`lib/schlecht_test.exs`: gescheitert"
      assert out =~ "nennt `README.md`"
      assert out =~ "A1 aus #1 fehlt"
    end

    test "a ticket without recognizable criteria is named, not passed over", %{tmp_dir: dir} do
      assert {out, 0} = script("run", repo(dir), String.replace(@body, "Closes #1", "Closes #2"))
      assert out =~ "In #2 ist kein „Fertig wenn“ zu erkennen"
    end

    test "a PR without a text is red, not a crash", %{tmp_dir: dir} do
      assert {out, 1} = script("run", repo(dir), "")
      assert out =~ "steht keine Tabelle"
    end

    test "a rename counts for both names", %{tmp_dir: dir} do
      body = String.replace(@body, "`lib/neu.ex`", "`docs/alt.md`, `docs/neu.md`")
      assert {_, 0} = script("run", repo(dir), body)
    end

    test "a test that lies there but is not tracked is not run", %{tmp_dir: dir} do
      repo(dir)
      File.cp!(Path.join(dir, "lib/gut_test.exs"), Path.join(dir, "lib/fremd_test.exs"))
      assert {out, 1} = script("run", dir, String.replace(@body, "gut_test", "fremd_test"))
      assert out =~ "`lib/fremd_test.exs`: Datei gibt es nicht"
    end

    test "plan names the set-ups, and lets only the known bots off", %{tmp_dir: dir} do
      repo(dir)

      plan = fn test ->
        "plan" |> script(dir, String.replace(@body, "lib/gut_test.exs", test)) |> elem(0)
      end

      assert plan.("lib/gut_test.exs") =~
               "run=true\nmix=false\nnode=false\npython=false\nshfmt=false"

      assert plan.("apps/a/test/x_test.exs") =~ "mix=true\nnode=false"
      assert plan.("tools/t/tests/test_x.py") =~ "python=true"
      assert plan.(".claude/hooks/test/h_test.exs") =~ "shfmt=true"

      assert {out, 0} = script("plan", dir, "", "dependabot[bot]")
      assert out =~ "run=false"
      assert {out, 0} = script("plan", dir, "", "komki-agent[bot]")
      assert out =~ "run=true"
    end
  end
end
