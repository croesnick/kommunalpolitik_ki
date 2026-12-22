# Pure decisions of the PR triage (#695). No I/O here: facts.exs gathers
# what GitHub and git say, assess.exs asks a read-only agent session, and
# everything that decides what a person may click on is computed here from
# plain maps, so it is unit-tested against recorded PRs
# (scripts/pr_triage/test/core_test.exs).
#
# The split follows the DefinitelyTyped mergebot: gather facts, compute
# actions, execute actions. A PR fact map is what facts.exs builds:
#
#   %{number:, title:, url:, author:, bot?:, draft?:, labels:, base:, head:,
#     head_sha:, parent:, additions:, deletions:, files: [path],
#     behind_main:, conflicts_main: [path], conflicts_base: [path],
#     adds_nothing?:, mergeable:, merge_state:, checks: [check],
#     required: [name], removed_lines: %{path => [line]},
#     report: %{sha:, commits_after:} | nil, closes: [n], refs: [n]}
#
#   check: %{name:, state: "SUCCESS" | "FAILURE" | "PENDING" | ..., url:}

Code.require_file("../dev_loop/core.exs", __DIR__)
Code.require_file("../pr_text.exs", __DIR__)

defmodule PrTriage.Core do
  @moduledoc false

  # The six verdicts, in the order a person works through them.
  @verdicts [
    {:go, "Durchwinken", "grün, sauber, nichts zu lesen"},
    {:read, "Lesen, dann mergen", "fertig, wenige Stellen für dich"},
    {:pull, "Erst nachziehen", "aktualisieren oder Konflikt lösen, dann du"},
    {:fix, "Nacharbeit", "Befund, der vor dem Merge weg muss"},
    {:ask, "Deine Entscheidung", "ohne dich geht es nicht weiter"},
    {:drop, "Schließen", "überholt"}
  ]

  # At most this many points per group reach the person: precision over
  # volume (Uber uReview, Sashiko). The agent is told the same limit.
  @max_points 5

  def verdicts, do: @verdicts
  def verdict_keys, do: Enum.map(@verdicts, &elem(&1, 0))
  def max_points, do: @max_points

  # -- groups ----------------------------------------------------------------

  @doc """
  Folds stacked PRs into one group each. A PR whose base branch is the head
  of another open PR belongs to that PR's stack; the group is named after
  its root (the PR based on main) and lists its members root first. Every
  other PR is a group of its own. Groups keep the order of their roots.
  """
  def groups(prs) do
    by_number = Map.new(prs, &{&1.number, &1})

    root = fn pr ->
      Stream.iterate(pr, &Map.get(by_number, &1.parent))
      |> Enum.take_while(& &1)
      |> List.last()
    end

    prs
    |> Enum.group_by(&root.(&1).number)
    |> Enum.map(fn {root_n, members} ->
      ordered = stack_order(members, root_n)

      %{
        id: "pr-#{root_n}",
        root: root_n,
        members: Enum.map(ordered, & &1.number),
        tip: List.last(ordered).number
      }
    end)
    |> Enum.sort_by(& &1.root)
  end

  defp stack_order(members, root_n) do
    children = Enum.group_by(members, & &1.parent)

    walk = fn walk, n ->
      [n | Enum.flat_map(Map.get(children, n, []), &walk.(walk, &1.number))]
    end

    by_number = Map.new(members, &{&1.number, &1})
    walk.(walk, root_n) |> Enum.map(&Map.fetch!(by_number, &1))
  end

  # -- superseded bot PRs ----------------------------------------------------

  @doc """
  Bot PRs that a newer bot PR makes moot: both replace the very same line
  of the same file (Renovate opens a minor and a major bump of one pin).
  Returns `%{older => newer}`.
  """
  def superseded(prs) do
    bots = prs |> Enum.filter(& &1.bot?) |> Enum.sort_by(& &1.number)

    for older <- bots,
        newer <- bots,
        newer.number > older.number,
        shared_removal?(older.removed_lines, newer.removed_lines),
        into: %{},
        do: {older.number, newer.number}
  end

  defp shared_removal?(a, b) do
    Enum.any?(a, fn {path, lines} ->
      lines != [] and MapSet.subset?(MapSet.new(lines), MapSet.new(Map.get(b, path, [])))
    end)
  end

  # -- facts → rule verdict ---------------------------------------------------

  @failed ~w(FAILURE ERROR TIMED_OUT CANCELLED ACTION_REQUIRED STARTUP_FAILURE)
  @passed ~w(SUCCESS NEUTRAL SKIPPED)

  # Bumps of these files change the runtime or the agent komki starts. CI
  # covers too little of that: pi 1.5.1, a patch release, broke every
  # session on a green CI (changeset pi-pnpm-store-spiegel).
  @runtime_files [".tool-versions", "packaging/pi/package.json"]

  def failed?(check), do: check.state in @failed

  @doc """
  CI of a PR as one of `:green`, `:red`, `:pending`, `:none`. Any failed
  check makes it red, required or not: GitHub would merge past a broken
  docs build, the triage does not. Green needs every required check to have
  passed (a required check that never reported counts as pending, as GitHub
  blocks on it) and every other check to have finished.
  """
  def ci(%{checks: checks, required: required}) do
    awaited =
      case required do
        [] ->
          checks

        names ->
          for name <- names,
              do: Enum.find(checks, %{name: name, state: "PENDING"}, &(&1.name == name))
      end

    cond do
      Enum.any?(checks, &failed?/1) -> :red
      awaited == [] -> :none
      Enum.all?(awaited ++ checks, &(&1.state in @passed)) -> :green
      true -> :pending
    end
  end

  @doc "Files of `pr` on the ai-tiers.md list: a person reviews them by rule."
  def tier_hits(pr), do: Enum.filter(pr.files, &listed?(&1, DevLoop.Core.tier_protected()))

  @doc """
  Files of `pr` that rule out `:go`: the ai-tiers.md list plus the paths
  the dev loop protects on top (its own rules, CI workflows, AGENTS.md).
  A Renovate bump of a workflow action is read, not waved through.
  """
  def protected_hits(pr), do: Enum.filter(pr.files, &listed?(&1, DevLoop.Core.protected_paths()))

  defp listed?(path, entries) do
    Enum.any?(entries, fn entry ->
      if String.ends_with?(entry, "/"), do: String.starts_with?(path, entry), else: path == entry
    end)
  end

  @version_branch "versionen"

  @doc """
  A bot bump in this repository: Dependabot by its author, Renovate by the
  owner's account and its branch. The rule is the one of the checks "PR-Text" and "Abnahme"
  (`PrText.exemption/4`). A fork or the agents' app (#736) can name its
  branch `renovate/x`; it is not a bot then, or it would skip the assessment
  and could make a real Renovate PR look superseded.
  """
  def bot?(author, branch, fork?, repo),
    do:
      fork? != true and branch != @version_branch and
        PrText.exemption(author || "", branch, repo, repo) != nil

  @doc "An author as GitHub's REST API and the checks name it: apps end in `[bot]`."
  def author_name(%{"__typename" => "Bot", "login" => login}), do: login <> "[bot]"
  def author_name(author), do: author["login"]

  @doc """
  The repository's own automation: bot bumps and the version PR of
  docs/agents/changesets.md (branch `versionen`, opened by the workflow).
  Its text is generated, not written; it needs no agent to read it.
  """
  def automation?(pr),
    do:
      pr.bot? or
        (pr.head == @version_branch and pr.fork? != true and pr.author == "github-actions[bot]")

  @doc """
  True for a PR whose text did not come from the owner: a fork, or an
  author who is neither the owner nor the repository's automation. Such a
  PR never gets `:go`; its text could talk an agent into "nothing to read".
  """
  def foreign?(pr, owner), do: pr.fork? == true or (pr.author != owner and not automation?(pr))

  @doc """
  The rule verdict of a group from facts alone:
  `%{verdict:, reasons: [String], hard?: boolean, locked?: boolean}`. A
  hard verdict rests on a fact the agent cannot argue away (red CI, a
  conflict, a newer PR replacing this one); a soft one is the rules' best
  guess, which an agent assessment may replace (`final_verdict/3`). A
  locked verdict stays whatever the agent says.
  """
  def rule_verdict(group, by_number, superseded) do
    members = Enum.map(group.members, &Map.fetch!(by_number, &1))
    root = Map.fetch!(by_number, group.root)
    tip = Map.fetch!(by_number, group.tip)
    stack? = length(members) > 1

    {verdict, reasons, hard?} =
      cond do
        Map.has_key?(superseded, root.number) ->
          {:drop, ["Überholt durch ##{superseded[root.number]}"], true}

        root.adds_nothing? and not stack? ->
          {:drop, ["Der Inhalt steht schon auf main"], true}

        # The version PR of docs/agents/changesets.md: its merge is the
        # release GO, and every changeset merged before it rewrites it.
        root.head == "versionen" ->
          {:ask, ["Version-PR: der Merge setzt die Release-Tags, deshalb als Letzter"], true}

        # A stack goes in from its root, so the root's hard facts stay a floor.
        stack? ->
          case root_floor(root) do
            nil -> {:ask, stack_reasons(members, root, tip), false}
            verdict -> {verdict, stack_reasons(members, root, tip), true}
          end

        root.draft? ->
          {:ask, ["Entwurf"], true}

        # Renovate rebuilds its branches on its own schedule; the person
        # reads the log, the bot does the fixing.
        root.bot? and ci(root) == :red ->
          {:pull,
           ["CI rot: " <> failing_names(root) <> ". Log ansehen, Renovate baut den Branch neu"],
           true}

        ci(root) == :red ->
          {:fix, ["CI rot: " <> failing_names(root)], true}

        root.conflicts_main != [] ->
          {:pull, ["Konflikt mit main in " <> count(root.conflicts_main, "Datei", "Dateien")],
           true}

        root.bot? and ci(root) == :green and runtime_bump?(root) ->
          {:read, ["Bot-PR für Laufzeit oder Agent: vor dem Merge einmal echt laufen lassen"],
           false}

        # Renovate names a major bump by its major alone ("to v26").
        root.bot? and ci(root) == :green and major_bump?(root.title) ->
          {:read, ["Bot-PR mit neuer Hauptversion: vor dem Merge einmal echt laufen lassen"],
           false}

        root.bot? and ci(root) == :green ->
          {:go, ["Bot-PR, CI grün, konfliktfrei"], false}

        root.bot? ->
          {:pull, ["CI noch nicht grün"], true}

        tier_hits(root) != [] ->
          {:ask,
           [
             "Berührt " <>
               count(tier_hits(root), "geschützte Datei", "geschützte Dateien") <>
               " (ai-tiers.md)"
           ], false}

        root.report == nil ->
          {:fix, ["Kein Review im PR-Text"], false}

        true ->
          {:read, read_reasons(root), false}
      end

    %{verdict: verdict, reasons: reasons, hard?: hard?, locked?: root.head == "versionen"}
  end

  defp root_floor(root) do
    cond do
      root.draft? -> :ask
      ci(root) == :red -> :fix
      root.conflicts_main != [] -> :pull
      true -> nil
    end
  end

  def major_bump?(title), do: Regex.match?(~r/ to v\d+$/, title)
  def runtime_bump?(pr), do: Enum.any?(pr.files, &(&1 in @runtime_files))

  defp stack_reasons(members, root, tip) do
    broken = Enum.filter(members, &(&1.conflicts_base != []))
    red = Enum.filter(members, &(ci(&1) == :red))
    numbers = &Enum.map_join(&1, ", ", fn pr -> "##{pr.number}" end)

    ["Stapel aus #{length(members)} PRs, ##{root.number} bis ##{tip.number}"] ++
      if(root.conflicts_main == [],
        do: [],
        else: ["Wurzel ##{root.number} hat Konflikte mit main"]
      ) ++
      if(broken == [],
        do: [],
        else: ["Bricht an #{numbers.(broken)}: Konflikt mit der eigenen Basis"]
      ) ++
      if(red == [], do: [], else: ["CI rot bei #{numbers.(red)}"]) ++
      if(tip.conflicts_main == [],
        do: ["Spitze konfliktfrei gegen main"],
        else: ["Spitze hat Konflikte mit main"]
      )
  end

  defp read_reasons(pr) do
    case pr.report do
      %{commits_after: n} when is_integer(n) and n > 0 ->
        [count(n, "Commit", "Commits") <> " nach dem Review"]

      _ ->
        []
    end
  end

  defp failing_names(pr),
    do: pr.checks |> Enum.filter(&failed?/1) |> Enum.map_join(", ", & &1.name)

  defp count(n, one, many) when is_integer(n), do: "#{n} #{if n == 1, do: one, else: many}"
  defp count(list, one, many), do: count(length(list), one, many)

  @strictness [:go, :read, :pull, :fix, :ask, :drop]

  @doc """
  The verdict shown, as `{verdict, source}` with source `:rule` or
  `:agent`. The agent's verdict wins, with three limits:

    * a hard rule verdict is a floor: an agent cannot call a PR with red
      CI or a conflict mergeable. `:drop` is accepted, it is a proposal the
      person still has to click;
    * a locked rule verdict (the version PR) stays;
    * `:go` (nothing to read) needs `go_allowed?`: no protected path, no
      foreign text (`protected_hits/1`, `foreign?/2`). Otherwise it becomes
      `:read`, whoever said `:go`, the rules included.
  """
  def final_verdict(rule, agent, go_allowed?) do
    {verdict, source} =
      cond do
        agent == nil or rule.locked? ->
          {rule.verdict, :rule}

        rule.hard? and agent != :drop and rank(agent) < rank(rule.verdict) ->
          {rule.verdict, :rule}

        true ->
          {agent, :agent}
      end

    if verdict == :go and not go_allowed?, do: {:read, source}, else: {verdict, source}
  end

  defp rank(v), do: Enum.find_index(@strictness, &(&1 == v))

  # -- merge gate ------------------------------------------------------------

  @doc """
  Why the merge button of `pr` is off right now, as a list of reasons; an
  empty list means it may be offered. `live` is what GitHub says at the
  moment of the click (facts.exs re-reads it). `gate` carries the rule
  verdict of the PR's group and the state of its assessment: `:current`,
  `:stale` or `:missing`. A PR that is not a bot bump needs a current
  assessment; a bot bump may go without one, the rules read it whole.
  """
  def merge_blockers(pr, live, gate) do
    [
      {gate.rule.verdict == :drop and gate.rule.hard?, Enum.join(gate.rule.reasons, "; ")},
      {pr.base != "main",
       "Basis ist #{if pr.parent, do: "##{pr.parent}", else: pr.base}, nicht main"},
      {pr.draft?, "Entwurf"},
      {live.head_sha != pr.head_sha, "Neuer Commit seit dem letzten Abruf"},
      {live.mergeable == "CONFLICTING", "GitHub meldet einen Konflikt mit der Basis"},
      {live.mergeable == "UNKNOWN", "GitHub rechnet die Mergebarkeit noch"},
      {ci(Map.put(pr, :checks, live.checks)) != :green, "CI nicht grün"},
      {gate.assessment == :stale, "Bewertung veraltet, erst neu bewerten"},
      {gate.assessment == :missing and not automation?(pr), "Noch nicht bewertet"}
    ]
    |> Enum.filter(&elem(&1, 0))
    |> Enum.map(&elem(&1, 1))
  end

  @doc """
  What an assessment of a group is measured against: the head of every
  member (keys are strings, as they come back from JSON) and the files
  any member changes.
  """
  def subject(members) do
    %{
      heads: Map.new(members, &{Integer.to_string(&1.number), &1.head_sha}),
      tip_sha: List.last(members).head_sha,
      files: members |> Enum.flat_map(& &1.files) |> Enum.uniq()
    }
  end

  @doc """
  An assessment is stale when any member of its group has a new head, or
  when main changed a file of any member since the assessment was made.
  `main_changed` lists the files that differ between the assessed main and
  today's. An assessment without member heads (stored by an early build)
  counts as stale: which head it read is not known.
  """
  def stale?(assessment, subject, main_changed) do
    heads_changed =
      case Map.get(assessment, :heads) do
        heads when is_map(heads) -> heads != subject.heads
        _ -> true
      end

    heads_changed or Enum.any?(main_changed, &(&1 in subject.files))
  end

  @doc """
  `stale?/3` with `changed` as the server keeps it: main sha to changed
  files, or `:all` when unknown. A main sha that is missing counts as
  `:all`: nobody measured, so the assessment is not trusted.
  """
  def outdated?(nil, _subject, _changed), do: false

  def outdated?(assessment, subject, changed) do
    files =
      case Map.get(changed, assessment.main_sha, :all) do
        :all -> subject.files
        list -> list
      end

    stale?(assessment, subject, files)
  end

  @doc "State of a group's assessment for the merge gate."
  def assessment_state(nil, _subject, _changed), do: :missing

  def assessment_state(assessment, subject, changed),
    do: if(outdated?(assessment, subject, changed), do: :stale, else: :current)

  @doc """
  The gate of the PR `number`: rule verdict and assessment state of the
  group it belongs to. The card and the server's click handler both use it.
  """
  def merge_gate(prs, number, assessments, changed) do
    by_number = Map.new(prs, &{&1.number, &1})
    group = Enum.find(groups(prs), &(number in &1.members))
    members = Enum.map(group.members, &Map.fetch!(by_number, &1))

    %{
      rule: rule_verdict(group, by_number, superseded(prs)),
      assessment: assessment_state(assessments[group.id], subject(members), changed)
    }
  end

  # -- agent output ----------------------------------------------------------

  # `title` is the line the page shows for a point; `why` opens on a click.
  @point_schema %{
    "type" => "object",
    "properties" => %{
      "title" => %{"type" => "string"},
      "file" => %{"type" => "string"},
      "line" => %{"type" => "integer", "minimum" => 1},
      "why" => %{"type" => "string"}
    },
    "required" => ~w(title file line why),
    "additionalProperties" => false
  }

  @doc """
  JSON Schema of an assessment, handed to `claude --json-schema` so the
  answer is constrained to this shape instead of parsed out of prose.
  """
  def assessment_schema do
    %{
      "type" => "object",
      "properties" => %{
        "verdict" => %{"type" => "string", "enum" => Enum.map(verdict_keys(), &Atom.to_string/1)},
        "summary" => %{"type" => "string"},
        "why" => %{"type" => "string"},
        "next" => %{"type" => "string"},
        "effort" => %{"type" => "string"},
        "points" => %{"type" => "array", "items" => @point_schema, "maxItems" => @max_points},
        "elsewhere" => %{"type" => "array", "items" => @point_schema},
        "confidence" => %{"type" => "string"}
      },
      "required" => ~w(verdict summary why next effort points elsewhere confidence),
      "additionalProperties" => false
    }
  end

  def verification_schema do
    %{
      "type" => "object",
      "properties" => %{
        "result" => %{"type" => "string", "enum" => ~w(confirmed refuted unclear)},
        "note" => %{"type" => "string"}
      },
      "required" => ~w(result note),
      "additionalProperties" => false
    }
  end

  # -- comparing two groups ----------------------------------------------------

  @relations ~w(same_goal overlap independent)
  @sides ~w(a b both neither)

  @doc """
  JSON Schema of a comparison between two groups A and B: do they want the
  same, which one is better, what the other one still has to give, and
  which one to close.
  """
  def comparison_schema do
    %{
      "type" => "object",
      "properties" => %{
        "relation" => %{"type" => "string", "enum" => @relations},
        "summary" => %{"type" => "string"},
        "preferred" => %{"type" => "string", "enum" => @sides},
        "why" => %{"type" => "string"},
        "carry_over" => %{
          "type" => "array",
          "items" => %{
            "type" => "object",
            "properties" => %{
              "from" => %{"type" => "string", "enum" => ~w(a b)},
              "title" => %{"type" => "string"},
              "what" => %{"type" => "string"}
            },
            "required" => ~w(from title what),
            "additionalProperties" => false
          }
        },
        "close" => %{"type" => "string", "enum" => ~w(a b none)},
        "close_comment" => %{"type" => "string"},
        "confidence" => %{"type" => "string"}
      },
      "required" => ~w(relation summary preferred why carry_over close close_comment confidence),
      "additionalProperties" => false
    }
  end

  @doc """
  Reads a comparison answer for groups with roots `a` and `b`; the sides
  "a" and "b" become those PR numbers. Returns `{:ok, map}` or `{:error, reason}`.
  """
  def parse_comparison(%{"relation" => relation} = raw, a, b) when relation in @relations do
    side = fn
      "a" -> a
      "b" -> b
      _ -> nil
    end

    {:ok,
     %{
       a: a,
       b: b,
       relation: relation,
       summary: text_of(raw["summary"]),
       preferred:
         if(raw["preferred"] in ~w(a b), do: side.(raw["preferred"]), else: raw["preferred"]),
       why: text_of(raw["why"]),
       carry_over:
         for(
           %{"from" => from, "what" => what} = item <- raw["carry_over"] || [],
           from in ~w(a b),
           do: carry(side.(from), item["title"], what)
         ),
       close: side.(raw["close"]),
       close_comment: text_of(raw["close_comment"]),
       confidence: text_of(raw["confidence"])
     }}
  end

  def parse_comparison(_, _, _), do: {:error, "keine lesbare Antwort zum Vergleich"}

  # One thing to carry over; comparisons from before the `title` field get
  # the start of `what`, as points do.
  defp carry(from, title, what) do
    what = text_of(what)
    %{from: from, title: title_of(title, what), what: what}
  end

  @doc "The key a comparison is stored under: both group ids, sorted."
  def comparison_key(id_a, id_b), do: [id_a, id_b] |> Enum.sort() |> Enum.join("+")

  @doc """
  The comparisons a card shows: the ones that involve its group, each
  marked stale as an assessment of both groups together would be: a
  member of either group has a new head, or main changed one of their
  files since (`outdated?/3`). A group that is gone makes it stale too.
  """
  def comparisons_for(group_id, comparisons, subjects, changed) do
    for {key, cmp} <- comparisons, group_id in String.split(key, "+") do
      [x, y] = String.split(key, "+")
      other = if cmp.group_a == group_id, do: cmp.b, else: cmp.a

      stale =
        subjects[x] == nil or subjects[y] == nil or
          outdated?(cmp, both(subjects[x], subjects[y]), changed)

      Map.merge(cmp, %{other: other, stale: stale})
    end
    |> Enum.sort_by(& &1.at, :desc)
  end

  defp both(x, y),
    do: %{heads: Map.merge(x.heads, y.heads), files: Enum.uniq(x.files ++ y.files)}

  @doc "Assigns for prompts/compare.md."
  def compare_assigns(group_a, group_b, by_number, snapshot) do
    members = fn g -> Enum.map(g.members, &Map.fetch!(by_number, &1)) end
    files = fn g -> g |> members.() |> Enum.flat_map(& &1.files) |> MapSet.new() end
    shared = MapSet.intersection(files.(group_a), files.(group_b)) |> Enum.sort()

    %{
      "repo" => snapshot.repo,
      "main_sha" => snapshot.main_sha,
      "a" => "##{group_a.root}",
      "b" => "##{group_b.root}",
      "members_a" => Enum.map_join(members.(group_a), "\n", &member_line/1),
      "members_b" => Enum.map_join(members.(group_b), "\n", &member_line/1),
      "shared" =>
        list_or_none(Enum.take(shared, 20)) <>
          if(length(shared) > 20, do: " und weitere", else: ""),
      "texts_a" => texts(members.(group_a), group_a),
      "texts_b" => texts(members.(group_b), group_b)
    }
  end

  @doc "A comparison back from JSON."
  def decode_comparison(json) do
    %{
      a: json["a"],
      b: json["b"],
      group_a: json["group_a"],
      group_b: json["group_b"],
      relation: json["relation"],
      summary: json["summary"] || "",
      preferred: json["preferred"],
      why: json["why"] || "",
      carry_over: for(c <- json["carry_over"] || [], do: carry(c["from"], c["title"], c["what"])),
      close: json["close"],
      close_comment: json["close_comment"] || "",
      confidence: json["confidence"] || "",
      heads: json["heads"] || %{},
      main_sha: json["main_sha"],
      at: json["at"],
      model: json["model"],
      cost_usd: json["cost_usd"]
    }
  end

  @doc """
  Reads the agent's answer: its structured output (a map), or as a
  fallback the last fenced `json` block of its text. Returns `{:ok, map}`
  with atom verdict and validated points, or `{:error, reason}`. The
  schema already constrains the shape; this checks it again, because the
  fallback path has no schema behind it.
  """
  def parse_assessment(text) when is_binary(text) do
    case Regex.scan(~r/```json\s*\n(.*?)\n```/s, text) do
      [] ->
        {:error, "keine JSON-Antwort"}

      blocks ->
        case JSON.decode(blocks |> List.last() |> Enum.at(1)) do
          {:ok, raw} when is_map(raw) -> parse_assessment(raw)
          _ -> {:error, "JSON nicht lesbar"}
        end
    end
  end

  def parse_assessment(raw) when is_map(raw) do
    with {:ok, verdict} <- verdict_of(raw["verdict"]),
         {:ok, points} <- points_of(raw["points"]) do
      {:ok,
       %{
         verdict: verdict,
         summary: text_of(raw["summary"]),
         why: text_of(raw["why"]),
         next: text_of(raw["next"]),
         effort: text_of(raw["effort"]),
         points: points,
         elsewhere: points_of(raw["elsewhere"] || []) |> elem(1),
         confidence: text_of(raw["confidence"])
       }}
    end
  end

  defp verdict_of(v) do
    case Enum.find(verdict_keys(), &(Atom.to_string(&1) == v)) do
      nil -> {:error, "unbekanntes Urteil #{inspect(v)}"}
      key -> {:ok, key}
    end
  end

  defp points_of(list) when is_list(list) do
    points =
      for %{"file" => file, "line" => line, "why" => why} = p <- list,
          is_binary(file) and is_integer(line) and line > 0 and is_binary(why),
          do: %{
            title: title_of(p["title"], why),
            file: file,
            line: line,
            why: why,
            check: :unchecked
          }

    {:ok, points}
  end

  defp points_of(_), do: {:error, "points ist keine Liste"}

  @doc """
  The short line of a point. Assessments from before the `title` field (and
  an agent that leaves it empty) get the start of the first sentence of
  `why`, cut at a word.
  """
  def title_of(title, why) do
    case text_of(title) do
      "" ->
        first = why |> String.split(~r/(?<=[.!?])\s/, parts: 2) |> hd() |> String.trim()

        title =
          if String.length(first) <= 80,
            do: String.trim_trailing(first, "."),
            else: (first |> String.slice(0, 80) |> String.replace(~r/\s+\S*$/, "")) <> " …"

        # A cut inside a code span leaves one backtick; drop it.
        if rem(length(String.split(title, "`")) - 1, 2) == 1,
          do: String.replace(title, ~r/`(?=[^`]*$)/, ""),
          else: title

      text ->
        text
    end
  end

  defp text_of(v) when is_binary(v), do: String.trim(v)
  defp text_of(_), do: ""

  @doc "Reads the structured answer of a verification session: `{:ok, {state, note}}` or `{:error, reason}`."
  def parse_verification(%{"result" => result} = raw) do
    case check_state(result) do
      :unchecked -> {:error, "keine lesbare Gegenprobe"}
      state -> {:ok, {state, text_of(raw["note"])}}
    end
  end

  def parse_verification(_), do: {:error, "keine lesbare Gegenprobe"}

  # -- prompts ---------------------------------------------------------------

  # Bodies of stack members between root and tip are cut harder: a stack of
  # 34 PRs with full bodies would not fit one prompt.
  @body_chars 8000
  @inner_body_chars 1500

  @doc "Assigns for prompts/assess.md."
  def assess_assigns(group, by_number, rule, overlaps, snapshot) do
    members = Enum.map(group.members, &Map.fetch!(by_number, &1))
    tip = Map.fetch!(by_number, group.tip)

    %{
      "repo" => snapshot.repo,
      "main_sha" => snapshot.main_sha,
      "tip_sha" => tip.head_sha,
      "max_points" => Integer.to_string(@max_points),
      "members" => Enum.map_join(members, "\n", &member_line/1),
      "rule_verdict" => Atom.to_string(rule.verdict),
      "rule_reasons" =>
        Enum.join(rule.reasons, "; ") |> then(&if(&1 == "", do: "keine", else: &1)),
      "overlaps" => overlap_text(overlaps),
      "texts" => texts(members, group)
    }
  end

  defp member_line(pr) do
    report =
      case pr.report do
        nil ->
          "kein Review"

        %{sha: nil} ->
          "Review ohne Commit-Angabe"

        %{sha: sha, commits_after: n} ->
          "Review gilt für `#{sha}`, #{n || "?"} Commits danach"
      end

    base = if pr.parent, do: "Basis ##{pr.parent}", else: "Basis #{pr.base}"

    "  - ##{pr.number} „#{pr.title}“: Head `#{pr.head_sha}`, #{base}, Branch `#{pr.head}`, " <>
      "+#{pr.additions}/−#{pr.deletions} in #{length(pr.files)} Dateien, #{pr.behind_main} Commits hinter main, " <>
      "Konflikte mit main: #{list_or_none(pr.conflicts_main)}, mit der Basis: #{list_or_none(pr.conflicts_base)}, " <>
      "CI: #{ci_label(ci(pr))}, geschützte Pfade: #{list_or_none(tier_hits(pr))}, #{report}."
  end

  defp list_or_none([]), do: "keine"
  defp list_or_none(list), do: Enum.map_join(list, ", ", &"`#{&1}`")

  defp overlap_text([]), do: "keine"

  defp overlap_text(overlaps) do
    Enum.map_join(overlaps, "; ", fn {root, files} ->
      "##{root} (#{files |> Enum.take(6) |> list_or_none()}#{if length(files) > 6, do: " …"})"
    end)
  end

  defp texts(members, group) do
    bodies =
      Enum.map_join(members, "\n\n", fn pr ->
        limit = if pr.number in [group.root, group.tip], do: @body_chars, else: @inner_body_chars
        body = String.slice(pr.body, 0, limit)
        cut = if String.length(pr.body) > limit, do: "\n\n[… gekürzt]", else: ""
        "### PR-Text ##{pr.number}\n\n<pr-text>\n#{body}#{cut}\n</pr-text>"
      end)

    tickets =
      members
      |> Enum.flat_map(& &1.tickets)
      |> Enum.uniq_by(& &1.number)
      |> Enum.map_join("\n\n", fn t ->
        comments =
          Enum.map_join(t.comments, "\n\n", &"<ticket-comment>\n#{&1}\n</ticket-comment>")

        "### Ticket ##{t.number} „#{t.title}“ (#{t.state})\n\n<ticket-text>\n#{t.body}\n</ticket-text>" <>
          if(comments == "",
            do: "",
            else: "\n\nDie letzten Kommentare der nutzenden Person:\n\n" <> comments
          )
      end)

    bodies <> if(tickets == "", do: "", else: "\n\n" <> tickets)
  end

  @doc "Assigns for prompts/verify.md."
  def verify_assigns(point, pr, snapshot) do
    %{
      "repo" => snapshot.repo,
      "number" => Integer.to_string(pr.number),
      "head_sha" => pr.head_sha,
      "main_sha" => snapshot.main_sha,
      "file" => point.file,
      "line" => Integer.to_string(point.line),
      "why" => point.why
    }
  end

  @doc """
  Keeps only points that are grounded: the file exists at the PR head and
  has at least that many lines (`line_counts` maps path to line count at
  head, missing files are absent). Grounded points are capped at
  #{@max_points}; dropped ones are returned so the card can say how many
  the check removed.
  """
  def ground(points, line_counts) do
    {kept, dropped} =
      Enum.split_with(points, fn p ->
        case Map.fetch(line_counts, p.file) do
          {:ok, n} -> p.line <= n
          :error -> false
        end
      end)

    {kept |> Enum.uniq_by(&{&1.file, &1.line}) |> Enum.take(@max_points), dropped}
  end

  # -- cards -----------------------------------------------------------------

  @doc "Step of a verdict in the walk-through, 1 to 6."
  def step(verdict), do: Enum.find_index(@strictness, &(&1 == verdict)) + 1

  @doc """
  Fact chips of a PR: short labels with a tone (`:ok`, `:warn`, `:bad` or
  nil), the line on top of every card.
  """
  def chips(pr) do
    [
      pr.bot? && {"Bot", nil},
      pr.parent && {"Basis ##{pr.parent}", nil},
      {ci_label(ci(pr)), ci_tone(ci(pr))},
      if(pr.conflicts_main == [],
        do: {"konfliktfrei", :ok},
        else: {count(pr.conflicts_main, "Konfliktdatei", "Konfliktdateien"), :bad}
      ),
      pr.behind_main > 0 && {"#{pr.behind_main} hinter main", if(pr.behind_main > 30, do: :warn)},
      tier_hits(pr) != [] &&
        {count(tier_hits(pr), "geschützte Datei", "geschützte Dateien"), :warn},
      report_chip(pr)
    ]
    |> Enum.filter(& &1)
  end

  defp report_chip(%{bot?: true}), do: nil
  defp report_chip(%{report: nil}), do: {"kein Review", :warn}
  defp report_chip(%{report: %{commits_after: 0}}), do: {"Review aktuell", :ok}

  defp report_chip(%{report: %{commits_after: n}}) when is_integer(n),
    do: {"Review +#{n} #{if n == 1, do: "Commit", else: "Commits"}", :warn}

  defp report_chip(_), do: {"Review ohne Commit", :warn}

  defp ci_label(:green), do: "CI grün"
  defp ci_label(:red), do: "CI rot"
  defp ci_label(:pending), do: "CI läuft"
  defp ci_label(:none), do: "keine CI"
  defp ci_tone(:green), do: :ok
  defp ci_tone(:red), do: :bad
  defp ci_tone(_), do: :warn

  @doc """
  Files that two groups both change, for the hint "berührt dieselben
  Dateien wie …". Lockfiles and changesets are left out: they collide all
  the time and say nothing about the content.
  """
  def overlaps(groups, by_number) do
    files = Map.new(groups, fn g -> {g.id, group_files(g, by_number)} end)

    for a <- groups, b <- groups, a.root < b.root, reduce: %{} do
      acc ->
        case MapSet.intersection(files[a.id], files[b.id]) |> MapSet.to_list() do
          [] ->
            acc

          shared ->
            acc
            |> Map.update(a.id, [{b.root, shared}], &[{b.root, shared} | &1])
            |> Map.update(b.id, [{a.root, shared}], &[{a.root, shared} | &1])
        end
    end
  end

  defp group_files(g, by_number) do
    g.members
    |> Enum.flat_map(&Map.fetch!(by_number, &1).files)
    |> Enum.reject(&noise?/1)
    |> MapSet.new()
  end

  defp noise?(path),
    do:
      String.ends_with?(path, [".lock", "-lock.yaml", "lock.json"]) or
        String.starts_with?(path, ".changeset/")

  # -- the board -------------------------------------------------------------

  @doc """
  Everything the page shows, as plain maps ready for JSON. `assessments`
  maps group id to an assessment, `jobs` group id to what runs for it
  (`%{kind:, started:}`), `changed` main sha to the files main changed
  since (or `:all`), `done` the group ids the person ticked off,
  `comparisons` comparison key to a comparison of two groups.
  """
  def board(snapshot, assessments, jobs, changed, done, comparisons \\ %{}) do
    by_number = Map.new(snapshot.prs, &{&1.number, &1})
    superseded = superseded(snapshot.prs)
    groups = groups(snapshot.prs)
    overlaps = overlaps(groups, by_number)

    subjects =
      Map.new(groups, fn g -> {g.id, subject(Enum.map(g.members, &Map.fetch!(by_number, &1)))} end)

    ctx = %{
      by_number: by_number,
      superseded: superseded,
      changed: changed,
      owner: snapshot.repo |> String.split("/") |> hd(),
      comparisons: comparisons,
      subjects: subjects
    }

    cards =
      for g <- groups do
        card(g, ctx, Map.get(overlaps, g.id, []), assessments[g.id], jobs[g.id], g.id in done)
      end
      |> Enum.sort_by(&{&1.step, &1.root})

    %{
      repo: snapshot.repo,
      main_sha: snapshot.main_sha,
      fetched_at: snapshot.fetched_at,
      required: snapshot.required,
      errors: Map.get(snapshot, :errors, []),
      pr_count: length(snapshot.prs),
      verdicts: verdict_list(),
      cards: cards
    }
  end

  @doc """
  The board before the first fetch: no cards yet, but the same shape, so
  the page renders its frame and says that facts are on their way.
  """
  def empty_board do
    %{errors: [], pr_count: 0, verdicts: verdict_list(), cards: []}
  end

  defp verdict_list,
    do:
      for(
        {key, label, sub} <- @verdicts,
        do: %{key: key, label: label, sub: sub, step: step(key)}
      )

  defp card(g, ctx, overlaps, assessment, job, done?) do
    root = Map.fetch!(ctx.by_number, g.root)
    tip = Map.fetch!(ctx.by_number, g.tip)
    members = Enum.map(g.members, &Map.fetch!(ctx.by_number, &1))
    rule = rule_verdict(g, ctx.by_number, ctx.superseded)
    state = assessment_state(assessment, subject(members), ctx.changed)
    agent = if state == :current, do: assessment.verdict
    foreign = Enum.filter(members, &foreign?(&1, ctx.owner))
    go_allowed? = Enum.all?(members, &(protected_hits(&1) == [])) and foreign == []
    {verdict, source} = final_verdict(rule, agent, go_allowed?)
    single? = length(members) == 1

    reasons =
      rule.reasons ++
        if(rule.verdict == :go and verdict == :read and source == :rule,
          do: ["Nicht durchwinken: berührt geschützte Pfade oder stammt nicht vom Owner"],
          else: []
        )

    authors = foreign |> Enum.map(& &1.author) |> Enum.uniq()

    %{
      id: g.id,
      root: g.root,
      tip: g.tip,
      members: g.members,
      stack: if(single?, do: nil, else: Enum.map(members, &member_summary/1)),
      title: if(single?, do: root.title, else: "Stapel ##{g.root} bis ##{g.tip}: " <> root.title),
      url: root.url,
      verdict: verdict,
      source: source,
      step: step(verdict),
      rule: %{verdict: rule.verdict, reasons: reasons, hard: rule.hard?},
      # As merge_blockers/3 has it for the PR the button merges: the page
      # offers no assessment where the gate needs none.
      automation: automation?(root),
      # The root's facts: it is the PR the merge button acts on. The rest of
      # a stack shows in its member table and the reasons.
      chips:
        for(
          {label, tone} <-
            chips(root) ++
              if(single?, do: [], else: [{"Wurzel ##{root.number}", nil}]) ++
              Enum.map(authors, &{"von #{&1}", :warn}),
          do: %{label: label, tone: tone}
        ),
      overlaps: for({other, files} <- Enum.sort(overlaps), do: %{root: other, files: files}),
      comparisons: comparisons_for(g.id, ctx.comparisons, ctx.subjects, ctx.changed),
      assessment: assessment && decorate(assessment, state == :stale, members),
      job: job,
      done: done?,
      head_sha: tip.head_sha,
      root_head_sha: root.head_sha,
      files: length(Enum.flat_map(members, & &1.files) |> Enum.uniq()),
      additions: Enum.sum_by(members, & &1.additions),
      deletions: Enum.sum_by(members, & &1.deletions),
      checks: if(single?, do: root.checks, else: []),
      actions: actions(root, %{rule: rule, assessment: state})
    }
  end

  # Each point links to its line twice: in the diff of the PR that changes
  # the file (for a stack the topmost member that does, so its version is
  # the one at the tip; GitHub anchors a file by the SHA-256 of its path),
  # and in the file at the tip commit, which works for every line. A file
  # no member changes gets no diff link.
  defp decorate(assessment, stale, members) do
    tip = List.last(members)
    repo_url = tip.url |> String.split("/pull/") |> hd()

    link = fn p ->
      owner = members |> Enum.reverse() |> Enum.find(&(p.file in &1.files))

      Map.merge(p, %{
        sha: tip.head_sha,
        blob: "#{repo_url}/blob/#{tip.head_sha}/#{p.file}#L#{p.line}",
        diff: owner && "#{owner.url}/files#diff-#{sha256(p.file)}R#{p.line}"
      })
    end

    assessment
    |> Map.put(:stale, stale)
    |> Map.update!(:points, &Enum.map(&1, link))
    |> Map.update!(:elsewhere, &Enum.map(&1, link))
  end

  defp sha256(text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)

  defp member_summary(pr) do
    %{
      number: pr.number,
      title: pr.title,
      url: pr.url,
      additions: pr.additions,
      deletions: pr.deletions,
      ci: ci(pr),
      conflicts_base: pr.conflicts_base,
      report_after: pr.report && pr.report.commits_after
    }
  end

  # What the card offers. Merge carries its blockers as seen at the last
  # refresh; the server checks them again with live data on the click.
  # A stack offers its root only: the PR based on main. Merging it lets
  # GitHub retarget the next one to main, so a stack goes in from the bottom.
  defp actions(pr, gate) do
    live = %{head_sha: pr.head_sha, mergeable: pr.mergeable, checks: pr.checks}
    blockers = merge_blockers(pr, live, gate)
    red_run = Enum.find_value(pr.checks, &(failed?(&1) && run_id(&1.url)))

    %{
      merge: %{number: pr.number, blockers: blockers},
      close: %{number: pr.number},
      update:
        if(pr.base == "main" and pr.behind_main > 0 and pr.conflicts_main == [],
          do: %{number: pr.number}
        ),
      rerun: red_run && %{number: pr.number, run: red_run}
    }
  end

  @doc "The Actions run id in a check's details URL, or nil."
  def run_id(nil), do: nil

  def run_id(url) do
    case Regex.run(~r{/actions/runs/(\d+)}, url) do
      [_, id] -> id
      _ -> nil
    end
  end

  # -- stored data -----------------------------------------------------------

  @pr_keys ~w(number title url author bot? fork? draft? labels base head head_sha parent created updated
              last_commit additions deletions files behind_main conflicts_main conflicts_base adds_nothing?
              mergeable merge_state required removed_lines body closes refs)a

  @doc """
  A PR fact map back from JSON (a saved snapshot or a test fixture). Keys
  become atoms from a fixed list, so a file cannot mint atoms; path keys
  of `removed_lines` stay strings.
  """
  def decode_pr(json) do
    base = for key <- @pr_keys, into: %{}, do: {key, Map.get(json, Atom.to_string(key))}

    Map.merge(base, %{
      removed_lines: json["removed_lines"] || %{},
      body: json["body"] || "",
      checks:
        for(c <- json["checks"] || [], do: %{name: c["name"], state: c["state"], url: c["url"]}),
      report:
        case json["report"] do
          nil -> nil
          r -> %{sha: r["sha"], commits_after: r["commits_after"]}
        end,
      tickets:
        for t <- json["tickets"] || [] do
          %{
            number: t["number"],
            title: t["title"],
            state: t["state"],
            body: t["body"] || "",
            comments: t["comments"] || []
          }
        end
    })
  end

  @doc "An assessment back from JSON, see `parse_assessment/1` for the shape."
  def decode_assessment(json) do
    point = fn p ->
      %{
        title: title_of(p["title"], p["why"] || ""),
        file: p["file"],
        line: p["line"],
        why: p["why"],
        check: check_state(p["check"]),
        check_note: p["check_note"] || ""
      }
    end

    %{
      verdict: elem(verdict_of(json["verdict"]), 1),
      summary: json["summary"] || "",
      why: json["why"] || "",
      next: json["next"] || "",
      effort: json["effort"] || "",
      confidence: json["confidence"] || "",
      points: Enum.map(json["points"] || [], point),
      elsewhere: Enum.map(json["elsewhere"] || [], point),
      dropped: json["dropped"] || 0,
      head_sha: json["head_sha"],
      heads: json["heads"],
      main_sha: json["main_sha"],
      at: json["at"],
      model: json["model"],
      cost_usd: json["cost_usd"]
    }
  end

  @check_states ~w(unchecked confirmed refuted unclear)a
  def check_state(s), do: Enum.find(@check_states, :unchecked, &(Atom.to_string(&1) == s))

  # -- local web guard -------------------------------------------------------

  @doc """
  Whether a request to the local server may proceed. The server listens on
  loopback only; this check stops DNS rebinding (Host must name loopback
  with our port) and cross-site writes from pages in the person's browser
  (writes need our token and, when the browser sends one, our Origin).
  """
  def allowed_request?(method, headers, port, token) do
    host_ok = get_header(headers, "host") in loopback_hosts(port)
    origin = get_header(headers, "origin")
    origin_ok = origin == nil or origin in Enum.map(loopback_hosts(port), &("http://" <> &1))

    write_ok =
      method in ~w(GET HEAD) or
        (is_binary(token) and get_header(headers, "x-triage-token") == token)

    host_ok and origin_ok and write_ok
  end

  defp loopback_hosts(port), do: ["127.0.0.1:#{port}", "localhost:#{port}"]

  defp get_header(headers, name) do
    Enum.find_value(headers, fn {k, v} -> if String.downcase(k) == name, do: v end)
  end
end
