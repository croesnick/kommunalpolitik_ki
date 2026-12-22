# Ticket check: holds the open issues against docs/agents/ticket-triage.md.
# It reads GitHub and never writes; closing and parking stay with a person
# or a session that has looked at the issue.
#
#   elixir scripts/tickets.exs show     # goals with their tickets, then broken rules
#   elixir scripts/tickets.exs check    # broken rules only; exit 1 if there are any
#
# In the sandbox of an interactive session a script cannot use the gh login.
# Fetch the answers with plain gh commands there and pass them as files:
#
#   gh api graphql --paginate --slurp -F query=@scripts/tickets/open.graphql
#   gh api graphql --paginate --slurp -F query=@scripts/tickets/closed.graphql
#   gh api graphql --paginate --slurp -F query=@scripts/tickets/prs.graphql
#   elixir scripts/tickets.exs show <open.json> <closed.json> <prs.json>

Code.require_file("abnahme.exs", __DIR__)

defmodule Tickets do
  # The numbers of the rules. The document names them, the test holds both together.
  @max_goals 7
  @max_tickets 60
  @max_next 5
  @triage_days 14
  @quiet_days 90

  @goal "ziel"
  # Labels of an issue that was closed on purpose.
  @shut ~w(geparkt wontfix)
  @states ~w(needs-triage ready-for-agent ready-for-human)
  @tiers ~w(ai:s-tier ai:a-tier ai:b-tier)
  # Renovate keeps its dashboard in an issue of its own.
  @bot_title "Dependency Dashboard"
  @repo "croesnick/kommunalpolitik_ki"

  def limits,
    do: %{
      goals: @max_goals,
      tickets: @max_tickets,
      next: @max_next,
      triage_days: @triage_days,
      quiet_days: @quiet_days
    }

  # -- rules --------------------------------------------------------------

  @doc """
  Broken rules as `[{number | nil, text}]`. `open` are the open issues,
  `closed` maps a closed issue to `{reason, duplicate_of}`, `now` is the
  time of the check.
  """
  def findings(open, closed, now) do
    {goals, tickets} = split(open)
    by_number = Map.new(open, &{&1.number, &1})

    Enum.flat_map(tickets, &ticket_findings(&1, by_number, closed, now)) ++
      Enum.flat_map(goals, &criteria_finding/1) ++
      Enum.flat_map(goals ++ tickets, &shut_finding/1) ++
      over("Ziele", length(goals), @max_goals) ++
      over("Tickets", length(tickets), @max_tickets) ++
      over("Tickets mit `next`", Enum.count(tickets, &("next" in &1.labels)), @max_next) ++
      duplicate_findings(by_number, closed)
  end

  @doc "Goals and tickets, without the issue of the Renovate bot."
  def split(open),
    do: open |> Enum.reject(&(&1.title == @bot_title)) |> Enum.split_with(&(@goal in &1.labels))

  # An issue that waits for triage owes nothing but a decision in time.
  defp ticket_findings(ticket, by_number, closed, now) do
    if "needs-triage" in ticket.labels do
      late(ticket, ticket.triage, @triage_days, now, "wartet auf die Triage") ++
        one_of(ticket, @states, "Zustand")
    else
      one_of(ticket, @states, "Zustand") ++
        one_of(ticket, @tiers, "Stufe") ++
        goal_finding(ticket, by_number) ++
        criteria_finding(ticket) ++
        blocker_findings(ticket, by_number, closed) ++
        late(ticket, ticket.updated, @quiet_days, now, "liegt unberührt")
    end
  end

  defp one_of(ticket, labels, name) do
    case Enum.filter(labels, &(&1 in ticket.labels)) do
      [_] -> []
      [] -> [{ticket.number, "#{name} fehlt (#{Enum.join(labels, ", ")})"}]
      many -> [{ticket.number, "#{name} mehrfach (#{Enum.join(many, ", ")})"}]
    end
  end

  defp shut_finding(ticket) do
    for label <- @shut,
        label in ticket.labels,
        do: {ticket.number, "ist offen, trägt aber `#{label}`"}
  end

  # GitHub counts a blocker as done once it is closed, whatever the reason.
  # Its work may still be open in the ticket it was folded into, or parked.
  defp blocker_findings(ticket, open, closed) do
    for blocker <- ticket.closed_blockers,
        reason = undone(blocker, ticket, open, closed, []),
        do: {ticket.number, "Blocker ##{blocker} ist geschlossen, aber #{reason}"}
  end

  # A broken or circular reference is reported by duplicate_findings/2.
  defp undone(number, ticket, open, closed, seen) do
    cond do
      number in seen or number == ticket.number or number in ticket.blockers -> nil
      Map.has_key?(open, number) -> "##{number} macht die Arbeit und fehlt als Blocker"
      true -> undone_at(closed[number], number, ticket, open, closed, seen)
    end
  end

  defp undone_at({"DUPLICATE", target}, number, ticket, open, closed, seen) when target != nil,
    do: undone(target, ticket, open, closed, [number | seen])

  defp undone_at({"NOT_PLANNED", _}, number, _ticket, _open, _closed, _seen),
    do: "##{number} ist geparkt oder verworfen"

  defp undone_at(_other, _number, _ticket, _open, _closed, _seen), do: nil

  defp goal_finding(ticket, by_number) do
    if goal_of(ticket, by_number),
      do: [],
      else: [{ticket.number, "gehört zu keinem offenen Ziel"}]
  end

  @doc "The open goal above a ticket, also through a map in between, or nil."
  def goal_of(ticket, by_number, seen \\ []) do
    parent = by_number[ticket.parent]

    cond do
      parent == nil or parent.number in seen -> nil
      @goal in parent.labels -> parent.number
      true -> goal_of(parent, by_number, [ticket.number | seen])
    end
  end

  # The same reading of a ticket as the check "Abnahme" on the PR.
  defp criteria_finding(issue) do
    points = issue.body |> Abnahme.criteria_text(issue.comments) |> Abnahme.criteria()

    if Enum.any?(points, &match?({"A" <> _, _}, &1)),
      do: [],
      else: [{issue.number, "kein prüfbares „Fertig, wenn“"}]
  end

  defp late(ticket, since, limit, now, text) do
    case DateTime.diff(now, since, :day) do
      days when days > limit -> [{ticket.number, "#{text}, seit #{days} Tagen (Grenze #{limit})"}]
      _ -> []
    end
  end

  defp over(_name, count, max) when count <= max, do: []
  defp over(name, count, max), do: [{nil, "#{count} #{name}, erlaubt sind #{max}"}]

  # A closed duplicate must lead to an issue that is open or done. Otherwise
  # the report is lost, although every single close looked right.
  defp duplicate_findings(open, closed) do
    for {number, {"DUPLICATE", _}} <- closed, reason = lost(number, open, closed, []), reason do
      {number, "als Duplikat geschlossen, aber #{reason}"}
    end
    |> Enum.sort()
  end

  defp lost(number, open, closed, seen) do
    cond do
      number in seen -> "die Verweise laufen im Kreis"
      Map.has_key?(open, number) -> nil
      true -> lost_at(closed[number], number, open, closed, seen)
    end
  end

  defp lost_at({"DUPLICATE", nil}, _number, _open, _closed, _seen),
    do: "ohne Verweis auf ein Ticket"

  defp lost_at({"DUPLICATE", target}, number, open, closed, seen),
    do: lost(target, open, closed, [number | seen])

  defp lost_at({"COMPLETED", _}, _number, _open, _closed, _seen), do: nil

  defp lost_at(_other, number, _open, _closed, _seen),
    do: "##{number} ist verworfen oder unbekannt"

  # -- overview -----------------------------------------------------------

  @doc "The goals with their tickets as text, `next` first."
  def overview(open) do
    {goals, tickets} = split(open)
    by_number = Map.new(open, &{&1.number, &1})
    grouped = Enum.group_by(tickets, &goal_of(&1, by_number))

    blocks =
      for goal <- goals ++ [nil], list = grouped[goal && goal.number] || [], goal || list != [] do
        head = if goal, do: "##{goal.number} #{goal.title}", else: "Ohne Ziel"
        lines = list |> Enum.sort_by(&{"next" not in &1.labels, &1.number}) |> Enum.map(&line/1)
        Enum.join(["#{head} (#{length(list)})" | lines], "\n")
      end

    Enum.join(blocks, "\n\n") <> "\n\n#{length(goals)} Ziele, #{length(tickets)} Tickets"
  end

  defp line(ticket) do
    mark = if "next" in ticket.labels, do: "→", else: " "
    "  #{mark} ##{ticket.number} [#{status(ticket)}] #{ticket.title}"
  end

  @doc "What a ticket waits for, the strongest reason first."
  def status(ticket) do
    cond do
      ticket.prs != [] -> "PR " <> Enum.map_join(ticket.prs, ", ", &"##{&1}")
      ticket.blockers != [] -> "wartet auf " <> Enum.map_join(ticket.blockers, ", ", &"##{&1}")
      "ready-for-agent" in ticket.labels -> "bereit"
      "ready-for-human" in ticket.labels -> "du"
      true -> "Triage"
    end
  end

  # -- GitHub -------------------------------------------------------------

  @queries for name <- ~w(open closed prs),
               do: Path.join([__DIR__, "tickets", name <> ".graphql"])

  @doc "`show` or `check`, with the three answers fetched here or read from files."
  def main([command]), do: report(command, Enum.map(@queries, &fetch/1))
  def main([command | files]), do: report(command, Enum.map(files, &File.read!/1))

  defp report(command, answers) do
    [open, closed, prs] = Enum.zip_with(answers, ~w(issues issues pullRequests), &nodes/2)
    closing = closing(prs)
    open = Enum.map(open, &issue(&1, closing))
    closed = Map.new(closed, &{&1["number"], {&1["stateReason"], &1["duplicateOf"]["number"]}})

    if command == "show", do: IO.puts(overview(open) <> "\n")

    case findings(open, closed, DateTime.utc_now()) do
      [] ->
        IO.puts("Alle Regeln aus docs/agents/ticket-triage.md eingehalten.")

      found ->
        IO.puts("#{length(found)} Regelverstöße (docs/agents/ticket-triage.md):")
        for {number, text} <- found, do: IO.puts("  #{if number, do: "##{number}: "}#{text}")
        if command == "check", do: System.halt(1)
    end
  end

  @doc """
  The open PRs that close an issue, as `%{issue => [pr]}`. Read from their
  texts like the check "Abnahme" does: GitHub links no issue to a PR that is
  based on another branch than `main`.
  """
  def closing(prs) do
    pairs =
      for pr <- prs, issue <- Abnahme.closes(pr["body"] || "", @repo), do: {issue, pr["number"]}

    Enum.group_by(pairs, &elem(&1, 0), &elem(&1, 1))
  end

  @doc "An issue of the API in the shape the rules read."
  def issue(node, closing \\ %{}) do
    %{
      number: node["number"],
      title: node["title"],
      body: node["body"],
      labels: names(node["labels"]),
      parent: node["parent"]["number"],
      blockers: numbers(node["blockedBy"], "OPEN"),
      closed_blockers: numbers(node["blockedBy"], "CLOSED"),
      prs: Map.get(closing, node["number"], []),
      comments:
        for(
          c <- node["comments"]["nodes"],
          do: %{"author_association" => c["authorAssociation"], "body" => c["body"]}
        ),
      # The time in triage starts with the label or when the issue comes back
      # with it. Only the event of a label names one.
      triage:
        node["timelineItems"]["nodes"]
        |> Enum.filter(&(&1["label"]["name"] in [nil, "needs-triage"]))
        |> List.last(node)
        |> Map.fetch!("createdAt")
        |> time(),
      updated: time(node["updatedAt"])
    }
  end

  defp names(%{"nodes" => nodes}), do: Enum.map(nodes, & &1["name"])

  defp numbers(%{"nodes" => nodes}, state),
    do: for(%{"state" => ^state, "number" => number} <- nodes, do: number)

  defp time(text) do
    {:ok, time, 0} = DateTime.from_iso8601(text)
    time
  end

  defp fetch(query_file) do
    case System.cmd("gh", ~w(api graphql --paginate --slurp -F query=@#{query_file})) do
      {out, 0} -> out
      {out, code} -> raise "gh api graphql (#{code}): #{String.slice(out, 0, 500)}"
    end
  end

  # fetch!: files in the wrong order end the run instead of hiding every PR.
  defp nodes(answer, name) do
    answer
    |> JSON.decode!()
    |> Enum.flat_map(&Map.fetch!(&1["data"]["repository"], name)["nodes"])
  end
end

# Only when this file is the script itself: the test loads it too.
argv = System.argv()
script = Enum.at(:init.get_plain_arguments(), -(length(argv) + 1)) || ~c""

if Path.basename(to_string(script)) == Path.basename(__ENV__.file) do
  case argv do
    [command | files] when command in ["show", "check"] and length(files) in [0, 3] ->
      Tickets.main(argv)

    _ ->
      IO.puts(
        :stderr,
        "Aufruf: elixir scripts/tickets.exs show|check [<open.json> <closed.json> <prs.json>]"
      )

      System.halt(2)
  end
end
