# GitHub App for the agents (#736): an identity of their own, so that the
# human can approve the PRs agents open and CODEOWNERS can require that
# approval (G3 in #724). "Pull request authors cannot approve their own pull
# requests": as long as every PR runs under the human's account, no one can.
#
#   elixir scripts/agent_app.exs create [<name>]   # once, in the human's terminal
#   elixir scripts/agent_app.exs token             # installation token for this repo, valid one hour
#   elixir scripts/agent_app.exs check             # app, installation and a token that works
#
# `create` runs GitHub's manifest flow: a page on 127.0.0.1 posts the
# manifest to github.com, the human confirms there, GitHub redirects back
# with a one-time code, and the script exchanges the code for the app's
# private key. The key never lands in a file: it goes to the login Keychain
# (service "komki-agent-app", the account is the app id), base64-encoded and
# through the stdin of `security -i`, never as a command-line argument.
# The logo has no API; `create` says where to upload scripts/agent_app/logo.png.

defmodule AgentApp do
  @service "komki-agent-app"
  @api "https://api.github.com"
  @default_name "komki-agent"

  # What agents need to open, update and merge PRs, comment on tickets and
  # read CI. Deliberately missing: `workflows` (the app cannot change files
  # under .github/workflows) and `administration` (no repo settings).
  @permissions %{
    "contents" => "write",
    "pull_requests" => "write",
    "issues" => "write",
    "checks" => "read",
    "actions" => "read",
    "statuses" => "read",
    "metadata" => "read"
  }

  @doc """
  The manifest for GitHub's manifest flow: private, without webhook, with
  the permissions above. `redirect_url` is the local page that receives the
  one-time code.
  """
  def manifest(name, repo_url, redirect_url) do
    %{
      "name" => name,
      "url" => repo_url,
      "description" =>
        "Agenten von Kommunalpolitik KI. Ihre PRs gibt die nutzende Person frei (#736).",
      "public" => false,
      "redirect_url" => redirect_url,
      "hook_attributes" => %{"url" => repo_url, "active" => false},
      "default_permissions" => @permissions,
      "default_events" => []
    }
  end

  @doc "The local page that posts the manifest to GitHub, for an app owned by the personal account."
  def page(manifest, state) do
    action = "https://github.com/settings/apps/new?" <> URI.encode_query(%{"state" => state})

    """
    <!doctype html>
    <html lang="de">
    <meta charset="utf-8">
    <title>komki-Agent anlegen</title>
    <body style="font-family: system-ui, sans-serif; max-width: 36rem; margin: 4rem auto; line-height: 1.5">
    <p>Weiter zu GitHub. Dort legst du die App mit „Create GitHub App“ an.</p>
    <form id="manifest" method="post" action="#{html(action)}">
    <input type="hidden" name="manifest" value="#{html(JSON.encode!(manifest))}">
    <button type="submit">Zu GitHub</button>
    </form>
    <script>document.getElementById("manifest").submit()</script>
    </body>
    </html>
    """
  end

  @doc """
  The one-time code from GitHub's redirect, if the request target is the
  callback and carries the state this run sent.
  """
  def callback(target, state) do
    case URI.parse(target) do
      %URI{path: "/callback", query: query} when is_binary(query) ->
        params = URI.decode_query(query)

        cond do
          params["state"] != state ->
            {:error, "state passt nicht zu diesem Lauf"}

          # the code becomes part of an API path
          not Regex.match?(~r/^[A-Za-z0-9_-]+$/, params["code"] || "") ->
            {:error, "kein gültiger Code von GitHub"}

          true ->
            {:ok, params["code"]}
        end

      _ ->
        :other
    end
  end

  @doc """
  A JWT for the app: RS256, issued 60 seconds in the past against clock
  drift, expiring nine minutes from now (GitHub allows at most ten).
  """
  def jwt(app_id, pem, now \\ System.os_time(:second)) do
    header = b64(JSON.encode!(%{"alg" => "RS256", "typ" => "JWT"}))
    claims = b64(JSON.encode!(%{"iat" => now - 60, "exp" => now + 540, "iss" => app_id}))
    input = header <> "." <> claims
    [entry] = :public_key.pem_decode(pem)
    input <> "." <> b64(:public_key.sign(input, :sha256, :public_key.pem_entry_decode(entry)))
  end

  @doc "Owner and name of the repository from the URL of a git remote."
  def repo_from_remote(url) do
    case Regex.run(~r{github\.com[:/]([^/]+)/(.+?)(?:\.git)?/?$}, String.trim(url)) do
      [_, owner, name] -> {:ok, {owner, name}}
      _ -> {:error, "kein GitHub-Remote: #{url}"}
    end
  end

  defp b64(data), do: Base.url_encode64(data, padding: false)

  defp html(text),
    do:
      text
      |> String.replace("&", "&amp;")
      |> String.replace("\"", "&quot;")
      |> String.replace("'", "&#39;")
      |> String.replace("<", "&lt;")
      |> String.replace(">", "&gt;")

  # -- commands -----------------------------------------------------------

  def main(["create" | rest]) do
    name = List.first(rest) || @default_name
    {owner, repo} = repo!()

    if key_stored?(),
      do:
        fail(
          "Im Schlüsselbund liegt schon eine App (Dienst „#{@service}“). Zum Neuanlegen erst die alte App auf GitHub löschen und dann den Eintrag: security delete-generic-password -s #{@service}"
        )

    {:ok, listen} =
      :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])

    {:ok, port} = :inet.port(listen)
    state = Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
    local = "http://127.0.0.1:#{port}"

    page =
      page(manifest(name, "https://github.com/#{owner}/#{repo}", local <> "/callback"), state)

    IO.puts("Öffne #{local}/ im Browser. Dort geht es weiter zu GitHub.")
    System.cmd("open", [local <> "/"])
    code = serve(listen, page, state)
    :gen_tcp.close(listen)

    app = api!(:post, "/app-manifests/#{code}/conversions", nil)
    store_key!(app["id"], app["pem"])
    IO.puts("App „#{app["name"]}“ angelegt (id #{app["id"]}), Schlüssel im Schlüsselbund.")

    install = "https://github.com/apps/#{app["slug"]}/installations/new"
    IO.puts("Jetzt installieren, nur für #{owner}/#{repo}: #{install}")
    System.cmd("open", [install])
    installation = await_installation(app["id"], app["pem"], owner, repo)
    IO.puts("Installiert am Repo (Installation #{installation}).")

    IO.puts("""

    Noch von Hand, weil GitHub dafür keine API hat:
    - Logo hochladen: scripts/agent_app/logo.png unter https://github.com/settings/apps/#{app["slug"]} („Display information“, „Upload a logo“), Hintergrund #1f5c9e.

    Prüfen: elixir scripts/agent_app.exs check
    """)
  end

  def main(["token"]) do
    {owner, repo} = repo!()
    {app_id, pem} = read_key!()
    IO.puts(token!(app_id, pem, owner, repo)["token"])
  end

  def main(["check"]) do
    {owner, repo} = repo!()
    {app_id, pem} = read_key!()
    app = api!(:get, "/app", jwt(app_id, pem))

    perms =
      app["permissions"] |> Enum.sort() |> Enum.map_join(", ", fn {k, v} -> "#{k}: #{v}" end)

    IO.puts("App: #{app["name"]} (#{app["slug"]}[bot], id #{app["id"]})")
    IO.puts("Rechte: #{perms}")
    token = token!(app_id, pem, owner, repo)
    seen = api!(:get, "/repos/#{owner}/#{repo}", token["token"])
    IO.puts("Token für #{seen["full_name"]} gilt bis #{token["expires_at"]}.")
  end

  def main(_) do
    IO.puts(:stderr, "Aufruf: elixir scripts/agent_app.exs create [<name>] | token | check")
    System.halt(2)
  end

  # -- local callback server ----------------------------------------------

  @wait_ms 15 * 60_000

  @doc false
  def serve(listen, page, state) do
    case :gen_tcp.accept(listen, @wait_ms) do
      {:ok, socket} ->
        case handle(socket, page, state) do
          {:ok, code} -> code
          :next -> serve(listen, page, state)
        end

      {:error, :timeout} ->
        fail("Nach 15 Minuten kam kein Rückruf von GitHub.")

      {:error, reason} ->
        fail("Lokaler Server: #{inspect(reason)}")
    end
  end

  # One request. A browser may open a connection and send nothing; that one
  # times out and the server takes the next.
  defp handle(socket, page, state) do
    with {:ok, {:http_request, :GET, {:abs_path, target}, _}} <- :gen_tcp.recv(socket, 0, 10_000) do
      drain_headers(socket)

      case callback(target, state) do
        {:ok, code} ->
          reply(socket, 200, "Fertig. Das Fenster kann zu, es geht im Terminal weiter.")
          {:ok, code}

        {:error, reason} ->
          reply(socket, 400, reason)
          fail("Rückruf von GitHub abgelehnt: #{reason}")

        :other ->
          if target == "/",
            do: reply(socket, 200, page, "text/html"),
            else: reply(socket, 404, "")

          :next
      end
    else
      _ ->
        :gen_tcp.close(socket)
        :next
    end
  end

  defp drain_headers(socket) do
    case :gen_tcp.recv(socket, 0, 10_000) do
      {:ok, :http_eoh} -> :ok
      {:ok, _header} -> drain_headers(socket)
      _ -> :ok
    end
  end

  defp reply(socket, status, body, type \\ "text/plain") do
    :gen_tcp.send(socket, [
      "HTTP/1.1 #{status} x\r\ncontent-type: #{type}; charset=utf-8\r\n",
      "content-length: #{byte_size(body)}\r\nconnection: close\r\n\r\n",
      body
    ])

    :gen_tcp.close(socket)
  end

  # -- GitHub API -----------------------------------------------------------

  @poll_ms 3_000

  defp await_installation(app_id, pem, owner, repo, waited \\ 0) do
    case api(:get, "/repos/#{owner}/#{repo}/installation", jwt(app_id, pem)) do
      {:ok, %{"id" => id}} ->
        id

      {:error, _} when waited < @wait_ms ->
        Process.sleep(@poll_ms)
        await_installation(app_id, pem, owner, repo, waited + @poll_ms)

      {:error, reason} ->
        fail("Die App ist nach 15 Minuten nicht am Repo installiert: #{reason}")
    end
  end

  # An installation token limited to this one repository.
  defp token!(app_id, pem, owner, repo) do
    %{"id" => installation} =
      api!(:get, "/repos/#{owner}/#{repo}/installation", jwt(app_id, pem))

    api!(:post, "/app/installations/#{installation}/access_tokens", jwt(app_id, pem), %{
      "repositories" => [repo]
    })
  end

  defp api!(method, path, bearer, body \\ nil) do
    case api(method, path, bearer, body) do
      {:ok, json} -> json
      {:error, reason} -> fail("GitHub #{path}: #{reason}")
    end
  end

  defp api(method, path, bearer, body \\ nil) do
    {:ok, _} = Application.ensure_all_started([:inets, :ssl])
    url = String.to_charlist(@api <> path)

    headers =
      [
        {~c"accept", ~c"application/vnd.github+json"},
        {~c"x-github-api-version", ~c"2022-11-28"},
        {~c"user-agent", ~c"komki-agent-app"}
      ] ++
        if(bearer, do: [{~c"authorization", String.to_charlist("Bearer " <> bearer)}], else: [])

    request =
      if method == :post,
        do: {url, headers, ~c"application/json", if(body, do: JSON.encode!(body), else: "")},
        else: {url, headers}

    ssl = [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
    ]

    case :httpc.request(method, request, [ssl: ssl, timeout: 30_000], body_format: :binary) do
      {:ok, {{_, status, _}, _headers, resp}} when status in 200..299 ->
        {:ok, JSON.decode!(resp)}

      {:ok, {{_, status, _}, _headers, resp}} ->
        {:error, "HTTP #{status} #{String.slice(resp, 0, 300)}"}

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end

  # -- Keychain -------------------------------------------------------------

  defp key_stored?,
    do:
      match?(
        {_, 0},
        System.cmd("security", ["find-generic-password", "-s", @service], stderr_to_stdout: true)
      )

  # `security -i` reads the command from stdin, so the key is never an argument
  # that `ps` could show. It knows no "exit" and runs until the end of stdin.
  # A lookup of the new entry (attributes only, no secret) marks that the
  # add is done; then closing the port ends stdin. Reading the key back is
  # the real check.
  defp store_key!(app_id, pem) do
    port =
      Port.open({:spawn_executable, System.find_executable("security")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["-i"]
      ])

    Port.command(port, [
      "add-generic-password -U -s #{@service} -a #{app_id} -l #{@service} -w #{Base.encode64(pem)}\n",
      "find-generic-password -s #{@service} -a #{app_id}\n"
    ])

    await_output(port, ~s("acct"<blob>="#{app_id}"), "")
    if Port.info(port), do: Port.close(port)
    flush(port)

    if key_stored?() and read_key!() == {app_id, pem},
      do: :ok,
      else:
        fail(
          "Der Schlüssel ließ sich nicht im Schlüsselbund ablegen. Die App (id #{app_id}) gibt es trotzdem: auf GitHub löschen und neu anlegen."
        )
  end

  defp await_output(port, marker, seen) do
    receive do
      {^port, {:data, data}} ->
        if String.contains?(seen <> data, marker),
          do: :ok,
          else: await_output(port, marker, seen <> data)

      {^port, {:exit_status, _}} ->
        :ok
    after
      15_000 -> :ok
    end
  end

  defp flush(port) do
    receive do
      {^port, _} -> flush(port)
    after
      0 -> :ok
    end
  end

  defp read_key! do
    with {attrs, 0} <- System.cmd("security", ["find-generic-password", "-s", @service]),
         [_, account] <- Regex.run(~r/"acct"<blob>="(\d+)"/, attrs),
         {secret, 0} <- System.cmd("security", ["find-generic-password", "-s", @service, "-w"]),
         {:ok, pem} <- Base.decode64(String.trim(secret)) do
      {String.to_integer(account), pem}
    else
      _ ->
        fail(
          "Kein Schlüssel der App im Schlüsselbund (Dienst „#{@service}“). Erst: elixir scripts/agent_app.exs create"
        )
    end
  end

  defp repo! do
    {url, 0} = System.cmd("git", ["remote", "get-url", "origin"])

    case repo_from_remote(url) do
      {:ok, repo} -> repo
      {:error, reason} -> fail(reason)
    end
  end

  defp fail(message) do
    IO.puts(:stderr, message)
    System.halt(1)
  end
end

if match?([cmd | _] when cmd in ["create", "token", "check"], System.argv()),
  do: AgentApp.main(System.argv())
