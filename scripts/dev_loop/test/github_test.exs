# elixir scripts/dev_loop/test/github_test.exs
#
# GitHub reads without a login: a fake gh on PATH serves fixtures, so the
# fetch layer is tested — the comment filter's wiring, the fork filter and
# the breaker's read.

ExUnit.start()
for file <- ~w(core github), do: Code.require_file("../#{file}.exs", __DIR__)

defmodule DevLoop.GitHubTest do
  use ExUnit.Case, async: false

  alias DevLoop.GitHub

  @fake_gh """
  #!/bin/sh
  case "$*" in
    *"issue list"*) cat "$GH_ISSUES" ;;
    *"kommunalpolitik_ki/issues?"*) cat "$GH_BLOCKERS" ;;
    *"pr list"*) cat "$GH_PRS" ;;
    *"pr view"*) cat "$GH_PR" ;;
    *"run list"*) cat "$GH_RUNS" ;;
    *) echo "unexpected gh call: $*" >&2; exit 1 ;;
  esac
  """

  setup do
    dir = System.tmp_dir!() |> Path.join("dev-loop-gh-#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(dir, "bin"))
    fake = Path.join(dir, "bin/gh")
    File.write!(fake, @fake_gh)
    File.chmod!(fake, 0o755)

    path = System.get_env("PATH")
    System.put_env("PATH", Path.join(dir, "bin") <> ":" <> path)

    on_exit(fn ->
      System.put_env("PATH", path)
      File.rm_rf!(dir)
    end)

    %{dir: dir, ctx: %{token: "t", log: fn _ -> :ok end}}
  end

  defp serve(dir, key, text) do
    file = Path.join(dir, key)
    File.write!(file, text)
    System.put_env("GH_" <> String.upcase(key), file)
  end

  test "open_issues keeps only the owner's comments and marks ownership", %{
    dir: dir,
    ctx: ctx
  } do
    serve(dir, "issues", """
    [{"number": 7, "title": "T7", "body": "B", "author": {"login": "someone"},
      "labels": [], "assignees": [],
      "comments": [
        {"author": {"login": "someone"}, "body": "inject"},
        {"author": {"login": "croesnick"}, "body": "GO"}
      ]}]
    """)

    serve(dir, "blockers", "")

    [issue] = GitHub.open_issues(ctx)

    assert issue.comments == ["GO"]
    assert issue.author == "someone"
    assert issue.owner? == false
  end

  test "open_prs drops fork PRs", %{dir: dir, ctx: ctx} do
    serve(dir, "prs", """
    [
      {"number": 401, "headRefName": "loop/164", "headRefOid": "abc",
       "isCrossRepository": false, "closingIssuesReferences": []},
      {"number": 402, "headRefName": "loop/999", "headRefOid": "def",
       "isCrossRepository": true, "closingIssuesReferences": [{"number": 999}]}
    ]
    """)

    prs = GitHub.open_prs(ctx)

    assert Enum.map(prs, & &1.number) == [401]
  end

  test "pr_comments keeps only the owner's comments", %{dir: dir, ctx: ctx} do
    serve(
      dir,
      "pr",
      ~s({"comments": [{"author": {"login": "bot"}, "body": "x"}, {"author": {"login": "croesnick"}, "body": "ok"}]})
    )

    assert GitHub.pr_comments(ctx, 401) == ["ok"]
  end

  test "pr_body returns the PR text for the review", %{dir: dir, ctx: ctx} do
    serve(dir, "pr", ~s({"body": "## Prüfbericht"}))
    assert GitHub.pr_body(ctx, 401) == "## Prüfbericht"
  end

  # A home with an installed komki-pr whose launcher only notes its call.
  defp fake_app(dir, output, code) do
    home = System.get_env("HOME")
    System.put_env("HOME", dir)
    on_exit(fn -> System.put_env("HOME", home) end)

    installed = Path.join(dir, ".local/share/komki-tools/komki-pr")
    for sub <- ~w(bin scripts), do: File.mkdir_p!(Path.join(installed, sub))

    for name <- ~w(agent_app.exs pr_text.exs),
        do:
          File.cp!(
            Path.expand("../../#{name}", __DIR__),
            Path.join([installed, "scripts", name])
          )

    fake = Path.join(installed, "bin/komki-pr-loop")

    File.write!(fake, """
    #!/bin/sh
    printf '%s\\n' "$@" > "#{dir}/args"
    printf '%s' "$GH_TOKEN" > "#{dir}/token"
    while [ $# -gt 0 ]; do [ "$1" = --body-file ] && cat "$2" > "#{dir}/body"; shift; done
    printf '%s\\n' "#{output}"
    exit #{code}
    """)

    File.chmod!(fake, 0o755)
    installed
  end

  test "create_pr opens the PR through the app, not with the PAT", %{dir: dir, ctx: ctx} do
    fake_app(dir, "https://github.com/croesnick/kommunalpolitik_ki/pull/77", 0)
    ctx = Map.put(ctx, :dry_run, false)
    before = System.get_env("GH_TOKEN")
    System.put_env("GH_TOKEN", "from-outside")

    on_exit(fn ->
      if before, do: System.put_env("GH_TOKEN", before), else: System.delete_env("GH_TOKEN")
    end)

    assert GitHub.create_pr(ctx, "loop/12", "Titel", "Text", ["ohne-changeset"]) == 77

    assert ["pr-vor-review", "--head", "loop/12", "--title", "Titel" | rest] =
             dir |> Path.join("args") |> File.read!() |> String.split("\n", trim: true)

    assert ["--body-file", _, "--label", "ohne-changeset"] = rest
    assert File.read!(Path.join(dir, "body")) == "Text"
    assert File.read!(Path.join(dir, "token")) == ""
  end

  test "create_pr raises if the app fails, even after the PR exists", %{dir: dir, ctx: ctx} do
    fake_app(dir, "https://github.com/croesnick/kommunalpolitik_ki/pull/77", 1)

    assert_raise RuntimeError, ~r{pull/77}, fn ->
      GitHub.create_pr(Map.put(ctx, :dry_run, false), "loop/12", "T", "x")
    end

    assert GitHub.create_pr(Map.put(ctx, :dry_run, true), "loop/12", "T", "x") == 0
  end

  test "check_app passes on what the app's check says", %{dir: dir} do
    fake_app(dir, "Kein Schlüssel", 1)
    assert {:error, "Kein Schlüssel" <> _} = GitHub.check_app()
    fake_app(dir, "gut", 0)
    assert GitHub.check_app() == :ok
    assert File.read!(Path.join(dir, "args")) == "pr-check\n"
  end

  test "check_app stops at a missing or outdated installation", %{dir: dir} do
    installed = fake_app(dir, "gut", 0)

    File.write!(Path.join(installed, "scripts/pr_text.exs"), "# alt")
    assert {:error, "komki-pr hat einen anderen Stand" <> _} = GitHub.check_app()

    File.rm_rf!(installed)
    assert {:error, "komki-pr-loop ist nicht installiert" <> _} = GitHub.check_app()

    refute File.exists?(Path.join(dir, "args"))
  end

  test "main_red? is nil on pending, green and gh failure, red otherwise", %{
    dir: dir,
    ctx: ctx
  } do
    serve(dir, "runs", ~s([{"status": "in_progress", "conclusion": null, "workflowName": "ci"}]))
    assert GitHub.main_red?(ctx, "abc") == nil

    serve(
      dir,
      "runs",
      ~s([{"status": "completed", "conclusion": "success", "workflowName": "ci"}])
    )

    assert GitHub.main_red?(ctx, "abc") == nil

    serve(
      dir,
      "runs",
      ~s([{"status": "completed", "conclusion": "failure", "workflowName": "Elixir quality gates"}])
    )

    assert GitHub.main_red?(ctx, "abc") == {:red, ["Elixir quality gates"]}

    File.rm(Path.join(dir, "runs"))
    assert GitHub.main_red?(ctx, "abc") == nil
  end
end
