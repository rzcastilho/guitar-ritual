defmodule Fretmonk.MetricsTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 1]
  import Fretmonk.PracticeFixtures, only: [tempo_entry_row_fixture: 2]

  alias Fretmonk.Metrics
  alias Fretmonk.Metrics.UsageEvent
  alias Fretmonk.Repo

  @today ~D[2026-12-11]

  defp event!(account_id, type, date) do
    Repo.insert_all(UsageEvent, [
      %{id: Ecto.UUID.generate(), account_id: account_id, type: type, date: date}
    ])
  end

  defp account, do: Ecto.UUID.generate()

  describe "consistency" do
    test "12 Monday-Sunday weeks, newest first, with sessions per active user" do
      {a, b} = {account(), account()}

      for {id, date} <- [
            {a, ~D[2026-12-07]},
            {a, ~D[2026-12-09]},
            {b, ~D[2026-12-11]},
            {a, ~D[2026-11-30]},
            {a, ~D[2026-09-21]},
            {a, ~D[2026-09-20]}
          ] do
        event!(id, :session_completed, date)
      end

      event!(a, :tempo_logged, ~D[2026-12-08])

      weeks = Metrics.signals(@today).consistency.weeks

      assert length(weeks) == 12
      assert hd(weeks).week_start == ~D[2026-12-07]
      assert List.last(weeks).week_start == ~D[2026-09-21]

      assert %{sessions: 3, active_users: 2} = hd(weeks)
      assert Decimal.equal?(hd(weeks).sessions_per_active_user, "1.5")

      assert %{sessions: 1, active_users: 1} = Enum.at(weeks, 1)
      assert %{sessions: 1, active_users: 1} = List.last(weeks)
    end

    test "an empty week has zeros and no ratio" do
      [week | _] = Metrics.signals(@today).consistency.weeks

      assert %{sessions: 0, active_users: 0, sessions_per_active_user: nil} = week
    end
  end

  describe "tempo progress" do
    defp entries!(user, bpms, opts \\ []) do
      scope = scope_fixture(user)
      exercise = if Keyword.get(opts, :exercise, true), do: exercise_fixture(scope)
      base = ~U[2026-12-01 10:00:00.000000Z]

      for {bpm, i} <- Enum.with_index(bpms) do
        tempo_entry_row_fixture(scope,
          exercise: exercise,
          exercise_name: "Free text",
          bpm: bpm,
          logged_at: DateTime.add(base, i, :hour),
          deleted_at: if(Keyword.get(opts, :delete_last) && i == length(bpms) - 1, do: base)
        )
      end

      :ok
    end

    test "no pairs gives nil figures" do
      assert %{pairs: 0, mean_percent: nil, median_percent: nil} =
               Metrics.signals(@today).tempo_progress
    end

    test "60 to 90 BPM at target 120 is 25.0 percent" do
      entries!(user_fixture(), [60, 75, 90])

      assert %{pairs: 1} = progress = Metrics.signals(@today).tempo_progress
      assert Decimal.equal?(progress.mean_percent, "25.0")
      assert Decimal.equal?(progress.median_percent, "25.0")
    end

    test "negative progress counts; mean and median over several pairs" do
      entries!(user_fixture(), [60, 90])
      entries!(user_fixture(), [60, 90])
      entries!(user_fixture(), [100, 80])

      assert %{pairs: 3} = progress = Metrics.signals(@today).tempo_progress
      assert Decimal.equal?(progress.mean_percent, "11.1")
      assert Decimal.equal?(progress.median_percent, "25.0")
    end

    test "single entries, deleted entries and entries without an exercise are excluded" do
      entries!(user_fixture(), [60])
      entries!(user_fixture(), [60, 120], delete_last: true)
      entries!(user_fixture(), [60, 120], exercise: false)

      assert %{pairs: 0} = Metrics.signals(@today).tempo_progress
    end
  end

  describe "retention" do
    defp cohort(signals, month), do: Enum.find(signals.retention.cohorts, &(&1.month == month))

    test "window is days 30 to 37 after sign-up, inclusive" do
      {a, b, c, d} = {account(), account(), account(), account()}

      for id <- [a, b, c], do: event!(id, :account_created, ~D[2026-10-01])
      event!(d, :account_created, ~D[2026-12-05])

      event!(a, :session_completed, ~D[2026-11-07])
      event!(b, :session_completed, ~D[2026-11-08])
      event!(c, :session_completed, ~D[2026-10-30])

      signals = Metrics.signals(@today)

      assert length(signals.retention.cohorts) == 12

      assert %{cohort_size: 3, matured: 3, retained: 1} =
               october = cohort(signals, ~D[2026-10-01])

      assert Decimal.equal?(october.retention_percent, "33.3")

      assert %{cohort_size: 1, matured: 0, retained: 0, retention_percent: nil} =
               cohort(signals, ~D[2026-12-01])
    end

    test "a member matures once signup + 37 is before today" do
      event!(account(), :account_created, ~D[2026-10-01])

      assert %{matured: 0} = cohort(Metrics.signals(~D[2026-11-07]), ~D[2026-10-01])
      assert %{matured: 1} = cohort(Metrics.signals(~D[2026-11-08]), ~D[2026-10-01])
    end
  end

  describe "growth" do
    test "12 months newest first, zeros kept, only account_created counts" do
      event!(account(), :account_created, ~D[2026-12-01])
      event!(account(), :account_created, ~D[2026-12-31])
      event!(account(), :account_created, ~D[2026-01-15])
      event!(account(), :account_created, ~D[2025-12-31])
      event!(account(), :session_completed, ~D[2026-12-02])

      months = Metrics.signals(@today).growth.months

      assert length(months) == 12
      assert hd(months) == %{month: ~D[2026-12-01], accounts: 2}
      assert Enum.at(months, 1) == %{month: ~D[2026-11-01], accounts: 0}
      assert List.last(months) == %{month: ~D[2026-01-01], accounts: 1}
    end
  end

  test "as_of defaults to the UTC date" do
    assert Metrics.signals().as_of == DateTime.to_date(Fretmonk.Clock.utc_now())
  end
end
