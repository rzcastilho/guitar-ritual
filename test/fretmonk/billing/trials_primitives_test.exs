defmodule Fretmonk.Billing.TrialsPrimitivesTest do
  use Fretmonk.DataCase, async: true

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures
  import Fretmonk.SubscriptionFixtures
  import Fretmonk.TrialFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing.{Trial, Trials}

  @now ~U[2027-03-10 12:00:00Z]
  @day 86_400

  defp scope_for(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}
  defp trial_of(user), do: Repo.get(Trial, user.id)

  describe "get/1" do
    test "returns the account's own trial" do
      user = user_fixture()
      other = user_fixture()
      trial = trial_fixture(user)
      trial_fixture(other)

      assert %Trial{user_id: id} = Trials.get(scope_for(user))
      assert id == trial.user_id
    end

    test "is nil without a trial or without a scope" do
      assert Trials.get(scope_for(user_fixture())) == nil
      assert Trials.get(nil) == nil
    end
  end

  describe "grant_missing/1" do
    test "gives a running trial of the configured length at the opening instant" do
      user = user_fixture()

      assert Trials.grant_missing(now: @now) >= 1

      assert %Trial{
               origin: :at_opening,
               state: :running,
               starts_at: @now,
               ends_at: ends_at,
               remaining_seconds: nil,
               converted_at: nil,
               announced_at: nil
             } = trial_of(user)

      assert DateTime.diff(ends_at, @now) == 14 * @day
    end

    test "skips an account that already has a trial and changes nothing on a second run" do
      kept = user_fixture()
      fresh = user_fixture()
      started = DateTime.add(@now, -5 * @day)
      trial_fixture(kept, state: :ended, starts_at: started, origin: :at_sign_up)

      assert Trials.grant_missing(now: @now) >= 1
      assert Trials.grant_missing(now: DateTime.add(@now, 3600)) == 0

      assert %Trial{state: :ended, starts_at: ^started, origin: :at_sign_up} = trial_of(kept)
      assert %Trial{starts_at: @now} = trial_of(fresh)
    end

    test "skips accounts with billing history" do
      paid = user_fixture()
      pix_period!(paid, DateTime.add(@now, -1, :day))

      subscribed = user_fixture()
      subscribe!(subscribed)

      with_payment = user_fixture()
      payment_fixture(subscribe!(with_payment), %{})
      Repo.delete_all(from t in Trial, where: t.user_id == ^with_payment.id)

      Trials.grant_missing(now: @now)

      assert trial_of(paid) == nil
      assert trial_of(subscribed) == nil
      assert trial_of(with_payment) == nil
    end

    test "an account that never paid but has a cancelled Pro history is skipped too" do
      user = user_fixture()
      ended_account!(user)

      Trials.grant_missing(now: @now)

      assert trial_of(user) == nil
    end

    test "at sign-up origin starts at the account's creation instant" do
      user = user_fixture()
      created = DateTime.add(@now, -2 * @day)

      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
        set: [inserted_at: created]
      )

      Trials.grant_missing(origin: :at_sign_up, now: @now)

      assert %Trial{origin: :at_sign_up, starts_at: ^created, ends_at: ends_at} = trial_of(user)
      assert DateTime.diff(ends_at, created) == 14 * @day
    end

    test "since limits the accounts considered" do
      old = user_fixture()
      recent = user_fixture()

      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^old.id),
        set: [inserted_at: DateTime.add(@now, -9 * @day)]
      )

      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^recent.id),
        set: [inserted_at: DateTime.add(@now, -1 * @day)]
      )

      Trials.grant_missing(origin: :at_sign_up, now: @now, since: DateTime.add(@now, -3 * @day))

      assert trial_of(old) == nil
      assert %Trial{} = trial_of(recent)
    end
  end

  describe "days_left/2" do
    test "rounds up to whole days" do
      assert Trials.days_left(DateTime.add(@now, 14 * @day), @now) == 14
      assert Trials.days_left(DateTime.add(@now, 14 * @day - 1), @now) == 14
      assert Trials.days_left(DateTime.add(@now, 9 * @day), @now) == 9
      assert Trials.days_left(DateTime.add(@now, 8 * @day + 1), @now) == 9
      assert Trials.days_left(DateTime.add(@now, 1), @now) == 1
    end

    test "is 0 at and after the end" do
      assert Trials.days_left(@now, @now) == 0
      assert Trials.days_left(DateTime.add(@now, -3 * @day), @now) == 0
    end

    test "takes a trial" do
      user = user_fixture()
      trial = trial_fixture(user, starts_at: DateTime.add(@now, -5 * @day))

      assert Trials.days_left(trial, @now) == 9
    end
  end
end
