# Structure of a PR body (#724, docs/agents/lane-protocol.md, section
# "PR-Text"): the part a machine can check. The PR hook
# (.claude/hooks/pr_report.exs), the workflow pr-text.yml and the dev loop
# load this file. Whether the evidence holds is the independent review's job.
#
#   elixir scripts/pr_text.exs check <body-file> [<head-sha>]
#   elixir scripts/pr_text.exs exempt <author> <branch> <head-repo> <repo>   # prints why no format is asked for, or nothing

defmodule PrText do
  @placeholder "(AUSFÜLLEN)"
  @max_words 250
  @table_head ~r/^\|\s*ID\s*\|\s*Kriterium\s*\|\s*Prüfung\s*\|\s*Ergebnis\s*\|\s*$/m

  @required [
    {~r/^\*\*Warum:\*\*[ \t]*\S/m, "Zeile „**Warum:** …“"},
    {~r/\b(?:Closes|Refs)\s+#\d+/, "„Closes #<n>“ oder „Refs #<n>“"},
    {~r/^\*\*Feedback gewünscht zu:\*\*[ \t]*\S/m, "Zeile „**Feedback gewünscht zu:** …“"},
    {~r/^## Was sich ändert[ \t]*$/m, "Abschnitt „## Was sich ändert“"},
    {~r/^## Abnahme\b/m, "Abschnitt „## Abnahme“"},
    {~r/^## Lücken und Risiken[ \t]*$/m, "Abschnitt „## Lücken und Risiken“"}
  ]

  @review_box {~r/<summary>[^<]*Unabhängiges Review[^<]*<\/summary>/u,
               "aufklappbares „Unabhängiges Review“ (`<details><summary>…</summary>`)"}

  # The three states of a check (passed, failed, not run with a reason).
  @results [{"✅", :passed}, {"❌", :failed}, {"⏭", :not_run}]

  @doc """
  What the body lacks, in German, empty if nothing. `head` is the commit the
  PR is opened for; the review box must name it ("Gilt für `<sha>`"). With
  nil only the structure is checked. HTML comments count for nothing: the
  template's hints name the placeholder and parts of the format.

  `words:` overrides the count of visible words, for a caller that sees the
  body in more than one place (the hook: command and body file).
  `review: false` checks a text before its review (the dev loop): no review
  box is asked for, and no head.
  """
  def gaps(body, head, opts \\ []) do
    body = body |> lf() |> String.replace(~r/<!--.*?-->/s, " ")
    review? = Keyword.get(opts, :review, true)
    required = if review?, do: @required ++ [@review_box], else: @required
    structure = for {pattern, label} <- required, not (body =~ pattern), do: label

    # Before the review the box must not be there: the review writes it.
    {box, _label} = @review_box

    structure =
      if not review? and body =~ box,
        do: structure ++ ["keine Review-Box: die schreibt das Review, nicht die Umsetzung"],
        else: structure

    structure ++
      table_gaps(body) ++
      door_gap(body) ++
      placeholder_gap(body) ++
      length_gap(Keyword.get_lazy(opts, :words, fn -> visible_words(body) end)) ++
      if(review?, do: head_gap(body, head), else: [])
  end

  @doc "Rows of the acceptance table: id, criterion, check, result (:passed, :failed, :not_run or nil)."
  def acceptance(body) do
    case String.split(lf(body), @table_head, parts: 2) do
      [_, rest] ->
        rest
        |> String.split("\n")
        |> Enum.drop_while(&(String.trim(&1) == ""))
        |> Enum.take_while(&String.starts_with?(String.trim_leading(&1), "|"))
        |> Enum.reject(&(&1 =~ ~r/^\s*\|[\s|:-]*$/))
        |> Enum.map(&row/1)

      _ ->
        []
    end
  end

  @doc """
  The commit the review box holds for, from „Gilt für `<sha>`“ in its
  summary. Backticks may be escaped, as in an inline shell body.
  """
  def review_sha(body) do
    case Regex.run(~r/<summary>[^<]*gilt für\s+\\?`?([0-9a-f]{7,40})/iu, body) do
      [_, sha] -> sha
      _ -> nil
    end
  end

  @doc "Words a reader sees first: without fenced code, tables, HTML comments and the review box."
  def visible_words(body) do
    body
    |> lf()
    |> String.replace(~r/```.*?```/s, " ")
    # the box ends at a line of its own, so a finding may name the tag inline
    |> String.replace(~r/<details>.*?^<\/details>[ \t]*$/ms, " ")
    |> String.replace(~r/<!--.*?-->/s, " ")
    |> String.split("\n")
    |> Enum.reject(&String.starts_with?(String.trim_leading(&1), "|"))
    |> Enum.join(" ")
    |> then(&Regex.scan(~r/\S+/u, &1))
    |> Enum.count(fn [token] -> token =~ ~r/[\p{L}\p{N}]/u end)
  end

  # A text saved in a web form may end its lines with CRLF; the rules work
  # on lines.
  defp lf(body), do: String.replace(body, "\r\n", "\n")

  defp row(line) do
    cells =
      line
      |> String.trim()
      |> String.trim_leading("|")
      |> String.trim_trailing("|")
      |> String.split(~r/(?<!\\)\|/)
      |> Enum.map(&String.trim/1)

    [id, criterion, check, result | _] = cells ++ List.duplicate("", 4)
    %{id: id, criterion: criterion, check: check, result: result_of(result), text: result}
  end

  defp result_of(text),
    do:
      Enum.find_value(@results, fn {mark, state} ->
        if String.starts_with?(text, mark), do: state
      end)

  defp table_gaps(body) do
    cond do
      not (body =~ ~r/^## Abnahme\b/m) ->
        []

      not (body =~ @table_head) ->
        ["Tabelle „| ID | Kriterium | Prüfung | Ergebnis |“ unter „## Abnahme“"]

      true ->
        case acceptance(body) do
          [] ->
            ["Abnahme-Tabelle hat keine Zeile"]

          # The row's number, not its ID: komki-pr must not repeat a text it refuses.
          rows ->
            for {%{result: nil}, n} <- Enum.with_index(rows, 1),
                do: "Ergebnis ✅, ❌ oder ⏭ in Zeile #{n} der Abnahme-Tabelle"
        end
    end
  end

  defp door_gap(body) do
    case Regex.run(~r/^## Lücken und Risiken[ \t]*\n(.*?)(?=^## |<details>|\z)/ms, body) do
      [_, section] ->
        if section =~ ~r/Door:/, do: [], else: ["„Door:“ unter „## Lücken und Risiken“"]

      _ ->
        []
    end
  end

  defp placeholder_gap(body),
    do:
      if(String.contains?(body, @placeholder),
        do: ["ersetzter Platzhalter „#{@placeholder}“ aus der Vorlage"],
        else: []
      )

  defp length_gap(words) do
    if words > @max_words,
      do: [
        "kürzerer Text: höchstens #{@max_words} Wörter sichtbare Prosa, hier #{words} (Tabellen, Code und Review-Box zählen nicht)"
      ],
      else: []
  end

  defp head_gap(_body, nil), do: []

  defp head_gap(body, head) do
    short = String.slice(head, 0, 7)

    case review_sha(body) do
      sha when is_binary(sha) ->
        if String.starts_with?(head, sha),
          do: [],
          else: ["Review-Box mit „Gilt für `#{short}`“ für den aktuellen Head"]

      nil ->
        ["Review-Box mit „Gilt für `#{short}`“ für den aktuellen Head"]
    end
  end

  @doc """
  Why a PR needs no text in our format, in German, or nil if it does. Bots
  count by login, never by "is a bot": the agents' own GitHub App is a bot
  too, and its PRs need the format (#736).

  Renovate runs with the owner's token (#715), so only its branch gives it
  away; a fork or another author with such a branch is not Renovate.
  """
  def exemption(author, branch, head_repo, repo) do
    [owner | _] = String.split(repo, "/")

    cond do
      author == "dependabot[bot]" ->
        "Dependabot-PR"

      author == "github-actions[bot]" and head_repo == repo and branch == "versionen" ->
        "Version-PR"

      author == owner and head_repo == repo and String.starts_with?(branch, "renovate/") ->
        "Renovate-PR"

      true ->
        nil
    end
  end

  def main(["exempt", author, branch, head_repo, repo]) do
    if why = exemption(author, branch, head_repo, repo),
      do: IO.puts("#{why}: kein PR-Text im Format des Lane-Protokolls verlangt.")
  end

  # A dev loop pr.md before the review: title line, then the body.
  def main(["check", "--vor-review", file]) do
    [_title | body] = file |> File.read!() |> String.split("\n", parts: 2) |> Kernel.++([""])
    report(gaps(hd(body), nil, review: false))
  end

  def main(["check", file | head]), do: report(gaps(File.read!(file), List.first(head)))

  defp report(gaps) do
    case gaps do
      [] ->
        IO.puts("PR-Text vollständig.")

      gaps ->
        IO.puts("PR-Text unvollständig. Es fehlt:\n" <> Enum.map_join(gaps, "\n", &("- " <> &1)))
        System.halt(1)
    end
  end
end

# Only when this file is the script itself: agent_app.exs loads it too and has
# a `check` of its own. The script stands right before its arguments.
argv = System.argv()
script = Enum.at(:init.get_plain_arguments(), -(length(argv) + 1)) || ~c""

if Path.basename(to_string(script)) == Path.basename(__ENV__.file) and
     match?([cmd | _] when cmd in ["check", "exempt"], argv),
   do: PrText.main(argv)
