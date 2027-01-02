defmodule Fretmonk.Billing.SubscriptionEventTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [free!: 1]
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Billing
  alias Fretmonk.Billing.SubscriptionEvent
  alias Fretmonk.Billing.Workers.DeliverSubscriptionEmail

  setup do
    user = free!(user_fixture())
    %{user: user, subscription: card_account!(user)}
  end

  describe "insert_once/1" do
    test "the second insert of the same kind and key reports :already", %{subscription: sub} do
      attrs = %{
        subscription_id: sub.id,
        user_id: sub.user_id,
        kind: :cancelled,
        dedupe_key: "2027-01-01T00:00:00Z",
        data: %{"ends_at" => "2027-02-01T00:00:00Z"}
      }

      assert {:ok, %SubscriptionEvent{id: id, kind: :cancelled}} =
               SubscriptionEvent.insert_once(attrs)

      assert is_integer(id)
      assert :already = SubscriptionEvent.insert_once(attrs)
      assert :already = SubscriptionEvent.insert_once(%{attrs | data: %{"other" => "data"}})

      assert [%SubscriptionEvent{id: ^id}] = events(sub)
    end

    test "another key or another kind is another event", %{subscription: sub} do
      base = %{subscription_id: sub.id, user_id: sub.user_id, kind: :cancelled, dedupe_key: "a"}

      assert {:ok, _} = SubscriptionEvent.insert_once(base)
      assert {:ok, _} = SubscriptionEvent.insert_once(%{base | dedupe_key: "b"})
      assert {:ok, _} = SubscriptionEvent.insert_once(%{base | kind: :cancellation_undone})
      assert length(events(sub)) == 3
    end

    test ":already leaves the surrounding transaction usable", %{subscription: sub} do
      attrs = %{subscription_id: sub.id, user_id: sub.user_id, kind: :ended, dedupe_key: "x"}

      assert {:ok, :done} =
               Repo.transaction(fn ->
                 {:ok, _} = SubscriptionEvent.insert_once(attrs)
                 :already = SubscriptionEvent.insert_once(attrs)
                 :done
               end)

      assert length(events(sub)) == 1
    end

    test "a kind that does not exist is a changeset error", %{subscription: sub} do
      assert {:error, %Ecto.Changeset{valid?: false}} =
               SubscriptionEvent.insert_once(%{
                 subscription_id: sub.id,
                 user_id: sub.user_id,
                 kind: :bogus,
                 dedupe_key: "x"
               })
    end
  end

  describe "Billing.record_event/4" do
    test "a new event of a kind with an email enqueues its job once", %{subscription: sub} do
      at = ~U[2027-03-01 10:00:00Z]

      assert {:ok, %SubscriptionEvent{id: id}} =
               Billing.record_event(sub, :cancelled, at, %{ends_at: at, plan: :monthly})

      assert_enqueued(worker: DeliverSubscriptionEmail, args: %{"event_id" => id})

      assert :already = Billing.record_event(sub, :cancelled, at, %{ends_at: at})
      assert [_one_job] = all_enqueued(worker: DeliverSubscriptionEmail)

      assert %SubscriptionEvent{data: %{"ends_at" => "2027-03-01T10:00:00Z", "plan" => "monthly"}} =
               Repo.get!(SubscriptionEvent, id)
    end

    test "an event without an email enqueues nothing", %{subscription: sub} do
      assert {:ok, _event} = Billing.record_event(sub, :renewal_fixed, "2027-03-01", %{})
      refute_enqueued(worker: DeliverSubscriptionEmail)
    end
  end

  describe "Billing.lock_account_subscription/2" do
    test "finds the live subscription of the account", %{user: user, subscription: sub} do
      assert {:ok, {locked_user, locked}} =
               Repo.transaction(fn ->
                 {:ok, locked_user, locked} = Billing.lock_account_subscription(user.id)
                 {locked_user, locked}
               end)

      assert locked_user.id == user.id
      assert locked.id == sub.id
    end

    test "re-checks the state", %{user: user, subscription: sub} do
      sub |> Ecto.Changeset.change(state: :ended) |> Repo.update!()

      assert {:ok, {:error, :not_allowed}} =
               Repo.transaction(fn -> Billing.lock_account_subscription(user.id) end)

      assert {:ok, {:ok, _user, %{state: :ended}}} =
               Repo.transaction(fn -> Billing.lock_account_subscription(user.id, [:ended]) end)
    end

    test "an account that is gone" do
      assert {:ok, {:error, :no_account}} =
               Repo.transaction(fn -> Billing.lock_account_subscription(Ecto.UUID.generate()) end)
    end
  end

  test "broadcast_subscription_changed/2 reaches the account's topic", %{
    user: user,
    subscription: sub
  } do
    Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))
    assert :ok = Billing.broadcast_subscription_changed(user.id, sub.id)
    assert_receive {:subscription_changed, id}
    assert id == sub.id
  end
end
