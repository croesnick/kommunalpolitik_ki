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

  @doc "Tickets the PR closes. A PR with `Refs` does part of a ticket and owes no full list."
  def closes(body) do
    ~r/\bcloses\s+#(\d+)/i
    |> Regex.scan(strip(body))
    |> Enum.map(fn [_, n] -> String.to_integer(n) end)
    |> Enum.uniq()
  end

  @doc """
  The text that holds a ticket's criteria: the owner's latest comment with
  a "## Zielbild" that names criteria, else the ticket itself. The repository
  is public, so a comment by anyone else does not count.
  """
  def criteria_text(issue_body, comments) do
    comments
    |> Enum.filter(
      &(&1["author_association"] == "OWNER" and lf(&1["body"]) =~ ~r/^## Zielbild\b/m)
    )
    |> Enum.map(& &1["body"])
    |> Enum.reverse()
    |> Enum.find(issue_body || "", &(criteria(&1) != []))
  end

  @doc """
  IDs of a ticket's points: `A…` for "Fertig wenn" and "Zu messen", `N…` for
  "Nicht anfassen". A point may name its ID ("A3: …"), otherwise its position
  counts. Nested points belong to their parent; a section without a list is
  one point.
  """
  def criteria(text) do
    sections = sections(text)

    ids(for({title, lines} <- sections, title =~ ~r/^(Fertig,? wenn|Zu messen)/i, do: lines), "A") ++
      ids(for({title, lines} <- sections, title =~ ~r/^Nicht anfassen/i, do: lines), "N")
  end

  defp ids(blocks, letter) do
    blocks
    |> Enum.flat_map(&points/1)
    |> Enum.with_index(1)
    |> Enum.map(fn {point, position} ->
      case Regex.run(~r/^(?:\[[ xX]\]\s*)?\**(#{letter}\d+)\b/, point) do
        [_, id] -> id
        nil -> "#{letter}#{position}"
      end
    end)
    |> Enum.uniq()
  end

  defp points(lines) do
    case for(
           line <- lines,
           [_, text] <- [Regex.run(~r/^(?:[-*+]|\d+[.)])\s+(.*)$/, line)],
           do: text
         ) do
      [] -> lines |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == "")) |> Enum.take(1)
      points -> points
    end
  end

  defp sections(text) do
    text
    |> strip()
    |> String.split("\n")
    |> Enum.reduce([], fn line, acc ->
      case {Regex.run(~r/^\#{2,6}\s+(.*?)\s*$/, line), acc} do
        {[_, title], _} -> [{title, []} | acc]
        {nil, [{title, lines} | rest]} -> [{title, lines ++ [line]} | rest]
        {nil, []} -> []
      end
    end)
    |> Enum.reverse()
  end

  # -- table --------------------------------------------------------------

  @doc "IDs a row stands for: `A1`, `A1, A2`, `A4–A6`, with `#12 A1` when several tickets close."
  def row_ids(cell) do
    prefix =
      case Regex.run(~r/#(\d+)/, cell) do
        [_, n] -> String.to_integer(n)
        nil -> nil
      end

    ~r/([ANP])(\d+)(?:\s*(?:–|-|bis)\s*\1?(\d+))?/u
    |> Regex.scan(String.replace(cell, ~r/#\d+/, ""))
    |> Enum.flat_map(fn
      [_, letter, from, to] ->
        for n <- to_int(from)..to_int(to)//1, do: {prefix, letter <> to_string(n)}

      [_, letter, from] ->
        [{prefix, letter <> from}]
    end)
  end

  defp to_int(digits), do: String.to_integer(digits)

  @doc "Points of the closed tickets without a row; `tickets` is `[{number, ids}]`."
  def uncovered(rows, tickets) do
    covered = MapSet.new(rows, & &1.id) |> Enum.flat_map(&row_ids/1) |> MapSet.new()
    several? = length(tickets) > 1

    for {number, ids} <- tickets, id <- ids, {if(several?, do: number), id} not in covered do
      row = if several?, do: "##{number} #{id}", else: id
      # With one ticket the prefix is allowed, not required.
      if several? or {number, id} not in covered,
        do: "#{row}: Punkt aus ##{number} fehlt in der Tabelle"
    end
    |> Enum.reject(&is_nil/1)
  end

  # -- diff ---------------------------------------------------------------

  @doc """
  Repository paths in backticks. `top` are the names at the root: a token
  counts as a path if it starts with one of them, so `a/b` or `mix test` do not.
  """
  def paths(text, top) do
    for [_, token] <- Regex.scan(~r/`([^`\s]+)`/, text),
        path = token |> String.replace(~r/:\d+(-\d+)?$/, "") |> String.trim_leading("./"),
        [first | _] = String.split(path, "/"),
        first in top,
        uniq: true,
        do: path
  end

  @doc "Whether the diff touches a file, a directory or a pattern with `*`."
  def touched?(path, changed) do
    pattern =
      path
      |> String.trim_trailing("/")
      |> String.split("*")
      |> Enum.map_join("[^/]*", &Regex.escape/1)

    Enum.any?(changed, &(&1 =~ ~r/^#{pattern}(\/|$)/))
  end

  @doc "Paths „Was sich ändert“ names although the diff does not touch them."
  def false_paths(body, changed, top) do
    case Enum.find(sections(body), fn {title, _} -> title == "Was sich ändert" end) do
      {_, lines} ->
        for path <- paths(Enum.join(lines, "\n"), top),
            not touched?(path, changed),
            do: "„Was sich ändert“ nennt `#{path}`, der Diff berührt es nicht"

      nil ->
        []
    end
  end

  # -- tests --------------------------------------------------------------

  @runners [
    {~r{^(apps/[^/]+)/(test/.+_test\.exs)$}, :mix},
    {~r{^().+_test\.exs$}, :elixir},
    {~r{^().+\.test\.(?:mjs|js|ts)$}, :node},
    {~r{^(tools/[^/]+)/(.*test_[^/]*\.py)$}, :pytest}
  ]

  @doc "The runner of a test file as `{runner, dir, file}`, or nil if it is none."
  def runner(path) do
    Enum.find_value(@runners, fn {pattern, runner} ->
      case Regex.run(pattern, path) do
        [_, "" | _] -> {runner, ".", path}
        [_, dir, file | _] -> {runner, dir, file}
        nil -> nil
      end
    end)
  end

  @doc "Test files a check cell cites, as `{path, line | nil}`."
  def cited_tests(check) do
    for [_, path | line] <- Regex.scan(~r/`([^`\s:]+)(?::(\d+))?`/, check),
        runner(path),
        uniq: true,
        do: {path, List.first(line)}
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

  @doc "A human decides the row: its check says „Urteil“."
  def judged?(row), do: row.check =~ ~r/\bUrteil/

  @doc "Tests to run: those cited by rows that claim to have passed."
  def tests(rows),
    do:
      for(%{result: :passed} = row <- rows, test <- cited_tests(row.check), uniq: true, do: test)

  @doc """
  What CI says about a row: `{:ok | :red | :info, text}`. `outcomes` maps a
  cited test to its outcome or to `:missing`.
  """
  def judge(row, outcomes, changed, top) do
    results = for test <- cited_tests(row.check), do: {test, outcomes[test]}

    broken =
      if untouched_claim?(row),
        do: Enum.filter(paths(row.criterion, top), &touched?(&1, changed)),
        else: []

    cond do
      row.result == nil -> {:red, "kein Ergebnis"}
      row.result == :not_run -> {:info, "nicht ausgeführt"}
      row.result == :failed and judged?(row) -> {:info, "❌ laut Urteil, entscheidest du"}
      row.result == :failed -> {:red, "❌ blockiert den Merge"}
      broken != [] -> {:red, "der Diff berührt #{Enum.map_join(broken, ", ", &"`#{&1}`")}"}
      results != [] -> results |> Enum.map(&test_text/1) |> combine()
      judged?(row) -> {:info, "Urteil im Review"}
      true -> {:info, "nicht maschinell nachgeprüft"}
    end
  end

  # „Nicht anfassen“ with the diff as evidence.
  defp untouched_claim?(row), do: row.id =~ ~r/\bN\d/ and row.check =~ ~r/\bDiff\b/

  defp test_text({{path, line}, outcome}) do
    name = "`#{path}#{if line, do: ":#{line}"}`"

    case outcome do
      {:passed, n} -> {:ok, "#{name}: #{n} bestanden"}
      :empty -> {:red, "#{name}: kein Test lief in der CI"}
      :missing -> {:red, "#{name}: Datei gibt es nicht"}
      _ -> {:red, "#{name}: gescheitert"}
    end
  end

  defp combine(texts) do
    state = if Enum.any?(texts, &match?({:red, _}, &1)), do: :red, else: :ok
    {state, Enum.map_join(texts, "<br>", &elem(&1, 1))}
  end

  @doc "The report as Markdown and whether it is green. Notes are shown and do not block."
  def report(rows, verdicts, problems, notes \\ []) do
    marks = %{ok: "✅", red: "❌", info: "–"}

    table =
      for {row, {state, text}} <- Enum.zip(rows, verdicts),
          do: "| #{row.id} | #{row.criterion} | #{row.text} | #{marks[state]} #{text} |"

    red = for {row, {:red, text}} <- Enum.zip(rows, verdicts), do: "#{row.id}: #{text}"
    problems = problems ++ red

    head =
      if problems == [],
        do: "Die Abnahme hält.",
        else: "Die Abnahme hält nicht:\n\n" <> Enum.map_join(problems, "\n", &("- " <> &1))

    head = Enum.join([head | notes], "\n\n")

    lines = [
      "## Abnahme",
      "",
      head,
      "",
      "| ID | Kriterium | im PR-Text | CI |",
      "|---|---|---|---|"
    ]

    {Enum.join(lines ++ table, "\n") <> "\n", problems == []}
  end

  defp strip(text), do: text |> lf() |> String.replace(~r/<!--.*?-->/s, " ")
  defp lf(text), do: String.replace(text || "", "\r\n", "\n")

  # -- CI -----------------------------------------------------------------

  def main(["plan"]) do
    repo = env("GITHUB_REPOSITORY")

    case PrText.exemption(env("AUTHOR"), env("HEAD_REF"), env("HEAD_REPO"), repo) do
      nil ->
        files = for {path, _} <- tests(PrText.acceptance(body())), do: path
        runners = for path <- files, do: path |> runner() |> elem(0)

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
    rows = PrText.acceptance(body)
    changed = changed()
    tracked = "HEAD" |> tree(["-r"]) |> MapSet.new()
    top = Enum.uniq(tree("HEAD", []) ++ tree("HEAD^1", []))

    tickets = for number <- closes(body), do: {number, ticket(repo, number)}
    outcomes = Map.new(tests(rows), &{&1, run_test(&1, tracked)})

    problems =
      if(rows == [], do: ["Der PR-Text hat keine Abnahme-Tabelle"], else: []) ++
        uncovered(rows, tickets) ++ false_paths(body, changed, top)

    # Older tickets name their criteria freely; then nobody checked coverage.
    notes =
      for {number, []} <- tickets,
          do:
            "Hinweis: In ##{number} ist kein „Fertig wenn“ zu erkennen, die Vollständigkeit ist nicht geprüft."

    verdicts = Enum.map(rows, &judge(&1, outcomes, changed, top))
    {markdown, green?} = report(rows, verdicts, problems, notes)

    IO.puts(markdown)
    if file = System.get_env("GITHUB_STEP_SUMMARY"), do: File.write!(file, markdown, [:append])
    unless green?, do: System.halt(1)
  end

  defp run_test({path, _} = test, tracked) do
    if path in tracked do
      {dir, command, args} = command(test)
      IO.puts("::group::#{command} #{Enum.join(args, " ")} (#{dir})")
      {out, code} = System.cmd(command, args, cd: dir, stderr_to_stdout: true)
      IO.puts(out)
      IO.puts("::endgroup::")
      outcome(path, out, code)
    else
      :missing
    end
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
