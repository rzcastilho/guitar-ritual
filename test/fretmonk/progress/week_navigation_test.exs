defmodule Fretmonk.Progress.WeekNavigationTest do
  use Fretmonk.DataCase, async: false

  alias Fretmonk.{Progress, Repo}

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.PracticeFixtures

  # The server only accepts a client "today" within a day of its own clock, so the base week
  # follows the real date; every other date below is relative to it.
  @today Date.utc_today()
  @base_monday Date.add(@today, 1 - Date.day_of_week(@today))
  @prev_monday Date.add(@base_monday, -14)

  setup do
    scope = scope_fixture()
    base = Progress.resolve_week(scope, "UTC", Date.to_iso8601(@today))
    %{scope: scope, base: base}
  end

  defp set_signup(scope, datetime) do
    Repo.query!("UPDATE users SET inserted_at = $2 WHERE id = $1", [
      Ecto.UUID.dump!(scope.user.id),
      datetime
    ])
  end

  describe "normalize_week/4" do
    setup %{base: base} do
      %{earliest: ~D[2026-09-28], base: base}
    end

    test "table", %{base: base, earliest: earliest} do
      assert base.monday == @base_monday

      for {param, expected} <- [
            {nil, {@base_monday, true, :visible}},
            {Date.to_iso8601(@prev_monday), {@prev_monday, true, :visible}},
            {Date.to_iso8601(@base_monday), {@base_monday, false, :visible}},
            {Date.to_iso8601(Date.add(@prev_monday, 3)), {@prev_monday, false, :visible}},
            {Date.to_iso8601(Date.add(@base_monday, 90)), {@base_monday, false, :visible}},
            {Date.to_iso8601(Date.add(@base_monday, 6)), {@base_monday, false, :visible}},
            {"2020-01-06", {earliest, false, :visible}},
            {"2026-09-28", {earliest, true, :visible}},
            {"nope", {@base_monday, false, :visible}},
            {"2026-13-01", {@base_monday, false, :visible}},
            {"", {@base_monday, false, :visible}}
          ] do
        assert Progress.normalize_week(param, base, earliest, nil) == expected,
               "param #{inspect(param)}"
      end
    end
  end

  describe "week_for/2" do
    test "current week keeps today_weekday", %{base: base} do
      week = Progress.week_for(base, @base_monday)
      assert week == base
      assert week.current?
      assert week.today_weekday == Date.day_of_week(@today)
    end

    test "past week has no today_weekday", %{base: base} do
      week = Progress.week_for(base, @prev_monday)
      prev_monday = @prev_monday
      prev_sunday = Date.add(@prev_monday, 6)

      assert %{
               monday: ^prev_monday,
               sunday: ^prev_sunday,
               current?: false,
               today_weekday: nil,
               zone: "UTC",
               today: @today
             } = week
    end
  end

  describe "earliest_monday/2" do
    test "sign-up only", %{scope: scope, base: base} do
      set_signup(scope, ~U[2026-10-14 12:00:00Z])
      assert Progress.earliest_monday(scope, base) == ~D[2026-10-12]
    end

    test "older session wins", %{scope: scope, base: base} do
      set_signup(scope, ~U[2026-10-14 12:00:00Z])
      completed_session_fixture(scope, ~D[2026-09-30], 20)
      assert Progress.earliest_monday(scope, base) == ~D[2026-09-28]
    end

    test "older tempo entry wins", %{scope: scope, base: base} do
      set_signup(scope, ~U[2026-10-14 12:00:00Z])
      tempo_entry_row_fixture(scope, logged_at: ~U[2026-08-05 10:00:00.000000Z])
      assert Progress.earliest_monday(scope, base) == ~D[2026-08-03]
    end

    test "a deleted older tempo entry is ignored", %{scope: scope, base: base} do
      set_signup(scope, ~U[2026-10-14 12:00:00Z])

      tempo_entry_row_fixture(scope,
        logged_at: ~U[2026-08-05 10:00:00.000000Z],
        deleted_at: ~U[2026-08-06 10:00:00.000000Z]
      )

      assert Progress.earliest_monday(scope, base) == ~D[2026-10-12]
    end

    test "never later than the base Monday", %{scope: scope, base: base} do
      set_signup(scope, DateTime.new!(@today, ~T[12:00:00], "Etc/UTC"))
      assert Progress.earliest_monday(scope, base) == @base_monday
    end

    test "sign-up instant is converted to the device zone", %{scope: scope} do
      # 2026-10-12 23:30 UTC is already Tuesday 2026-10-13 in Tokyo.
      set_signup(scope, ~U[2026-10-11 23:30:00Z])
      tokyo = Progress.resolve_week(scope, "Asia/Tokyo", "2026-12-11")
      utc = Progress.resolve_week(scope, "UTC", "2026-12-11")
      assert Progress.earliest_monday(scope, tokyo) == ~D[2026-10-12]
      assert Progress.earliest_monday(scope, utc) == ~D[2026-10-05]
    end
  end

  describe "retention (FR-011)" do
    test "the configured cron workers leave sessions and tempo entries untouched", %{
      scope: scope
    } do
      exercise = Fretmonk.ExercisesFixtures.exercise_fixture(scope)

      completed_session_fixture(scope, ~D[2026-01-06], 30,
        inserted_at: ~U[2026-01-06 10:00:00.000000Z]
      )

      tempo_entry_row_fixture(scope,
        exercise: exercise,
        logged_at: ~U[2026-01-06 10:00:00.000000Z]
      )

      counts = fn ->
        for table <- ["practice_sessions", "practice_tempo_entries"] do
          %{rows: [[n]]} = Repo.query!("SELECT count(*) FROM #{table}")
          n
        end
      end

      before = counts.()

      # The crontab in config/config.exs (test config overrides the plugin list)
      workers = [
        Fretmonk.Accounts.Workers.PruneSessions,
        Fretmonk.Plans.Workers.PruneChanges,
        Fretmonk.Practice.Workers.PruneDayStates
      ]

      for worker <- workers, do: assert(:ok = worker.perform(%Oban.Job{}))

      assert counts.() == before
    end
  end
end
