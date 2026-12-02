# Agent side of the PR triage (#695): one fresh, read-only Claude Code
# session per group (assessment) or per finding (verification). The answer
# is constrained by a JSON Schema (`--json-schema`), every point is then
# checked against the PR head (core.exs `ground/2`), so a cited line that
# does not exist never reaches the person.
#
# The sessions run under the dev loop's agent rules
# (scripts/dev_loop/agent_settings.json: Bash sandbox, no gh, no push, no
# credentials) and may not edit files. They work in a worktree of their
# own on main, so a stray write lands nowhere that matters, and they see
# the PRs only through git objects.

Code.require_file("../dev_loop/proc.exs", __DIR__)
Code.require_file("core.exs", __DIR__)
Code.require_file("facts.exs", __DIR__)

defmodule PrTriage.Assess do
  @moduledoc false

  alias PrTriage.{Core, Facts}

  @prompts Path.expand("prompts", __DIR__)
  @settings Path.expand("../dev_loop/agent_settings.json", __DIR__)
  @model "claude-opus-5-5"
  @timeout_ms 30 * 60 * 1000
  @idle_ms 15 * 60 * 1000
  # A ceiling per session, not a target: a large stack costs a few dollars.
  @budget %{assess: "8", verify: "2", compare: "8"}
  @result_line ~s({"type":"result")

  # Variables of an outer Claude Code session that a triage session must
  # not inherit (same list as DevLoop.Agent).
  @scrubbed ~w(GH_TOKEN GITHUB_TOKEN ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY CLAUDE_CONFIG_DIR
               CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_SESSION_ATTENDED
               CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_MESSAGING_TOKEN)

  def model, do: @model

  @doc """
  Assesses one group. Returns `{:ok, assessment}` (the map of
  `Core.decode_assessment/1`, grounded) or `{:error, text}`.
  """
  def assess(group, snapshot, ctx) do
    by_number = Map.new(snapshot.prs, &{&1.number, &1})
    rule = Core.rule_verdict(group, by_number, Core.superseded(snapshot.prs))
    overlaps = Map.get(Core.overlaps(Core.groups(snapshot.prs), by_number), group.id, [])
    assigns = Core.assess_assigns(group, by_number, rule, overlaps, snapshot)
    prompt = DevLoop.Core.render(File.read!(Path.join(@prompts, "assess.md")), assigns)
    members = Enum.map(group.members, &Map.fetch!(by_number, &1))
    tip = List.last(members)

    with {:ok, result} <- run(:assess, group.id, prompt, Core.assessment_schema(), ctx),
         {:ok, parsed} <-
           Core.parse_assessment(result["structured_output"] || result["result"] || "") do
      cited = Enum.map(parsed.points ++ parsed.elsewhere, & &1.file)
      counts = Facts.line_counts(ctx, tip.head_sha, cited)
      {points, dropped} = Core.ground(parsed.points, counts)
      {elsewhere, dropped_elsewhere} = Core.ground(parsed.elsewhere, counts)

      {:ok,
       Map.merge(parsed, %{
         points: Enum.map(points, &Map.put(&1, :check_note, "")),
         elsewhere: Enum.map(elsewhere, &Map.put(&1, :check_note, "")),
         dropped: length(dropped) + length(dropped_elsewhere),
         head_sha: tip.head_sha,
         heads: Core.subject(members).heads,
         main_sha: snapshot.main_sha,
         at: now(),
         model: @model,
         cost_usd: result["total_cost_usd"]
       })}
    end
  end

  @doc """
  Compares two groups: same goal, which is better, what to carry over,
  which to close. Returns `{:ok, comparison}` (the map of
  `Core.decode_comparison/1`) or `{:error, text}`.
  """
  def compare(group_a, group_b, snapshot, ctx) do
    by_number = Map.new(snapshot.prs, &{&1.number, &1})
    assigns = Core.compare_assigns(group_a, group_b, by_number, snapshot)
    prompt = DevLoop.Core.render(File.read!(Path.join(@prompts, "compare.md")), assigns)
    members = Enum.map(group_a.members ++ group_b.members, &Map.fetch!(by_number, &1))
    id = "#{group_a.id}-#{group_b.id}"

    with {:ok, result} <- run(:compare, id, prompt, Core.comparison_schema(), ctx),
         {:ok, cmp} <-
           Core.parse_comparison(result["structured_output"], group_a.root, group_b.root) do
      {:ok,
       Map.merge(cmp, %{
         group_a: group_a.id,
         group_b: group_b.id,
         heads: Core.subject(members).heads,
         main_sha: snapshot.main_sha,
         at: now(),
         model: @model,
         cost_usd: result["total_cost_usd"]
       })}
    end
  end

  @doc "Tries to refute one point. Returns `{:ok, {state, note}}` or `{:error, text}`."
  def verify(point, pr, snapshot, ctx) do
    prompt =
      DevLoop.Core.render(
        File.read!(Path.join(@prompts, "verify.md")),
        Core.verify_assigns(point, pr, snapshot)
      )

    id = "pr-#{pr.number}-#{Path.basename(point.file)}-#{point.line}"

    with {:ok, result} <- run(:verify, id, prompt, Core.verification_schema(), ctx) do
      Core.parse_verification(result["structured_output"])
    end
  end

  # -- the session -----------------------------------------------------------

  defp run(kind, id, prompt, schema, ctx) do
    log = Path.join(ctx.logs, "#{stamp()}-#{kind}-#{id}.jsonl")
    File.mkdir_p!(ctx.logs)
    workdir = add_worktree(ctx, "#{kind}-#{id}")

    try do
      session(kind, prompt, schema, workdir, log)
    after
      remove_worktree(ctx, workdir)
    end
  catch
    {:stopped, :timeout, _} -> {:error, "Zeitlimit überschritten"}
    {:stopped, :idle, _} -> {:error, "Session gab #{div(@idle_ms, 60_000)} Minuten keine Ausgabe"}
    {:stopped, reason, _} -> {:error, "Session beendet: #{reason}"}
  end

  defp session(kind, prompt, schema, workdir, log) do
    args =
      ["-p", prompt] ++
        ~w(--output-format stream-json --verbose --permission-mode auto --permission-prompts none) ++
        [
          "--model",
          @model,
          "--json-schema",
          JSON.encode!(schema),
          "--max-budget-usd",
          @budget[kind]
        ] ++
        ~w(--strict-mcp-config --setting-sources user,local --settings #{@settings}) ++
        ["--disallowedTools", "Edit,Write,NotebookEdit"]

    outcome =
      DevLoop.Proc.run("claude", args,
        cd: workdir,
        env: Enum.map(@scrubbed, &{&1, false}),
        timeout_ms: @timeout_ms,
        idle_ms: @idle_ms,
        finish_on: @result_line,
        log: log
      )

    lines =
      case outcome do
        {:ok, lines} -> lines
        {:error, _status, lines} -> lines
        {reason, lines} -> throw({:stopped, reason, lines})
      end

    case Enum.find_value(Enum.reverse(lines), &result_event/1) do
      %{"is_error" => false} = result ->
        {:ok, result}

      %{} = result ->
        {:error, "Session fehlgeschlagen: " <> String.slice(to_string(result["result"]), 0, 500)}

      nil ->
        {:error, "Session ohne Ergebnis, Log: #{log}"}
    end
  end

  defp result_event(line) do
    case JSON.decode(line) do
      {:ok, %{"type" => "result"} = r} -> r
      _ -> nil
    end
  end

  # A detached worktree on origin/main per session, removed afterwards.
  # Sessions run side by side, so they do not share one; a session only
  # reads, and whatever it leaves goes with the worktree.
  defp add_worktree(ctx, name) do
    dir = Path.join([ctx.home, "worktrees", name])
    Facts.git(ctx, ["worktree", "remove", "--force", dir])
    Facts.git(ctx, ["worktree", "prune"])

    case Facts.git(ctx, ["worktree", "add", "--detach", "--quiet", dir, "origin/main"]) do
      {_, 0} -> dir
      {out, _} -> raise "git worktree add #{dir}: #{out}"
    end
  end

  defp remove_worktree(ctx, dir), do: Facts.git(ctx, ["worktree", "remove", "--force", dir])

  @doc """
  Removes the session worktrees a previous run left behind (a crash, a
  killed server): every worktree of the repo under `<home>/worktrees`.
  """
  def cleanup_worktrees(ctx) do
    root = Path.join(ctx.home, "worktrees")

    with {out, 0} <- Facts.git(ctx, ["worktree", "list", "--porcelain"]) do
      for "worktree " <> dir <- String.split(out, "\n"),
          String.starts_with?(Path.expand(dir), Path.expand(root) <> "/"),
          do: remove_worktree(ctx, dir)
    end

    Facts.git(ctx, ["worktree", "prune"])
    :ok
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
  defp stamp, do: Calendar.strftime(DateTime.utc_now(), "%Y%m%d-%H%M%S")
end
