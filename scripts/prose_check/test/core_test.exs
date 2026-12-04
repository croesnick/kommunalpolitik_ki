# elixir scripts/prose_check/test/core_test.exs

ExUnit.start()
Code.require_file("../core.exs", __DIR__)

defmodule ProseCheck.CoreTest do
  use ExUnit.Case, async: true

  alias ProseCheck.Core

  defp check(path, text, banned \\ []), do: Core.findings(Core.segments(path, text), banned)
  defp messages(findings), do: Enum.map(findings, & &1.message)

  describe "segments/2 for Markdown" do
    test "skips fenced code and keeps headings, tables and paragraphs apart" do
      text = """
      # Titel

      Ein Absatz, der den Inhalt erklärt und nicht kurz ist.

      ```bash
      echo "das ist Code"
      ```

      | a | b |
      |---|---|
      """

      kinds = text |> then(&Core.segments("x.md", &1)) |> Enum.map(& &1.kind)
      assert kinds == [:heading, :paragraph, :table]
    end

    test "records line numbers of a block" do
      [heading, paragraph] = Core.segments("x.md", "# T\n\nZeile eins\nZeile zwei\n")
      assert {heading.first, paragraph.first, paragraph.last} == {1, 3, 4}
    end
  end

  describe "segments/2 for code" do
    test "reads Elixir doc heredocs and line comments" do
      code = ~S'''
      defmodule M do
        @moduledoc """
        Reads the file and returns the list of entries.
        """

        # Die Funktion liest die Datei und gibt die Liste zurück.
        def f, do: :ok
      end
      '''

      langs = code |> then(&Core.segments("m.ex", &1)) |> Enum.map(&{&1.kind, &1.lang})
      assert langs == [{:paragraph, :en}, {:comment, :de}]
    end

    test "reads Lean doc blocks" do
      code =
        "/-- The sum of the list is not negative, and it is the same for a copy. -/\ntheorem t : True := trivial\n"

      assert [%{lang: :en, first: 1}] = Core.segments("t.lean", code)
    end
  end

  describe "findings/2" do
    test "a German comment in code is an error" do
      code = "# Die Funktion liest die Datei und gibt die Liste zurück.\ndef f, do: :ok\n"
      assert ["deutscher Kommentar in englischem Code" <> _] = messages(check("m.ex", code))
    end

    test "straight quotes in German prose are an error, inside code they are not" do
      assert [_] = check("x.md", "Der Wert ist \"wahr\" und nicht falsch, das ist klar.\n")

      assert [] =
               check("x.md", "Der Wert `\"wahr\"` ist nicht falsch, das ist für den Test klar.\n")
    end

    test "a table needs a lead-in sentence" do
      assert ["Tabelle ohne einleitenden Satz" <> _] =
               messages(check("x.md", "## Teil\n\n| a |\n|---|\n"))

      assert [] = check("x.md", "Die Tabelle zeigt die Werte:\n\n| a |\n|---|\n")
    end

    test "a banned term is an error when used, not when quoted or in code" do
      used = "Die Provenanzkette ist hier nicht vollständig und wird ergänzt.\n"
      quoted = "Das Wort „Provenanz“ ist nicht gemeint, und `Provenanz` ist Code.\n"
      assert ["Fehlform „Provenanz“" <> _] = messages(check("x.md", used, ["Provenanz"]))
      assert [] = check("x.md", quoted, ["Provenanz"])
    end

    test "a banned term in a table cell is an error" do
      table =
        "Die Tabelle zeigt den Stand:\n\n| Prüfung | Ergebnis |\n|---|---|\n| Provenanz geprüft | ok |\n"

      assert ["Fehlform „Provenanz“" <> _] = messages(check("x.md", table, ["Provenanz"]))
    end

    test "each line with a banned term is reported on its own line" do
      text =
        "Provenanz steht hier.\nDas Wort „Zitat\nüber zwei Zeilen“ ist gemeint.\nProvenanz steht auch hier.\n\n" <>
          "Die Tabelle zeigt den Stand:\n\n| Prüfung | Ergebnis |\n|---|---|\n| ok | ok |\n| Provenanz geprüft | ok |\n"

      assert [1, 4, 11] = "x.md" |> check(text, ["Provenanz"]) |> Enum.map(& &1.line)
    end

    test "a stock phrase is a hint" do
      assert [%{severity: :hint}] =
               check("x.md", "Die Prüfung erfolgt im Rahmen von CI und nicht lokal.\n")
               |> Enum.filter(&String.contains?(&1.message, "im rahmen von"))
    end
  end

  describe "banned_terms/1" do
    test "reads forbidden, FEHLFORM and replace rows, skipping qualified terms" do
      inventory = """
      | Alt (verboten) | Neu (festgelegt) | Kontext |
      |---|---|---|
      | Fähigkeitsfläche | Funktionsumfang | RFC0003 |
      | Kanal-Token; Kanal (pi → Vermittler) | Socket-Token | CLI |

      | Begriff | Status | Folge |
      |---|---|---|
      | Provenanz | FEHLFORM | ersetzen |
      | Wandzeit → Gesamtdauer | „Wandzeit“ FEHLFORM (Lehnübersetzung) | ersetzen |
      | Prüflabel | OFFEN (kein Beleg) | ersetzen durch „Validierungslabels“ (GO) |
      """

      assert Core.banned_terms(inventory) == [
               "Fähigkeitsfläche",
               "Kanal-Token",
               "Provenanz",
               "Wandzeit",
               "Prüflabel"
             ]
    end
  end

  describe "profile/1" do
    test "counts sentences, long sentences and nominal style" do
      text =
        "Die Prüfung der Abhängigkeit ist kurz. Ein Satz. Dann " <>
          String.duplicate("wort ", 30) <> "Ende.\n"

      %{metrics: m} =
        text |> then(&Core.segments("x.md", &1)) |> Enum.map(&%{&1 | lang: :de}) |> Core.profile()

      assert m.sentences == 3
      assert m.long_share == 1 / 3
      assert m.nominal_share > 0
    end
  end

  describe "changed_lines/1" do
    test "reads the new-side ranges of a zero-context diff" do
      diff = "@@ -1,0 +2,3 @@\n+a\n+b\n+c\n@@ -10 +13 @@\n-x\n+y\n@@ -20,2 +23,0 @@\n"
      assert Core.changed_lines(diff) == MapSet.new([2, 3, 4, 13])
    end
  end

  describe "touched/2" do
    defp check_changed(path, text, changed, banned \\ []) do
      path
      |> Core.segments(text)
      |> Core.touched(MapSet.new(changed))
      |> Core.findings(banned)
    end

    test "a new English line in an old German doc block is no error" do
      code = ~S'''
      defmodule M do
        @moduledoc """
        Die Funktion liest die Datei und gibt die Liste der Einträge zurück.
        Sie ist für den Aufruf aus der Kommandozeile und aus den Tests gedacht.
        Reads the file and returns the list of entries in the given order.
        """
      end
      '''

      assert [] = check_changed("m.ex", code, [5])
      assert ["deutscher Kommentar" <> _] = messages(check_changed("m.ex", code, [3]))
    end

    test "an old table without lead-in is no error when only a row changes" do
      text = "# Titel\n\n| a | b |\n|---|---|\n| eins | zwei |\n"
      assert [] = check_changed("x.md", text, [5])
      assert ["Tabelle ohne einleitenden Satz" <> _] = messages(check_changed("x.md", text, [3]))
    end

    test "only changed lines count for quotes and banned terms" do
      text = "Der Wert ist \"wahr\" und nicht falsch.\nDie Provenanz ist hier ganz klar.\n"
      assert [%{line: 2}] = check_changed("x.md", text, [2], ["Provenanz"])
    end

    test "the profile counts only changed lines" do
      text =
        Enum.map_join(1..11, "\n", fn _ ->
          String.duplicate("wort ", 30) <> "und das ist ein langer Satz."
        end) <>
          "\nKurz und klar ist dieser Satz.\n"

      segments = "x.md" |> Core.segments(text) |> Core.touched(MapSet.new([12]))
      assert Core.profile(segments).metrics.max_words < 10
    end

    test "a quotation that starts on an unchanged line still counts as mention" do
      text = "Das Wort „Zitat über\nProvenanz“ ist hier nur erwähnt und nicht verwendet.\n"
      assert [] = check_changed("x.md", text, [2], ["Provenanz"])
    end
  end

  describe "line numbers" do
    test "straight quotes are reported on their line, also in tables" do
      text =
        "Der Wert ist klar und nicht falsch,\nnur hier steht \"wahr\" im Satz.\n\n" <>
          "Die Tabelle zeigt die Werte:\n\n| Wert | Bedeutung |\n|---|---|\n| eins | das \"wahre\" Ergebnis der Prüfung |\n"

      assert [2, 8] = "x.md" |> check(text) |> Enum.map(& &1.line)
    end

    test "a banned term in a block of line comments is reported on its line" do
      code =
        "# The parser reads the input.\n# It keeps the Provenanz of every field.\ndef f, do: :ok\n"

      assert [%{line: 2}] = check("m.ex", code, ["Provenanz"])
    end

    test "German text in a heredoc string is no comment" do
      code = ~S'''
      test "x" do
        text = """
        # Die Funktion liest die Datei und gibt die Liste zurück.
        """
      end
      '''

      assert [] = check("m_test.exs", code)
    end

    test "a German doc block inside a test fixture is no doc" do
      code =
        "test \"x\" do\n  code = ~S'''\n  defmodule M do\n    @moduledoc \"\"\"\n" <>
          "    Die Funktion liest die Datei und gibt die Liste zurück.\n    \"\"\"\n  end\n  '''\nend\n"

      assert [] = check("m_test.exs", code)
    end
  end

  describe "segments/2 for MDX" do
    test "skips frontmatter, imports and JSX lines and reads the prose" do
      text = """
      ---
      title: "Worum es geht"
      ---
      import { Card } from "@astrojs/starlight/components";

      <Card title="Start">

      Der Wert ist "wahr" und nicht falsch, das ist für alle klar.

      </Card>
      """

      assert [%{line: 8, message: "gerade Anführungszeichen" <> _}] = check("x.mdx", text)
    end

    test "keeps prose inside a JSX tag and skips a tag that spans lines" do
      text = """
      <p class="lead">Der Wert ist "wahr" und nicht falsch, das ist für alle klar.</p>

      <Card
        title="Start"
      >
      """

      assert [%{line: 1, message: "gerade Anführungszeichen" <> _}] = check("x.mdx", text)
    end
  end

  describe "the command line with --base" do
    @script Path.expand("../../prose_check.exs", __DIR__)

    # Inside a pre-commit hook, Git exports GIT_DIR, GIT_INDEX_FILE and the
    # like. Inherited, they would point every git call of these tests at the
    # real repo, so the tests drop them.
    @clean_env for {key, _} <- System.get_env(), String.starts_with?(key, "GIT_"), do: {key, nil}

    setup do
      dir = Path.join(System.tmp_dir!(), "prose_check_cli_#{System.unique_integer([:positive])}")
      File.mkdir_p!(Path.join(dir, "sub"))
      on_exit(fn -> File.rm_rf!(dir) end)

      git = fn args ->
        {_, 0} = System.cmd("git", args, cd: dir, env: @clean_env, stderr_to_stdout: true)
      end

      # Before the first write, git must see no repo here; after init, this one.
      {_, outside} =
        System.cmd("git", ["rev-parse", "--git-dir"],
          cd: dir,
          env: @clean_env,
          stderr_to_stdout: true
        )

      assert outside != 0
      git.(["init", "-q"])
      {top, 0} = System.cmd("git", ["rev-parse", "--show-toplevel"], cd: dir, env: @clean_env)
      assert Path.basename(String.trim(top)) == Path.basename(dir)
      git.(["config", "user.email", "t@t"])
      git.(["config", "user.name", "t"])
      git.(["config", "core.hooksPath", "/dev/null"])

      File.write!(
        Path.join(dir, "sub/alt.md"),
        "Der Wert ist \"wahr\" und nicht falsch, das ist klar.\n"
      )

      git.(["add", "-A"])
      git.(["commit", "-q", "-m", "init"])
      %{dir: dir, git: git}
    end

    defp run(dir, args) do
      System.cmd("elixir", [@script | args], cd: dir, env: @clean_env, stderr_to_stdout: true)
    end

    test "reports only the new line of a tracked file, also from a subdirectory", %{dir: dir} do
      File.write!(
        Path.join(dir, "sub/alt.md"),
        "Der Wert ist \"wahr\" und nicht falsch, das ist klar.\n\nNeu ist \"das\" hier, und das ist klar.\n"
      )

      {out, 1} = run(Path.join(dir, "sub"), ["--base", "HEAD"])
      assert out =~ ~r/Fehler\s+3\s+gerade/
      refute out =~ ~r/Fehler\s+1\s/
    end

    test "a pure rename has no changed lines", %{dir: dir, git: git} do
      git.(["mv", "sub/alt.md", "sub/neu.md"])
      assert {_, 0} = run(dir, ["--base", "HEAD"])
    end

    test "an untracked file counts as new", %{dir: dir} do
      File.write!(Path.join(dir, "neu.md"), "Ein \"neuer\" Satz, und das ist klar.\n")
      assert {out, 1} = run(dir, ["--base", "HEAD"])
      assert out =~ "neu.md"
    end

    test "--json escapes quotes, backslashes and interpolation in names", %{dir: dir} do
      name = ~S(a"b\c#{x}.md)
      File.write!(Path.join(dir, name), "Ein Satz.\n")
      assert {out, 0} = run(dir, ["--json", name])
      assert [%{"file" => ^name}] = JSON.decode!(out)
    end

    test "an unknown ref stops with a message", %{dir: dir} do
      assert {out, 2} = run(dir, ["--base", "origni/main"])
      assert out =~ "origni/main"
    end
  end
end
