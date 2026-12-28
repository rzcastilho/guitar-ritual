defmodule Fretmonk.Progress.PerformanceTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Progress

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0, exercise_fixtures: 2]
  import Fretmonk.PracticeFixtures

  @moduletag :performance
  @moduletag timeout: 120_000

  # Five years of daily data. The tempo table floors `logged_at` at 2026-01-01, so the window
  # is synthetic (R-08) and the base week is built directly rather than via `resolve_week/3`.
  @first ~D[2026-01-05]
  @last ~D[2031-01-04]
  @today ~D[2031-01-01]
  @budget_ms 2_000

  setup do
    scope = scope_fixture()
    exercises = exercise_fixtures(scope, 20)
    counts = bulk_history_fixture(scope, Date.range(@first, @last), exercises, 5)

    monday = Date.beginning_of_week(@today, :monday)

    base = %{
      zone: "UTC",
      today: @today,
      monday: monday,
      sunday: Date.add(monday, 6),
      today_weekday: Date.day_of_week(@today),
      current?: true
    }

    %{scope: scope, base: base, counts: counts}
  end

  test "seeds five years of daily history", %{counts: counts} do
    assert counts.sessions == Date.diff(@last, @first) + 1
    assert counts.tempo_entries == counts.sessions * 5
  end

  test "any week loads in under 2 s", %{scope: scope, base: base} do
    mid = Date.beginning_of_week(~D[2028-07-01], :monday)
    earliest = Progress.earliest_monday(scope, base)
    assert earliest == Date.beginning_of_week(@first, :monday)

    for {label, monday} <- [current: base.monday, mid: mid, earliest: earliest] do
      week = Progress.week_for(base, monday)

      {micros, {summary, rows}} =
        :timer.tc(fn -> {Progress.week_summary(scope, week), Progress.exercise_rows(scope)} end)

      ms = div(micros, 1_000)
      IO.puts("progress #{label} week #{monday}: #{ms} ms")

      assert summary.mode == :real
      refute summary.empty?
      assert length(rows) == 20
      assert ms < @budget_ms, "#{label} week took #{ms} ms"
    end
  end

  test "the week streak of five years of daily sessions loads in under 2 s", %{
    scope: scope,
    base: base
  } do
    {micros, streak} = :timer.tc(fn -> Progress.streak(scope, base) end)

    ms = div(micros, 1_000)
    IO.puts("progress streak: #{ms} ms")

    assert streak.state == :running
    assert streak.longest >= 260
    assert length(streak.days) == 7
    assert ms < @budget_ms, "streak took #{ms} ms"
  end
end
