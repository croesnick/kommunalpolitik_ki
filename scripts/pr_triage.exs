# PR triage (#695): a local page to work through the open pull requests.
# Facts come from git and GitHub without a model, an agent session assesses
# a group on request, and merging, closing, updating and rerunning CI are
# buttons on the page. Rules and design: docs/agents/pr-triage.md.
#
#     elixir scripts/pr_triage.exs                  # http://127.0.0.1:4747
#     elixir scripts/pr_triage.exs --dry-run        # GitHub writes only logged; assessments still run
#     elixir scripts/pr_triage.exs --port 4800 --no-open
#
# Start it in your own terminal, not from a Claude Code session: it needs
# your gh login, which the session sandbox hides. It listens on loopback
# only and writes to GitHub only when you click.

Mix.install([{:bandit, "~> 1.15"}, {:plug, "~> 1.20"}],
  lockfile: Path.expand("pr_triage/mix.lock", __DIR__)
)

Code.require_file("pr_triage/server.exs", __DIR__)

defmodule PrTriage.Main do
  @moduledoc false

  @usage """
  Aufruf: elixir scripts/pr_triage.exs [--port N] [--repo owner/name] [--home DIR] [--dry-run] [--no-open]
  """

  def main(argv) do
    {opts, _, invalid} =
      OptionParser.parse(argv,
        strict: [
          port: :integer,
          repo: :string,
          home: :string,
          dry_run: :boolean,
          open: :boolean,
          help: :boolean
        ]
      )

    if opts[:help] || invalid != [], do: halt(@usage, if(opts[:help], do: 0, else: 2))

    dir = repo_dir()
    port = opts[:port] || 4747
    home = Path.expand(opts[:home] || "~/.pr-triage")

    ctx = %{
      repo: opts[:repo] || origin_repo(dir),
      dir: dir,
      home: home,
      logs: Path.join(home, "logs"),
      fetch?: true,
      dry_run?: opts[:dry_run] || false
    }

    # A fresh token per start: a page from another start, or from another
    # site, cannot write.
    Application.put_env(:pr_triage, :port, port)

    Application.put_env(
      :pr_triage,
      :token,
      Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)
    )

    {:ok, _} =
      Supervisor.start_link(
        [{PrTriage.State, ctx}, {Bandit, plug: PrTriage.Web, ip: {127, 0, 0, 1}, port: port}],
        strategy: :one_for_one
      )

    url = "http://127.0.0.1:#{port}"

    IO.puts(
      "PR-Triage für #{ctx.repo} läuft auf #{url}#{if ctx.dry_run?, do: " (Probelauf: nichts wird nach GitHub geschrieben)"}"
    )

    IO.puts("Daten unter #{home}. Beenden mit Ctrl-C, zweimal.")
    if Keyword.get(opts, :open, true), do: System.cmd("open", [url], stderr_to_stdout: true)
    Process.sleep(:infinity)
  end

  defp repo_dir do
    case System.cmd("git", ["-C", __DIR__, "rev-parse", "--show-toplevel"],
           stderr_to_stdout: true
         ) do
      {dir, 0} -> String.trim(dir)
      {out, _} -> halt("Kein Git-Repository: #{out}", 2)
    end
  end

  defp origin_repo(dir) do
    {url, 0} = System.cmd("git", ["-C", dir, "remote", "get-url", "origin"])

    case Regex.run(~r{github\.com[:/]([^/]+/[^/.]+?)(?:\.git)?\s*$}, url) do
      [_, repo] -> repo
      _ -> halt("origin zeigt nicht auf GitHub (#{String.trim(url)}), bitte --repo angeben", 2)
    end
  end

  defp halt(message, code) do
    IO.puts(:stderr, message)
    System.halt(code)
  end
end

PrTriage.Main.main(System.argv())
