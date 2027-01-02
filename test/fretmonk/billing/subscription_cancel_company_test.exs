defmodule Fretmonk.Billing.SubscriptionCancelCompanyTest do
  # The company's down switch and the parallel presses are global or need the shared sandbox.
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [free!: 1]
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing
  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Billing.Subscription
  alias Fretmonk.Billing.Workers.{DeliverSubscriptionEmail, ReconcileSubscription}

  setup do
    Store.reset()
    on_exit(&Store.reset/0)
    user = free!(user_fixture())
    %{user: user, scope: %Scope{user: user}}
  end

  describe "the company cannot confirm (FR-022)" do
    test "cancel writes nothing, says not done and queues a read of the real state", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      Store.set_down(true)

      assert {:error, :provider_unavailable} = Billing.cancel(scope)

      row = Repo.get!(Subscription, sub.id)
      assert row.cancel_effective_at == nil
      assert row.cancel_requested_at == nil
      assert events(sub) == []
      assert [] = all_enqueued(worker: DeliverSubscriptionEmail)
      assert_enqueued(worker: ReconcileSubscription, args: %{"subscription_id" => sub.id})
    end

    test "undo writes nothing and queues a read too", %{user: user, scope: scope} do
      sub = user |> card_account!() |> cancel_at_period_end!()
      Store.set_down(true)

      assert {:error, :provider_unavailable} = Billing.undo_cancel(scope)

      assert Repo.get!(Subscription, sub.id).cancel_effective_at == sub.current_period_end
      assert events(sub) == []
      assert_enqueued(worker: ReconcileSubscription, args: %{"subscription_id" => sub.id})
    end

    test "a slower company than the wait is not done either", %{user: user, scope: scope} do
      sub = card_account!(user)
      Store.set_delay(Fretmonk.Entitlements.provider_wait_ms() + 200)

      assert {:error, :provider_unavailable} = Billing.cancel(scope)
      assert Repo.get!(Subscription, sub.id).cancel_effective_at == nil
    end
  end

  describe "refresh/1 while the company is unavailable (FR-022)" do
    test "down: unavailable, the row untouched and a read queued", %{user: user, scope: scope} do
      sub = card_account!(user)
      Store.set_down(true)

      assert {:error, :provider_unavailable} = Billing.refresh(scope)

      assert Repo.get!(Subscription, sub.id) == sub
      assert_enqueued(worker: ReconcileSubscription, args: %{"subscription_id" => sub.id})
    end

    test "slower than the wait: unavailable", %{user: user, scope: scope} do
      config = Application.get_env(:fretmonk, Fretmonk.Entitlements, [])

      Application.put_env(
        :fretmonk,
        Fretmonk.Entitlements,
        Keyword.put(config, :provider_wait_ms, 50)
      )

      on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Entitlements, config) end)

      card_account!(user)
      Store.set_delay(300)

      assert {:error, :provider_unavailable} = Billing.refresh(scope)
    end

    test "ReconcileSubscription fails while down, so Oban retries it later", %{user: user} do
      sub = card_account!(user)
      Store.set_down(true)

      assert {:error, :provider_unavailable} =
               perform_job(ReconcileSubscription, %{"subscription_id" => sub.id})

      assert Repo.get!(Subscription, sub.id) == sub
    end

    test "the tier is untouched", %{user: user, scope: scope} do
      card_account!(user)
      Store.set_down(true)

      assert {:error, :provider_unavailable} = Billing.refresh(scope)
      assert Fretmonk.Repo.reload!(user).tier == :pro
    end
  end

  describe "parallel presses (SC-008)" do
    test "100 presses of Confirm cancellation give one event and one email job", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)

      results =
        1..100
        |> Task.async_stream(fn _ -> Billing.cancel(scope) end,
          max_concurrency: 8,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert [{:ok, %{ends_at: _}}] = Enum.filter(results, &match?({:ok, %{}}, &1))
      assert Enum.count(results, &(&1 == {:ok, :already})) == 99

      assert [%{kind: :cancelled}] = events(sub)
      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)
      assert Repo.get!(Subscription, sub.id).cancel_effective_at == sub.current_period_end
    end
  end
end
