defmodule Fretmonk.Billing.Workers.CancelEndedSubscriptionTest do
  # The simulated company's store is one process for the whole node
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Billing.Workers.CancelEndedSubscription

  setup do
    Store.reset()
    on_exit(&Store.reset/0)
  end

  test "asks the company to cancel the subscription" do
    assert :ok = perform_job(CancelEndedSubscription, %{"subscription_ref" => "sub_9"})
    assert Store.calls(:cancel_subscription) == ["sub_9"]
  end

  test "is one job per company reference while it is waiting" do
    args = %{"subscription_ref" => "sub_9"}
    {:ok, first} = Oban.insert(CancelEndedSubscription.new(args))
    {:ok, second} = Oban.insert(CancelEndedSubscription.new(args))

    assert second.conflict? or first.id == second.id
    assert [_one] = all_enqueued(worker: CancelEndedSubscription)
  end

  test "retries until the company answers ok" do
    assert CancelEndedSubscription.__opts__()[:max_attempts] == 20
  end
end
