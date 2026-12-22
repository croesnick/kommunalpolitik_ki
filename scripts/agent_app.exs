# GitHub App for the agents (#736): an identity of their own, so that the
# human can approve the PRs agents open and CODEOWNERS can require that
# approval (G3 in #724). "Pull request authors cannot approve their own pull
# requests": as long as every PR runs under the human's account, no one can.
#
#   elixir scripts/agent_app.exs create [<name>]   # once, in the human's terminal
#   elixir scripts/agent_app.exs token             # installation token for this repo, valid one hour
#   elixir scripts/agent_app.exs check             # app, installation and a token that works
#   elixir scripts/agent_app.exs import <pem-file> [<app-id>]   # a new key after rotation
#   elixir scripts/agent_app.exs pr --head <branch> --title <title> --body-file </abs/file> [--label <label>]
#   elixir scripts/agent_app.exs pr-vor-review …   # the same for the dev loop, whose review follows
#   elixir scripts/agent_app.exs pr-check          # `check` for the repository `pr` writes to, from any folder
#
# `pr` opens a PR as the app and never shows the token. Sessions reach it only
# through bin/komki-pr of a read-only copy (scripts/agent_app/install.sh),
# since it runs outside their sandbox; the dev loop uses bin/komki-pr-loop of
# the same copy. It publishes nothing but a text that passes the rules of
# scripts/pr_text.exs, so it cannot carry out some other file; a refusal names
# the missing parts, never the content.
#
# `create` runs GitHub's manifest flow: a page on 127.0.0.1 posts the
# manifest to github.com, the human confirms there, GitHub redirects back
# with a one-time code, and the script exchanges the code for the app's
# private key. The key lives in the login Keychain (service
# "komki-agent-app", the account is the app id), base64-encoded and passed
# through the stdin of `security -i`, never as a command-line argument. A
# file exists only briefly on rotation: GitHub hands out a new key as a
# download, and `import` deletes that file once the Keychain holds the key.
# The logo has no API; `create` says where to upload scripts/agent_app/logo.png.
# Setup, rotation and removal: docs/prerequisites.md, "GitHub App der Agenten".

Code.require_file("pr_text.exs", __DIR__)

