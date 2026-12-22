# elixir scripts/agent_app/test/agent_app_test.exs
#
# The GitHub App of the agents (#736), without GitHub: the manifest and
# its rights, the local page and callback server of the manifest flow, and
# the JWT the app signs. Keychain and API calls need a real run
# (`elixir scripts/agent_app.exs check`).

ExUnit.start()
Code.require_file("../../agent_app.exs", __DIR__)

defmodule AgentAppTest do
  use ExUnit.Case, async: true

  @repo "https://github.com/croesnick/kommunalpolitik_ki"
  @script Path.expand("../../agent_app.exs", __DIR__)

  test "the manifest asks for exactly the PR and CI rights, no webhook, and stays private" do
    m = AgentApp.manifest("komki-agent", @repo, "http://127.0.0.1:4711/callback")

    # The whole map: any further right, such as issues, workflows or
    # administration, turns this red.
    assert m["default_permissions"] == %{
             "contents" => "write",
             "pull_requests" => "write",
             "checks" => "read",
             "actions" => "read",
             "statuses" => "read",
             "metadata" => "read"
           }

    assert m["public"] == false
    assert m["hook_attributes"]["active"] == false
    assert m["default_events"] == []
    assert m["redirect_url"] =~ ~r{^http://127\.0\.0\.1:\d+/callback$}
  end

  test "check names every right that differs from the manifest, and an installation on all repos" do
    manifest = AgentApp.manifest("x", @repo, "http://127.0.0.1:1/callback")["default_permissions"]
    assert AgentApp.permission_drift(manifest, "App") == []

    # the app as first created, with issues; and contents only readable
    drifted = manifest |> Map.put("issues", "write") |> Map.put("contents", "read")

    assert AgentApp.permission_drift(drifted, "Installation") == [
             "Installation: Recht contents: read ist nicht im Manifest",
             "Installation: Recht issues: write ist nicht im Manifest",
             "Installation: Recht contents: write fehlt"
           ]

    assert AgentApp.selection_drift(%{"repository_selection" => "selected", "id" => 1}, "o/r") ==
             []

    assert [hint] = AgentApp.selection_drift(%{"repository_selection" => "all", "id" => 7}, "o/r")
    assert hint =~ "settings/installations/7"
  end

  test "the page posts the manifest, escaped, to the personal account with the state" do
    m = AgentApp.manifest(~s(a"b<c>), @repo, "http://127.0.0.1:1/callback")
    page = AgentApp.page(m, "S1")

    assert page =~ ~s(action="https://github.com/settings/apps/new?state=S1")
    assert page =~ ~s(name="manifest")
    refute page =~ ~s(a"b<c>)
    assert page =~ "a\\&quot;b&lt;c&gt;"
  end

  test "the callback takes the code only with this run's state" do
    assert {:ok, "c0de"} = AgentApp.callback("/callback?code=c0de&state=S1", "S1")
    assert {:error, _} = AgentApp.callback("/callback?code=c0de&state=other", "S1")
    assert {:error, _} = AgentApp.callback("/callback?state=S1", "S1")
    # the code becomes part of an API path
    assert {:error, _} = AgentApp.callback("/callback?code=..%2Fapp&state=S1", "S1")
    assert {:error, _} = AgentApp.callback("/callback?code=abc%0A&state=S1", "S1")
    assert :other = AgentApp.callback("/favicon.ico", "S1")
    assert :other = AgentApp.callback("/", "S1")
  end

  test "the local server answers page and unknown paths, and returns the code from the callback" do
    {:ok, listen} =
      :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])

    {:ok, port} = :inet.port(listen)
    host = "127.0.0.1:#{port}"
    server = Task.async(fn -> AgentApp.serve(listen, "<html>seite</html>", "S1", host) end)

    assert {200, "<html>seite</html>"} = get(port, "/", host)
    assert {404, ""} = get(port, "/favicon.ico", host)
    # another host name for the same address, as after DNS rebinding
    assert {403, ""} = get(port, "/", "rebind.example:#{port}")
    assert {403, ""} = get(port, "/callback?code=c0de&state=S1", "rebind.example:#{port}")
    assert {200, _} = get(port, "/callback?code=c0de&state=S1", host)
    assert Task.await(server) == "c0de"
  end

  test "the JWT is RS256, verifies with the app's key, and lives at most ten minutes" do
    key = :public_key.generate_key({:rsa, 2048, 65_537})
    pem = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPrivateKey, key)])
    now = 1_800_000_000

    [header, claims, signature] = String.split(AgentApp.jwt(12_345, pem, now), ".")
    decode = &(&1 |> Base.url_decode64!(padding: false) |> JSON.decode!())

    assert decode.(header) == %{"alg" => "RS256", "typ" => "JWT"}
    assert %{"iss" => 12_345, "iat" => iat, "exp" => exp} = decode.(claims)
    assert iat == now - 60
    assert exp == now + 540

    public = {:RSAPublicKey, elem(key, 2), elem(key, 3)}

    assert :public_key.verify(
             header <> "." <> claims,
             :sha256,
             Base.url_decode64!(signature, padding: false),
             public
           )
  end

  test "import takes only a single unencrypted private key" do
    key = :public_key.generate_key({:rsa, 2048, 65_537})
    pkcs1 = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPrivateKey, key)])
    public = {:RSAPublicKey, elem(key, 2), elem(key, 3)}

    assert AgentApp.private_key?(pkcs1)
    refute AgentApp.private_key?(pkcs1 <> pkcs1)

    refute AgentApp.private_key?(
             :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPublicKey, public)])
           )

    refute AgentApp.private_key?("")
    refute AgentApp.private_key?("kein Schlüssel")
  end

  test "owner and name come from SSH and HTTPS remotes" do
    for url <- [
          "git@github.com:croesnick/kommunalpolitik_ki.git",
          "https://github.com/croesnick/kommunalpolitik_ki.git\n",
          "https://github.com/croesnick/kommunalpolitik_ki"
        ] do
      assert AgentApp.repo_from_remote(url) == {:ok, {"croesnick", "kommunalpolitik_ki"}}
    end

    assert {:error, _} = AgentApp.repo_from_remote("https://gitlab.com/x/y.git")
  end

  test "pr needs a branch, a title and an absolute body file, and knows nothing else" do
    good = ~w(--head loop/12 --title T --body-file /tmp/b.md --label a --label b)

    assert AgentApp.pr_args(good) ==
             {:ok, %{head: "loop/12", title: "T", file: "/tmp/b.md", labels: ["a", "b"]}}

    for {bad, reason} <- [
          {~w(--title T --body-file /b), "--head"},
          {~w(--head ../../x --title T --body-file /b), "--head"},
          {~w(--head a/../../x --title T --body-file /b), "--head"},
          {~w(--head a?x=1 --title T --body-file /b), "--head"},
          {~w(--head x --body-file /b), "--title"},
          {~w(--head x --title T --body-file b.md), "absoluten"},
          {~w(--head x --title T --body-file /b --repo o/r), "--repo"},
          {~w(--head x --title T --body-file /b extra), "extra"}
        ] do
      assert {:error, text} = AgentApp.pr_args(bad)
      assert text =~ reason
    end
  end

  # Runs the script itself. It must stop before it reads the key, and it must
  # not show what the file holds.
  test "a file that is no PR text is refused, without its content" do
    file = Path.join(System.tmp_dir!(), "komki-pr-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm(file) end)

    table = "## Abnahme\n\n| ID | Kriterium | Prüfung | Ergebnis |\n|---|---|---|---|\n"

    for {command, text, reason} <- [
          {"pr", "geheim-4711", "nicht im Format"},
          {"pr-vor-review", "geheim-4711", "nicht im Format"},
          {"pr", table <> "| geheim-4711 | geheim-4711 | x | geheim-4711 |\n", "Zeile 1"},
          {"pr", "geheim-4711 " <> <<0xFF, 0xFE>>, "keine Textdatei"},
          {"pr", String.duplicate("geheim-4711 ", 30_000), "keine Textdatei"}
        ] do
      File.write!(file, text)
      args = [@script, command, "--head", "x", "--title", "T", "--body-file", file]
      assert {out, 1} = System.cmd("elixir", args, stderr_to_stdout: true)
      assert out =~ reason
      refute out =~ "4711"
      refute out =~ "Schlüssel"
    end
  end

  # `check` is a command of pr_text.exs as well, which this script loads. In an
  # empty folder it ends at the missing remote, before any key.
  test "check runs the app's own check" do
    dir = Path.join(System.tmp_dir!(), "komki-check-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    elixir = System.find_executable("elixir")
    File.cp!(Path.expand("../../../.tool-versions", __DIR__), Path.join(dir, ".tool-versions"))

    git = for {name, _} <- System.get_env(), String.starts_with?(name, "GIT_"), do: {name, nil}

    env = [{"GIT_CEILING_DIRECTORIES", Path.dirname(dir)} | git]

    {out, code} =
      System.cmd(elixir, [@script, "check"], cd: dir, env: env, stderr_to_stdout: true)

    assert code == 1
    refute out =~ "PrText"
    assert out =~ "repo!"
  end

  # The launcher starts a shell with the caller's environment, outside every
  # sandbox: `-p` keeps functions and SHELLOPTS from running code there.
  test "both launchers ignore functions and options from the environment" do
    for install <- ["../install.sh", "../../screenshot/install.sh"] do
      text = install |> Path.expand(__DIR__) |> File.read!()

      assert [_ | [_ | _] = launchers] =
               String.split(text, ~r/cat > "\$dest\/bin\/[^"]+" <<\w+\n/)

      assert Enum.all?(launchers, &String.starts_with?(&1, "#!/bin/sh -p\n"))
    end
  end

  # The install script without its download, and a fake elixir that prints its
  # arguments.
  test "the installed launchers reach only the commands meant for them" do
    dir = Path.join(System.tmp_dir!(), "komki-inst-#{System.unique_integer([:positive])}")
    dest = Path.join(dir, "dest")

    on_exit(fn ->
      System.cmd("chmod", ["-R", "u+w", dir])
      File.rm_rf!(dir)
    end)

    for sub <- ~w(dest/bin dest/scripts src/scripts ex/bin erl/bin),
        do: File.mkdir_p!(Path.join(dir, sub))

    for name <- ~w(agent_app.exs pr_text.exs),
        do: File.write!(Path.join([dir, "src/scripts", name]), "")

    fake = Path.join(dir, "ex/bin/elixir")
    File.write!(fake, "#!/bin/sh\nshift\necho \"$PWD $*\"\n")
    File.chmod!(fake, 0o755)

    text = "../install.sh" |> Path.expand(__DIR__) |> File.read!()
    [_, _] = String.split(text, ~r/^\. .*source\.sh"$/m)
    script = Path.join(dir, "install.sh")
    File.write!(script, String.replace(text, ~r/^\. .*source\.sh"$/m, ""))

    env = [
      {"tmp", dir},
      {"ex", Path.join(dir, "ex")},
      {"erl", Path.join(dir, "erl")},
      {"repo", "r"},
      {"sha", "abc"}
    ]

    assert {_, 0} = System.cmd("sh", [script, dest], env: env)

    run = fn name, args ->
      System.cmd("sh", [Path.join([dest, "bin", name]) | args], stderr_to_stdout: true)
    end

    assert run.("komki-pr", ["token"]) == {"/ pr token\n", 0}
    assert run.("komki-pr-loop", ["pr-check"]) == {"/ pr-check\n", 0}

    assert run.("komki-pr-loop", ["pr-vor-review", "--head", "b"]) ==
             {"/ pr-vor-review --head b\n", 0}

    for args <- [["token"], ["create"], ["import", "x"], []],
        do: assert({"Aufruf: " <> _, 2} = run.("komki-pr-loop", args))
  end

  defp get(port, path, host) do
    {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false])
    :ok = :gen_tcp.send(socket, "GET #{path} HTTP/1.1\r\nhost: #{host}\r\n\r\n")
    {:ok, response} = recv_all(socket, "")
    [head, body] = String.split(response, "\r\n\r\n", parts: 2)
    [_, status | _] = String.split(head, " ")
    {String.to_integer(status), body}
  end

  defp recv_all(socket, acc) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, data} -> recv_all(socket, acc <> data)
      {:error, :closed} -> {:ok, acc}
    end
  end
end
