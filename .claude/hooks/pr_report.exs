# PreToolUse hook (#462, #724): `gh pr create` goes through only with a PR
# body in the format of docs/agents/lane-protocol.md, its review box bound
# to the current head. The rules live in scripts/pr_text.exs, shared with
# CI; whether the evidence holds is the reviewer's job (#463).
#
#   elixir .claude/hooks/pr_report.exs run   # reads the hook JSON on stdin

Code.require_file("../../scripts/pr_text.exs", __DIR__)

defmodule PrReport do
  # `gh pr create` or its alias `gh pr new`, with flags such as `-R <repo>`
  # between the words; `gh pr list --search new` does not count.
  @flags "(?:\\s+-{1,2}[\\w-]+(?:[=\\s]+[^-\\s]\\S*)?)*"
  @create Regex.compile!("\\bgh#{@flags}\\s+pr#{@flags}\\s+(?:create|new)\\b")

  def main do
    input = :stdio |> IO.read(:eof) |> JSON.decode!()
    IO.write(run(input))
  end

  @doc """
  Returns the hook's stdout: empty to let the call pass, a deny decision
  otherwise. `shfmt` is the parser for the command (#540); nil means none.
  """
  def run(input, shfmt \\ System.find_executable("shfmt")) do
    command = get_in(input, ["tool_input", "command"]) || ""
    cwd = input["cwd"] || File.cwd!()

    if command =~ @create do
      # The body may stand in the command (inline, heredoc) and in the file
      # of `-F`, the same text twice when a heredoc writes that file. The
      # structure counts from either; the length is the larger of the two.
      inline = inline_body(command)
      file = body_file(command, cwd)
      words = max(PrText.visible_words(inline), PrText.visible_words(file))

      case missing(inline <> "\n" <> file, head(command, cwd, shfmt), words) do
        [] -> ""
        gaps -> deny(gaps)
      end
    else
      ""
    end
  end

  @doc """
  What the PR body lacks (scripts/pr_text.exs) and whether its review box
  names the head. `head` is a SHA, `{:unknown, branch}` for a `--head` that
  does not resolve, or nil. `words` is the length of the body as the hook
  measured it.
  """
  def missing(body, head, words \\ nil) do
    opts = if words, do: [words: words], else: []

    case head do
      {:unknown, branch} ->
        PrText.gaps(body, nil, opts) ++
          ["der Branch `#{branch}` (weder lokal noch unter origin/)"]

      sha when is_binary(sha) ->
        PrText.gaps(body, sha, opts)

      nil ->
        PrText.gaps(body, nil, opts) ++ ["der aktuelle Head `?` („Gilt für …“ in der Review-Box)"]
    end
  end

  defp deny(gaps) do
    reason =
      "PR-Text nicht im Format von docs/agents/lane-protocol.md (Abschnitt „PR-Text“). " <>
        "Es fehlt: #{Enum.join(gaps, "; ")}. Vorlage: .github/pull_request_template.md. " <>
        "Die Review-Box schreibt eine Session, die nicht gebaut hat."

    JSON.encode!(%{
      hookSpecificOutput: %{
        hookEventName: "PreToolUse",
        permissionDecision: "deny",
        permissionDecisionReason: reason
      }
    })
  end

  # An inline body (`--body "…"`, `-b '…'`) starts on the line of the call;
  # a line break after the opening quote lets the line rules of PrText see
  # its first line.
  defp inline_body(command),
    do: Regex.replace(~r/(--body|-b)([=\s]+)(["'])/, command, "\\1\\2\\3\n")

  defp body_file(command, cwd) do
    with [_, path] <- Regex.run(~r/(?:--body-file|-F)[=\s]+("[^"]+"|'[^']+'|\S+)/, command),
         {:ok, text} <-
           path |> String.trim("\"") |> String.trim("'") |> Path.expand(cwd) |> File.read() do
      text
    else
      _ -> ""
    end
  end

  # The commit the PR is opened for: with `--head <branch>` (`-H`, also
  # `owner:branch`) that branch, local or under origin/ (#532), otherwise
  # HEAD of the session's directory. A branch that does not resolve yields
  # `{:unknown, branch}`, and the call is denied.
  defp head(command, cwd, shfmt) do
    case heads(command, shfmt) do
      [] -> commit("HEAD", cwd)
      values -> values |> List.last() |> branch_head(cwd)
    end
  end

  defp branch_head({:unknown, text}, _cwd), do: {:unknown, text}

  defp branch_head(value, cwd) do
    branch = value |> String.split(":") |> List.last()

    Enum.find_value([branch, "refs/remotes/origin/#{branch}"], &commit(&1, cwd)) ||
      {:unknown, branch}
  end

  # `--head` values as gh would get them (#540), read from the shell's
  # syntax tree. Where that reading is unsure, or shfmt is missing, the old
  # one of #532 applies: the first `--head` anywhere in the command. The
  # hook thus never lets more through than before.
  @old_flag ~r/(?:--head|-H)[=\s]+("[^"]+"|'[^']+'|\S+)/

  defp heads(command, shfmt) do
    case PrReport.GhArgs.heads(command, shfmt) do
      {:ok, values} ->
        values

      :unsure ->
        for [_, value] <- [Regex.run(@old_flag, command)],
            do: value |> String.trim("\"") |> String.trim("'")
    end
  end

  defp commit(ref, cwd) do
    case System.cmd("git", ["rev-parse", "--verify", "--quiet", ref <> "^{commit}"],
           cd: cwd,
           stderr_to_stdout: true
         ) do
      {sha, 0} -> String.trim(sha)
      _ -> nil
    end
  end
end

defmodule PrReport.GhArgs do
  @moduledoc false

  # Reads the `gh pr create` call the shell would run from the syntax tree
  # of shfmt (mvdan/sh, `--to-json`), so quotes, escapes, heredocs and
  # comments mean what they mean to the shell (#540). Flags follow pflag,
  # as gh parses them.
  #
  # The reading holds only where the tree shows a single way gh runs:
  # `gh` occurs in exactly one word of the whole command, text and heredocs
  # included, and that word heads the call; no function is defined; no
  # command name comes from an expansion; and no argument of the call is
  # split or expanded by the shell. Anything else, such as `command gh`,
  # `eval`, `bash -c '…'` or `{-H,fix}`, is `:unsure`, as are an unknown
  # flag and a parse error. Commands that build "gh" from pieces inside
  # another program stay out of sight, as they did before.

  # Flags of `gh pr create` and the persistent `--repo`.
  @value_long ~w(assignee attach base body body-file head label milestone project recover repo reviewer template title)
  @bool_long ~w(draft dry-run editor fill fill-first fill-verbose help no-maintainer-edit web)
  @value_short ~w(B F H R T a b l m p r t)
  @bool_short ~w(d e f h w)

  @doc "`{:ok, values}` of `--head` in order, a value that is no literal as `{:unknown, source}`; or `:unsure`."
  @gh ~r/(?<![\w-])gh(?![\w-])/

  def heads(_command, nil), do: :unsure

  def heads(command, shfmt) do
    with {:ok, tree} <- parse(command, shfmt),
         nodes = nodes(tree),
         false <- Enum.any?(nodes, &opaque?/1),
         [word] <- Enum.filter(nodes, &(word?(&1) and text(&1) =~ @gh)),
         [args] <- for(%{"Type" => "CallExpr", "Args" => [^word | args]} <- nodes, do: args),
         false <- Enum.any?(args, &expands?/1),
         {:create, values} <- call(args, command) do
      {:ok, values}
    else
      _ -> :unsure
    end
  end

  # shfmt reads the tree only from stdin.
  defp parse(command, shfmt) do
    path =
      Path.join(System.tmp_dir!(), "pr-report-#{Base.encode16(:crypto.strong_rand_bytes(8))}.sh")

    File.write!(path, command, [:exclusive])

    script = ~s(exec "$0" --to-json -ln bash < "$1" 2>/dev/null)

    try do
      case System.cmd("sh", ["-c", script, shfmt, path]) do
        {json, 0} -> JSON.decode(json)
        _ -> :error
      end
    after
      File.rm(path)
    end
  end

  defp nodes(node) when is_map(node), do: [node | node |> Map.values() |> Enum.flat_map(&nodes/1)]
  defp nodes(list) when is_list(list), do: Enum.flat_map(list, &nodes/1)
  defp nodes(_), do: []

  defp word?(node), do: Map.has_key?(node, "Parts") and not Map.has_key?(node, "Type")

  # A function may stand in for gh; a command name from an expansion may be gh.
  defp opaque?(%{"Type" => "FuncDecl"}), do: true
  defp opaque?(%{"Type" => "CallExpr", "Args" => [first | _]}), do: literal(first) == :error
  defp opaque?(_), do: false

  # Unquoted expansions, braces and globs may turn one word into several.
  defp expands?(%{"Parts" => parts}) do
    Enum.any?(parts, fn
      %{"Type" => "Lit"} = part -> literal_part(part) == :error
      %{"Type" => type} -> type not in ["SglQuoted", "DblQuoted"]
    end)
  end

  # {:create, heads}, :other for a gh call that is no `pr create`, :unsure.
  defp call(args, command) do
    case flags(args, command, [], []) do
      {["pr", sub | _], heads} when sub in ["create", "new"] -> {:create, heads}
      {_, _} -> :other
      :unsure -> :unsure
    end
  end

  defp flags([], _command, positional, heads), do: {Enum.reverse(positional), Enum.reverse(heads)}

  defp flags([word | rest], command, positional, heads) do
    case literal(word) do
      :error ->
        :unsure

      {:ok, "--"} ->
        :unsure

      {:ok, "--" <> long} ->
        long(String.split(long, "=", parts: 2), rest, command, positional, heads)

      {:ok, "-" <> short} when short != "" ->
        short(String.graphemes(short), rest, command, positional, heads)

      {:ok, arg} ->
        flags(rest, command, [arg | positional], heads)
    end
  end

  defp long([name, value], rest, command, positional, heads) when name in @value_long,
    do: flags(rest, command, positional, record(name == "head", value, heads))

  defp long([name], rest, command, positional, heads) when name in @value_long,
    do: value(name == "head", rest, command, positional, heads)

  defp long([name | _], rest, command, positional, heads) when name in @bool_long,
    do: flags(rest, command, positional, heads)

  defp long(_, _rest, _command, _positional, _heads), do: :unsure

  # A cluster such as `-dH fix` or `-Hfix`: booleans, then at most one flag
  # that takes the rest of the cluster or the next word.
  defp short([], rest, command, positional, heads), do: flags(rest, command, positional, heads)

  defp short([char | more], rest, command, positional, heads) when char in @bool_short,
    do: short(more, rest, command, positional, heads)

  defp short([char | more], rest, command, positional, heads) when char in @value_short do
    case Enum.join(more) do
      "" ->
        value(char == "H", rest, command, positional, heads)

      inline ->
        flags(
          rest,
          command,
          positional,
          record(char == "H", String.replace_prefix(inline, "=", ""), heads)
        )
    end
  end

  defp short(_, _rest, _command, _positional, _heads), do: :unsure

  defp value(_head?, [], _command, positional, heads), do: flags([], nil, positional, heads)

  defp value(head?, [word | rest], command, positional, heads) do
    value =
      case literal(word) do
        {:ok, value} -> value
        :error -> {:unknown, source(word, command)}
      end

    flags(rest, command, positional, record(head?, value, heads))
  end

  defp record(true, value, heads), do: [value | heads]
  defp record(false, _value, heads), do: heads

  defp source(%{"Pos" => %{"Offset" => from}, "End" => %{"Offset" => to}}, command),
    do: binary_part(command, from, to - from)

  # The word's value if it is fixed text, as the shell would pass it.
  defp literal(%{"Parts" => parts}) do
    values = Enum.map(parts, &literal_part/1)
    if :error in values, do: :error, else: {:ok, Enum.join(values)}
  end

  # Braces, globs and a tilde are expanded by the shell: no fixed text.
  defp literal_part(%{"Type" => "Lit", "Value" => value}) do
    if value =~ ~r/[{}*?\[\]~]/,
      do: :error,
      else:
        Regex.replace(~r/\\(\n|.)/s, value, fn _, char -> if char == "\n", do: "", else: char end)
  end

  defp literal_part(%{"Type" => "SglQuoted", "Dollar" => true, "Value" => value}),
    do: if(String.contains?(value, "\\"), do: :error, else: value)

  defp literal_part(%{"Type" => "SglQuoted", "Value" => value}), do: value

  # `$"…"` is a translated string: its text is not known here.
  defp literal_part(%{"Type" => "DblQuoted", "Dollar" => true}), do: :error

  defp literal_part(%{"Type" => "DblQuoted"} = part) do
    values =
      for p <- Map.get(part, "Parts", []) do
        case p do
          %{"Type" => "Lit", "Value" => value} ->
            Regex.replace(~r/\\([$`"\\\n])/, value, fn _, char ->
              if char == "\n", do: "", else: char
            end)

          _ ->
            :error
        end
      end

    if :error in values, do: :error, else: Enum.join(values)
  end

  defp literal_part(_), do: :error

  # The fixed text of a word, other parts as a blank, to find calls in text.
  defp text(%{"Parts" => parts}), do: Enum.map_join(parts, &text_part/1)

  defp text_part(%{"Type" => type, "Value" => value}) when type in ["Lit", "SglQuoted"], do: value

  defp text_part(%{"Type" => "DblQuoted"} = part),
    do: text(%{"Parts" => Map.get(part, "Parts", [])})

  defp text_part(_), do: " "
end

if System.argv() == ["run"], do: PrReport.main()
