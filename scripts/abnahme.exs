# Check "Abnahme" (#724): holds the acceptance table of a PR text against the
# ticket, the diff and the tests it cites. The author writes the claims; this
# script runs the cited tests on the merge commit and turns red when a claim
# does not hold. Rows decided by a human ("Urteil") are shown, never blocked.
#
#   elixir scripts/abnahme.exs plan   # which rows and set-ups; writes GITHUB_OUTPUT
#   elixir scripts/abnahme.exs run    # runs the tests, writes the table, exit 1 if red
#
# Both read BODY, AUTHOR, HEAD_REF, HEAD_REPO and GITHUB_REPOSITORY from the
# environment, tickets through gh, and the diff from the checked-out merge
# commit (HEAD^1 is the base). Ticket and PR text are data: they never reach
# a shell, and a cited path must be a tracked test file.

Code.require_file("pr_text.exs", __DIR__)

defmodule Abnahme do
  # -- ticket -------------------------------------------------------------

  @po_marker "<!-- dev-loop:po -->"
  @done_when ~r/^(Fertig,? wenn|Zu messen)\b/iu
  @hands_off ~r/^Nicht anfassen\b/iu

  @doc """
  Tickets of `repo` the merge closes, by every keyword and every form of
  reference GitHub knows (`#1`, `owner/repo#1`, the URL). A PR with `Refs`
  does part of a ticket and owes no full list. Code spans close nothing.
  """
  def closes(body, repo) do
    text = body |> strip() |> unfence() |> String.replace(~r/`[^`\n]*`/, " ")

    for [_, url_repo, url_number, short_repo, number] <-
          Regex.scan(
            ~r{\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?):?\s+(?:https://github\.com/([\w.-]+/[\w.-]+)/issues/(\d+)|([\w.-]+/[\w.-]+)?#(\d+))}i,
            text
          )
          |> Enum.map(&Enum.take(&1 ++ ["", ""], 5)),
        String.downcase(url_repo <> short_repo) in ["", String.downcase(repo)],
        uniq: true,
        do: String.to_integer(url_number <> number)
  end

  @doc """
  The text that holds a ticket's criteria: the owner's latest comment with
  a "## Zielbild" that names criteria, else the ticket itself. The repository
  is public, so a comment by anyone else does not count; neither does a
  draft of the dev loop's PO, which runs under the owner's account.
  """
  def criteria_text(issue_body, comments) do
    comments
    |> Enum.filter(fn comment ->
      comment["author_association"] == "OWNER" and lf(comment["body"]) =~ ~r/^## Zielbild\b/m and
        not String.contains?(comment["body"], @po_marker)
    end)
    |> Enum.map(& &1["body"])
    |> Enum.reverse()
    |> Enum.find(issue_body || "", &(criteria(&1) != []))
  end

  @doc """
  A ticket's points as `[{id, text}]`: `A…` for "Fertig wenn" and "Zu
  messen", `N…` for "Nicht anfassen", each as a heading or as the bold label
  of a Zielbild (ai-tiers.md). A point may name its ID ("A3: …"), otherwise
  its position counts. Nested points belong to their parent; a section
  without a list is one point. A "## Zielbild" in the text goes before older
  sections beside it, so that its points keep their numbers.
  """
  def criteria(text) do
    zielbild = text |> blocks(~r/^Zielbild\b/) |> Enum.concat() |> Enum.join("\n")

    Enum.flat_map([{@done_when, @hands_off, "A"}, {@hands_off, @done_when, "N"}], fn
      {wanted, stop, letter} ->
        with [] <- points(blocks(zielbild, wanted, stop), letter),
             do: points(blocks(text, wanted, stop), letter)
    end)
  end

  defp points(blocks, letter) do
    blocks
    |> Enum.flat_map(&items/1)
    |> Enum.with_index(1)
    |> Enum.map(fn {item, position} ->
      case Regex.run(~r/^\**(#{letter}\d+)\**\s*[:.]?\**\s*(.*)$/su, item) do
        [_, id, text] -> {id, text}
        nil -> {"#{letter}#{position}", item}
      end
    end)
    |> Enum.uniq_by(&elem(&1, 0))
  end

  defp items(lines) do
    listed =
      for line <- lines,
          [_, text] <- [Regex.run(~r/^(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s*)?(.*)$/, line)],
          do: text

    case listed do
      [] -> lines |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == "")) |> Enum.take(1)
      listed -> listed
    end
  end

  # The lines under each title that matches. A deeper title inside belongs to
  # the section; one of the same or a higher level, or one that matches
  # `stop`, ends it. A bold label ("**Fertig, wenn:**") is the deepest level.
  # Code blocks are left out: a `# comment` in one is no title.
  defp blocks(text, wanted, stop \\ nil) do
    {done, open} =
      text
      |> strip()
      |> unfence()
      |> String.split("\n")
      |> Enum.reduce({[], nil}, fn line, {done, open} ->
        case {title(line), open} do
          {nil, nil} ->
            {done, nil}

          {nil, {level, lines}} ->
            {done, {level, [line | lines]}}

          {{level, title, rest}, open} ->
            cond do
              title =~ wanted -> {close(done, open), {level, [rest]}}
              open == nil -> {done, nil}
              level <= elem(open, 0) or (stop && title =~ stop) -> {close(done, open), nil}
              true -> {done, {elem(open, 0), [line | elem(open, 1)]}}
            end
        end
      end)

    done |> close(open) |> Enum.reverse()
  end

  # Leaves out code blocks, line by line: a fence may open behind a list
  # marker, which stays as a point. A block that never closes is kept, so
  # that nothing vanishes unseen.
  defp unfence(text) do
    {kept, open} =
      text
      |> String.split("\n")
      |> Enum.reduce({[], nil}, fn
        line, {kept, nil} ->
          case Regex.run(~r/^(\s*(?:(?:[-*+]|\d+[.)])\s+)*)(`{3,}|~{3,})[^`]*$/, line) do
            [_, marker, fence] -> {kept, {fence, marker, [line]}}
            nil -> {[line | kept], nil}
          end

        line, {kept, {fence, marker, held}} ->
          if line =~ ~r/^\s*#{fence}#{String.first(fence)}*\s*$/,
            do: {[marker | kept], nil},
            else: {kept, {fence, marker, [line | held]}}
      end)

    held = if open, do: elem(open, 2), else: []
    (held ++ kept) |> Enum.reverse() |> Enum.join("\n")
  end

  defp close(done, nil), do: done
  defp close(done, {_level, lines}), do: [Enum.reverse(lines) | done]

  defp title(line) do
    case Regex.run(~r/^(\#{1,6})\s+(.*?)\s*$/, line) do
      [_, marks, title] ->
        {String.length(marks), title, ""}

      nil ->
        case Regex.run(~r/^\*\*([^*]+?)(?::\*\*|\*\*:)\s*(.*)$/, line) do
          [_, title, rest] -> {7, title, rest}
          nil -> nil
        end
    end
  end

  # -- table --------------------------------------------------------------

  @doc """
  Rows of the table under "## Abnahme", and what is wrong with it. Only that
  section counts, and only one table: a second one, or one in a comment or a
  code block, must not stand in for what the reader sees.
  """
  def table(body) do
    lines = body |> blocks(~r/^Abnahme\b/) |> Enum.concat()
    rows = PrText.acceptance(Enum.join(lines, "\n"))
    shown = Enum.count(lines, &(&1 =~ ~r/^\s*\|/))

    problems =
      cond do
        rows == [] -> ["Unter „## Abnahme“ steht keine Tabelle"]
        shown != length(rows) + 2 -> ["Unter „## Abnahme“ steht mehr als eine Tabelle"]
        true -> []
      end

    {rows, problems}
  end

  @doc "IDs a row stands for: `A1`, `A1, A2`, `A4–A6`, and `#12 A1` when several tickets close."
  def row_ids(cell) do
    ~r/#(\d+)|([ANP])(\d+)(?:\s*(?:–|-|bis)\s*\2?(\d+))?/u
    |> Regex.scan(cell)
    |> Enum.reduce({nil, []}, fn
      [_, ticket], {_, ids} ->
        {String.to_integer(ticket), ids}

      [_, "", letter, from | to], {ticket, ids} ->
        last = List.first(to) || from
        range = String.to_integer(from)..String.to_integer(last)//1
        {ticket, ids ++ for(n <- range, do: {ticket, "#{letter}#{n}"})}
    end)
    |> elem(1)
  end

  @doc "Points of the closed tickets a row stands for; `tickets` is `[{number, criteria}]`."
  def points_of(row, tickets) do
    ids = row_ids(row.id)

    for {number, criteria} <- tickets,
        {id, text} <- criteria,
        {number, id} in ids or (length(tickets) == 1 and {nil, id} in ids),
        do: {number, id, text}
  end

  @doc "Points of the closed tickets without a row."
  def uncovered(rows, tickets) do
    covered = for row <- rows, {number, id, _} <- points_of(row, tickets), do: {number, id}

    for {number, criteria} <- tickets, {id, text} <- criteria, {number, id} not in covered do
      row = if length(tickets) > 1, do: "##{number} #{id}", else: id
      "#{row} aus ##{number} fehlt in der Tabelle: #{text}"
    end
  end

  # -- diff ---------------------------------------------------------------

  @doc """
  Repository paths in backticks. `top` are the names at the root: a span
  counts as a path if it starts with one of them, so `a/b` or `mix test` do not.
  """
  def paths(text, top) do
    for span <- spans(text),
        not (span =~ ~r/\s/),
        path <- span |> String.replace(~r/:\d+(-\d+)?$/, "") |> braces(),
        path = String.trim_leading(path, "./"),
        [first | _] = String.split(path, "/"),
        first in top or (first =~ "*" and Enum.any?(top, &(&1 =~ regex(first)))),
        uniq: true,
        do: path
  end

  # Matched pairwise, so that two spans side by side do not shift.
  defp spans(text), do: for([_, span] <- Regex.scan(~r/`([^`\n]+)`/, text), do: span)

  defp braces(path) do
    case Regex.run(~r/^([^{]*)\{([^}]*)\}(.*)$/, path) do
      [_, before, list, rest] ->
        list |> String.split(",") |> Enum.flat_map(&braces(before <> String.trim(&1) <> rest))

      nil ->
        [path]
    end
  end

  @doc """
  Whether the diff touches a file, a directory or a pattern with `*`. A bare
  name such as `mix.exs` stands for that file in any directory.
  """
  def touched?(path, changed) do
    pattern = regex(path)
    bare? = not String.contains?(String.trim_trailing(path, "/"), "/")
    Enum.any?(changed, &(&1 =~ pattern or (bare? and Path.basename(&1) =~ pattern)))
  end

  defp regex(path) do
    body =
      ~r/\*\*\/|\*\*|\*/
      |> Regex.split(String.trim_trailing(path, "/"), include_captures: true)
      |> Enum.map_join(fn
        "**/" -> "(?:.*/)?"
        "**" -> ".*"
        "*" -> "[^/]*"
        text -> Regex.escape(text)
      end)

    Regex.compile!("^#{body}(/|$)", "u")
  end

  @doc "Paths „Was sich ändert“ names although the diff does not touch them."
  def false_paths(body, changed, top) do
    text = body |> blocks(~r/^Was sich ändert$/u) |> Enum.concat() |> Enum.join("\n")

    for path <- paths(text, top),
        not touched?(path, changed),
        do: "„Was sich ändert“ nennt `#{path}`, der Diff berührt es nicht"
  end

  # -- tests --------------------------------------------------------------

  # The last pattern: a Python test outside tools/ has no project and no CI job.
  @runners [
    {~r{^(apps/[^/]+)/(test/.+_test\.exs)$}, :mix},
    {~r{^().+_test\.exs$}, :elixir},
    {~r{^().+\.test\.(?:mjs|js|ts)$}, :node},
    {~r{^(tools/[^/]+)/(.*test_[^/]*\.py)$}, :pytest},
    {~r{^()(?:.*/)?test_[^/]*\.py$}, :none}
  ]

  @doc "The runner of a test file as `{runner, dir, file}`, or nil if it is none."
  def runner(path) do
    Enum.find_value(@runners, fn {pattern, runner} ->
      case Regex.run(pattern, path) do
        [_, dir, file] -> {runner, dir, file}
        [_ | _] -> {runner, ".", path}
        nil -> nil
      end
    end)
  end

  @doc """
  Test files a check cites in backticks, alone or in a command, as `{path,
  line | nil}`. A short name (`x_test.exs`) means the one tracked file that
  ends so; an unknown or ambiguous one stays as written, and is then missing.
  Only `mix test` can run a single line.
  """
  def cited_tests(check, tracked) do
    for span <- spans(check),
        token <- String.split(span),
        [_, name | line] <- [Regex.run(~r/^([^:]+)(?::(\d+))?$/, token)],
        runner(name) || String.ends_with?(name, "_test.exs"),
        uniq: true do
      path = resolve(String.trim_leading(name, "./"), tracked)
      {path, if(match?({:mix, _, _}, runner(path)), do: List.first(line))}
    end
  end

  defp resolve(name, tracked) do
    with false <- name in tracked,
         [path] <- Enum.filter(tracked, &String.ends_with?(&1, "/" <> name)) do
      path
    else
      _ -> name
    end
  end

  @doc "Command of a test, run without a shell."
  def command({path, line}) do
    {runner, dir, file} = runner(path)

    case runner do
      :mix -> {dir, "mix", ["test", if(line, do: "#{file}:#{line}", else: file)]}
      :elixir -> {dir, "elixir", [file]}
      :node -> {dir, "node", ["--test", "--test-reporter=tap", file]}
      :pytest -> {dir, "uv", ["run", "pytest", file]}
    end
  end

  @doc """
  Outcome of a run: `{:passed, n}`, `:empty` if no test ran, `:failed`. A run
  in which every test is excluded or skipped exits 0 and proves nothing.
  """
  def outcome(_path, _out, code) when code not in [0, 5], do: :failed

  def outcome(path, out, _code) do
    pattern =
      case runner(path) do
        {:node, _, _} -> ~r/^# pass (\d+)/m
        {:pytest, _, _} -> ~r/(\d+) passed/
        _ -> ~r/^Result: (\d+) passed/m
      end

    case Regex.run(pattern, out) do
      [_, n] when n != "0" -> {:passed, String.to_integer(n)}
      _ -> :empty
    end
  end

  # -- verdict ------------------------------------------------------------

  @doc "Only a human decides the row: „Urteil“, and no test or command beside it."
  def judged?(row), do: row.check =~ ~r/\bUrteil/ and spans(row.check) == []

  @doc "Tests to run: those cited by rows that claim to have passed."
  def tests(rows, tracked) do
    for %{result: :passed} = row <- rows,
        test <- cited_tests(row.check, tracked),
        uniq: true,
        do: test
  end

  @doc """
  What CI says about a row: `{:ok | :red | :info, text}`. `points` are the
  ticket's points behind it; `ci` holds the tests' outcomes, the changed and
  the tracked files, and the names at the root.
  """
  def judge(row, points, ci) do
    results = for test <- cited_tests(row.check, ci.tracked), do: {test, ci.outcomes[test]}

    notes =
      for path <- hit(row, words(points), ci),
          do: {:info, "der Diff berührt `#{path}` aus dem Ticket, entscheidest du"}

    cond do
      row.result == nil ->
        {:red, "kein Ergebnis"}

      row.result == :not_run ->
        {:info, "nicht ausgeführt"}

      row.result == :failed and judged?(row) ->
        {:info, "❌ laut Urteil, entscheidest du"}

      row.result == :failed ->
        {:red, "❌ blockiert den Merge"}

      (hit = hit(row, [row.criterion], ci)) != [] ->
        {:red, "der Diff berührt #{code(hit)}"}

      results != [] or notes != [] ->
        combine(Enum.map(results, &test_text/1) ++ notes)

      judged?(row) ->
        {:info, "Urteil im Review"}

      true ->
        {:info, "nicht maschinell nachgeprüft"}
    end
  end

  # „Nicht anfassen“ with the diff as evidence. A path in the row is the
  # author's claim and blocks. One in the ticket's words may also be the place
  # where work is allowed ("ändert nur `x`"), so it is only shown.
  defp hit(row, texts, ci) do
    if row.id =~ ~r/\bN\d/ and row.check =~ ~r/\bDiff\b/ do
      texts
      |> Enum.join("\n")
      |> paths(ci.top)
      |> Enum.filter(&touched?(&1, ci.changed))
    else
      []
    end
  end

  defp words(points), do: for({_, "N" <> _, text} <- points, do: text)
  defp code(paths), do: Enum.map_join(paths, ", ", &"`#{&1}`")

  defp test_text({{path, line}, outcome}) do
    name = "`#{path}#{if line, do: ":#{line}"}`"

    case outcome do
      {:passed, n} -> {:ok, "#{name}: #{n} bestanden"}
      :empty -> {:red, "#{name}: kein Test lief in der CI"}
      :missing -> {:red, "#{name}: Datei gibt es nicht, oder der Name ist nicht eindeutig"}
      :unsupported -> {:info, "#{name}: läuft nicht in der CI"}
      _ -> {:red, "#{name}: gescheitert"}
    end
  end

  defp combine(texts) do
    states = Enum.map(texts, &elem(&1, 0))
    state = Enum.find([:red, :info], :ok, &(&1 in states))
    {state, Enum.map_join(texts, "<br>", &elem(&1, 1))}
  end

  @doc """
  The report as Markdown and whether it is green. A row shows the ticket's
  own words where the PR closes the ticket, so a softened criterion stands
  out. Notes are shown and do not block.
  """
  def report(rows, verdicts, tickets, problems, notes \\ []) do
    marks = %{ok: "✅", red: "❌", info: "–"}

    table =
      for {row, {state, text}} <- Enum.zip(rows, verdicts) do
        words =
          case points_of(row, tickets) do
            [] ->
              row.criterion

            points ->
              Enum.map_join(points, "<br>", fn {_, id, text} -> "#{id}: #{cell(text)}" end)
          end

        "| #{row.id} | #{words} | #{row.text} | #{marks[state]} #{text} |"
      end

    red = for {row, {:red, text}} <- Enum.zip(rows, verdicts), do: "#{row.id}: #{text}"
    problems = problems ++ red

    head =
      if problems == [],
        do: "Die Abnahme hält.",
        else: "Die Abnahme hält nicht:\n\n" <> Enum.map_join(problems, "\n", &("- " <> &1))

    lines =
      ["## Abnahme", "", Enum.join([head | notes], "\n\n"), ""] ++
        ["| ID | Kriterium (Wortlaut des Tickets) | im PR-Text | CI |", "|---|---|---|---|"]

    {Enum.join(lines ++ table, "\n") <> "\n", problems == []}
  end

  defp cell(text), do: String.replace(text, "|", "\\|")
  defp strip(text), do: text |> lf() |> String.replace(~r/<!--.*?-->/s, " ")
  defp lf(text), do: String.replace(text || "", "\r\n", "\n")

  # -- CI -----------------------------------------------------------------

  def main(["plan"]) do
    repo = env("GITHUB_REPOSITORY")

    case PrText.exemption(env("AUTHOR"), env("HEAD_REF"), env("HEAD_REPO"), repo) do
      nil ->
        {rows, _} = table(body())
        files = for {path, _} <- tests(rows, tree("HEAD", ["-r"])), do: path
        runners = for path <- files, {runner, _, _} <- [runner(path)], do: runner

        output(
          run: true,
          mix: :mix in runners,
          node: :node in runners,
          python: :pytest in runners,
          shfmt: Enum.any?(files, &String.starts_with?(&1, ".claude/hooks/"))
        )

      why ->
        IO.puts("#{why}: keine Abnahme-Tabelle verlangt.")
        output(run: false)
    end
  end

  def main(["run"]) do
    body = body()
    repo = env("GITHUB_REPOSITORY")
    {rows, table_problems} = table(body)
    changed = changed()
    tracked = tree("HEAD", ["-r"])
    top = Enum.uniq(tree("HEAD", []) ++ tree("HEAD^1", []))

    tickets = for number <- closes(body, repo), do: {number, ticket(repo, number)}
    outcomes = Map.new(tests(rows, tracked), &{&1, run_test(&1, tracked)})
    ci = %{outcomes: outcomes, changed: changed, tracked: tracked, top: top}

    problems = table_problems ++ uncovered(rows, tickets) ++ false_paths(body, changed, top)

    # Older tickets name their criteria freely; then nobody checked coverage.
    notes =
      for {number, []} <- tickets,
          do:
            "Hinweis: In ##{number} ist kein „Fertig wenn“ zu erkennen, die Vollständigkeit ist nicht geprüft."

    verdicts = Enum.map(rows, &judge(&1, points_of(&1, tickets), ci))
    {markdown, green?} = report(rows, verdicts, tickets, problems, notes)
    IO.puts(markdown)
    if file = System.get_env("GITHUB_STEP_SUMMARY"), do: File.write!(file, markdown, [:append])
    unless green?, do: System.halt(1)
  end

  defp run_test({path, _} = test, tracked) do
    cond do
      path not in tracked -> :missing
      match?({:none, _, _}, runner(path)) -> :unsupported
      true -> run_tracked(test)
    end
  end

  defp run_tracked({path, _} = test) do
    {dir, command, args} = command(test)
    IO.puts("::group::#{command} #{Enum.join(args, " ")} (#{dir})")
    # The token is for reading tickets; code of the PR runs without it, as in ci.yml.
    env = [{"GH_TOKEN", nil}]
    {out, code} = System.cmd(command, args, cd: dir, env: env, stderr_to_stdout: true)
    IO.puts(out)
    IO.puts("::endgroup::")
    outcome(path, out, code)
  end

  # A rename counts for both names. HEAD is the merge commit, HEAD^1 the base.
  defp changed do
    "git"
    |> cmd!(["diff", "--name-only", "--no-renames", "-z", "HEAD^1", "HEAD"])
    |> String.split("\0", trim: true)
  end

  defp tree(commit, opts),
    do:
      "git"
      |> cmd!(["ls-tree", "--name-only", "-z"] ++ opts ++ [commit])
      |> String.split("\0", trim: true)

  defp ticket(repo, number) do
    issue = "gh" |> cmd!(["api", "repos/#{repo}/issues/#{number}"]) |> JSON.decode!()

    comments =
      "gh"
      |> cmd!([
        "api",
        "--paginate",
        "--slurp",
        "repos/#{repo}/issues/#{number}/comments?per_page=100"
      ])
      |> JSON.decode!()
      |> Enum.concat()

    criteria(criteria_text(issue["body"], comments))
  end

  defp cmd!(command, args) do
    case System.cmd(command, args) do
      {out, 0} ->
        out

      {out, code} ->
        raise "#{command} #{Enum.join(args, " ")} (#{code}): #{String.slice(out, 0, 500)}"
    end
  end

  # A PR may have no text; then every rule about the table is red.
  defp body, do: System.get_env("BODY", "")

  defp env(name), do: System.get_env(name) || raise("#{name} fehlt")

  defp output(pairs) do
    lines = Enum.map_join(pairs, "\n", fn {key, value} -> "#{key}=#{value}" end)
    IO.puts(lines)
    if file = System.get_env("GITHUB_OUTPUT"), do: File.write!(file, lines <> "\n", [:append])
  end
end

if System.argv() in [["plan"], ["run"]], do: Abnahme.main(System.argv())
