# elixir scripts/pr_text/test/pr_text_test.exs
#
# What a machine checks in a PR body (#724): sections, the acceptance
# table, the review box bound to the head, leftover placeholders and the
# length of the visible prose.

ExUnit.start()
Code.require_file("../../pr_text.exs", __DIR__)

defmodule PrTextTest do
  use ExUnit.Case, async: true

  @head "715d771fefeda124c825815ef755469a65ebb4a4"

  defp body(overrides \\ %{}) do
    parts =
      Map.merge(
        %{
          warum: "**Warum:** Die alten Aufgaben trennen die Modelle nicht mehr. Closes #719",
          feedback: "**Feedback gewünscht zu:** der Regel für die Rundenzahl",
          was: "## Was sich ändert\n\n- Drei neue Aufgaben mit automatischer Bewertung",
          abnahme: """
          ## Abnahme

          | ID | Kriterium | Prüfung | Ergebnis |
          |---|---|---|---|
          | A1 | Pin nicht an der Decke | Vorlauf | ❌ Aufgabe 8, geht nach #722 |
          | A2 | Kennzahlen gepaart | `node --test smoke/grade-ab.test.mjs` | ✅ |
          | A3 | Laufzeit über Nacht | Urteil im Review | ⏭ nicht gemessen: kein Kandidat |
          """,
          luecken:
            "## Lücken und Risiken\n\n- A1 offen, geht nach #722\n- Door: two-way · Blast Radius: Harness · Rückweg: Revert",
          review: """
          <details><summary>Unabhängiges Review, gilt für `715d771f`: 2 Befunde</summary>

          - 🔴 Timeout wirkte nicht, behoben in 60e2f85c
          - 🟡 nur vier Kennzahlen gepaart, behoben in 715d771f

          </details>
          """
        },
        overrides
      )

    Enum.map_join([:warum, :feedback, :was, :abnahme, :luecken, :review], "\n\n", &parts[&1])
  end

  test "a complete body bound to the head has no gaps" do
    assert PrText.gaps(body(), @head) == []
  end

  test "a body with CRLF line ends, as a web form may save it, has no gaps" do
    crlf = String.replace(body(), "\n", "\r\n")
    assert PrText.gaps(crlf, @head) == []
    assert length(PrText.acceptance(crlf)) == 3
  end

  test "each missing part is named" do
    gaps = PrText.gaps("Closes #1", @head)

    for label <- [
          "**Warum:**",
          "**Feedback gewünscht zu:**",
          "## Was sich ändert",
          "## Abnahme",
          "## Lücken und Risiken",
          "Unabhängiges Review"
        ] do
      assert Enum.any?(gaps, &String.contains?(&1, label)), label
    end
  end

  test "Closes or Refs is required" do
    gaps = PrText.gaps(body(%{warum: "**Warum:** weil."}), @head)
    assert Enum.any?(gaps, &String.contains?(&1, "Closes #<n>"))
    assert PrText.gaps(body(%{warum: "**Warum:** teilweise. Refs #724"}), @head) == []
  end

  test "a review for an older commit, or none named, does not count" do
    old = String.replace(body(), "715d771f", "0000000")
    assert Enum.any?(PrText.gaps(old, @head), &String.contains?(&1, "715d771"))
    assert PrText.review_sha(body()) == "715d771f"
  end

  test "every acceptance row has one of three results" do
    bad = String.replace(body(), "| ✅ |", "| bestanden |")
    assert Enum.any?(PrText.gaps(bad, @head), &String.contains?(&1, "Zeile 2"))
  end

  test "an acceptance table without rows is a gap" do
    empty =
      body(%{
        abnahme: "## Abnahme\n\n| ID | Kriterium | Prüfung | Ergebnis |\n|---|---|---|---|\n"
      })

    assert Enum.any?(PrText.gaps(empty, @head), &String.contains?(&1, "keine Zeile"))
  end

  test "rows are read with their parts" do
    assert [
             %{id: "A1", result: :failed},
             %{id: "A2", result: :passed, check: "`node --test smoke/grade-ab.test.mjs`"},
             %{id: "A3", result: :not_run}
           ] =
             PrText.acceptance(body())
  end

  test "the gaps section needs the door" do
    gaps = PrText.gaps(body(%{luecken: "## Lücken und Risiken\n\n- keine"}), @head)
    assert Enum.any?(gaps, &String.contains?(&1, "Door:"))
  end

  test "a leftover placeholder from the template is a gap" do
    gaps = PrText.gaps(body(%{feedback: "**Feedback gewünscht zu:** (AUSFÜLLEN)"}), @head)
    assert Enum.any?(gaps, &String.contains?(&1, "(AUSFÜLLEN)"))
  end

  test "visible prose counts neither tables, code nor the review box" do
    words = PrText.visible_words(body())
    assert words > 20 and words < 80, "#{words}"
    long = body(%{was: "## Was sich ändert\n\n" <> String.duplicate("Wort ", 300)})
    assert Enum.any?(PrText.gaps(long, @head), &String.contains?(&1, "Wörter"))

    fenced =
      body(%{was: "## Was sich ändert\n\n```text\n" <> String.duplicate("Wort ", 300) <> "\n```"})

    assert PrText.gaps(fenced, @head) == []
  end

  test "the repo's template, filled in with its comments kept, has no gaps" do
    # A person fills the placeholders and leaves the comments as they are;
    # the top comment itself names the placeholder.
    filled =
      Path.expand("../../../.github/pull_request_template.md", __DIR__)
      |> File.read!()
      |> String.replace("„(AUSFÜLLEN)“", "KOMMENTAR")
      |> String.replace("Closes #(AUSFÜLLEN)", "Closes #1")
      |> String.replace("`(AUSFÜLLEN)`", "`715d771f`")
      |> String.replace("| (AUSFÜLLEN) | (AUSFÜLLEN) | (AUSFÜLLEN) |", "| x | `mix test` | ✅ |")
      |> String.replace("(AUSFÜLLEN)", "x")
      |> String.replace("KOMMENTAR", "„(AUSFÜLLEN)“")

    assert filled =~ "(AUSFÜLLEN)"
    assert PrText.gaps(filled, @head) == []
  end

  test "comments count for nothing: neither as placeholder nor as a part" do
    with_comment = body() <> "\n<!-- (AUSFÜLLEN) Door: Closes #9 -->\n"
    assert PrText.gaps(with_comment, @head) == []

    no_door = body(%{luecken: "## Lücken und Risiken\n\n- keine\n<!-- Door: two-way -->"})
    assert Enum.any?(PrText.gaps(no_door, @head), &String.contains?(&1, "Door:"))
  end

  test "escaped backticks of an inline shell body still name the commit" do
    assert PrText.review_sha(
             "<summary>Unabhängiges Review · Gilt für \\`715d771f\\` · 0 Befunde</summary>"
           ) ==
             "715d771f"
  end

  test "before the review, the box is not asked for and not allowed (dev loop)" do
    no_box = body(%{review: ""})
    assert Enum.any?(PrText.gaps(no_box, nil), &String.contains?(&1, "Unabhängiges Review"))
    assert PrText.gaps(no_box, nil, review: false) == []
    assert PrText.gaps(no_box, @head, review: false) == []
    # the builder must not write the box itself: the review does
    assert Enum.any?(
             PrText.gaps(body(), nil, review: false),
             &String.contains?(&1, "schreibt das Review")
           )
  end

  test "the CLI checks a dev loop pr.md before the review, title line first" do
    file = Path.join(System.tmp_dir!(), "pr-text-#{System.unique_integer([:positive])}.md")
    File.write!(file, "Titel\n" <> body(%{review: ""}))
    on_exit(fn -> File.rm(file) end)

    {out, 0} =
      System.cmd("elixir", [
        Path.expand("../../pr_text.exs", __DIR__),
        "check",
        "--vor-review",
        file
      ])

    assert out =~ "vollständig"
  end

  test "a finding that names the closing tag inline does not end the box early" do
    inline = """
    <details><summary>Unabhängiges Review · Gilt für `715d771f` · 1 Befund</summary>

    - ⚪ Die Regex endet am ersten </details> im Text, #{String.duplicate("Wort ", 300)}

    </details>
    """

    assert PrText.gaps(body(%{review: inline}), @head) == []
  end

  test "without a head only the structure is checked" do
    assert PrText.gaps(body(), nil) == []
  end

  describe "exemption/4" do
    @repo "croesnick/kommunalpolitik_ki"

    test "only the bots with a generated text, not every app" do
      assert PrText.exemption("dependabot[bot]", "dependabot/uv/x", @repo, @repo)
      assert PrText.exemption("github-actions[bot]", "versionen", @repo, @repo)
      refute PrText.exemption("github-actions[bot]", "other", @repo, @repo)
      refute PrText.exemption("komki-agent[bot]", "worktree-1-x", @repo, @repo)
      refute PrText.exemption("komki-agent[bot]", "versionen", @repo, @repo)
      refute PrText.exemption("croesnick", "worktree-1-x", @repo, @repo)
      # a user may not carry the suffix, so the bare name is someone else
      refute PrText.exemption("dependabot", "dependabot/uv/x", @repo, @repo)
    end

    test "a renovate branch counts only from the owner in this repository" do
      assert PrText.exemption("croesnick", "renovate/node-26.x", @repo, @repo)
      refute PrText.exemption("komki-agent[bot]", "renovate/node-26.x", @repo, @repo)
      refute PrText.exemption("croesnick", "renovate/node-26.x", "other/fork", @repo)
      refute PrText.exemption("croesnick", "feature/renovate/x", @repo, @repo)
    end

    # The step of pr-text.yml itself, with the values the event would give.
    test "the workflow step exempts Dependabot and checks the agents' app" do
      root = Path.expand("../../..", __DIR__)
      yaml = File.read!(Path.join(root, ".github/workflows/pr-text.yml"))
      [_, step] = String.split(yaml, "        run: |\n")

      run = fn author ->
        env = [
          {"BODY", "no format"},
          {"HEAD", "0123456789"},
          {"HEAD_REF", "x"},
          {"HEAD_REPO", @repo},
          {"GITHUB_REPOSITORY", @repo},
          {"RUNNER_TEMP", System.tmp_dir!()},
          {"AUTHOR", author}
        ]

        System.cmd("bash", ["-e", "-c", step], env: env, cd: root, stderr_to_stdout: true)
      end

      assert {"Dependabot-PR" <> _, 0} = run.("dependabot[bot]")
      assert {"PR-Text unvollständig" <> _, 1} = run.("komki-agent[bot]")
    end
  end
end
