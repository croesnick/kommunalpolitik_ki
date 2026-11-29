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
end
