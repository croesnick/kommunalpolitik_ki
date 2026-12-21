# elixir scripts/gates/test/gates_test.exs
#
# The collecting gate (#724): when it is green, red, or still waiting, and
# that its list of expected checks matches the workflows. Each red case is
# also the negative test of the gate: it shows the gate can turn red.

ExUnit.start()
Code.require_file("../../gates.exs", __DIR__)

defmodule GatesTest do
  use ExUnit.Case, async: true

  @workflows Path.expand("../../../.github/workflows", __DIR__)

  defp run(name, conclusion),
    do: %{
      "id" => 100,
      "name" => name,
      "status" => "completed",
      "conclusion" => conclusion,
      "html_url" => "https://example.org/#{name}"
    }

  defp all_green(ref \\ "feature"), do: Enum.map(Gates.expected(ref), &run(&1, "success"))

  test "every expected check passed: green" do
    assert {:green, _} = Gates.verdict(all_green(), Gates.expected("feature"))
  end

  test "a failed, skipped or cancelled check is red, with its name" do
    for conclusion <- ~w(failure skipped cancelled timed_out neutral action_required stale) do
      [first | rest] = all_green()
      runs = [%{first | "conclusion" => conclusion} | rest]
      assert {:red, reasons} = Gates.verdict(runs, Gates.expected("feature")), conclusion
      assert Enum.any?(reasons, &String.contains?(&1, first["name"])), conclusion
    end
  end

  test "an expected check that never ran keeps the gate waiting, and is red at the end" do
    [_missing | rest] = all_green()
    assert {:waiting, [_]} = Gates.verdict(rest, Gates.expected("feature"))
    assert {:red, [reason]} = Gates.verdict(rest, Gates.expected("feature"), final: true)
    assert reason =~ "nie gelaufen"
  end

  test "a check still running keeps the gate waiting, and is red at the end" do
    [first | rest] = all_green()
    running = [%{first | "status" => "in_progress", "conclusion" => nil} | rest]
    assert {:waiting, [_]} = Gates.verdict(running, Gates.expected("feature"))
    assert {:red, [reason]} = Gates.verdict(running, Gates.expected("feature"), final: true)
    assert reason =~ "nicht fertig"
  end

  test "a failed check outside the list is red too" do
    assert {:red, [reason]} =
             Gates.verdict(
               all_green() ++ [run("Neuer Job", "failure")],
               Gates.expected("feature")
             )

    assert reason =~ "Neuer Job"
  end

  test "only the latest run of a check counts, by id" do
    [first | rest] = all_green()
    failed = %{first | "conclusion" => "failure", "id" => 1}
    assert {:green, _} = Gates.verdict([failed, first | rest], Gates.expected("feature"))

    # A queued re-run has no start time yet; it still replaces the old run.
    queued = %{first | "status" => "queued", "conclusion" => nil, "id" => 200}
    assert {:waiting, [_]} = Gates.verdict([failed, queued | rest], Gates.expected("feature"))
  end

  test "the gate itself and the Pages deploy, skipped on every PR, do not count" do
    runs = all_green() ++ [run("Gates", "failure"), run("deploy", "skipped")]
    assert {:green, _} = Gates.verdict(runs, Gates.expected("feature"))
  end

  test "the version PR, started by workflow_dispatch, expects only the CI jobs" do
    assert "PR-Text" in Gates.expected("feature")
    refute "PR-Text" in Gates.expected("versionen")
    assert {:green, _} = Gates.verdict(all_green("versionen"), Gates.expected("versionen"))
  end

  test "every expected name is a job name in a workflow, and the Python tools match the matrix" do
    text = @workflows |> File.ls!() |> Enum.map_join("\n", &File.read!(Path.join(@workflows, &1)))

    [_, tools] =
      Regex.run(~r/tool: \[([^\]]+)\]/, File.read!(Path.join(@workflows, "python.yml")))

    python = for tool <- String.split(tools, ~r/,\s*/), do: "python (#{String.trim(tool)})"
    expected = Gates.expected("feature")

    assert Enum.sort(Enum.filter(expected, &String.starts_with?(&1, "python ("))) ==
             Enum.sort(python)

    for name <- expected, not String.starts_with?(name, "python (") do
      assert text =~ "name: #{name}\n", name
    end
  end
end
