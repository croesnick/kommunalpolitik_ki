# Mechanical language checks for docs and doc comments (#687). Rules and
# the quality scale around it: docs/agents/sprachqualitaet.md.
#
#     elixir scripts/prose_check.exs <file>...                 # whole files
#     elixir scripts/prose_check.exs --base origin/main <file>...  # only changed lines
#     elixir scripts/prose_check.exs --base origin/main        # every changed .md/.mdx/.ex/.exs/.lean
#     elixir scripts/prose_check.exs --json <file>...
#     elixir scripts/prose_check.exs --referenz <file>...    # spec or reference text: no corridor hints
#
# Exit code 1 when a file has an error; hints never fail the run.

Code.require_file("prose_check/core.exs", __DIR__)

defmodule ProseCheck do
  @moduledoc false

  alias ProseCheck.Core

  # Resolved from the script, so the check works from any directory.
  @inventory Path.expand("../docs/sprachinventur.md", __DIR__)
  @extensions ~w(.md .mdx .ex .exs .lean)
  # Boundary files of the inventory: they quote banned terms on purpose.
  @exempt_from_terms Enum.map(
                       ["docs/sprachinventur.md", "skills/sprachinventur/SKILL.md"],
                       &Path.expand("../" <> &1, __DIR__)
                     )

  def main(args) do
    {opts, files, _} =
      OptionParser.parse(args, strict: [base: :string, json: :boolean, referenz: :boolean])

    opts = if opts[:base], do: Keyword.put(opts, :renames, check_base!(opts[:base])), else: opts
    files = if files == [] and opts[:base], do: changed_files(opts[:base]), else: files
    banned = Core.banned_terms(File.read!(@inventory))

    reports = Enum.map(files, &report(&1, opts, banned))

    if opts[:json], do: IO.puts(json(reports)), else: Enum.each(reports, &print/1)

    errors = Enum.sum(Enum.map(reports, &count(&1, :error)))
    hints = Enum.sum(Enum.map(reports, &count(&1, :hint)))

    unless opts[:json],
      do: IO.puts("\nErgebnis: #{errors} Fehler, #{hints} Hinweise in #{length(reports)} Dateien")

    if errors > 0, do: System.halt(1)
  end

  # Changed tracked files (also renamed ones) plus new files Git does not
  # track yet, so a new document is checked before its first `git add`. Git
  # names them relative to the repo root; the script may run below it.
  defp changed_files(base) do
    root = git_root()
    {changed, 0} = git(["diff", "--name-only", "--diff-filter=AMR", base], root)
    {untracked, 0} = git(["ls-files", "--others", "--exclude-standard"], root)

    (changed <> untracked)
    |> String.split("\n", trim: true)
    |> Enum.uniq()
    |> Enum.filter(&(Path.extname(&1) in @extensions))
    |> Enum.map(&Path.relative_to_cwd(Path.join(root, &1)))
  end

  defp git_root do
    case System.cmd("git", ["rev-parse", "--show-toplevel"], stderr_to_stdout: true) do
      {root, 0} ->
        String.trim(root)

      _ ->
        IO.puts(:stderr, "--base braucht ein Git-Repository; ohne --base ganze Dateien prüfen.")
        System.halt(2)
    end
  end

  defp git(args, dir), do: System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  # Stops early on a ref Git does not know, instead of failing in a match
  # later. Returns the renamed files of the diff (see renames/1).
  defp check_base!(base) do
    git_root()

    case System.cmd("git", ["rev-parse", "--verify", "--quiet", base <> "^{commit}"]) do
      {_, 0} ->
        renames(base)

      _ ->
        IO.puts(:stderr, "--base: Git kennt „#{base}“ nicht.")
        System.halt(2)
    end
  end

  # Renamed files by their new name (relative to the repo root) with their
  # old name, so changed lines are found against the old path and a pure
  # move has none.
  defp renames(base) do
    {out, 0} = System.cmd("git", ["diff", "--name-status", "-M", base])

    for line <- String.split(out, "\n", trim: true),
        ["R" <> _, old, new] <- [String.split(line, "\t")],
        into: %{},
        do: {new, old}
  end

  defp report(file, opts, banned) do
    if Path.extname(file) in @extensions,
      do: check(file, opts, banned),
      else: %{file: file, findings: [unchecked()], profile: Core.profile([])}
  end

  defp unchecked,
    do: %{severity: :hint, line: nil, message: "Endung nicht unterstützt, Datei nicht geprüft"}

  defp check(file, opts, banned) do
    segments = Core.segments(file, File.read!(file))

    segments =
      if opts[:base],
        do: Core.touched(segments, changed(file, opts[:base], opts[:renames])),
        else: segments

    banned = if Path.expand(file) in @exempt_from_terms, do: [], else: banned
    findings = Core.findings(segments, banned)
    profile = Core.profile(segments)

    hints =
      for {key, false} <- profile.in_corridor,
          profile.metrics.sentences >= 10,
          !opts[:referenz] do
        %{severity: :hint, line: nil, message: corridor_message(key, profile)}
      end

    %{file: file, findings: findings ++ hints, profile: profile}
  end

  # Every line of a file Git does not track (new, or outside the repo)
  # counts as changed; an unchanged tracked file has no changed lines. Git
  # runs in the working directory: run from the file's directory inside the
  # pre-commit hook, it took tracked files for untracked ones.
  defp changed(file, base, renames) do
    case System.cmd("git", ["ls-files", "--full-name", "--error-unmatch", file],
           stderr_to_stdout: true
         ) do
      {name, 0} ->
        name = String.trim(name)
        paths = if old = renames[name], do: [":/" <> old, ":/" <> name], else: [file]
        {out, 0} = System.cmd("git", ["diff", "-U0", "-M", base, "--" | paths])
        Core.changed_lines(out)

      _ ->
        MapSet.new(1..length(String.split(File.read!(file), "\n")))
    end
  end

  defp count(report, severity), do: Enum.count(report.findings, &(&1.severity == severity))

  defp corridor_message(key, %{metrics: m, corridors: c}) do
    {low, high} = c[key]

    "#{label(key)} #{format(key, m[key])} außerhalb des Korridors #{format(key, low)}–#{format(key, high)}"
  end

  defp label(:mean_words), do: "Ø Satzlänge"
  defp label(:long_share), do: "Anteil Sätze über 25 Wörter"
  defp label(:nominal_share), do: "Nominalstil (Wörter auf -ung, -heit, -keit …)"
  defp label(:passive_share), do: "Anteil Passivsätze"
  defp label(:bold_per_1000), do: "Fettungen je 1000 Wörter"
  defp label(:wstf), do: "Wiener Sachtextformel"

  defp format(key, value) when key in [:long_share, :nominal_share, :passive_share],
    do: "#{:erlang.float_to_binary(value * 100.0, decimals: 0)} %"

  defp format(_key, value), do: :erlang.float_to_binary(value * 1.0, decimals: 1)

  defp print(%{file: file, findings: findings, profile: %{metrics: m}}) do
    IO.puts(file)

    for f <- Enum.sort_by(findings, &{&1.severity != :error, &1.line || 0}) do
      severity = if f.severity == :error, do: "Fehler ", else: "Hinweis"
      line = if f.line, do: String.pad_leading(Integer.to_string(f.line), 5), else: "     "
      IO.puts("  #{severity} #{line}  #{f.message}")
    end

    if m.sentences > 0 do
      IO.puts(
        "  Profil: #{m.sentences} Sätze, Ø #{format(:mean_words, m.mean_words)} Wörter, " <>
          "längster #{m.max_words}, über 25 Wörter #{format(:long_share, m.long_share)}, " <>
          "Nominalstil #{format(:nominal_share, m.nominal_share)}, Passiv #{format(:passive_share, m.passive_share)}, " <>
          "Fett #{format(:bold_per_1000, m.bold_per_1000)}/1000, WSTF #{format(:wstf, m.wstf)} (experimentell)"
      )
    end
  end

  # Small JSON encoder: the script runs without dependencies.
  defp json(value) when is_map(value),
    do:
      "{" <>
        Enum.map_join(value, ",", fn {k, v} -> json(to_string(k)) <> ":" <> json(v) end) <> "}"

  defp json(value) when is_list(value), do: "[" <> Enum.map_join(value, ",", &json/1) <> "]"
  defp json(value) when is_tuple(value), do: json(Tuple.to_list(value))

  defp json(value) when is_binary(value) do
    escaped =
      value
      |> String.replace("\\", "\\\\")
      |> String.replace("\"", "\\\"")
      |> then(
        &Regex.replace(~r/[\x00-\x1f]/, &1, fn c ->
          "\\u" <> String.pad_leading(Integer.to_string(:binary.first(c), 16), 4, "0")
        end)
      )

    "\"" <> escaped <> "\""
  end

  defp json(nil), do: "null"
  defp json(value) when is_boolean(value), do: to_string(value)
  defp json(value) when is_atom(value), do: json(to_string(value))
  defp json(value) when is_float(value), do: :erlang.float_to_binary(value, decimals: 4)
  defp json(value), do: to_string(value)
end

ProseCheck.main(System.argv())
