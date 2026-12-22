# elixir scripts/tickets/test/tickets_test.exs
#
# The ticket check: each rule has a case that breaks it, so the test also
# shows that the check can turn red.

ExUnit.start()
Code.require_file("../../tickets.exs", __DIR__)

defmodule TicketsTest do
  use ExUnit.Case, async: true

  @now ~U[2026-12-22 12:00:00Z]
  @zielbild "## Zielbild\n**Ziel:** Etwas ist besser.\n**Fertig, wenn:**\n- [ ] A1: Test grün. Prüfung: Test"

  defp ticket(number, changes \\ %{}) do
    Map.merge(
      %{
        number: number,
        title: "Ticket #{number}",
        body: @zielbild,
        labels: ["ready-for-agent", "ai:b-tier"],
        parent: 1,
        blockers: [],
        folded: [],
        prs: [],
        comments: [],
        opened: ~U[2026-12-01 12:00:00Z],
        updated: ~U[2026-12-20 12:00:00Z]
      },
      Map.new(changes)
    )
  end

  defp goal(number \\ 1), do: ticket(number, labels: ["ziel"], parent: nil)

  defp findings(open, closed \\ %{}), do: Tickets.findings(open, closed, @now)

  test "a ticket with state, tier, goal and criteria breaks no rule" do
    assert findings([goal(), ticket(2)]) == []
  end

  test "state and tier: exactly one each" do
    assert [{2, "Zustand fehlt" <> _}, {2, "Stufe fehlt" <> _}] =
             findings([goal(), ticket(2, labels: [])])

    both = ["ready-for-agent", "ready-for-human", "ai:b-tier"]
    assert [{2, "Zustand mehrfach" <> _}] = findings([goal(), ticket(2, labels: both)])
  end

  test "a ticket belongs to an open goal, directly or through a map" do
    assert [{2, "gehört zu keinem offenen Ziel"}] = findings([goal(), ticket(2, parent: nil)])
    # 9 is closed or unknown
    assert [{2, "gehört zu keinem offenen Ziel"}] = findings([goal(), ticket(2, parent: 9)])
    assert findings([goal(), ticket(2), ticket(3, parent: 2)]) == []
  end

  test "parents in a circle end the search" do
    open = [goal(), ticket(2, parent: 3), ticket(3, parent: 2)]
    assert [{2, _}, {3, _}] = findings(open)
  end

  test "criteria are read like the check Abnahme reads them" do
    assert [{2, "kein prüfbares" <> _}] = findings([goal(), ticket(2, body: "Eine Idee")])

    comment = %{"author_association" => "OWNER", "body" => @zielbild}
    assert findings([goal(), ticket(2, body: "Eine Idee", comments: [comment])]) == []

    stranger = %{comment | "author_association" => "NONE"}
    assert [{2, _}] = findings([goal(), ticket(2, body: "Eine Idee", comments: [stranger])])
  end

  test "a goal needs criteria too" do
    assert [{1, "kein prüfbares" <> _}] = findings([%{goal() | body: "Irgendwann"}])
  end

  test "triage has a deadline and asks for nothing else" do
    new = ticket(2, labels: ["needs-triage"], body: "", parent: nil)
    assert findings([goal(), %{new | opened: ~U[2026-12-08 12:00:00Z]}]) == []

    assert [{2, "wartet auf die Triage, seit 15 Tagen" <> _}] =
             findings([goal(), %{new | opened: ~U[2026-12-07 12:00:00Z]}])
  end

  test "a ticket nobody touches is reported" do
    assert [{2, "liegt unberührt, seit 91 Tagen" <> _}] =
             findings([goal(), ticket(2, updated: ~U[2026-09-22 12:00:00Z])])
  end

  test "goals, tickets and next have an upper limit" do
    %{goals: goals, tickets: tickets, next: next} = Tickets.limits()

    many = for n <- 1..(goals + 1), do: goal(n)
    assert [{nil, text}] = findings(many)
    assert text == "#{goals + 1} Ziele, erlaubt sind #{goals}"

    full = for n <- 101..(100 + tickets), do: ticket(n)
    assert findings([goal() | full]) == []
    assert [{nil, text}] = findings([goal(), ticket(100) | full])
    assert text =~ "#{tickets + 1} Tickets"

    first =
      for n <- 2..(next + 2), do: ticket(n, labels: ["next", "ready-for-agent", "ai:b-tier"])

    assert [{nil, text}] = findings([goal() | first])
    assert text =~ "`next`"
  end

  test "the Renovate dashboard is no ticket" do
    assert findings([goal(), ticket(49, title: "Dependency Dashboard", labels: [], body: "")]) ==
             []
  end

  test "a duplicate leads to an issue that is open or done" do
    open = [goal(), ticket(2)]
    assert findings(open, %{3 => {"DUPLICATE", 2}}) == []
    assert findings(open, %{3 => {"DUPLICATE", 4}, 4 => {"COMPLETED", nil}}) == []
    assert findings(open, %{3 => {"DUPLICATE", 4}, 4 => {"DUPLICATE", 2}}) == []

    assert [{3, "als Duplikat geschlossen, aber #4 ist verworfen" <> _}] =
             findings(open, %{3 => {"DUPLICATE", 4}, 4 => {"NOT_PLANNED", nil}})

    assert [{3, "als Duplikat geschlossen, aber ohne Verweis" <> _}] =
             findings(open, %{3 => {"DUPLICATE", nil}})

    assert [{3, circle}, {4, circle}] =
             findings(open, %{3 => {"DUPLICATE", 4}, 4 => {"DUPLICATE", 3}})

    assert circle =~ "im Kreis"
  end

  test "an open issue carries no label of a closed one" do
    parked = ["geparkt", "ready-for-agent", "ai:b-tier"]

    assert [{2, "ist offen, trägt aber `geparkt`"}] =
             findings([goal(), ticket(2, labels: parked)])

    back = ticket(3, labels: ["needs-triage", "wontfix"], opened: @now)
    assert [{3, "ist offen, trägt aber `wontfix`"}] = findings([goal(), back])
  end

  test "a blocker that was folded into an open ticket still blocks" do
    folded = ticket(2, folded: [{8, 3}])

    assert [{2, "Blocker #8 ging in #3 auf, #3 fehlt als Blocker"}] =
             findings([goal(), folded, ticket(3)])

    assert findings([goal(), %{folded | blockers: [3]}, ticket(3)]) == []
    # folded into the ticket itself, or into one that is done
    assert findings([goal(), ticket(2, folded: [{8, 2}])]) == []
    assert findings([goal(), folded]) == []
  end

  test "status names the strongest reason" do
    assert Tickets.status(ticket(2, prs: [7], blockers: [8])) == "PR #7"
    assert Tickets.status(ticket(2, blockers: [8])) == "wartet auf #8"
    assert Tickets.status(ticket(2)) == "bereit"
    assert Tickets.status(ticket(2, labels: ["ready-for-human"])) == "du"
  end

  test "the overview puts next first and shows tickets without a goal" do
    text =
      Tickets.overview([
        goal(),
        ticket(2),
        ticket(3, labels: ["next", "ready-for-agent"]),
        ticket(4, parent: nil)
      ])

    assert text =~ ~r/#1 .*\(2\)\n  → #3 .*\n    #2 .*\n\nOhne Ziel \(1\)\n    #4 /
    assert text =~ "1 Ziele, 3 Tickets"
  end

  test "an issue of the API becomes a ticket" do
    node = %{
      "number" => 5,
      "title" => "T",
      "body" => "B",
      "createdAt" => "2026-12-01T00:00:00Z",
      "updatedAt" => "2026-12-02T00:00:00Z",
      "labels" => %{"nodes" => [%{"name" => "next"}]},
      "parent" => nil,
      "blockedBy" => %{
        "nodes" => [
          %{"number" => 6, "state" => "OPEN", "duplicateOf" => nil},
          %{"number" => 7, "state" => "CLOSED", "duplicateOf" => %{"number" => 9}}
        ]
      },
      "timelineItems" => %{"nodes" => []},
      "comments" => %{"nodes" => [%{"authorAssociation" => "OWNER", "body" => "C"}]}
    }

    assert %{number: 5, labels: ["next"], parent: nil, blockers: [6], folded: [{7, 9}], prs: []} =
             Tickets.issue(node)

    assert %{prs: [8]} = Tickets.issue(node, %{5 => [8]})
    assert Tickets.issue(node).opened == ~U[2026-12-01 00:00:00Z]

    back = %{node | "timelineItems" => %{"nodes" => [%{"createdAt" => "2026-12-20T00:00:00Z"}]}}
    assert Tickets.issue(back).opened == ~U[2026-12-20 00:00:00Z]
  end

  test "a PR closes what its text says, whatever branch it is based on" do
    prs = [
      %{"number" => 8, "body" => "**Warum:** Closes #5"},
      %{"number" => 9, "body" => "Closes #5\n\nRefs #6"},
      %{"number" => 10, "body" => nil}
    ]

    assert Tickets.closing(prs) == %{5 => [8, 9]}
  end

  test "the document names the same limits as the script" do
    text = File.read!(Path.expand("../../../docs/agents/ticket-triage.md", __DIR__))
    limits = Tickets.limits()

    for phrase <- [
          "höchstens #{limits.goals} Ziele",
          "höchstens #{limits.tickets} Tickets",
          "höchstens #{limits.next} Tickets mit `next`",
          "#{limits.triage_days} Tage",
          "#{limits.quiet_days} Tage"
        ],
        do: assert(text =~ phrase, "missing in ticket-triage.md: #{phrase}")
  end
end
