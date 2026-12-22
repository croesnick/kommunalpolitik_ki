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

  describe "ticket" do
    test "only `Closes` owes the full list, and a comment in the template counts for nothing" do
      assert Abnahme.closes("Closes #1, closes #2. Refs #3 <!-- Closes #4 -->") == [1, 2]
    end

    test "points get their own ID or their position; nested points belong to the parent" do
      ticket = """
      ## Ziel
      - kein Kriterium
      ## Fertig, wenn
      - [ ] ein Befehl gibt aus:
        - Zeile
        - Zeile
      - [x] zweitens
      ## Zu messen / Zu verifizieren
      1. drittens
      ## Nicht anfassen
      - N1: Schlüssel
      - **N2**: Board
      ## Kontext
      - egal
      """

      assert Abnahme.criteria(ticket) == ~w(A1 A2 A3 N1 N2)
    end

    test "a section without a list is one point, an empty one none" do
      assert Abnahme.criteria("## Fertig wenn\n\n## Nicht anfassen\n\nDas Journal.\r\nMehr.") == [
               "N1"
             ]
    end

    test "the owner's latest Zielbild with criteria replaces the ticket; others do not" do
      comment = fn author, body -> %{"author_association" => author, "body" => body} end
      issue = "## Fertig wenn\n- eins"
      new = "## Zielbild\n## Fertig wenn\n- eins\n- zwei"

      text = fn comments -> issue |> Abnahme.criteria_text(comments) |> Abnahme.criteria() end
      assert text.([comment.("OWNER", new)]) == ~w(A1 A2)
      assert text.([comment.("NONE", new)]) == ~w(A1)
      assert text.([comment.("OWNER", "## Zielbild\nnur Prosa")]) == ~w(A1)
    end
  end

  describe "coverage" do
    test "ranges, lists and prefixes in the ID cell" do
      assert Abnahme.row_ids("A4–A6") == [{nil, "A4"}, {nil, "A5"}, {nil, "A6"}]
      assert Abnahme.row_ids("A1, N2") == [{nil, "A1"}, {nil, "N2"}]
      assert Abnahme.row_ids("#12 A1") == [{12, "A1"}]
      assert Abnahme.row_ids("Extra") == []
    end

    test "a point without a row is named" do
      assert Abnahme.uncovered([row(id: "A1"), row(id: "N1")], [{7, ~w(A1 A2 N1)}]) == [
               "A2: Punkt aus #7 fehlt in der Tabelle"
             ]

      assert Abnahme.uncovered([row(id: "#7 A1")], [{7, ~w(A1)}]) == []
    end

    test "with two tickets the row must say which one" do
      tickets = [{7, ~w(A1)}, {8, ~w(A1)}]
      assert Abnahme.uncovered([row(id: "#7 A1"), row(id: "#8 A1")], tickets) == []
      assert [_, _] = Abnahme.uncovered([row(id: "A1")], tickets)
    end
  end

  describe "diff" do
    test "a named path must be touched; commands and foreign paths are no paths" do
      body =
        "## Was sich ändert\n\n- `scripts/a.exs:3`, `docs/x/`, `mix test`, `try/rescue`, `apps/weg.ex`\n\n## Abnahme"

      assert [reason] = Abnahme.false_paths(body, ["scripts/a.exs", "docs/x/y.md"], @top)
      assert reason =~ "apps/weg.ex"
    end

    test "directories and patterns match whole names" do
      assert Abnahme.touched?("scripts/agent_app*", ["scripts/agent_app/logo.png"])
      assert Abnahme.touched?("scripts/agent_app*", ["scripts/agent_app.exs"])
      refute Abnahme.touched?("scripts/a", ["scripts/ab.exs"])
      refute Abnahme.touched?("docs/x.md", ["docs/xamd"])
    end
  end

  describe "tests" do
    test "each kind of test file has its command, anything else none" do
      assert Abnahme.cited_tests("`apps/a/test/x_test.exs:12`, `mix test`, `lib/x.ex`") ==
               [{"apps/a/test/x_test.exs", "12"}]

      assert Abnahme.command({"apps/a/test/x_test.exs", "12"}) ==
               {"apps/a", "mix", ["test", "test/x_test.exs:12"]}

      assert {".", "elixir", ["scripts/x/test/x_test.exs"]} =
               Abnahme.command({"scripts/x/test/x_test.exs", nil})

      assert {".", "node", _} = Abnahme.command({"apps/a/test/pi/x.test.ts", nil})

      assert {"tools/t", "uv", ["run", "pytest", "tests/test_x.py"]} =
               Abnahme.command({"tools/t/tests/test_x.py", nil})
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
    @test {"scripts/x/test/x_test.exs", nil}

    defp judge(fields, outcome \\ nil, changed \\ []),
      do: row(fields) |> Abnahme.judge(%{@test => outcome}, changed, @top) |> elem(0)

    test "a claimed test holds only if CI saw it pass" do
      check = [check: "`scripts/x/test/x_test.exs`"]
      assert judge(check, {:passed, 1}) == :ok
      for outcome <- [:failed, :empty, :missing], do: assert(judge(check, outcome) == :red)
    end

    test "a failed row blocks, unless a human decides it" do
      assert judge(result: :failed, check: "Lauf") == :red
      assert judge(result: :failed, check: "Urteil im Review") == :info
      assert judge(result: :not_run, check: "`scripts/x/test/x_test.exs`") == :info
      assert judge(result: nil) == :red
    end

    test "„Nicht anfassen“ by the diff is red when the diff touches the path" do
      row = [id: "N1", criterion: "`apps/a/config.ex` bleibt", check: "Diff"]
      assert judge(row, nil, ["apps/a/config.ex"]) == :red
      assert judge(row, nil, ["apps/a/other.ex"]) == :info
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
      git.(["add", "README.md"])
      git.(["commit", "-qm", "base"])
      git.(["switch", "-qc", "pr"])
      write.("lib/neu.ex", "x")

      for {name, assertion} <- [gut: "assert true", schlecht: "assert false"] do
        write.("lib/#{name}_test.exs", """
        ExUnit.start()
        defmodule T do
          use ExUnit.Case
          test("t", do: #{assertion})
        end
        """)
      end

      git.(["add", "lib"])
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
      assert File.read!(Path.join(dir, "summary.md")) =~ "`lib/gut_test.exs`: 1 bestanden"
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
      assert out =~ "A1: Punkt aus #1 fehlt"
    end

    test "a ticket without recognizable criteria is named, not passed over", %{tmp_dir: dir} do
      assert {out, 0} = script("run", repo(dir), String.replace(@body, "Closes #1", "Closes #2"))
      assert out =~ "In #2 ist kein „Fertig wenn“ zu erkennen"
    end

    test "a PR without a text is red, not a crash", %{tmp_dir: dir} do
      assert {out, 1} = script("run", repo(dir), "")
      assert out =~ "hat keine Abnahme-Tabelle"
    end

    test "plan names the set-ups, and lets only the known bots off", %{tmp_dir: dir} do
      body = String.replace(@body, "lib/gut_test.exs", "apps/a/test/x_test.exs")
      assert {out, 0} = script("plan", dir, body)
      assert out =~ "run=true\nmix=true\nnode=false"
      assert {out, 0} = script("plan", dir, "", "dependabot[bot]")
      assert out =~ "run=false"
      assert {out, 0} = script("plan", dir, "", "komki-agent[bot]")
      assert out =~ "run=true"
    end
  end
end
