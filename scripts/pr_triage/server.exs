# Local server of the PR triage (#695): state, storage and HTTP. Needs
# Plug and Bandit, which scripts/pr_triage.exs installs before it loads
# this file. Decisions live in core.exs; this file only moves data and
# runs what the person clicks.

for file <- ~w(core facts assess), do: Code.require_file("#{file}.exs", __DIR__)

defmodule PrTriage.Store do
  @moduledoc false

  # Everything the triage keeps lives under one directory (default
  # ~/.pr-triage): the last snapshot for a fast start, assessments per
  # group, ticked-off groups, the journal of clicks and the session logs.

  alias PrTriage.Core

  def snapshot(home) do
    with {:ok, text} <- File.read(Path.join(home, "snapshot.json")),
         {:ok, json} <- JSON.decode(text) do
      %{
        repo: json["repo"],
        main_sha: json["main_sha"],
        fetched_at: json["fetched_at"],
        required: json["required"] || [],
        prs: Enum.map(json["prs"] || [], &Core.decode_pr/1)
      }
    else
      _ -> nil
    end
  end

  def save_snapshot(home, snapshot), do: write(home, "snapshot.json", snapshot)

  def assessments(home) do
    dir = Path.join(home, "assessments")

    for file <- Path.wildcard(Path.join(dir, "*.json")),
        {:ok, json} <- [File.read!(file) |> JSON.decode()],
        into: %{},
        do: {Path.basename(file, ".json"), Core.decode_assessment(json)}
  end

  def save_assessment(home, id, assessment), do: write(home, "assessments/#{id}.json", assessment)

  def comparisons(home) do
    for file <- Path.wildcard(Path.join([home, "comparisons", "*.json"])),
        {:ok, json} <- [File.read!(file) |> JSON.decode()],
        into: %{},
        do: {Path.basename(file, ".json"), Core.decode_comparison(json)}
  end

  def save_comparison(home, key, cmp), do: write(home, "comparisons/#{key}.json", cmp)

  def done(home) do
    case File.read(Path.join(home, "done.json")) do
      {:ok, text} -> text |> JSON.decode!() |> MapSet.new()
      _ -> MapSet.new()
    end
  end

  def save_done(home, done), do: write(home, "done.json", MapSet.to_list(done))

  @doc """
  Appends one line per click to journal.jsonl: what was done to which PR
  at which head, and what came back. It is the person's own record; a
  later step may use it to tell their GO from an agent's comment (#695).
  """
  def journal(home, entry) do
    line = JSON.encode!(Map.put(entry, :at, DateTime.utc_now() |> DateTime.to_iso8601()))
    File.write!(Path.join(home, "journal.jsonl"), line <> "\n", [:append])
  end

  # Write to a fresh name, then rename: a crash never leaves half a file.
  defp write(home, name, data) do
    path = Path.join(home, name)
    File.mkdir_p!(Path.dirname(path))
    tmp = path <> ".#{System.unique_integer([:positive])}.tmp"
    File.write!(tmp, JSON.encode!(data))
    File.rename!(tmp, path)
  end
end

