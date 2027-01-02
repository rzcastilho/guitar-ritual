defmodule Fretmonk.Billing.TrialsTest do
  # Reads and writes the sales state, a singleton row, so it cannot run beside other tests.
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures
  import Fretmonk.TrialFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Payment, ProEntitlement, Sales, Tier, Trial, Trials}
  alias Fretmonk.Billing.Workers.DeliverPaymentConfirmation

  @now ~U[2027-03-10 12:00:00Z]
  @day 86_400

  defp scope_for(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}
  defp trial_of(user), do: Repo.get(Trial, user.id)

  describe "grant_at_sign_up!/2" do
    test "gives a running 14-day trial that starts at the creation instant" do
      Sales.put(true, "test")
      user = user_fixture()
      Repo.delete_all(Trial)

      assert :granted = Trials.grant_at_sign_up!(user, @now)

      trial = trial_of(user)
      assert trial.origin == :at_sign_up
      assert trial.state == :running
      assert trial.starts_at == @now
      assert trial.ends_at == DateTime.add(@now, 14 * @day, :second)
    end

    test "gives nothing while sales are closed" do
      Sales.put(false, "test")
      user = user_fixture()

      assert trial_of(user) == nil
      assert :closed = Trials.grant_at_sign_up!(user, @now)
      assert trial_of(user) == nil
    end

    test "never gives a second trial, and never moves the first" do
      Sales.put(true, "test")
      user = user_fixture()
      first = trial_of(user)
      assert %Trial{} = first

      assert :exists = Trials.grant_at_sign_up!(user, DateTime.add(@now, 5 * @day, :second))
      assert Repo.aggregate(Trial, :count, :user_id) == 1
      assert trial_of(user).starts_at == first.starts_at
    end

    test "a switch turned on without in-product cancelling still gives nothing" do
      Sales.put(true, "test")
      Application.put_env(:fretmonk, :cancel_in_product, false)
      on_exit(fn -> Application.put_env(:fretmonk, :cancel_in_product, true) end)

      user = free!(user_fixture())
      assert :closed = Trials.grant_at_sign_up!(user, @now)
    end
  end

  describe "menu_line/2" do
    setup do
      Sales.put(true, "test")
      user = user_fixture()
      Repo.delete_all(Trial)
      %{user: user}
    end

    defp running(user, started_days_ago) do
      starts_at = DateTime.add(@now, -started_days_ago * @day, :second)
      trial_fixture(user, state: :running, starts_at: starts_at)
    end

    test "shows 14 days on the first day, without the end date", %{user: user} do
      running(user, 0)
      assert %{days_left: 14, show_end_date?: false} = Trials.menu_line(scope_for(user), @now)
    end

    test "counts down: 9 days after 5 days", %{user: user} do
      running(user, 5)
      assert %{days_left: 9, show_end_date?: false} = Trials.menu_line(scope_for(user), @now)
    end

    test "shows the end date in the last 3 days and 1 on the last day", %{user: user} do
      trial = running(user, 11)
      assert %{days_left: 3, show_end_date?: true} = Trials.menu_line(scope_for(user), @now)

      Repo.update_all(Trial, set: [ends_at: DateTime.add(@now, 3600, :second)])
      line = Trials.menu_line(scope_for(user), @now)
      assert %{days_left: 1, show_end_date?: true} = line
      assert line.ends_at == DateTime.add(@now, 3600, :second)
      assert trial.user_id == user.id
    end

    test "is nil unless the trial is running", %{user: user} do
      running(user, 0)
      Repo.update_all(Trial, set: [state: :ended])
      assert Trials.menu_line(scope_for(user), @now) == nil
    end

    test "is nil while sales are closed", %{user: user} do
      running(user, 0)
      Sales.put(false, "test")
      assert Trials.menu_line(scope_for(user), @now) == nil
    end

    test "is nil without a trial or a scope", %{user: user} do
      assert Trials.menu_line(scope_for(user), @now) == nil
      assert Trials.menu_line(nil, @now) == nil
    end
  end

  describe "plans_note/1" do
    test "gives the end date for a running trial only" do
      Sales.put(true, "test")
      user = user_fixture()
      Repo.delete_all(Trial)
      assert Trials.plans_note(scope_for(user)) == nil

      trial = trial_fixture(user, state: :running, starts_at: @now)
      assert Trials.plans_note(scope_for(user)) == %{ends_at: trial.ends_at}

      Repo.update_all(Trial, set: [state: :ended])
      assert Trials.plans_note(scope_for(user)) == nil
    end

    test "is nil while sales are closed" do
      user = user_fixture()
      trial_fixture(user, state: :running, starts_at: @now)
      Sales.put(false, "test")
      assert Trials.plans_note(scope_for(user)) == nil
    end
  end

  describe "record_payment!/2" do
    setup do
      Sales.put(true, "test")
      %{user: free!(user_fixture())}
    end

    test "a running trial becomes converted at the payment instant", %{user: user} do
      trial_fixture(user, state: :running, starts_at: DateTime.add(@now, -5 * @day, :second))

      assert :converted = Trials.record_payment!(user.id, @now)

      assert %Trial{state: :converted, converted_at: @now} = trial_of(user)
    end

    test "an ended trial converts up to the end of the conversion window, and not after", %{
      user: user
    } do
      ends_at = DateTime.add(@now, -60, :second)
      trial_fixture(user, state: :ended, starts_at: DateTime.add(ends_at, -14 * @day, :second))
      window_end = DateTime.add(ends_at, 7 * @day, :second)

      assert :unchanged = Trials.record_payment!(user.id, DateTime.add(window_end, 1, :second))
      assert %Trial{state: :ended, converted_at: nil} = trial_of(user)

      assert :converted = Trials.record_payment!(user.id, window_end)
      assert %Trial{state: :converted, converted_at: ^window_end} = trial_of(user)
    end

    test "a converted, paused or missing trial is left as it is", %{user: user} do
      assert :unchanged = Trials.record_payment!(user.id, @now)
      assert trial_of(user) == nil

      trial_fixture(user, state: :paused, starts_at: @now)
      assert :unchanged = Trials.record_payment!(user.id, @now)
      assert %Trial{state: :paused, converted_at: nil} = trial_of(user)

      later = DateTime.add(@now, @day, :second)
      trial_fixture(user, state: :converted, starts_at: @now, converted_at: @now)
      assert :unchanged = Trials.record_payment!(user.id, later)
      assert %Trial{state: :converted, converted_at: @now} = trial_of(user)
    end

    test "an applied payment converts the trial in its own transaction, adding no days", %{
      user: user
    } do
      paid_at = DateTime.to_unix(@now)

      trial =
        trial_fixture(user, state: :running, starts_at: DateTime.add(@now, -5 * @day, :second))

      purchase = purchase_fixture(user)
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))

      assert :ok =
               purchase
               |> invoice_paid(period_start: paid_at)
               |> reduced()
               |> Billing.apply_event()

      assert %Trial{state: :converted, converted_at: @now} = trial_of(user)
      assert [%Payment{paid_at: @now}] = Repo.all(Payment)

      # The trial's remaining days are not added: Pro runs to the paid period's own end.
      paid_until = DateTime.add(@now, 30 * @day, :second)
      assert %ProEntitlement{paid_until: ^paid_until} = Repo.get!(ProEntitlement, user.id)

      # The one confirmation is 070's; the trial sends no email of its own.
      assert [_one] = all_enqueued(worker: DeliverPaymentConfirmation)
      assert [] = all_enqueued(worker: Fretmonk.Billing.Workers.DeliverTrialEmail)

      assert_received {:tier_changed, :pro}

      # Pro holds past the original trial end and to the period's end, then stops.
      after_trial_end = DateTime.add(trial.ends_at, 60, :second)
      assert Tier.desired(user.id, after_trial_end) == :pro
      assert Tier.desired(user.id, DateTime.add(paid_until, 1, :second)) == :free
    end

    test "a payment for a tier already Pro by the trial still tells the open pages", %{user: user} do
      trial_fixture(user, state: :running, starts_at: DateTime.add(@now, -5 * @day, :second))
      user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
      purchase = purchase_fixture(user)
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))

      assert :ok =
               purchase
               |> invoice_paid(period_start: DateTime.to_unix(@now))
               |> reduced()
               |> Billing.apply_event()

      assert_received {:tier_changed, :pro}
      assert Trials.menu_line(scope_for(user), @now) == nil
      assert Trials.plans_note(scope_for(user)) == nil
    end
  end

  describe "export/1 (US5)" do
    setup do
      Sales.put(false, "test")
      %{user: user_fixture()}
    end

    test "nil without a trial", %{user: user} do
      Repo.delete_all(from t in Trial, where: t.user_id == ^user.id)
      assert Trials.export(user) == nil
    end

    test "the origin, the dates, the state word and the conversion instant only", %{user: user} do
      starts_at = DateTime.add(@now, -5 * @day, :second)
      converted_at = DateTime.add(@now, -1 * @day, :second)

      trial_fixture(user,
        state: :converted,
        origin: :at_opening,
        starts_at: starts_at,
        converted_at: converted_at,
        announced_at: starts_at,
        announcement_email_state: :sent,
        notice_dismissed_at: starts_at,
        ending_email_at: starts_at,
        ending_email_state: :sent
      )

      assert %{
               origin: :at_opening,
               starts_at: ^starts_at,
               ends_at: ends_at,
               state: :converted,
               converted_at: ^converted_at
             } = export = Trials.export(user)

      assert ends_at == DateTime.add(starts_at, 14 * @day, :second)

      assert export |> Map.keys() |> Enum.sort() ==
               ~w(converted_at ends_at origin starts_at state)a
    end

    test "converted_at is nil for a trial that did not convert", %{user: user} do
      trial_fixture(user, state: :running)
      assert %{state: :running, converted_at: nil} = Trials.export(user)
    end
  end
end
