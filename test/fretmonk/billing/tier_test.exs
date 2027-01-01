defmodule Fretmonk.Billing.TierTest do
  # Switches the sales state, a singleton row, so it cannot run beside other tests.
  use Fretmonk.DataCase, async: false

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures
  import Fretmonk.SubscriptionFixtures
  import Fretmonk.TrialFixtures

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{ProEntitlement, Sales, Tier}

  @now ~U[2027-03-10 12:00:00Z]

  setup do
    Sales.put(true, "test")
    %{user: free!(user_fixture())}
  end

  defp at(offset_s), do: DateTime.add(@now, offset_s, :second)
  defp day(n), do: n * 86_400

  defp trial(user, state, ends_in_s, attrs \\ []) do
    ends_at = at(ends_in_s)

    trial_fixture(
      user,
      Keyword.merge([state: state, starts_at: at(ends_in_s - day(14)), ends_at: ends_at], attrs)
    )
  end

  defp paid_until!(user, paid_until) do
    Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix})
  end

  describe "desired/2" do
    test "an account with nothing is Free while sales are open", %{user: user} do
      assert Tier.desired(user.id, @now) == :free
    end

    test "is Pro for everyone while sales are closed", %{user: user} do
      Sales.put(false, "test")

      assert Tier.desired(user.id, @now) == :pro

      trial(user, :ended, -day(1))
      assert Tier.desired(user.id, @now) == :pro
    end

    test "a running trial not yet ended is Pro", %{user: user} do
      trial(user, :running, day(3))
      assert Tier.desired(user.id, @now) == :pro
    end

    test "a converted trial not yet ended is Pro, so paying early never costs trial days", %{
      user: user
    } do
      trial(user, :converted, day(3))
      assert Tier.desired(user.id, @now) == :pro
    end

    test "a running trial whose end has passed is Free until the sweep marks it ended", %{
      user: user
    } do
      trial(user, :running, -1)
      assert Tier.desired(user.id, @now) == :free
    end

    test "a trial ends at its last instant with no gap at equal instants", %{user: user} do
      trial(user, :running, 0)
      assert Tier.desired(user.id, @now) == :free
      assert Tier.desired(user.id, at(-1)) == :pro
    end

    test "an ended or paused trial gives nothing by itself", %{user: user} do
      trial(user, :ended, day(3))
      assert Tier.desired(user.id, @now) == :free

      other = free!(user_fixture())
      trial(other, :paused, day(3), remaining_seconds: day(3))
      assert Tier.desired(other.id, @now) == :free
    end

    test "a paid period covering now is Pro", %{user: user} do
      paid_until!(user, at(day(2)))
      assert Tier.desired(user.id, @now) == :pro
    end

    test "a paid period that ended is Free", %{user: user} do
      paid_until!(user, at(-1))
      assert Tier.desired(user.id, @now) == :free
    end

    test "an open renewal grace covering now is Pro", %{user: user} do
      grace_open_account!(user, due_at: at(-day(1)))
      assert Tier.desired(user.id, @now) == :pro
    end

    test "an active subscription covering now is Pro", %{user: user} do
      subscribe!(user, period_end: at(day(5)))
      assert Tier.desired(user.id, @now) == :pro
    end

    test "the latest of trial end, paid end and grace end wins", %{user: user} do
      trial(user, :running, day(2))
      paid_until!(user, at(day(5)))

      assert Tier.desired(user.id, at(day(1))) == :pro
      assert Tier.desired(user.id, at(day(3))) == :pro
      assert Tier.desired(user.id, at(day(5))) == :free

      other = free!(user_fixture())
      trial(other, :running, day(5))
      paid_until!(other, at(day(2)))

      assert Tier.desired(other.id, at(day(3))) == :pro
      assert Tier.desired(other.id, at(day(5))) == :free
    end

    test "a trial ending inside a renewal grace leaves the grace in charge", %{user: user} do
      {_subscription, grace} = grace_open_account!(user, due_at: at(-day(1)))
      trial(user, :running, day(1))

      assert DateTime.compare(grace.grace_ends_at, at(day(1))) == :gt
      assert Tier.desired(user.id, at(day(2))) == :pro
      assert Tier.desired(user.id, grace.grace_ends_at) == :free
    end
  end

  describe "apply!/2" do
    test "writes Free and broadcasts after the commit when the tier changes", %{user: user} do
      user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))

      assert Tier.apply!(user.id, @now) == :free

      assert Repo.get!(User, user.id).tier == :free
      assert_receive {:tier_changed, :free}
    end

    test "writes Pro and broadcasts it", %{user: user} do
      trial(user, :running, day(3))
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))

      assert Tier.apply!(user.id, @now) == :pro

      assert Repo.get!(User, user.id).tier == :pro
      assert_receive {:tier_changed, :pro}
    end

    test "writes nothing and broadcasts nothing when the tier already is the desired one", %{
      user: user
    } do
      before = Repo.get!(User, user.id)
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))

      assert Tier.apply!(user.id, @now) == :free

      assert Repo.get!(User, user.id).updated_at == before.updated_at
      refute_receive {:tier_changed, _tier}
    end

    test "does nothing for an account that no longer exists" do
      assert Tier.apply!(Ecto.UUID.generate(), @now) == :gone
    end

    test "does not broadcast when the surrounding transaction rolls back", %{user: user} do
      trial(user, :running, day(3))
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))

      assert {:error, :rolled_back} =
               Repo.transaction(fn ->
                 assert {:pro, true} = Tier.apply_in_transaction!(user.id, @now)
                 Repo.rollback(:rolled_back)
               end)

      assert Repo.get!(User, user.id).tier == :free
      refute_receive {:tier_changed, _tier}
    end
  end
end
