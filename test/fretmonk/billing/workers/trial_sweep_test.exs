defmodule Fretmonk.Billing.Workers.TrialSweepTest do
  # Switches the sales state, a singleton row, so it cannot run beside other tests.
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Ecto.Query, only: [from: 2]
  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures
  import Fretmonk.LaunchHelpers, only: [enqueued_count: 2]
  import Fretmonk.TrialFixtures

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{ProEntitlement, Sales, Trial}
  alias Fretmonk.Billing.Workers.{DeliverTrialEmail, TrialSweep}

  @now ~U[2027-03-10 12:00:00Z]
  @day 86_400

  setup do
    Sales.put(true, "test")
    %{user: free!(user_fixture())}
  end

  defp at(offset_s), do: DateTime.add(@now, offset_s, :second)

  defp trial(user, ends_in_s, attrs \\ []) do
    trial_fixture(
      user,
      Keyword.merge(
        [state: :running, starts_at: at(ends_in_s - 14 * @day), ends_at: at(ends_in_s)],
        attrs
      )
    )
  end

  defp sweep(now \\ @now), do: perform_job(TrialSweep, %{"now" => DateTime.to_iso8601(now)})

  defp ending_jobs(user),
    do: enqueued_count(DeliverTrialEmail, %{user_id: user.id, kind: "ending_soon"})

  describe "ending email" do
    test "fires once, at 72 hours before the end and not before", %{user: user} do
      trial(user, 72 * 3600 + 1)
      assert :ok = sweep()
      assert ending_jobs(user) == 0
      assert %Trial{ending_email_at: nil, ending_email_state: nil} = Repo.get!(Trial, user.id)

      assert :ok = sweep(at(1))
      assert ending_jobs(user) == 1

      assert %Trial{ending_email_at: marked, ending_email_state: :pending} =
               Repo.get!(Trial, user.id)

      assert marked == at(1)

      # Swept again, and a minute later: the same single job.
      assert :ok = sweep(at(1))
      assert :ok = sweep(at(61))
      assert ending_jobs(user) == 1
    end

    test "fires at once for a trial reopened with under 72 hours left", %{user: user} do
      trial(user, 5 * 3600)
      assert :ok = sweep()
      assert ending_jobs(user) == 1
    end

    test "not for a converted, paused or ended trial, nor for a deleted account", %{user: user} do
      converted = free!(user_fixture())
      paused = free!(user_fixture())
      gone = free!(user_fixture())
      trial(converted, 2 * 3600, state: :converted)
      trial(paused, 2 * 3600, state: :paused, remaining_seconds: 2 * 3600)
      trial(user, -3600, state: :ended)
      trial(gone, 2 * 3600)
      Repo.delete!(Repo.get!(User, gone.id))

      assert :ok = sweep()

      for skipped <- [converted, paused, user, gone], do: assert(ending_jobs(skipped) == 0)
    end

    test "nothing while sales are closed", %{user: user} do
      trial(user, 2 * 3600)
      Sales.put(false, "test")
      assert :ok = sweep()
      assert ending_jobs(user) == 0
    end
  end

  describe "the end" do
    test "a running trial becomes ended at ends_at and the account Free, nothing deleted", %{
      user: user
    } do
      user = Repo.update!(Ecto.Changeset.change(user, tier: :pro))
      trial(user, 0)
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))

      assert :ok = sweep()

      assert %Trial{state: :ended} = Repo.get!(Trial, user.id)
      assert %User{tier: :free} = Repo.get!(User, user.id)
      assert_received {:tier_changed, :free}
    end

    test "one second before the end nothing changes", %{user: user} do
      user = Repo.update!(Ecto.Changeset.change(user, tier: :pro))
      trial(user, 1)
      assert :ok = sweep()
      assert %Trial{state: :running} = Repo.get!(Trial, user.id)
      assert %User{tier: :pro} = Repo.get!(User, user.id)
    end

    test "an account whose paid period covers the end stays Pro", %{user: user} do
      user = Repo.update!(Ecto.Changeset.change(user, tier: :pro))
      trial(user, -60)
      Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: at(10 * @day), source: :pix})

      assert :ok = sweep()

      assert %Trial{state: :ended} = Repo.get!(Trial, user.id)
      assert %User{tier: :pro} = Repo.get!(User, user.id)
    end

    test "a converted trial is left alone and the sweep is idempotent", %{user: user} do
      trial(user, -60, state: :converted)
      assert :ok = sweep()
      assert %Trial{state: :converted} = Repo.get!(Trial, user.id)

      other = free!(user_fixture())
      trial(other, -60)
      assert :ok = sweep()
      assert :ok = sweep()
      assert %Trial{state: :ended} = Repo.get!(Trial, other.id)
      assert %User{tier: :free} = Repo.get!(User, other.id)
    end

    test "nothing runs while sales are closed", %{user: user} do
      trial(user, -60)
      Sales.put(false, "test")
      assert :ok = sweep()
      assert %Trial{state: :running} = Repo.get!(Trial, user.id)
    end
  end

  describe "after a payment converted the trial" do
    defp pay!(user) do
      purchase = purchase_fixture(user)

      :ok =
        purchase
        |> invoice_paid(period_start: DateTime.to_unix(@now))
        |> reduced()
        |> Billing.apply_event()
    end

    test "no ending email goes out and the account stays Pro on the original end date", %{
      user: user
    } do
      trial(user, 2 * 3600)
      pay!(user)
      assert %Trial{state: :converted} = Repo.get!(Trial, user.id)

      assert :ok = sweep()
      assert ending_jobs(user) == 0
      assert :ok = sweep(at(2 * 3600 + 1))

      assert %Trial{state: :converted, ending_email_at: nil} = Repo.get!(Trial, user.id)
      assert %User{tier: :pro} = Repo.get!(User, user.id)
      assert ending_jobs(user) == 0
    end
  end

  describe "grant missing" do
    test "an account created while open but missed gets a trial", %{user: user} do
      Repo.delete_all(from t in Trial, where: t.user_id == ^user.id)
      assert Repo.get(Trial, user.id) == nil

      assert :ok = sweep(DateTime.utc_now())

      assert %Trial{origin: :at_sign_up, state: :running} = Repo.get!(Trial, user.id)
    end
  end
end
