defmodule Fretmonk.Billing.Workers.CancelDeletedSubscriptionTest do
  # The simulated company's store is one process for the whole node
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [free!: 1, invoice_paid: 2, reduced: 1]
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing
  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Billing.Workers.CancelDeletedSubscription

  @args %{"provider" => "simulated", "subscription_ref" => "sub_gone_1"}

  setup do
    Store.reset()
    on_exit(&Store.reset/0)
  end

  defp issues(kind), do: Billing.list_issues(kind: kind)

  test "asks the company to cancel at once and records no issue when it answers" do
    assert :ok = perform_job(CancelDeletedSubscription, @args)

    assert Store.calls(:cancel_subscription) == ["sub_gone_1"]
    assert issues(:cancel_pending) == []
  end

  test "is retried while the company is down, with one cancel_pending issue after the first failure" do
    Store.set_down(true)

    assert {:error, _} = perform_job(CancelDeletedSubscription, @args, attempt: 1)
    assert {:error, _} = perform_job(CancelDeletedSubscription, @args, attempt: 2)
    assert {:error, _} = perform_job(CancelDeletedSubscription, @args, attempt: 3)
    assert Store.calls(:cancel_subscription) == []

    assert [%{kind: :cancel_pending, provider_ref: "sub_gone_1", user_id: nil}] =
             issues(:cancel_pending)

    Store.set_down(false)
    assert :ok = perform_job(CancelDeletedSubscription, @args, attempt: 4)
    assert Store.calls(:cancel_subscription) == ["sub_gone_1"]
    assert [_one] = issues(:cancel_pending)
  end

  test "retries about a week: up to 50 attempts with a capped, growing pause" do
    assert CancelDeletedSubscription.__opts__()[:max_attempts] == 50

    pauses =
      for attempt <- 1..50, do: CancelDeletedSubscription.backoff(%Oban.Job{attempt: attempt})

    assert pauses == Enum.sort(pauses)
    assert Enum.max(pauses) == 4 * 3600
    assert 5 * 86_400 < Enum.sum(pauses) and Enum.sum(pauses) < 10 * 86_400
  end

  test "is one job per company reference while it is waiting" do
    {:ok, first} = Oban.insert(CancelDeletedSubscription.new(@args))
    {:ok, second} = Oban.insert(CancelDeletedSubscription.new(@args))

    assert second.conflict? or first.id == second.id
    assert [_one] = all_enqueued(worker: CancelDeletedSubscription)
  end

  test "deleting the account with the company down completes, then the job lands once it is up" do
    user = free!(user_fixture())
    sub = card_account!(user)
    Store.set_down(true)

    assert {:ok, _} = Accounts.delete_own_account(%Scope{user: user})

    [job] = all_enqueued(worker: CancelDeletedSubscription)
    assert {:error, _} = perform_job(CancelDeletedSubscription, job.args, attempt: 1)
    assert [%{provider_ref: ref}] = issues(:cancel_pending)
    assert ref == sub.provider_subscription_ref

    Store.set_down(false)
    assert :ok = perform_job(CancelDeletedSubscription, job.args, attempt: 2)
    assert Store.calls(:cancel_subscription) == [sub.provider_subscription_ref]
  end

  test "a charge that still lands for the deleted account is an unknown_account issue, nothing else" do
    user = free!(user_fixture())
    sub = card_account!(user)
    assert {:ok, _} = Accounts.delete_own_account(%Scope{user: user})

    purchase = Repo.get!(Fretmonk.Billing.Purchase, sub.purchase_id)
    assert purchase.user_id == nil

    assert :ok =
             purchase |> invoice_paid(invoice: "in_late") |> reduced() |> Billing.apply_event()

    assert [%{kind: :unknown_account, provider_ref: "in_late"}] = issues(:unknown_account)
    assert Repo.aggregate(Fretmonk.Billing.Payment, :count) == 1
  end
end
