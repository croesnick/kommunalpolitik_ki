defmodule KomkiMediator.ConnectorGateTest do
  use ExUnit.Case, async: false

  alias Anubis.Server.Frame
  alias KomkiMediator.{ConnectorGate, FakeConnector, Journal, Templates, TestHelpers, Tools}

  @recherche [
    "doc-oeffentlich@2",
    "ris-oeffentlich@1",
    "vault-oeffentlich@1",
    "web-oeffentlich@1"
  ]

  setup do
    base = TestHelpers.provisioned_base()
    dir = FakeConnector.short_dir()
    on_exit(fn -> File.rm_rf!(dir) end)

    env = TestHelpers.restart_env(base, %{connectors_dir: dir, session_id: "sess-test"})
    %{env: env, dir: dir}
  end

  defp fake(env, id, reply) do
    pid = FakeConnector.start(id, env.connectors_dir, env.journal_path, reply)
    on_exit(fn -> Process.exit(pid, :kill) end)
  end

  defp ok(result), do: fn _op, _params, _context -> {:ok, result} end

  defp records(env), do: TestHelpers.journal_records(env.journal_path)

  defp ris_hits do
    %{
      "results" => [
        %{
          "top_id" => "top-1",
          "nummer" => "3",
          "titel" => "Bahnhofstrasse",
          "sitzung" => "Stadtrat",
          "datum" => "2026-10-01",
          "url" => "https://ris.example/top-1"
        }
      ],
      "abrufdatum" => "2026-10-23"
    }
  end

  # #516: one meeting from the calendar and its public agenda.
  defp ris_sessions do
    %{
      "results" => [
        %{
          "sitzung_id" => "4711",
          "sitzung" => "Gartenstadt-Rat, Zusammenkunft Nr. 15",
          "gremium" => "Gartenstadt-Rat",
          "datum" => "2026-06-02",
          "uhrzeit" => "18:00",
          "url" => "https://ris.example/guestmeetings/4711"
        }
      ],
      "abrufdatum" => "2026-05-28T09:00:00Z"
    }
  end

  defp ris_agenda do
    %{
      "sitzung_id" => "4711",
      "sitzung" => "Gartenstadt-Rat, Zusammenkunft Nr. 15",
      "gremium" => "Gartenstadt-Rat",
      "datum" => "2026-06-02",
      "uhrzeit" => "18:00",
      "url" => "https://ris.example/guestmeetings/4711",
      "tops" => [
        %{"top_id" => "4711-1", "nummer" => "1", "titel" => "Kläranlagen-Erneuerung im Süden"},
        %{"top_id" => "4711-3", "nummer" => "3", "titel" => "Lindenallee: Baumpflanzungen"}
      ],
      "abrufdatum" => "2026-05-28T09:00:00Z"
    }
  end

  defp note(labels) do
    %{"note_id" => "a.md", "title" => "A", "content" => "geheimer Inhalt", "labels" => labels}
  end

  defp remedy_codes(response), do: Enum.map(response["remedies"], & &1["code"])

  # -----------------------------------------------------------------------
  # Permit flow: every decision journaled when made, then the record before
  # effect, then admit; one call_id (#298)
  # -----------------------------------------------------------------------

  test "#516 ris_sessions und ris_agenda: Gate 1 erlaubt, Gate 2 nimmt mit RIS-Label auf",
       %{env: env} do
    fake(env, "ris", fn
      "sessions", _params, _context -> {:ok, ris_sessions()}
      "agenda", _params, _context -> {:ok, ris_agenda()}
    end)

    response = ConnectorGate.call(env, "ris_sessions", %{"von" => "2026-06-02"})

    assert_received {:connector_called, "ris", "sessions",
                     %{"von" => "2026-06-02", "limit" => 20}, %{}, 3}

    assert response["decision"] == "permit"
    assert response["labels"] == ["ris-oeffentlich@1"]
    assert response["results"] == ris_sessions()["results"]

    response = ConnectorGate.call(env, "ris_agenda", %{"sitzung_id" => "4711"})

    assert_received {:connector_called, "ris", "agenda", %{"sitzung_id" => "4711"}, %{}, _}
    assert response["decision"] == "permit"
    assert response["labels"] == ["ris-oeffentlich@1"]
    assert response["tops"] == ris_agenda()["tops"]
  end

  test "#516 ris_agenda mit verborgener Zahl verletzt die Form und wird zurueckgehalten",
       %{env: env} do
    fake(env, "ris", ok(Map.put(ris_agenda(), "nicht_oeffentlich", "Verborgen4711")))

    response = ConnectorGate.call(env, "ris_agenda", %{"sitzung_id" => "4711"})

    # Gate 2 withholds the whole answer; `verify` names the offending keys
    # (as for every shape violation), never their values.
    assert response["admitted"] == "redacted"
    refute Map.has_key?(response, "tops")
    refute inspect(response) =~ "Verborgen4711"
  end

  test "recherche ris_search: Entscheidungen und Vorbeleg liegen vor dem Connector-Aufruf, dann admit",
       %{env: env} do
    fake(env, "ris", ok(ris_hits()))

    response = ConnectorGate.call(env, "ris_search", %{"text" => "Bahnhof"})

    # When called, the fake saw exactly three journal records: the emit and
    # transfer decisions and the record before effect. Default parameters
    # are set, no context for a read.
    assert_received {:connector_called, "ris", "search", %{"text" => "Bahnhof", "limit" => 10},
                     %{}, 3}

    assert response["decision"] == "permit"
    assert response["labels"] == ["ris-oeffentlich@1"]
    assert response["results"] == ris_hits()["results"]
    assert response["payload_hash"] =~ "sha256:"

    [decided, transfer, emit, admit] = records(env)

    # The emit decision itself, with the assigned λ(y) = B_W.
    assert decided["rule"] == "emit"
    assert decided["outcome"] == "permitted"
    assert decided["assigned_label"] == @recherche
    assert decided["snapshot_id"] =~ "snap-emit-"
    assert decided["call_id"] == emit["decision_id"]

    # Handover to the RIS under λ(y) = B_W, in the manifest environment.
    assert transfer["rule"] == "transfer"
    assert transfer["outcome"] == "permitted"
    assert transfer["call_id"] == emit["decision_id"]
    assert transfer["checked_label"] == @recherche
    assert transfer["snapshot_id"] =~ "snap-transfer-"
    assert transfer["intent_hash"] == emit["intent_hash"]

    assert emit["rule"] == "emit"
    assert emit["outcome"] == "emitted"
    assert emit["call_id"] == emit["decision_id"]
    assert emit["checked_label"] == @recherche
    assert emit["session_id"] == "sess-test"
    # Ticket #495: Die Session-Angabe ist behauptet, nicht authentisiert.
    assert emit["session_id_provenance"] == "caller-asserted"
    assert emit["schema"] == "komki-pdr/6"
    # The record before effect decides nothing and names the two decisions
    # it relies on (R.11).
    assert emit["decision"] == nil
    assert emit["authorized_by"] == [decided["decision_id"], transfer["decision_id"]]
    assert transfer["authorized_by"] == nil

    assert admit["rule"] == "admit"
    assert admit["outcome"] == "admitted"
    assert admit["call_id"] == emit["decision_id"]
    assert admit["decision_id"] == response["decision_id"]
    assert admit["intent_hash"] == emit["intent_hash"]
    assert admit["payload_hash"] == response["payload_hash"]
    assert response["emit_decision_id"] == emit["decision_id"]

    assert {:ok, %{records: 4}} = Journal.verify(File.read!(env.journal_path))
  end

  test "call_id im Frame ist die decision_id des Vorbelegs (emitted)", %{env: env} do
    test = self()

    fake(env, "web", fn _op, _params, _context ->
      send(test, :web_called)
      {:ok, %{"results" => [], "abrufdatum" => "2026-10-23"}}
    end)

    response = ConnectorGate.call(env, "web_search", %{"query" => "Foerderung"})
    assert_received :web_called
    assert response["labels"] == ["web-oeffentlich@1"]

    # The server side answers only if the call_id matches (the client checks
    # it); a permit therefore proves call_id == record before effect.
    [_decided, _transfer, emitted, _admit] = records(env)
    assert emitted["outcome"] == "emitted"
    assert emitted["decision"] == nil
    assert response["emit_decision_id"] == emitted["decision_id"]
  end

  # -----------------------------------------------------------------------
  # Lethal-Trifecta-Sperre: Raum vertraulich
  # -----------------------------------------------------------------------

  for {tool, id, params} <- [
        {"web_search", "web", %{"query" => "Buergerfall 4711"}},
        {"ris_search", "ris", %{"text" => "Buergerfall"}}
      ] do
    # Producing inside the room is allowed; the handover to RIS or web
    # search fails on the recipient set of vault-vertraulich (#298).
    test "vertraulich #{tool}: transfer deny recipient_not_allowed, Connector nicht gerufen",
         %{env: env} do
      fake(env, unquote(id), ok(%{}))
      env = TestHelpers.vertraulich(env)

      response = ConnectorGate.call(env, unquote(tool), unquote(Macro.escape(params)))

      assert response["decision"] == "deny"
      assert response["rule"] == "transfer"
      assert "recipient_not_allowed" in remedy_codes(response)
      # Endpunkt fuers Modell (#166)
      assert response["hinweis"] == KomkiMediator.Hinweis.text(:deny)
      refute_received {:connector_called, _, _, _, _, _}

      # The emit decision is journaled although nothing runs; the denial
      # carries the same call_id, and the answer names no record before
      # effect, because nothing was executed.
      [decided, pdr] = records(env)
      assert decided["rule"] == "emit"
      assert decided["outcome"] == "permitted"
      assert decided["assigned_label"] == env.room.workspace_bindings
      assert decided["call_id"] == pdr["call_id"]
      assert pdr["rule"] == "transfer"
      assert pdr["decision"] == "deny"
      assert is_binary(pdr["call_id"])
      refute Map.has_key?(response, "emit_decision_id")
      # The label the handover was denied under: λ(y) = B_W of the room.
      assert pdr["checked_label"] == env.room.workspace_bindings
    end
  end

  test "vertraulich vault_read: vertrauliche Notiz wird zugelassen", %{env: env} do
    fake(env, "vault", ok(note(["vault-vertraulich@1"])))
    env = TestHelpers.vertraulich(env)

    response = ConnectorGate.call(env, "vault_read", %{"note_id" => "a.md"})

    assert response["decision"] == "permit"
    assert response["content"] == "geheimer Inhalt"
    assert response["labels"] == ["vault-vertraulich@1"]
  end

  # -----------------------------------------------------------------------
  # Gate 2: Labels und Ergebnisform
  # -----------------------------------------------------------------------

  test "recherche vault_read einer vertraulichen Notiz: deny, kein Inhalt", %{env: env} do
    fake(env, "vault", ok(note(["vault-vertraulich@1"])))

    response = ConnectorGate.call(env, "vault_read", %{"note_id" => "a.md"})

    assert response["decision"] == "deny"
    assert response["rule"] == "admit"
    assert "label_not_included" in remedy_codes(response)
    refute Map.has_key?(response, "content")
    refute inspect(response) =~ "geheimer Inhalt"

    [_decided, _transfer, emit, admit] = records(env)
    assert admit["call_id"] == emit["decision_id"]
    assert admit["outcome"] == "not_admitted"
  end

  test "recherche vault_search: vertraulicher Treffer faellt still heraus (kein Orakel, L-109)",
       %{env: env} do
    hits = [
      %{"note_id" => "a.md", "title" => "A", "labels" => ["vault-oeffentlich@1"]},
      %{"note_id" => "b.md", "title" => "Geheim B", "labels" => ["vault-vertraulich@1"]}
    ]

    fake(env, "vault", ok(%{"results" => hits}))

    response = ConnectorGate.call(env, "vault_search", %{"text" => "x"})
    assert response["decision"] == "permit"
    assert Enum.map(response["results"], & &1["note_id"]) == ["a.md"]
    assert response["labels"] == ["vault-oeffentlich@1"]
    refute inspect(response) =~ "Geheim B"
  end

  test "recherche vault_search: nur vertrauliche Treffer sehen aus wie keine Treffer",
       %{env: env} do
    secret = [%{"note_id" => "b.md", "title" => "Geheim B", "labels" => ["vault-vertraulich@1"]}]
    fake(env, "vault", ok(%{"results" => secret}))
    with_secret = ConnectorGate.call(env, "vault_search", %{"text" => "x"})

    fake(env, "vault", ok(%{"results" => []}))
    without = ConnectorGate.call(env, "vault_search", %{"text" => "x"})

    keys = ["decision", "results", "labels"]
    assert Map.take(with_secret, keys) == Map.take(without, keys)
  end

  # -----------------------------------------------------------------------
  # #482 (F10/F14): Notizen ausserhalb von Γ sind unsichtbar — die Suche
  # verwirft sie still (L-109-Invariante), das Einzellesen antwortet wie
  # not-found. Keine Antwortform darf ihre Existenz verraten.
  # -----------------------------------------------------------------------

  test "vault_search mit Nicht-Γ-Treffer: still verworfen, zulaessige Treffer bleiben (#482)",
       %{env: env} do
    admissible = [%{"note_id" => "a.md", "title" => "A", "labels" => ["vault-oeffentlich@1"]}]
    hidden = [%{"note_id" => "p.md", "title" => "P", "labels" => ["gibt-es-nicht@1"]}]

    fake(env, "vault", ok(%{"results" => admissible ++ hidden}))
    with_hidden = ConnectorGate.call(env, "vault_search", %{"text" => "x"})

    fake(env, "vault", ok(%{"results" => admissible}))
    without = ConnectorGate.call(env, "vault_search", %{"text" => "x"})

    keys = ["decision", "results", "labels"]
    assert Map.take(with_hidden, keys) == Map.take(without, keys)
    assert Enum.map(with_hidden["results"], & &1["note_id"]) == ["a.md"]
    refute inspect(with_hidden) =~ "p.md"
  end

  test "vault_search mit nur Nicht-Γ-Treffern: sieht aus wie keine Treffer (#482)", %{
    env: env
  } do
    hidden = [%{"note_id" => "p.md", "title" => "P", "labels" => ["gibt-es-nicht@1"]}]

    fake(env, "vault", ok(%{"results" => hidden}))
    with_hidden = ConnectorGate.call(env, "vault_search", %{"text" => "x"})

    fake(env, "vault", ok(%{"results" => []}))
    without = ConnectorGate.call(env, "vault_search", %{"text" => "x"})

    keys = ["decision", "results", "labels"]
    assert Map.take(with_hidden, keys) == Map.take(without, keys)
    assert with_hidden["results"] == []
    refute inspect(with_hidden) =~ "p.md"
  end

  test "vault_search mit Treffer ohne Labels: still verworfen (#482)", %{env: env} do
    admissible = [%{"note_id" => "a.md", "title" => "A", "labels" => ["vault-oeffentlich@1"]}]
    unlabelled = [%{"note_id" => "u.md", "title" => "U", "labels" => []}]

    fake(env, "vault", ok(%{"results" => admissible ++ unlabelled}))

    response = ConnectorGate.call(env, "vault_search", %{"text" => "x"})

    assert response["decision"] == "permit"
    assert Enum.map(response["results"], & &1["note_id"]) == ["a.md"]
  end

  # #211 fuehrte den Γ-Check fuer Vault-Notizen ein und antwortete auf
  # Nicht-Γ mit einer unterscheidbaren Redaktion; #482 (neuerer,
  # expliziter Vertrag) verlangt die Not-found-Form. Γ-interne Notizen
  # ausserhalb B_W bleiben deny mit Remedy-Katalog (Test weiter oben).
  test "vault_read einer Nicht-Γ-Notiz: antwortet wie not-found (#482, Spannung zu #211)",
       %{env: env} do
    fake(env, "vault", fn "read", _params, _context -> {:ok, note(["gibt-es-nicht@1"])} end)
    hidden = ConnectorGate.call(env, "vault_read", %{"note_id" => "a.md"})

    fake(env, "vault", fn "read", _params, _context -> {:error, "not-found", "KANARIE"} end)
    absent = ConnectorGate.call(env, "vault_read", %{"note_id" => "a.md"})

    keys = ["decision", "rule", "admitted", "error"]
    assert Map.take(hidden, keys) == Map.take(absent, keys)
    assert Map.keys(hidden) == Map.keys(absent)
    assert hidden["error"] == %{"code" => "not-found", "detail" => "nicht gefunden"}
    refute Map.has_key?(hidden, "content")
    refute inspect(hidden) =~ "geheimer Inhalt"

    [_decided, _transfer, _emit, admit | _rest] = records(env)
    assert admit["outcome"] == "redacted"
  end

  test "Notiz ohne Labels: antwortet wie not-found (fail-closed, #482)", %{env: env} do
    fake(env, "vault", ok(note([])))

    response = ConnectorGate.call(env, "vault_read", %{"note_id" => "a.md"})

    assert response["admitted"] == false
    assert response["error"] == %{"code" => "not-found", "detail" => "nicht gefunden"}
    refute Map.has_key?(response, "content")
    refute inspect(response) =~ "geheimer Inhalt"
  end

  test "RIS-Labels kommen aus dem Manifest, nicht aus der Antwort", %{env: env} do
    fake(env, "ris", ok(Map.put(ris_hits(), "labels", ["vault-vertraulich@1"])))

    # Zusatzfeld verletzt die geschlossene Ergebnisform.
    response = ConnectorGate.call(env, "ris_search", %{"text" => "x"})
    assert response["admitted"] == "redacted"
    refute Map.has_key?(response, "results")
  end

  test "Ergebnisform verletzt (fehlendes Feld, falscher Typ): redacted", %{env: env} do
    fake(env, "ris", fn
      "show", _params, _context -> {:ok, %{"top_id" => "t", "titel" => 1}}
    end)

    response = ConnectorGate.call(env, "ris_show", %{"top_id" => "t"})
    assert response["admitted"] == "redacted"
    assert response["reason"] =~ "Ergebnisform"
  end

  # -----------------------------------------------------------------------
  # Vorpruefung: Schema, B_W
  # -----------------------------------------------------------------------

  test "Schemaverstoss: error mit PDR, kein Vollzug", %{env: env} do
    fake(env, "ris", ok(%{}))

    for params <- [
          %{"top_id" => "../etc/passwd"},
          %{"top_id" => "t", "url" => "https://evil.example"},
          %{}
        ] do
      response = ConnectorGate.call(env, "ris_show", params)
      assert response["decision"] == "error"
      assert response["detail"] =~ "Parameter"
    end

    refute_received {:connector_called, _, _, _, _, _}

    pdrs = records(env)
    assert length(pdrs) == 3
    assert Enum.all?(pdrs, &(&1["decision"] == "error" and &1["rule"] == "emit"))
    # A pre-check rejection happens before there is a call: no call_id.
    assert Enum.all?(pdrs, &is_nil(&1["call_id"]))
  end

  test "Raum ohne workspace_bindings: Connector-Tools fail-closed", %{env: env} do
    fake(env, "web", ok(%{}))
    env = put_in(env.room.workspace_bindings, nil)

    response = ConnectorGate.call(env, "web_search", %{"query" => "x"})

    assert response["decision"] == "error"
    assert response["detail"] =~ "workspace_bindings"
    refute_received {:connector_called, _, _, _, _, _}
    assert [%{"decision" => "error", "admitted" => false}] = records(env)
  end

  # -----------------------------------------------------------------------
  # Connector-Fehler
  # -----------------------------------------------------------------------

  test "Connector down: admitted false mit allen Entscheidungen, Vorbeleg und admit-PDR", %{
    env: env
  } do
    response = ConnectorGate.call(env, "ris_search", %{"text" => "x"})

    assert response["decision"] == "permit"
    assert response["admitted"] == false
    assert response["error"]["code"] == "upstream-error"

    [decided, transfer, emit, admit] = records(env)
    assert decided["outcome"] == "permitted"
    assert transfer["rule"] == "transfer"
    assert emit["rule"] == "emit"
    assert admit["outcome"] == "error"
    assert admit["call_id"] == emit["decision_id"]
  end

  test "Connector meldet not-found: admitted false", %{env: env} do
    fake(env, "ris", fn _op, _params, _context -> {:error, "not-found", "FREITEXT-KANARIE"} end)

    response = ConnectorGate.call(env, "ris_show", %{"top_id" => "t"})
    assert response["admitted"] == false
    # Der Freitext des Connectors erreicht das Modell nicht, nur der feste Text.
    assert response["error"] == %{"code" => "not-found", "detail" => "nicht gefunden"}
    refute inspect(response) =~ "FREITEXT-KANARIE"
  end

  # -----------------------------------------------------------------------
  # Schreibende Operation
  # -----------------------------------------------------------------------

  # Seit #205 braucht jedes Schreiben ein GO (store ohne Regel in Γ); der
  # Weg mit GO steht in KomkiMediator.GoStoreTest.
  test "vault_write_test ohne GO: emit erlaubt, store abgelehnt, kein Vollzug", %{env: env} do
    fake(env, "vault", ok(%{"note_id" => "komki-test/x.md", "labels" => @recherche}))

    response = ConnectorGate.call(env, "vault_write_test", %{"title" => "T", "body" => "B"})

    assert response["decision"] == "deny"
    assert response["rule"] == "store"
    # Ein Blocker je Bindung in λ(y) = B_W.
    assert remedy_codes(response) == List.duplicate("missing_operation_rule", length(@recherche))

    assert %{"type" => "aktionsfreigabe", "scope" => "call"} =
             response["remedies"] |> hd() |> Map.fetch!("transitions") |> List.last()

    refute_received {:connector_called, "vault", _, _, _, _}

    [decided, store] = records(env)
    assert {decided["rule"], decided["outcome"]} == {"emit", "permitted"}
    assert store["rule"] == "store"
    assert store["decision"] == "deny"
    assert store["outcome"] == "not_admitted"
  end

  # -----------------------------------------------------------------------
  # MCP-Tool und Default-Raum
  # -----------------------------------------------------------------------

  test "MCP-Tool ris_search laeuft ueber Env und ConnectorGate", %{env: env} do
    fake(env, "ris", ok(ris_hits()))

    assert {:reply, response, _frame} =
             Tools.RisSearch.execute(%{text: "Bahnhof", limit: 3}, Frame.new())

    refute response.isError
    [%{"type" => "text", "text" => json}] = response.content
    body = JSON.decode!(json)
    assert body["decision"] == "permit"
    assert_received {:connector_called, "ris", "search", %{"limit" => 3}, _, 3}
  end

  test "Default-Raum ist recherche", %{env: env} do
    assert env.room.workspace_bindings == Templates.recherche_bindings()
    assert Templates.recherche_bindings() == @recherche
  end

  # -----------------------------------------------------------------------
  # Ticket #417: only a store without a GO way is reduced to the note and
  # recipients_outside (KomkiMediator.GoStoreTest). Every other denial keeps
  # its form: catalog, relaxation authorities, the usual note.
  # -----------------------------------------------------------------------

  @denial_keys ~w(decision decision_id hinweis registry_id relaxation_authorities remedies rule)

  test "Ablehnungen mit GO-Weg oder ohne Empfaengerbefund behalten ihre Form", %{env: env} do
    fake(env, "vault", ok(note(["vault-vertraulich@1"])))

    cases = [
      # emit: doc-vertraulich@1 has no emit rule.
      {"emit", put_in(env.room.workspace_bindings, ["doc-vertraulich@1", "web-oeffentlich@1"]),
       "web_search", %{"query" => "Radweg"}, @denial_keys},
      # transfer: brave-search is outside the circle of vault-vertraulich@1,
      # a GO still bridges it (#354).
      {"transfer", TestHelpers.vertraulich(env), "web_search", %{"query" => "Radweg"},
       @denial_keys},
      # store with a GO way: missing_operation_rule only.
      {"store", env, "vault_write_test", %{"title" => "T", "body" => "B"}, @denial_keys},
      # admit: the note's label lies outside B_W (Gate 2, after execution).
      {"admit", env, "vault_read", %{"note_id" => "a.md"},
       Enum.sort(["emit_decision_id" | @denial_keys])}
    ]

    for {rule, env, tool, params, keys} <- cases do
      response = ConnectorGate.call(env, tool, params)

      assert {response["decision"], response["rule"]} == {"deny", rule}
      assert Enum.sort(Map.keys(response)) == keys, rule
      assert response["hinweis"] == KomkiMediator.Hinweis.text(:deny), rule
    end
  end
end
