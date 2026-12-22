# Facts of the PR triage (#695): what GitHub and git say about every open
# PR, gathered without a model. GitHub comes through `gh` (the person's
# login), git runs on the local clone, whose objects every worktree shares.
# Trial merges use `git merge-tree --write-tree`, which touches neither a
# worktree nor the index.
#
# The result is the PR fact map documented in core.exs, plus the snapshot
# around it: `%{repo:, main_sha:, fetched_at:, required:, prs: [pr], errors: [String]}`.

Code.require_file("core.exs", __DIR__)

defmodule PrTriage.Facts do
  @moduledoc false

  # Large pages of statusCheckRollup make GitHub answer 502 (measured on
  # 2026-12-02 with 64 PRs); 30 per page stays well below.
  @page 30
  @ticket_chars 6000

  @query """
  query($owner: String!, $name: String!, $after: String) {
    repository(owner: $owner, name: $name) {
      pullRequests(states: OPEN, first: #{@page}, after: $after, orderBy: {field: CREATED_AT, direction: ASC}) {
        pageInfo { hasNextPage endCursor }
        nodes {
          number title url body isDraft createdAt updatedAt additions deletions
          author { __typename login }
          baseRefName headRefName headRefOid mergeable mergeStateStatus
          isCrossRepository
          labels(first: 20) { nodes { name } }
          closingIssuesReferences(first: 5) { nodes { number title body state
            comments(last: 10) { nodes { author { login } body } } } }
          commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 100) { nodes {
            __typename
            ... on CheckRun { name status conclusion detailsUrl }
            ... on StatusContext { context state targetUrl }
          } } } } } }
        }
      }
    }
  }
  """

  @doc """
  Collects the snapshot. `ctx` carries `repo` ("owner/name"), `dir` (a
  checkout of it) and `fetch?` (run `git fetch` first).
  """
  def collect(ctx) do
    if ctx.fetch?, do: git!(ctx, ~w(fetch origin --prune --quiet))
    main_sha = git!(ctx, ~w(rev-parse origin/main)) |> String.trim()
    raw = fetch_prs(ctx.repo)
    required = required_checks(ctx.repo)
    heads = Map.new(raw, &{&1["headRefName"], &1["number"]})
    sha_of = Map.new(raw, &{&1["number"], &1["headRefOid"]})

    # One PR whose facts cannot be read (a vanished base, a timeout) must
    # not take the whole snapshot down: it is left out and named.
    results =
      raw
      |> Task.async_stream(
        fn pr ->
          try do
            {:ok, pr_facts(pr, ctx, main_sha, heads, sha_of, required)}
          catch
            kind, reason ->
              {:error, "##{pr["number"]}: " <> Exception.format_banner(kind, reason)}
          end
        end,
        max_concurrency: 8,
        timeout: 120_000,
        on_timeout: :kill_task,
        zip_input_on_exit: true
      )
      |> Enum.map(fn
        {:ok, result} -> result
        {:exit, {pr, reason}} -> {:error, "##{pr["number"]}: abgebrochen (#{inspect(reason)})"}
      end)

    %{
      repo: ctx.repo,
      main_sha: main_sha,
      fetched_at: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      required: required,
      prs: for({:ok, pr} <- results, do: pr),
      errors: for({:error, message} <- results, do: String.slice(message, 0, 400))
    }
  end

  @doc """
  What GitHub says about one PR right now: head, mergeability and checks.
  The merge button asks this at the moment of the click.
  """
  def live(repo, number) do
    json =
      gh!([
        "pr",
        "view",
        Integer.to_string(number),
        "--repo",
        repo,
        "--json",
        "headRefOid,mergeable,statusCheckRollup,state"
      ])
      |> JSON.decode!()

    %{
      head_sha: json["headRefOid"],
      mergeable: json["mergeable"],
      state: json["state"],
      checks: for(node <- json["statusCheckRollup"] || [], check = check_of(node), do: check)
    }
  end

  @doc "Files that differ between two commits of main (for staleness)."
  def changed_files(_ctx, same, same), do: []

  def changed_files(ctx, from, to) do
    case git(ctx, ["diff", "--name-only", from, to]) do
      {out, 0} -> String.split(out, "\n", trim: true)
      # An assessed main that is gone (force-push): treat every file as changed.
      _ -> :all
    end
  end

  @doc "Line counts at `sha` for the given paths; files missing there are absent."
  def line_counts(ctx, sha, paths) do
    for path <- Enum.uniq(paths),
        {text, 0} <- [git(ctx, ["show", "#{sha}:#{path}"])],
        into: %{} do
      {path, text |> String.split("\n") |> length()}
    end
  end

  # -- GitHub ----------------------------------------------------------------

  defp fetch_prs(repo, cursor \\ nil, acc \\ []) do
    [owner, name] = String.split(repo, "/")

    args =
      ["api", "graphql", "-f", "query=#{@query}", "-F", "owner=#{owner}", "-F", "name=#{name}"] ++
        if(cursor, do: ["-F", "after=#{cursor}"], else: [])

    page = gh!(args) |> JSON.decode!() |> get_in(["data", "repository", "pullRequests"])
    acc = acc ++ page["nodes"]

    if page["pageInfo"]["hasNextPage"],
      do: fetch_prs(repo, page["pageInfo"]["endCursor"], acc),
      else: acc
  end

  # Needs admin rights on the repo; without them the triage falls back to
  # all checks.
  defp required_checks(repo) do
    case gh([
           "api",
           "repos/#{repo}/branches/main/protection",
           "--jq",
           ".required_status_checks.contexts[]"
         ]) do
      {out, 0} -> String.split(out, "\n", trim: true)
      _ -> []
    end
  end

  defp check_of(%{"__typename" => "CheckRun"} = c) do
    state = if c["status"] == "COMPLETED", do: c["conclusion"] || "NEUTRAL", else: "PENDING"
    %{name: c["name"], state: state, url: c["detailsUrl"]}
  end

  defp check_of(%{"__typename" => "StatusContext"} = c),
    do: %{name: c["context"], state: c["state"], url: c["targetUrl"]}

  defp check_of(_), do: nil

  # -- one PR ----------------------------------------------------------------

  defp pr_facts(raw, ctx, main_sha, heads, sha_of, required) do
    number = raw["number"]
    head = ensure_commit(ctx, number, raw["headRefOid"])
    parent = if raw["baseRefName"] != "main", do: Map.get(heads, raw["baseRefName"])

    base_sha =
      if parent,
        do: ensure_commit(ctx, parent, sha_of[parent]),
        else: base_ref(ctx, raw, main_sha)

    merge_base = git!(ctx, ["merge-base", base_sha, head]) |> String.trim()
    files = git!(ctx, ["diff", "--name-only", merge_base, head]) |> String.split("\n", trim: true)
    {conflicts_main, tree} = trial_merge(ctx, main_sha, head)

    conflicts_base =
      if base_sha == main_sha, do: conflicts_main, else: elem(trial_merge(ctx, base_sha, head), 0)

    author = PrTriage.Core.author_name(raw["author"])
    bot? = PrTriage.Core.bot?(author, raw["headRefName"], raw["isCrossRepository"], ctx.repo)
    body = raw["body"] || ""

    checks =
      for node <-
            get_in(raw, [
              "commits",
              "nodes",
              Access.at(0),
              "commit",
              "statusCheckRollup",
              "contexts",
              "nodes"
            ]) || [],
          check = check_of(node),
          do: check

    %{
      number: number,
      title: raw["title"],
      url: raw["url"],
      author: author,
      bot?: bot?,
      fork?: raw["isCrossRepository"],
      draft?: raw["isDraft"],
      labels: Enum.map(get_in(raw, ["labels", "nodes"]) || [], & &1["name"]),
      base: raw["baseRefName"],
      head: raw["headRefName"],
      head_sha: head,
      parent: parent,
      created: String.slice(raw["createdAt"], 0, 10),
      updated: String.slice(raw["updatedAt"], 0, 10),
      last_commit: git!(ctx, ["log", "-1", "--format=%cs", head]) |> String.trim(),
      additions: raw["additions"],
      deletions: raw["deletions"],
      files: files,
      behind_main:
        git!(ctx, ["rev-list", "--count", "#{head}..#{main_sha}"])
        |> String.trim()
        |> String.to_integer(),
      conflicts_main: conflicts_main,
      conflicts_base: conflicts_base,
      adds_nothing?: tree == git!(ctx, ["rev-parse", "#{main_sha}^{tree}"]) |> String.trim(),
      mergeable: raw["mergeable"],
      merge_state: raw["mergeStateStatus"],
      checks: checks,
      required: required,
      removed_lines: if(bot?, do: removed_lines(ctx, merge_base, head), else: %{}),
      report: report(ctx, body, head),
      body: body,
      tickets:
        for t <- get_in(raw, ["closingIssuesReferences", "nodes"]) || [] do
          %{
            number: t["number"],
            title: t["title"],
            state: t["state"],
            body: String.slice(t["body"] || "", 0, @ticket_chars),
            comments: owner_comments(t, ctx.repo)
          }
        end,
      closes: refs(body, ~r/(?i)\b(?:closes|fixes|resolves)\s+#(\d+)/),
      refs: refs(body, ~r/(?i)\brefs\s+#(\d+)/)
    }
  end

  # Heads of fork PRs are not on origin's branches; GitHub keeps them
  # under refs/pull/<n>/head.
  defp ensure_commit(ctx, number, sha) do
    case git(ctx, ["cat-file", "-e", "#{sha}^{commit}"]) do
      {_, 0} -> sha
      _ -> git!(ctx, ["fetch", "--quiet", "origin", "pull/#{number}/head"]) && sha
    end
  end

  defp base_ref(ctx, raw, main_sha) do
    if raw["baseRefName"] == "main",
      do: main_sha,
      else: git!(ctx, ["rev-parse", "origin/#{raw["baseRefName"]}"]) |> String.trim()
  end

  defp trial_merge(ctx, ours, theirs) do
    case git(ctx, ~w(merge-tree --write-tree --name-only --no-messages) ++ [ours, theirs]) do
      {out, 0} ->
        {[], out |> String.split("\n", trim: true) |> hd()}

      {out, 1} ->
        {out |> String.split("\n", trim: true) |> tl() |> Enum.uniq() |> Enum.sort(), nil}

      {out, code} ->
        raise "git merge-tree #{ours} #{theirs} (#{code}): #{out}"
    end
  end

  defp removed_lines(ctx, from, to) do
    git!(ctx, ["diff", "-U0", from, to])
    |> String.split("\n")
    |> Enum.reduce({nil, %{}}, fn
      "--- a/" <> path, {_, acc} ->
        {path, acc}

      "--- " <> _, {_, acc} ->
        {nil, acc}

      "-" <> line, {path, acc} when is_binary(path) ->
        {path, Map.update(acc, path, [line], &[line | &1])}

      _, state ->
        state
    end)
    |> elem(1)
  end

  @doc """
  The review a PR body carries: the review box of the lane protocol (#724)
  or the older Prüfbericht, each naming the commit it holds for ("Gilt für
  `<sha>`", backticks possibly escaped). nil without either, `%{sha: nil}`
  without a commit.
  """
  def review_ref(body) do
    cond do
      not (String.contains?(body, "Unabhängiges Review") or String.contains?(body, "Prüfbericht")) ->
        nil

      match = Regex.run(~r/Gilt für\s+\\?`?([0-9a-f]{7,40})/iu, body) ->
        %{sha: Enum.at(match, 1)}

      true ->
        %{sha: nil}
    end
  end

  # Commits after the reviewed one are unreviewed.
  defp report(ctx, body, head) do
    case review_ref(body) do
      nil ->
        nil

      %{sha: nil} ->
        %{sha: nil, commits_after: nil}

      %{sha: sha} ->
        case git(ctx, ["rev-list", "--count", "#{sha}..#{head}"]) do
          {n, 0} -> %{sha: sha, commits_after: n |> String.trim() |> String.to_integer()}
          _ -> %{sha: sha, commits_after: nil}
        end
    end
  end

  # The repo is public; only the owner's comments reach a prompt (the same
  # rule as the dev loop, scripts/dev_loop/core.exs).
  defp owner_comments(ticket, repo) do
    owner = repo |> String.split("/") |> hd()

    for c <- get_in(ticket, ["comments", "nodes"]) || [],
        get_in(c, ["author", "login"]) == owner,
        do: String.slice(c["body"] || "", 0, @ticket_chars)
  end

  defp refs(body, re),
    do: Regex.scan(re, body) |> Enum.map(&String.to_integer(Enum.at(&1, 1))) |> Enum.uniq()

  # -- processes -------------------------------------------------------------

  def git(ctx, args),
    do: System.cmd("git", ["-C", ctx.dir | args], stderr_to_stdout: true, env: git_env())

  defp git!(ctx, args) do
    case git(ctx, args) do
      {out, 0} -> out
      {out, code} -> raise "git #{Enum.join(args, " ")} (#{code}): #{out}"
    end
  end

  # A pre-commit hook or an outer git call may leave GIT_DIR and friends
  # behind; they would point every call at another repository.
  defp git_env,
    do: for(var <- ~w(GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX), do: {var, nil})

  def gh(args), do: System.cmd("gh", args, stderr_to_stdout: true)

  def gh!(args) do
    case gh(args) do
      {out, 0} ->
        out

      {out, code} ->
        raise "gh #{Enum.take(args, 2) |> Enum.join(" ")} (#{code}): #{String.slice(out, 0, 500)}"
    end
  end
end
