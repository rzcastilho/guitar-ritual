defmodule Fretmonk.Progress.Streak do
  @moduledoc """
  Pure week-streak rules (data-model.md § 2.2 and § 2.3). No database, no tier.

  A week is identified by its Monday and counts when it has at least one completed session.
  Two counted weeks are consecutive iff their Mondays are exactly seven days apart (FR-024).
  """

  @type figures :: %{
          ever?: boolean(),
          current_counts?: boolean(),
          run_before: non_neg_integer(),
          current: non_neg_integer(),
          longest: non_neg_integer(),
          last_run: non_neg_integer()
        }

  @type state :: :none | :running | :pending | :ended

  @doc """
  Streak figures from the counted Mondays.

  `mondays` is sorted ascending and unique, each `<= current_monday`; `current_monday` is the
  Monday of the base week.
  """
  @spec compute([Date.t()], Date.t()) :: figures()
  def compute(mondays, %Date{} = current_monday) when is_list(mondays) do
    runs = runs(mondays)
    current_counts? = current_monday in mondays

    # The run that ends the week before the current one, whether or not the current week counts.
    run_before =
      mondays
      |> Enum.reject(&(&1 == current_monday))
      |> runs()
      |> run_ending_at(Date.add(current_monday, -7))

    %{
      ever?: mondays != [],
      current_counts?: current_counts?,
      run_before: run_before,
      current: if(current_counts?, do: run_before + 1, else: run_before),
      longest: runs |> Enum.map(&elem(&1, 1)) |> Enum.max(fn -> 0 end),
      last_run: runs |> List.last() |> last_length()
    }
  end

  @doc "The state the streak block is in (data-model.md § 2.3)."
  @spec state(figures()) :: state()
  def state(%{ever?: false}), do: :none
  def state(%{current_counts?: true}), do: :running
  def state(%{current: current}) when current > 0, do: :pending
  def state(_figures), do: :ended

  # Runs of consecutive weeks as `{last_monday, length}`, oldest first.
  defp runs(mondays) do
    mondays
    |> Enum.reduce([], fn
      monday, [{previous, length} | rest] ->
        if Date.diff(monday, previous) == 7,
          do: [{monday, length + 1} | rest],
          else: [{monday, 1}, {previous, length} | rest]

      monday, [] ->
        [{monday, 1}]
    end)
    |> Enum.reverse()
  end

  defp run_ending_at(runs, monday) do
    Enum.find_value(runs, 0, fn
      {^monday, length} -> length
      _ -> nil
    end)
  end

  defp last_length({_monday, length}), do: length
  defp last_length(nil), do: 0
end