defmodule PrTriage.State do
  @moduledoc false

  # Holds the snapshot, the assessments and the running jobs, and tells
  # every open page (server-sent events) when something changed. Slow work
  # (gathering facts, agent sessions, gh writes) runs in tasks, so the page
  # always gets an answer.

  use GenServer

  alias PrTriage.{Assess, Core, Facts, Store}

  @max_sessions 3

  def start_link(ctx), do: GenServer.start_link(__MODULE__, ctx, name: __MODULE__)

  def board, do: GenServer.call(__MODULE__, :board)
  def refresh, do: GenServer.cast(__MODULE__, :refresh)
  def subscribe, do: GenServer.call(__MODULE__, {:subscribe, self()})
  def assess(id), do: GenServer.call(__MODULE__, {:assess, id})
  def verify(id, index), do: GenServer.call(__MODULE__, {:verify, id, index})
  def compare(id, other), do: GenServer.call(__MODULE__, {:compare, id, other})
  def toggle_done(id), do: GenServer.call(__MODULE__, {:toggle_done, id})
  def snippet(sha, file, line), do: GenServer.call(__MODULE__, {:snippet, sha, file, line})

  # A gh write waits for GitHub; the page waits with it.
  def act(kind, number, params),
    do: GenServer.call(__MODULE__, {:act, kind, number, params}, 120_000)

  @impl true
  def init(ctx) do
    File.mkdir_p!(ctx.home)
    Assess.cleanup_worktrees(ctx)

    state = %{
      ctx: ctx,
      snapshot: Store.snapshot(ctx.home),
      assessments: Store.assessments(ctx.home),
      comparisons: Store.comparisons(ctx.home),
      done: Store.done(ctx.home),
      changed: %{},
      jobs: %{},
      queue: [],
      refreshing: false,
      # A refresh asked for while one runs (a merge during the fetch) runs
      # right after it, so the page never keeps the state before the merge.
      refresh_again: false,
      error: nil,
      subscribers: MapSet.new()
    }

    send(self(), :refresh)
    {:ok, state}
  end

  # -- reads -----------------------------------------------------------------

  @impl true
  def handle_call(:board, _from, %{snapshot: nil} = s),
    do: {:reply, meta(Core.empty_board(), s), s}

  def handle_call(:board, _from, s) do
    board = Core.board(s.snapshot, s.assessments, s.jobs, s.changed, s.done, s.comparisons)
    {:reply, meta(board, s), s}
  end

  def handle_call({:subscribe, pid}, _from, s) do
    Process.monitor(pid)
    {:reply, :ok, %{s | subscribers: MapSet.put(s.subscribers, pid)}}
  end

  # Only heads of open PRs, only their files: the endpoint cannot be used
  # to read arbitrary objects of the repository.
  def handle_call({:snippet, sha, file, line}, _from, s) do
    pr = s.snapshot && Enum.find(s.snapshot.prs, &(&1.head_sha == sha))

    reply =
      if pr do
        case Facts.git(s.ctx, ["show", "#{sha}:#{file}"]) do
          {text, 0} -> {:ok, around(text, line)}
          _ -> {:error, "Datei gibt es im Stand #{String.slice(sha, 0, 8)} nicht"}
        end
      else
        {:error, "unbekannter Commit"}
      end

    {:reply, reply, s}
  end

  # -- jobs ------------------------------------------------------------------

  def handle_call({:assess, id}, _from, s) do
    cond do
      s.snapshot == nil -> {:reply, {:error, "Noch keine Fakten geladen"}, s}
      busy?(s, id) -> {:reply, {:error, "Läuft schon"}, s}
      group(s, id) == nil -> {:reply, {:error, "Unbekannter Vorgang"}, s}
      true -> {:reply, :ok, s |> enqueue({:assess, id}) |> start_jobs() |> notify()}
    end
  end

  def handle_call({:verify, id, index}, _from, s) do
    point = s.assessments[id] && Enum.at(s.assessments[id].points, index)

    cond do
      point == nil -> {:reply, {:error, "Unbekannte Stelle"}, s}
      busy?(s, id) -> {:reply, {:error, "Für diesen Vorgang läuft schon etwas"}, s}
      true -> {:reply, :ok, s |> enqueue({:verify, id, index}) |> start_jobs() |> notify()}
    end
  end

  # The job runs under the group it was started from; its card shows it.
  def handle_call({:compare, id, other}, _from, s) do
    cond do
      s.snapshot == nil ->
        {:reply, {:error, "Noch keine Fakten geladen"}, s}

      id == other ->
        {:reply, {:error, "Ein Vorgang lässt sich nicht mit sich selbst vergleichen"}, s}

      group(s, id) == nil or group(s, other) == nil ->
        {:reply, {:error, "Unbekannter Vorgang"}, s}

      busy?(s, id) ->
        {:reply, {:error, "Für diesen Vorgang läuft schon etwas"}, s}

      true ->
        {:reply, :ok, s |> enqueue({:compare, id, other}) |> start_jobs() |> notify()}
    end
  end

  def handle_call({:toggle_done, id}, _from, s) do
    done = if id in s.done, do: MapSet.delete(s.done, id), else: MapSet.put(s.done, id)
    Store.save_done(s.ctx.home, done)
    {:reply, :ok, notify(%{s | done: done})}
  end

  # -- clicks that write to GitHub ---------------------------------------------

  def handle_call({:act, kind, number, params}, from, s) do
    pr = s.snapshot && Enum.find(s.snapshot.prs, &(&1.number == number))

    if pr do
      gate = Core.merge_gate(s.snapshot.prs, number, s.assessments, s.changed)
      ctx = s.ctx
      Task.start(fn -> GenServer.reply(from, perform(kind, pr, params, gate, ctx)) end)
      {:noreply, s}
    else
      {:reply, {:error, "PR ##{number} ist nicht (mehr) offen"}, s}
    end
  end

  # -- messages --------------------------------------------------------------

  @impl true
  def handle_cast(:refresh, s), do: handle_info(:refresh, s)

  @impl true
  def handle_info(:refresh, %{refreshing: true} = s), do: {:noreply, %{s | refresh_again: true}}

  def handle_info(:refresh, s) do
    me = self()
    ctx = s.ctx

    # catch, not rescue: an exit or throw in collect/1 must end in a
    # message too, or the page waits forever. Per-PR failures are caught
    # inside the stream (facts.exs), so no linked task takes this one down.
    Task.start(fn ->
      result =
        try do
          {:ok, Facts.collect(ctx)}
        catch
          kind, reason -> {:error, Exception.format_banner(kind, reason)}
        end

      send(me, {:snapshot, result})
    end)

    {:noreply, notify(%{s | refreshing: true, refresh_again: false})}
  end

  def handle_info({:snapshot, {:ok, snapshot}}, s) do
    Store.save_snapshot(s.ctx.home, snapshot)

    changed =
      (Map.values(s.assessments) ++ Map.values(s.comparisons))
      |> Enum.map(& &1.main_sha)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Map.new(&{&1, Facts.changed_files(s.ctx, &1, snapshot.main_sha)})

    s = %{s | snapshot: snapshot, changed: changed, refreshing: false, error: nil}
    if s.refresh_again, do: send(self(), :refresh)
    {:noreply, notify(s)}
  end

  def handle_info({:snapshot, {:error, message}}, s) do
    if s.refresh_again, do: send(self(), :refresh)
    {:noreply, notify(%{s | refreshing: false, error: "Abruf gescheitert: " <> message})}
  end

  # main may have moved while the session ran: measure the assessment
  # against the main of the current snapshot, not against nothing.
  def handle_info({:job_done, {:assess, id}, {:ok, assessment}}, s) do
    Store.save_assessment(s.ctx.home, id, assessment)

    changed =
      Map.put(
        s.changed,
        assessment.main_sha,
        Facts.changed_files(s.ctx, assessment.main_sha, s.snapshot.main_sha)
      )

    s = %{s | assessments: Map.put(s.assessments, id, assessment), changed: changed}
    {:noreply, s |> finish(id) |> start_jobs() |> notify()}
  end

  def handle_info({:job_done, {:verify, id, index}, {:ok, {check, note}}}, s) do
    assessment =
      update_in(
        s.assessments[id].points,
        &List.update_at(&1, index, fn p -> %{p | check: check, check_note: note} end)
      )

    Store.save_assessment(s.ctx.home, id, assessment)
    s = %{s | assessments: Map.put(s.assessments, id, assessment)}
    {:noreply, s |> finish(id) |> start_jobs() |> notify()}
  end

  def handle_info({:job_done, {:compare, id, _other}, {:ok, cmp}}, s) do
    key = Core.comparison_key(cmp.group_a, cmp.group_b)
    Store.save_comparison(s.ctx.home, key, cmp)

    changed =
      Map.put(
        s.changed,
        cmp.main_sha,
        Facts.changed_files(s.ctx, cmp.main_sha, s.snapshot.main_sha)
      )

    s = %{s | comparisons: Map.put(s.comparisons, key, cmp), changed: changed}
    {:noreply, s |> finish(id) |> start_jobs() |> notify()}
  end

  def handle_info({:job_done, job, {:error, message}}, s) do
    id = elem(job, 1)
    s = put_in(s.jobs[id], %{kind: elem(job, 0), error: message, finished: now()})
    {:noreply, s |> start_jobs() |> notify()}
  end

  def handle_info({:DOWN, _ref, :process, pid, _}, s),
    do: {:noreply, %{s | subscribers: MapSet.delete(s.subscribers, pid)}}

  # -- helpers ---------------------------------------------------------------

  defp meta(board, s) do
    Map.merge(board, %{
      refreshing: s.refreshing,
      error: s.error,
      dry_run: s.ctx.dry_run?,
      model: Assess.model(),
      home: s.ctx.home
    })
  end

  defp group(s, id), do: Enum.find(Core.groups(s.snapshot.prs), &(&1.id == id))

  defp enqueue(s, job),
    do: %{
      s
      | queue: s.queue ++ [job],
        jobs: Map.put(s.jobs, elem(job, 1), %{kind: elem(job, 0), queued: now()})
    }

  defp finish(s, id), do: %{s | jobs: Map.delete(s.jobs, id)}

  defp start_jobs(s) do
    running = Enum.count(s.jobs, fn {_, j} -> Map.has_key?(j, :started) end)

    case s.queue do
      [job | rest] when running < @max_sessions ->
        id = elem(job, 1)
        me = self()
        snapshot = s.snapshot
        ctx = s.ctx
        assessments = s.assessments
        group = group(s, id)

        Task.start(fn ->
          result =
            try do
              run_job(job, group, assessments, snapshot, ctx)
            rescue
              e -> {:error, Exception.message(e)}
            end

          send(me, {:job_done, job, result})
        end)

        start_jobs(%{
          s
          | queue: rest,
            jobs: Map.put(s.jobs, id, %{kind: elem(job, 0), started: now()})
        })

      _ ->
        s
    end
  end

  defp run_job({:assess, _id}, group, _assessments, snapshot, ctx),
    do: Assess.assess(group, snapshot, ctx)

  defp run_job({:compare, _id, other}, group, _assessments, snapshot, ctx) do
    other_group = Enum.find(Core.groups(snapshot.prs), &(&1.id == other))
    Assess.compare(group, other_group, snapshot, ctx)
  end

  defp run_job({:verify, id, index}, group, assessments, snapshot, ctx) do
    point = Enum.at(assessments[id].points, index)
    pr = Enum.find(snapshot.prs, &(&1.number == group.tip))
    Assess.verify(point, pr, snapshot, ctx)
  end

  # A job that ended with an error stays visible until the next attempt.
  defp busy?(s, id), do: match?(%{} = job when not is_map_key(job, :error), s.jobs[id])

  defp notify(s) do
    for pid <- s.subscribers, do: send(pid, :board_changed)
    s
  end

  defp around(text, line) do
    lines = String.split(text, "\n")
    from = max(line - 12, 1)
    to = min(line + 12, length(lines))
    %{from: from, line: line, lines: Enum.slice(lines, (from - 1)..(to - 1)//1)}
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  # -- the writes ------------------------------------------------------------

  # Runs in a task. Every write is journalled, refused writes too, and a
  # successful one triggers a refresh so the page shows GitHub's new state.
  defp perform(kind, pr, params, gate, ctx) do
    result = write(kind, pr, params, gate, ctx)
    {ok, message} = result

    Store.journal(ctx.home, %{
      action: kind,
      pr: pr.number,
      head: pr.head_sha,
      dry_run: ctx.dry_run?,
      ok: ok == :ok,
      message: message
    })

    if match?({:ok, _}, result), do: refresh()
    result
  end

  defp write("merge", pr, %{"head_sha" => seen}, gate, ctx) do
    live = Facts.live(ctx.repo, pr.number)

    blockers =
      Core.merge_blockers(pr, live, gate) ++
        if(seen != live.head_sha,
          do: ["Die Seite zeigte einen älteren Stand, bitte neu laden"],
          else: []
        )

    case blockers do
      [] ->
        # --match-head-commit: GitHub refuses if a commit landed after the check.
        gh(
          ctx,
          ~w(pr merge #{pr.number} --squash --match-head-commit #{live.head_sha} --repo #{ctx.repo}),
          "##{pr.number} gemergt"
        )

      _ ->
        {:error, "Nicht gemergt: " <> Enum.join(blockers, "; ")}
    end
  end

  defp write("merge", _pr, _params, _gate, _ctx),
    do: {:error, "Ohne den gesehenen Head-Commit wird nicht gemergt"}

  defp write("close", pr, params, _gate, ctx) do
    comment = params |> Map.get("comment", "") |> String.trim()

    args =
      ~w(pr close #{pr.number} --repo #{ctx.repo}) ++
        if(comment == "", do: [], else: ["--comment", comment])

    gh(ctx, args, "##{pr.number} geschlossen")
  end

  # Merges main into the branch on GitHub (no rebase, no force push).
  defp write("update", pr, _params, _gate, ctx),
    do:
      gh(
        ctx,
        ~w(pr update-branch #{pr.number} --repo #{ctx.repo}),
        "##{pr.number} auf main aktualisiert"
      )

  defp write("rerun", pr, _params, _gate, ctx) do
    case Enum.find_value(pr.checks, &(Core.failed?(&1) && Core.run_id(&1.url))) do
      nil ->
        {:error, "Kein fehlgeschlagener Lauf gefunden"}

      run ->
        gh(
          ctx,
          ~w(run rerun #{run} --failed --repo #{ctx.repo}),
          "Fehlgeschlagene Jobs von ##{pr.number} neu gestartet"
        )
    end
  end

  defp write(kind, _pr, _params, _gate, _ctx), do: {:error, "Unbekannte Aktion #{kind}"}

  defp gh(%{dry_run?: true}, args, message),
    do: {:ok, "Probelauf, nicht ausgeführt: gh " <> Enum.join(args, " ") <> " (#{message})"}

  defp gh(_ctx, args, message) do
    case Facts.gh(args) do
      {_, 0} -> {:ok, message}
      {out, _} -> {:error, String.trim(out) |> String.slice(0, 600)}
    end
  end
end

defmodule PrTriage.Web do
  @moduledoc false

  # HTTP on loopback. Every request passes the guard of core.exs (Host,
  # Origin, token for writes); the page gets the token in a meta tag and
  # loads no script from elsewhere (Content-Security-Policy).

  use Plug.Router

  alias PrTriage.{Core, State}

  @assets Path.expand("assets", __DIR__)
  @csp "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; " <>
         "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"

  plug(:guard)
  plug(:match)
  plug(Plug.Parsers, parsers: [:json], json_decoder: JSON, length: 100_000)
  plug(:dispatch)

  def guard(conn, _opts) do
    port = Application.fetch_env!(:pr_triage, :port)
    token = Application.fetch_env!(:pr_triage, :token)

    if Core.allowed_request?(conn.method, conn.req_headers, port, token) do
      conn
      |> put_resp_header("x-content-type-options", "nosniff")
      |> put_resp_header("referrer-policy", "no-referrer")
    else
      conn |> send_resp(403, "Abgelehnt") |> halt()
    end
  end

  get "/" do
    html =
      File.read!(Path.join(@assets, "index.html"))
      |> String.replace("{{token}}", Application.fetch_env!(:pr_triage, :token))

    conn
    |> put_resp_header("content-security-policy", @csp)
    |> put_resp_content_type("text/html")
    |> send_resp(200, html)
  end

  get("/app.js", do: asset(conn, "app.js", "text/javascript"))
  get("/app.css", do: asset(conn, "app.css", "text/css"))

  get("/api/board", do: json(conn, 200, State.board()))

  get "/api/snippet" do
    %{"sha" => sha, "file" => file, "line" => line} = conn.query_params

    case State.snippet(sha, file, String.to_integer(line)) do
      {:ok, snippet} -> json(conn, 200, snippet)
      {:error, message} -> json(conn, 404, %{error: message})
    end
  end

  get "/api/events" do
    :ok = State.subscribe()

    conn =
      conn
      |> put_resp_header("cache-control", "no-cache")
      |> put_resp_content_type("text/event-stream")
      |> send_chunked(200)

    stream(conn)
  end

  post "/api/refresh" do
    State.refresh()
    json(conn, 202, %{ok: true})
  end

  post("/api/assess/:id", do: reply(conn, State.assess(id)))
  post("/api/done/:id", do: reply(conn, State.toggle_done(id)))

  post("/api/verify/:id/:index", do: reply(conn, State.verify(id, String.to_integer(index))))
  post("/api/compare/:id/:other", do: reply(conn, State.compare(id, other)))

  post "/api/pr/:number/:kind" when kind in ~w(merge close update rerun) do
    reply(conn, State.act(kind, String.to_integer(number), conn.body_params))
  end

  match(_, do: send_resp(conn, 404, "Nicht gefunden"))

  defp asset(conn, name, type) do
    conn |> put_resp_content_type(type) |> send_resp(200, File.read!(Path.join(@assets, name)))
  end

  defp reply(conn, :ok), do: json(conn, 200, %{ok: true})
  defp reply(conn, {:ok, message}), do: json(conn, 200, %{ok: true, message: message})
  defp reply(conn, {:error, message}), do: json(conn, 409, %{ok: false, error: message})

  defp json(conn, status, data) do
    conn |> put_resp_content_type("application/json") |> send_resp(status, JSON.encode!(data))
  end

  # One event per change; a comment line every 20 s keeps proxies and the
  # browser from closing an idle stream. A closed stream ends the loop.
  defp stream(conn) do
    receive do
      :board_changed -> send_event(conn, "event: board\ndata: {}\n\n")
    after
      20_000 -> send_event(conn, ": ping\n\n")
    end
  end

  defp send_event(conn, text) do
    case chunk(conn, text) do
      {:ok, conn} -> stream(conn)
      {:error, _} -> conn
    end
  end
end
