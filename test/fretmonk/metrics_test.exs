defmodule Fretmonk.MetricsTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 1]
  import Fretmonk.PracticeFixtures, only: [tempo_entry_row_fixture: 2]
  import Fretmonk.TrialFixtures, only: [trial_fixture: 2]

  alias Fretmonk.Billing.ProEntitlement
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

  describe "tiers" do
    @day 86_400

    defp account!(tier) do
      user = user_fixture()
      user |> Ecto.Changeset.change(tier: tier) |> Repo.update!()
    end

    defp on_trial!(opts \\ []) do
      user = account!(:pro)
      trial_fixture(user, Keyword.merge([state: :running], opts))
      user
    end

    defp paid!(user, paid_until) do
      Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :card})
    end

    # A trial whose 14 days ended `days_ago` days ago, in `state`.
    defp finished!(state, days_ago, origin \\ :at_sign_up) do
      user = account!(if(state == :converted, do: :pro, else: :free))
      now = DateTime.utc_now(:second)
      ends_at = DateTime.add(now, -days_ago * @day, :second)

      trial_fixture(user,
        state: state,
        origin: origin,
        starts_at: DateTime.add(ends_at, -14 * @day, :second),
        ends_at: ends_at
      )

      user
    end

    defp tiers, do: Metrics.signals(@today).tiers

    test "on trial, Free and subscribed accounts sum to the total" do
      for _ <- 1..4, do: on_trial!()
      for _ <- 1..3, do: account!(:free)

      for _ <- 1..2 do
        user = account!(:pro)
        paid!(user, DateTime.add(DateTime.utc_now(:second), 10 * @day, :second))
      end

      assert %{on_trial: 4, free: 3, pro_subscribed: 2, pro_other: 0, total: 9} =
               tiers().accounts
    end

    test "pro_other counts accounts on Pro by neither a trial nor a paid period" do
      account!(:pro)
      expired = account!(:pro)
      paid!(expired, DateTime.add(DateTime.utc_now(:second), -@day, :second))
      account!(:free)

      assert %{on_trial: 0, free: 1, pro_subscribed: 0, pro_other: 2, total: 3} =
               tiers().accounts
    end

    test "a converted trial with a paid period counts as subscribed, not on trial" do
      user = account!(:pro)
      trial_fixture(user, state: :converted)
      paid!(user, DateTime.add(DateTime.utc_now(:second), 20 * @day, :second))

      assert %{on_trial: 0, pro_subscribed: 1, pro_other: 0, total: 1} = tiers().accounts
    end

    test "10 decided trials of which 3 converted give 30.0" do
      for _ <- 1..3, do: finished!(:converted, 2)
      for _ <- 1..7, do: finished!(:ended, 10)
      for _ <- 1..5, do: on_trial!()

      assert %{
               decided: 10,
               undecided: 5,
               converted: 3,
               conversion_share: share
             } = tiers().trials.all

      assert Decimal.equal?(share, Decimal.new("30.0"))
      assert Decimal.to_string(share) == "30.0"
    end

    test "no decided trials give no share, never 0.0" do
      on_trial!()
      finished!(:ended, 3)

      assert %{decided: 0, undecided: 2, converted: 0, conversion_share: nil} =
               tiers().trials.all

      assert %{decided: 0, undecided: 0, converted: 0, conversion_share: nil} =
               tiers().trials.at_opening
    end

    test "an ended trial is decided exactly 7 days after it ended" do
      finished!(:ended, 6)
      finished!(:ended, 8)
      paused = account!(:pro)
      trial_fixture(paused, state: :paused)

      assert %{decided: 1, undecided: 2} = tiers().trials.all
    end

    test "trials are split by origin" do
      finished!(:converted, 1, :at_opening)
      finished!(:ended, 9, :at_opening)
      finished!(:ended, 9, :at_opening)
      finished!(:ended, 9, :at_opening)
      finished!(:converted, 1, :at_sign_up)
      finished!(:ended, 9, :at_sign_up)
      on_trial!(origin: :at_sign_up)

      assert %{decided: 4, undecided: 0, converted: 1, conversion_share: opening} =
               tiers().trials.at_opening

      assert Decimal.to_string(opening) == "25.0"

      assert %{decided: 2, undecided: 1, converted: 1, conversion_share: sign_up} =
               tiers().trials.at_sign_up

      assert Decimal.to_string(sign_up) == "50.0"
      assert %{decided: 6, undecided: 1, converted: 2} = tiers().trials.all
    end

    test "only counts, no identifier, email or name" do
      user = on_trial!()

      refute inspect(tiers()) =~ user.id
      refute inspect(tiers()) =~ user.email

      assert tiers() |> Map.keys() |> Enum.sort() == [:accounts, :trials]
      assert tiers().trials |> Map.keys() |> Enum.sort() == [:all, :at_opening, :at_sign_up]
    end
  end
end
