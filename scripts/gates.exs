# Collecting gate (#724): the one check branch protection requires. It
# waits until every check run on the head has finished and turns red if one
# failed, was skipped or cancelled, or if an expected check never ran. On
# GitHub a skipped job reports success to a required check ("A job that is
# skipped will report its status as Success", docs: status checks), so the
# single jobs cannot be the required checks themselves.
#
#   elixir scripts/gates.exs wait <owner/repo> <sha> <head-ref>   # in CI, needs GH_TOKEN
#   elixir scripts/gates.exs verdict <check-runs.ndjson> <head-ref>

defmodule Gates do
  @self "Gates"

  # Checks that may be skipped: the Pages deploy runs only on pushes to main.
  @may_skip ["deploy"]

  # Every job of a PR workflow. Workflows run without job-level `if`, so
  # each of these reports on every PR (the test holds the list against the
  # workflow files).
  @ci ["Elixir quality gates", "komki-anzeige (Node-Tests)", "Harness (Node-Tests)"]
  @python_tools ~w(allgaeuer_zeitung_mcp pdf_ingest nextcloud_ods_mcp obsidian_mcp ratsinfo_mcp)
  @pull_request @ci ++
                  [
                    "PR-Text",
                    "Abnahme",
                    "Changesets",
                    "Markdown-Links (lychee, offline)",
                    "Lose Python-Skripte (skills/*/scripts)"
                  ] ++ Enum.map(@python_tools, &"python (#{&1})")

  @doc """
  The checks a head must have. The version PR comes from versionen.yml with
  the GITHUB_TOKEN, which starts no pull_request workflows; versionen.yml
  dispatches the CI and this gate on its branch.
  """
  def expected("versionen"), do: @ci
  def expected(_ref), do: @pull_request

  @doc """
  The verdict over the check runs of a head: `{:green, lines}`,
  `{:red, reasons}`, or `{:waiting, names}` while a check runs or an
  expected one has not appeared. With `final: true` waiting is red.
  """
  def verdict(runs, expected, opts \\ []) do
    final? = Keyword.get(opts, :final, false)

    latest =
      runs
      |> Enum.reject(&(&1["name"] in [@self]))
      |> Enum.group_by(& &1["name"])
      # The id orders the runs: a queued re-run has no start time yet.
      |> Map.new(fn {name, list} -> {name, Enum.max_by(list, & &1["id"])} end)

    bad =
      for {name, run} <- latest,
          run["status"] == "completed",
          run["conclusion"] != "success",
          not (run["conclusion"] == "skipped" and name in @may_skip),
          do: "#{name}: #{run["conclusion"]} (#{run["html_url"]})"

    running = for {name, run} <- latest, run["status"] != "completed", do: name
    missing = Enum.reject(expected, &Map.has_key?(latest, &1))

    cond do
      bad != [] ->
        {:red, Enum.sort(bad)}

      final? and (running != [] or missing != []) ->
        {:red,
         Enum.map(Enum.sort(running), &"#{&1}: nicht fertig") ++
           Enum.map(missing, &"#{&1}: nie gelaufen")}

      running != [] or missing != [] ->
        {:waiting, Enum.sort(running ++ missing)}

      true ->
        {:green, latest |> Map.keys() |> Enum.sort() |> Enum.map(&"#{&1}: success")}
    end
  end

  # -- CI -----------------------------------------------------------------

  @poll_ms 30_000
  @timeout_ms 90 * 60_000

  def main(["wait", repo, sha, ref]),
    do: wait(repo, sha, expected(ref), System.monotonic_time(:millisecond))

  def main(["verdict", file, ref]) do
    runs = file |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
    report(verdict(runs, expected(ref), final: true))
  end

  defp wait(repo, sha, expected, started) do
    final? = System.monotonic_time(:millisecond) - started > @timeout_ms

    case verdict(check_runs(repo, sha), expected, final: final?) do
      {:waiting, names} ->
        IO.puts("Warte auf: #{Enum.join(names, ", ")}")
        Process.sleep(@poll_ms)
        wait(repo, sha, expected, started)

      result ->
        report(result)
    end
  end

  defp check_runs(repo, sha) do
    jq = ".check_runs[] | {id, name, status, conclusion, html_url}"

    case System.cmd("gh", [
           "api",
           "--paginate",
           "repos/#{repo}/commits/#{sha}/check-runs?per_page=100",
           "--jq",
           jq
         ]) do
      {out, 0} -> out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      {out, code} -> raise "gh api check-runs (#{code}): #{String.slice(out, 0, 500)}"
    end
  end

  defp report({:green, lines}) do
    IO.puts("Alle Checks grün:\n" <> Enum.map_join(lines, "\n", &("- " <> &1)))
  end

  defp report({:red, reasons}) do
    IO.puts("Gates rot:\n" <> Enum.map_join(reasons, "\n", &("- " <> &1)))
    System.halt(1)
  end
end

if match?([cmd | _] when cmd in ["wait", "verdict"], System.argv()), do: Gates.main(System.argv())
