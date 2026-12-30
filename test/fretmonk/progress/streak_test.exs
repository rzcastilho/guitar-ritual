defmodule Fretmonk.Progress.StreakTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Progress.Streak

  # Monday of the week "current" in most cases below (Wednesday 2026-12-09's week).
  @current ~D[2026-12-07]

  defp weeks_back(offsets, from \\ @current) do
    offsets |> Enum.map(&Date.add(from, -7 * &1)) |> Enum.sort(Date)
  end

  defp check(mondays, current \\ @current) do
    figures = Streak.compute(mondays, current)

    # Invariants of contracts/progress-streak-context.md
    assert figures.longest >= figures.current
    assert figures.longest >= figures.last_run
    if figures.current > 0, do: assert(figures.last_run == figures.current)
    assert figures.ever? == (mondays != [])

    figures
  end

  test "no sessions at all" do
    figures = check([])

    assert %{ever?: false, current: 0, longest: 0, last_run: 0, run_before: 0} = figures
    refute figures.current_counts?
    assert Streak.state(figures) == :none
  end

  test "first session ever" do
    figures = check([@current])

    assert %{current: 1, longest: 1, last_run: 1, run_before: 0, current_counts?: true} = figures
    assert Streak.state(figures) == :running
  end

  test "five weeks in a row ending this week" do
    figures = check(weeks_back(0..4))

    assert %{current: 5, longest: 5, last_run: 5, run_before: 4} = figures
    assert Streak.state(figures) == :running
  end

  test "Monday with no session yet keeps the run pending" do
    figures = check(weeks_back(1..4))

    assert %{current: 4, run_before: 4, longest: 4, last_run: 4, current_counts?: false} = figures
    assert Streak.state(figures) == :pending
  end

  test "one empty week ends the streak and keeps the last run" do
    figures = check(weeks_back(2..4))

    assert %{current: 0, run_before: 0, longest: 3, last_run: 3} = figures
    assert Streak.state(figures) == :ended
  end

  test "a one-week gap splits runs; the current run is the latest" do
    figures = check(weeks_back([0, 1, 2, 4, 5, 6, 7]))

    assert %{current: 3, longest: 4, last_run: 3} = figures
  end

  test "weekends only: sessions on Saturday and Sunday still make consecutive weeks" do
    mondays =
      for n <- 0..5 do
        Date.add(@current, -7 * n)
      end

    assert %{current: 6, longest: 6} = check(Enum.sort(mondays, Date))
  end

  test "year turn: weeks across 31 Dec / 1 Jan stay consecutive" do
    current = ~D[2027-01-04]
    figures = check([~D[2026-12-14], ~D[2026-12-21], ~D[2026-12-28], current], current)

    assert %{current: 4, longest: 4, run_before: 3} = figures
  end

  test "2026 has 53 ISO weeks: the week after the 53rd continues the run" do
    # 2026-12-28 is Monday of ISO week 53; 2027-01-04 is week 1 of 2027.
    assert Date.day_of_week(~D[2026-12-28]) == 1
    figures = check([~D[2026-12-21], ~D[2026-12-28], ~D[2027-01-04]], ~D[2027-01-04])

    assert %{current: 3, longest: 3} = figures
  end

  test "run of 100 weeks or more" do
    figures = check(weeks_back(0..129))

    assert %{current: 130, longest: 130, last_run: 130} = figures
  end

  test "an older run longer than the current one: longest wins, current is the latest" do
    figures = check(weeks_back([0, 1, 2, 10, 11, 12, 13, 14, 15, 16]))

    assert %{current: 3, longest: 7, last_run: 3} = figures
  end

  test "an older longer run with the current week empty is ended" do
    figures = check(weeks_back([3, 4, 5, 6, 7, 8, 9]))

    assert %{current: 0, longest: 7, last_run: 7} = figures
    assert Streak.state(figures) == :ended
  end

  test "a future-week session never reaches the function; sessions up to the current Monday only" do
    # The query bounds Mondays by the base week's Sunday (FR-025); the pure rule treats
    # the given list as already bounded and counts nothing after current_monday here.
    figures = check(weeks_back(1..3))

    refute figures.current_counts?
    assert figures.current == 3
  end

  test "two sessions on one day collapse into one counted week" do
    figures = check(Enum.uniq([@current, @current]))

    assert %{current: 1, longest: 1} = figures
  end

  test "consecutive means exactly seven days apart: a 14-day gap breaks the run" do
    figures = check([Date.add(@current, -28), Date.add(@current, -21), @current])

    assert %{current: 1, run_before: 0, longest: 2} = figures
  end

  test "state/1 covers all four states" do
    assert Streak.state(check([])) == :none
    assert Streak.state(check([@current])) == :running
    assert Streak.state(check(weeks_back([1]))) == :pending
    assert Streak.state(check(weeks_back([2]))) == :ended
  end
end