defmodule AgentApp do
  @service "komki-agent-app"
  @security "/usr/bin/security"
  @api "https://api.github.com"
  @default_name "komki-agent"

  # The repository `pr` writes to. Fixed: the git config a session may change
  # must not choose it.
  @pr_repo {"croesnick", "kommunalpolitik_ki"}

  # What agents need to open, update and merge PRs, comment on and label
  # them, and read CI. Deliberately missing: `issues` (tickets and the board
  # stay with the human's account, #736 N2; PR comments and labels need
  # only `pull_requests`), `workflows` (no changes to .github/workflows) and
  # `administration` (no repo settings).
  @permissions %{
    "contents" => "write",
    "pull_requests" => "write",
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

  @doc """
  How a set of rights differs from the manifest, in German, empty if not at
  all; `where` names whose rights they are. The manifest counts only at
  creation. `check` holds both sets against it: the app's, changed later in
  the settings, and the installation's, which a token gets and which follow
  raised app rights only once the owner has accepted them.
  """
  def permission_drift(actual, where) do
    extra =
      for {k, v} <- Enum.sort(actual),
          @permissions[k] != v,
          do: "#{where}: Recht #{k}: #{v} ist nicht im Manifest"

    missing =
      for {k, v} <- Enum.sort(@permissions),
          actual[k] != v,
          do: "#{where}: Recht #{k}: #{v} fehlt"

    extra ++ missing
  end

  @doc "Whether the installation covers only the selected repositories, not all of the account."
  def selection_drift(%{"repository_selection" => "selected"}, _repo), do: []

  def selection_drift(installation, repo),
    do: [
      "installiert für alle Repositories des Kontos statt nur für #{repo}: https://github.com/settings/installations/#{installation["id"]}"
    ]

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
          not Regex.match?(~r/\A[A-Za-z0-9_-]+\z/, params["code"] || "") ->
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

  @doc """
  The arguments of `pr` as a map, or what is wrong with them. The body file
  needs an absolute path, because the launcher leaves the caller's folder.
  """
  def pr_args(args) do
    {opts, rest, invalid} =
      OptionParser.parse(args,
        strict: [head: :string, title: :string, body_file: :string, label: :keep]
      )

    [head, title, file] = for key <- [:head, :title, :body_file], do: opts[key] || ""

    cond do
      rest != [] or invalid != [] ->
        {:error, "unbekannte Angabe: #{Enum.join(rest ++ Enum.map(invalid, &elem(&1, 0)), " ")}"}

      # the branch becomes part of an API path
      not (head =~ ~r{\A[A-Za-z0-9_][A-Za-z0-9._/-]*\z}) or String.contains?(head, "..") ->
        {:error, "--head <branch> fehlt oder ist kein Branch-Name"}

      String.trim(title) == "" ->
        {:error, "--title fehlt"}

      Path.type(file) != :absolute ->
        {:error, "--body-file braucht einen absoluten Pfad"}

      true ->
        {:ok, %{head: head, title: title, file: file, labels: Keyword.get_values(opts, :label)}}
    end
  end

  defp b64(data), do: Base.url_encode64(data, padding: false)

  defp rights_line(rights),
    do: Enum.map_join(Enum.sort(rights), ", ", fn {k, v} -> "#{k}: #{v}" end)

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
        fail("""
        Im Schlüsselbund liegt schon eine App (Dienst „#{@service}“).
        Prüfen: elixir scripts/agent_app.exs check (fehlt nur die Installation, nennt es den Link).
        Neu anlegen erst, wenn die alte App auf GitHub gelöscht ist, dann den Eintrag löschen: security delete-generic-password -s #{@service}\
        """)

    {:ok, listen} =
      :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])

    {:ok, port} = :inet.port(listen)
    state = Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
    host = "127.0.0.1:#{port}"

    page =
      page(
        manifest(name, "https://github.com/#{owner}/#{repo}", "http://#{host}/callback"),
        state
      )

    IO.puts("Öffne http://#{host}/ im Browser. Dort geht es weiter zu GitHub.")
    System.cmd("open", ["http://#{host}/"])
    code = serve(listen, page, state, host)
    :gen_tcp.close(listen)

    app = api!(:post, "/app-manifests/#{code}/conversions", nil)
    settings = "https://github.com/settings/apps/#{app["slug"]}"

    # A private app installs only on its owner's repositories: another
    # account signed in to the browser would own it.
    if String.downcase(app["owner"]["login"]) != String.downcase(owner),
      do:
        fail(
          "Die App gehört dem Konto „#{app["owner"]["login"]}“, nicht „#{owner}“: Im Browser war ein anderes Konto angemeldet. Mit jenem Konto unter #{settings} löschen („Advanced“) und neu anlegen. Der Schlüssel wurde nicht abgelegt."
        )

    store_key!(
      app["id"],
      app["pem"],
      "Die App (id #{app["id"]}) gibt es trotzdem: unter #{settings} löschen („Advanced“), den Eintrag mit security delete-generic-password -s #{@service} entfernen, neu anlegen. Oder dort unter „Private keys“ einen neuen Schlüssel erzeugen und: elixir scripts/agent_app.exs import <datei> #{app["id"]}"
    )

    IO.puts("App „#{app["name"]}“ angelegt (id #{app["id"]}), Schlüssel im Schlüsselbund.")

    install = "https://github.com/apps/#{app["slug"]}/installations/new"
    IO.puts("Jetzt installieren, nur für #{owner}/#{repo}: #{install}")
    System.cmd("open", [install])
    installation = await_installation(app["id"], app["pem"], owner, repo, install)
    IO.puts("Installiert am Repo (Installation #{installation}).")

    IO.puts("""

    Noch von Hand, weil GitHub dafür keine API hat:
    - Logo hochladen: scripts/agent_app/logo.png unter #{settings} („Display information“, „Upload a logo“), Hintergrund #1f5c9e.

    Prüfen: elixir scripts/agent_app.exs check
    """)
  end

  def main(["token"]) do
    {owner, repo} = repo!()
    {app_id, pem} = read_key!()
    IO.puts(token!(app_id, pem, owner, repo)["token"])
  end

  def main(["check"]), do: check(repo!())
  def main(["pr-check"]), do: check(@pr_repo)
  def main(["pr" | args]), do: open_pr(args, true)
  def main(["pr-vor-review" | args]), do: open_pr(args, false)

  # Rotation: GitHub hands out a new key only as a downloaded file. The app id
  # comes from the Keychain entry, or from the argument on a fresh machine.
  def main(["import", file]) do
    import_key(
      file,
      stored_app_id() ||
        fail("Keine App im Schlüsselbund: App-ID angeben, import <pem-datei> <app-id>")
    )
  end

  def main(["import", file, id]) do
    stored = stored_app_id()

    case Integer.parse(id) do
      {app_id, ""} when app_id > 0 and stored in [nil, app_id] ->
        import_key(file, app_id)

      {app_id, ""} when app_id > 0 ->
        # A second entry under the same service would make every later lookup
        # pick one of the two.
        fail(
          "Im Schlüsselbund liegt schon die App #{stored}. Erst ihren Eintrag löschen: security delete-generic-password -s #{@service} -a #{stored}"
        )

      _ ->
        fail("App-ID ist keine positive Zahl: #{id}")
    end
  end

  def main(_) do
    IO.puts(
      :stderr,
      "Aufruf: elixir scripts/agent_app.exs create [<name>] | token | check | import <pem-datei> [<app-id>] | pr --head <branch> --title <titel> --body-file <datei> [--label <label>]"
    )

    System.halt(2)
  end

  defp check({owner, repo}) do
    {app_id, pem} = read_key!()
    app = api!(:get, "/app", jwt(app_id, pem))
    IO.puts("App: #{app["name"]} (#{app["slug"]}[bot], id #{app["id"]})")
    IO.puts("Rechte der App: " <> rights_line(app["permissions"]))

    installation =
      case api(:get, "/repos/#{owner}/#{repo}/installation", jwt(app_id, pem)) do
        {:ok, installation} ->
          installation

        {:error, 404, _} ->
          fail(
            "Nicht an #{owner}/#{repo} installiert: https://github.com/apps/#{app["slug"]}/installations/new"
          )

        {:error, _status, reason} ->
          fail("GitHub, Installation abfragen: #{reason}")
      end

    IO.puts("Rechte der Installation: " <> rights_line(installation["permissions"]))

    token = token!(app_id, pem, owner, repo)
    seen = api!(:get, "/repos/#{owner}/#{repo}", token["token"])
    IO.puts("Token für #{seen["full_name"]} gilt bis #{token["expires_at"]}.")

    drift =
      permission_drift(app["permissions"], "App") ++
        permission_drift(installation["permissions"], "Installation") ++
        selection_drift(installation, "#{owner}/#{repo}")

    case drift do
      [] -> IO.puts("Rechte und Installation wie vorgesehen.")
      drift -> fail("Abweichungen:\n" <> Enum.map_join(drift, "\n", &("- " <> &1)))
    end
  end

  # Prints the URL of the new PR, then sets the labels. The format is checked
  # before the key is read.
  defp open_pr(args, review?) do
    pr =
      case pr_args(args) do
        {:ok, pr} -> pr
        {:error, reason} -> fail(reason)
      end

    body = read_body!(pr.file)
    refuse(gaps(body, nil, review: review?))
    {owner, repo} = @pr_repo
    path = "/repos/#{owner}/#{repo}"
    {app_id, pem} = read_key!()
    rights = %{"pull_requests" => "write", "contents" => "read"}
    token = token!(app_id, pem, owner, repo, rights)["token"]

    head = api!(:get, "#{path}/git/ref/heads/#{pr.head}", token)["object"]["sha"]
    if review?, do: refuse(gaps(body, head, []))

    created =
      api!(:post, "#{path}/pulls", token, %{
        "title" => pr.title,
        "head" => pr.head,
        "base" => "main",
        "body" => body
      })

    IO.puts(created["html_url"])

    if pr.labels != [],
      do:
        api!(:post, "#{path}/issues/#{created["number"]}/labels", token, %{
          "labels" => pr.labels
        })
  end

  # GitHub takes at most 65,536 characters. Invalid UTF-8 would raise deep in
  # a regex, with the text in the stack trace.
  @max_body 4 * 65_536

  defp read_body!(file) do
    with {:ok, %{type: :regular, size: size}} when size <= @max_body <- File.stat(file),
         {:ok, body} <- File.read(file),
         true <- String.valid?(body) do
      body
    else
      {:error, reason} -> fail("--body-file: #{:file.format_error(reason)}")
      _ -> fail("--body-file ist keine Textdatei in UTF-8 bis 256 KB")
    end
  end

  # Whatever goes wrong here, the text must not reach the output.
  defp gaps(body, head, opts) do
    PrText.gaps(body, head, opts)
  rescue
    _ -> fail("Der PR-Text ließ sich nicht prüfen.")
  end

  defp refuse([]), do: :ok

  defp refuse(gaps),
    do:
      fail(
        "PR-Text nicht im Format von docs/agents/lane-protocol.md. Es fehlt:\n" <>
          Enum.map_join(gaps, "\n", &("- " <> &1))
      )

  @doc "Whether a PEM text holds exactly one unencrypted private key."
  def private_key?(pem),
    do:
      match?(
        [{type, _der, :not_encrypted}] when type in [:RSAPrivateKey, :PrivateKeyInfo],
        :public_key.pem_decode(pem)
      )

  defp import_key(file, app_id) do
    pem = File.read!(file)

    if not private_key?(pem),
      do: fail("#{file} ist kein unverschlüsselter privater Schlüssel im PEM-Format.")

    app = api!(:get, "/app", jwt(app_id, pem))
    old = if stored_app_id(), do: "Der bisherige Schlüssel gilt weiter. ", else: ""

    store_key!(
      app_id,
      pem,
      "#{old}Schlüsselbund entsperren und import erneut ausführen; #{file} liegt noch da."
    )

    File.rm!(file)

    IO.puts("""
    Neuer Schlüssel für #{app["slug"]} im Schlüsselbund, #{file} gelöscht.
    Jetzt den alten Schlüssel unter https://github.com/settings/apps/#{app["slug"]} löschen („Private keys“).\
    """)
  end

  # -- local callback server ----------------------------------------------

  @wait_ms 15 * 60_000

  @doc """
  Serves the page and waits for GitHub's redirect; returns the code. Only
  requests addressed to `host` count, against DNS rebinding (as the server
  of the PR triage does).
  """
  def serve(listen, page, state, host) do
    case :gen_tcp.accept(listen, @wait_ms) do
      {:ok, socket} ->
        case handle(socket, page, state, host) do
          {:ok, code} -> code
          :next -> serve(listen, page, state, host)
        end

      {:error, :timeout} ->
        fail("Nach 15 Minuten kam kein Rückruf von GitHub.")

      {:error, reason} ->
        fail("Lokaler Server: #{inspect(reason)}")
    end
  end

  # One request. A browser may open a connection and send nothing; that one
  # times out and the server takes the next.
  defp handle(socket, page, state, host) do
    with {:ok, {:http_request, :GET, {:abs_path, target}, _}} <-
           :gen_tcp.recv(socket, 0, 10_000),
         ^host <- host_header(socket, nil) do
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
        reply(socket, 403, "")
        :next
    end
  end

  # Reads the headers up to the blank line and returns the Host header.
  defp host_header(socket, host) do
    case :gen_tcp.recv(socket, 0, 10_000) do
      {:ok, :http_eoh} -> host
      {:ok, {:http_header, _, :Host, _, value}} -> host_header(socket, value)
      {:ok, _header} -> host_header(socket, host)
      _ -> nil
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

  # Only "not installed yet" (404) is worth waiting for; any other answer,
  # such as a 401 from a wrong clock, ends the wait at once.
  defp await_installation(app_id, pem, owner, repo, install, waited \\ 0) do
    case api(:get, "/repos/#{owner}/#{repo}/installation", jwt(app_id, pem)) do
      {:ok, %{"id" => id}} ->
        id

      {:error, 404, _} when waited < @wait_ms ->
        Process.sleep(@poll_ms)
        await_installation(app_id, pem, owner, repo, install, waited + @poll_ms)

      {:error, 404, _} ->
        fail(
          "Nach 15 Minuten ist die App noch nicht an #{owner}/#{repo} installiert. App und Schlüssel bleiben gültig: installieren unter #{install}, dann elixir scripts/agent_app.exs check"
        )

      {:error, _status, reason} ->
        fail(
          "GitHub, Installation abfragen: #{reason}. App und Schlüssel bleiben gültig: installieren unter #{install}, dann elixir scripts/agent_app.exs check"
        )
    end
  end

  # An installation token limited to this one repository, and to `rights` if given.
  defp token!(app_id, pem, owner, repo, rights \\ nil) do
    %{"id" => installation} =
      api!(:get, "/repos/#{owner}/#{repo}/installation", jwt(app_id, pem))

    limits = if rights, do: %{"permissions" => rights}, else: %{}

    api!(
      :post,
      "/app/installations/#{installation}/access_tokens",
      jwt(app_id, pem),
      Map.put(limits, "repositories", [repo])
    )
  end

  defp api!(method, path, bearer, body \\ nil) do
    case api(method, path, bearer, body) do
      {:ok, json} -> json
      {:error, _status, reason} -> fail("GitHub #{path}: #{reason}")
    end
  end

  # {:ok, json} or {:error, http_status_or_nil, text}.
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
        {:error, status, "HTTP #{status} #{String.slice(resp, 0, 300)}"}

      {:error, reason} ->
        {:error, nil, inspect(reason)}
    end
  end

  # -- Keychain -------------------------------------------------------------

  defp key_stored?,
    do:
      match?(
        {_, 0},
        System.cmd(@security, ["find-generic-password", "-s", @service], stderr_to_stdout: true)
      )

  # `security -i` reads the command from stdin, so the key is never an
  # argument that `ps` could show. `head -n 1` ends stdin after the one line,
  # so `security -i` ends too (the pattern of KomkiCli.Keychain). Reading the
  # key back is the real check. The long timeout leaves room for a locked
  # Keychain that asks for its password. `advice` says what to do if it fails;
  # that differs between a new app and a rotation.
  defp store_key!(app_id, pem, advice) do
    port =
      Port.open({:spawn_executable, "/bin/sh"}, [
        :binary,
        :exit_status,
        args: ["-c", "head -n 1 | exec \"$0\" -i >/dev/null 2>&1", @security]
      ])

    Port.command(
      port,
      "add-generic-password -U -s #{@service} -a #{app_id} -l #{@service} -w #{Base.encode64(pem)}\n"
    )

    receive do
      {^port, {:exit_status, _}} -> :ok
    after
      120_000 -> stop(port)
    end

    flush(port)

    stored? =
      case System.cmd(@security, [
             "find-generic-password",
             "-s",
             @service,
             "-a",
             "#{app_id}",
             "-w"
           ]) do
        {secret, 0} -> Base.decode64(String.trim(secret)) == {:ok, pem}
        _ -> false
      end

    if not stored?, do: fail("Der Schlüssel ließ sich nicht im Schlüsselbund ablegen. " <> advice)
  end

  # A `security -i` that still waits for a Keychain prompt could store the key
  # after the script has given up: end it and its shell. `exec` makes it a
  # child of the port's shell.
  defp stop(port) do
    case Port.info(port, :os_pid) do
      {:os_pid, pid} ->
        System.cmd("/usr/bin/pkill", ["-KILL", "-P", to_string(pid)])
        System.cmd("/bin/kill", ["-KILL", to_string(pid)])

      nil ->
        :ok
    end

    # the port may close by itself right after the kill
    try do
      Port.close(port)
    rescue
      ArgumentError -> :ok
    end
  end

  defp stored_app_id do
    with {attrs, 0} <-
           System.cmd(@security, ["find-generic-password", "-s", @service],
             stderr_to_stdout: true
           ),
         [_, account] <- Regex.run(~r/"acct"<blob>="(\d+)"/, attrs) do
      String.to_integer(account)
    else
      _ -> nil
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
    with app_id when is_integer(app_id) <- stored_app_id(),
         {secret, 0} <-
           System.cmd(@security, [
             "find-generic-password",
             "-s",
             @service,
             "-a",
             "#{app_id}",
             "-w"
           ]),
         {:ok, pem} <- Base.decode64(String.trim(secret)) do
      {app_id, pem}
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

if match?(
     [cmd | _]
     when cmd in ["create", "token", "check", "import", "pr", "pr-vor-review", "pr-check"],
     System.argv()
   ),
   do: AgentApp.main(System.argv())
