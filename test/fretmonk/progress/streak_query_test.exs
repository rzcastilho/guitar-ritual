defmodule Fretmonk.Progress.StreakQueryTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.{Progress, Repo}

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0, exercise_fixture: 1]
  import Fretmonk.PracticeFixtures

  # Wednesday; the base week is built directly so the tests do not depend on the server clock.
  @today ~D[2026-12-09]
  @monday ~D[2026-12-07]

  setup do
    scope = scope_fixture()
    %{scope: scope, base: base_week(@today)}
  end

  defp base_week(today) do
    monday = Date.beginning_of_week(today, :monday)

    %{
      zone: "UTC",
      today: today,
      monday: monday,
      sunday: Date.add(monday, 6),
      today_weekday: Date.day_of_week(today),
      current?: true
    }
  end

  defp session(scope, date), do: completed_session_fixture(scope, date, 10)

  defp weekly(scope, from_monday, count) do
    for n <- 0..(count - 1), do: session(scope, Date.add(from_monday, 7 * n))
  end

  describe "streak/2" do
    test "a session dated Sunday counts for that week", %{scope: scope, base: base} do
      session(scope, Date.add(@monday, -1))

      view = Progress.streak(scope, base)

      assert view.state == :pending
      assert view.current == 1
      assert view.longest == 1
      assert Enum.all?(view.days, &(not &1.practiced?))
    end

    test "seven days Monday to Sunday with practiced and today marks", %{scope: scope, base: base} do
      session(scope, @monday)
      session(scope, @today)
      session(scope, @today)

      view = Progress.streak(scope, base)

      assert view.state == :running
      assert Enum.map(view.days, & &1.weekday) == [1, 2, 3, 4, 5, 6, 7]
      assert Enum.map(view.days, & &1.date) == Enum.map(0..6, &Date.add(@monday, &1))
      assert for(d <- view.days, d.practiced?, do: d.weekday) == [1, 3]
      assert for(d <- view.days, d.today?, do: d.weekday) == [3]
    end

    test "a Free account with 40 weeks has no tier filter", %{scope: scope, base: base} do
      weekly(scope, Date.add(@monday, -7 * 39), 40)

      view = Progress.streak(scope, base)

      assert %{state: :running, current: 40, longest: 40} = view
    end

    test "deleting the plan keeps the streak", %{scope: scope, base: base} do
      %{plan: plan} = practice_plan_fixture(scope, %{1 => [10]})

      for n <- 0..2 do
        completed_session_fixture(scope, Date.add(@monday, -7 * n), 10, plan_id: plan.id)
      end

      Repo.delete!(plan)

      assert %{current: 3, longest: 3} = Progress.streak(scope, base)
    end

    test "tempo entries only give :none", %{scope: scope, base: base} do
      tempo_entry_row_fixture(scope, exercise: exercise_fixture(scope))

      view = Progress.streak(scope, base)

      assert %{state: :none, current: 0, longest: 0, last_run: 0} = view
    end

    test "another user's sessions are never counted", %{scope: scope, base: base} do
      weekly(scope_fixture(), Date.add(@monday, -21), 4)

      assert %{state: :none, longest: 0} = Progress.streak(scope, base)
    end

    test "a session in a later week is ignored", %{scope: scope, base: base} do
      session(scope, Date.add(@monday, 7))
      session(scope, Date.add(@monday, 14))

      assert %{state: :none, current: 0, longest: 0} = Progress.streak(scope, base)
    end

    test "an ended streak keeps the last run and the longest", %{scope: scope, base: base} do
      weekly(scope, Date.add(@monday, -7 * 9), 4)

      assert %{state: :ended, current: 0, longest: 4, last_run: 4} = Progress.streak(scope, base)
    end
  end

  describe "streak_snapshot/2" do
    test "computes for the Monday of the device date", %{scope: scope} do
      weekly(scope, Date.add(@monday, -28), 4)
      session(scope, Date.add(@monday, 2))
      session(scope, @monday)

      assert Progress.streak_snapshot(scope, @today) == %{
               week: "2026-12-07",
               practiced: [1, 3],
               run_before: 4,
               longest: 5,
               last_run: 5,
               ever: true
             }
    end

    test "a user with no session", %{scope: scope} do
      assert Progress.streak_snapshot(scope, @today) == %{
               week: "2026-12-07",
               practiced: [],
               run_before: 0,
               longest: 0,
               last_run: 0,
               ever: false
             }
    end

    test "a session in a later week than the date is ignored", %{scope: scope} do
      session(scope, Date.add(@monday, 8))

      assert %{ever: false, practiced: [], longest: 0} =
               Progress.streak_snapshot(scope, @today)
    end

    test "the week boundary follows the given date: Sunday belongs to the previous Monday", %{
      scope: scope
    } do
      session(scope, Date.add(@monday, -1))

      assert %{week: "2026-11-30", practiced: [7], ever: true} =
               Progress.streak_snapshot(scope, Date.add(@monday, -1))
    end
  end

  describe "weeks and time zones (US3)" do
    test "a session received on Monday with Sunday's date counts for Sunday's week", %{
      scope: scope,
      base: base
    } do
      sunday = Date.add(@monday, -1)
      received = DateTime.new!(@monday, ~T[08:30:00.000000], "Etc/UTC")
      completed_session_fixture(scope, sunday, 10, inserted_at: received)
      weekly(scope, Date.add(@monday, -21), 2)

      # The run is the two weeks of 11-16 and 11-23 plus Sunday's week (11-30); this week is empty.
      assert %{state: :pending, current: 3, longest: 3} = Progress.streak(scope, base)

      assert %{week: "2026-12-07", practiced: [], run_before: 3, ever: true} =
               Progress.streak_snapshot(scope, @today)

      # Sent on Monday, the snapshot taken on that Monday already has Sunday behind it.
      assert %{week: "2026-12-07", run_before: 3} = Progress.streak_snapshot(scope, @monday)
    end

    test "the Progress zone falls back to America/Sao_Paulo", %{scope: scope} do
      base = Progress.resolve_week(scope, nil, nil)

      assert base.zone == "America/Sao_Paulo"
      assert Date.day_of_week(base.monday) == 1
      assert Date.diff(base.sunday, base.monday) == 6
      assert Date.compare(base.today, base.monday) != :lt
      assert Date.compare(base.today, base.sunday) != :gt

      weekly(scope, Date.add(base.monday, -14), 3)

      assert %{state: :running, current: 3, longest: 3} = Progress.streak(scope, base)
    end

    test "an unknown zone falls back too and keeps the device date's week", %{scope: scope} do
      base = Progress.resolve_week(scope, "Mars/Olympus", Date.to_iso8601(Date.utc_today()))

      assert base.zone == "America/Sao_Paulo"
      assert base.monday == Date.beginning_of_week(Date.utc_today(), :monday)
    end

    test "weeks across the DST changes of several zones stay consecutive", %{
      scope: scope,
      base: base
    } do
      # 40 weekly sessions from 2026-03-02 cross the US spring forward (03-08), the EU fall back
      # (10-25) and the US fall back (11-01).
      weekly(scope, ~D[2026-03-02], 40)

      for zone <- ["America/New_York", "Europe/Lisbon", "America/Sao_Paulo", "Asia/Kolkata"] do
        assert %{state: :pending, current: 40, longest: 40} =
                 Progress.streak(scope, %{base | zone: zone})
      end
    end

    test "a 53-week year and the year turn keep one run", %{scope: scope} do
      # 2026 has 53 ISO weeks: weekly from 12-14 through 2027-01-04, then an empty week.
      weekly(scope, ~D[2026-12-14], 4)
      base = base_week(~D[2027-01-12])

      assert %{state: :pending, current: 4, longest: 4} = Progress.streak(scope, base)
    end

    test "weekend-only practice keeps the run: Sunday then Saturday of the next week", %{
      scope: scope,
      base: base
    } do
      for n <- 1..6 do
        session(scope, Date.add(@monday, -7 * n + 5))
        session(scope, Date.add(@monday, -7 * n + 6))
      end

      assert %{current: 6, longest: 6} = Progress.streak(scope, base)
    end
  end
end
