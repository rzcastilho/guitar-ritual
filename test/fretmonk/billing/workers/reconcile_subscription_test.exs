defmodule Fretmonk.Billing.Workers.ReconcileSubscriptionTest do
  # The simulated company's store is one process for the whole node
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [free!: 1]
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Billing.{PaymentIssue, PlanSwitch, Subscription}
  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Billing.Workers.ReconcileSubscription

  setup do
    Store.reset()
    on_exit(&Store.reset/0)

    user = free!(user_fixture())
    %{user: user, subscription: card_account!(user)}
  end

  defp remote!(subscription, attrs) do
    Store.put_subscription(
      subscription.provider_subscription_ref,
      Map.merge(
        %{
          status: "active",
          cancel_at_period_end: false,
          current_period_end: subscription.current_period_end,
          schedule_ref: nil,
          card_brand: "visa",
          card_last4: "4242"
        },
        attrs
      )
    )
  end

  defp reconcile(subscription),
    do: perform_job(ReconcileSubscription, %{"subscription_id" => subscription.id})

  defp mismatches(user),
    do: Repo.all(from i in PaymentIssue, where: i.user_id == ^user.id and i.kind == :mismatch)

  test "a company that agrees changes nothing and records nothing", %{
    user: user,
    subscription: sub
  } do
    remote!(sub, %{})

    assert :ok = reconcile(sub)
    assert Repo.get!(Subscription, sub.id) == sub
    assert mismatches(user) == []
  end

  test "a cancellation the company holds and the row lacks is written", %{
    user: user,
    subscription: sub
  } do
    remote!(sub, %{cancel_at_period_end: true})
    Phoenix.PubSub.subscribe(Fretmonk.PubSub, Fretmonk.Billing.topic(user.id))

    assert :ok = reconcile(sub)

    reloaded = Repo.get!(Subscription, sub.id)
    assert reloaded.cancel_effective_at == sub.current_period_end
    assert %DateTime{} = reloaded.cancel_requested_at
    assert [%PaymentIssue{provider_ref: ref}] = mismatches(user)
    assert ref == sub.provider_subscription_ref
    assert_receive {:subscription_changed, id}
    assert id == sub.id
  end

  test "an undone cancellation the row still shows is cleared", %{subscription: sub} do
    cancelled = cancel_at_period_end!(sub)
    remote!(sub, %{cancel_at_period_end: false})

    assert :ok = reconcile(cancelled)

    reloaded = Repo.get!(Subscription, sub.id)
    assert is_nil(reloaded.cancel_effective_at)
    assert is_nil(reloaded.cancel_requested_at)
  end

  test "a subscription the company ended is ended here too", %{subscription: sub} do
    cancelled = cancel_at_period_end!(sub)
    remote!(sub, %{status: "canceled", cancel_at_period_end: true})

    assert :ok = reconcile(cancelled)

    assert %Subscription{state: :ended, ended_reason: :cancelled, ended_at: %DateTime{}} =
             Repo.get!(Subscription, sub.id)
  end

  test "a schedule the company dropped undoes the scheduled switch", %{subscription: sub} do
    sub = sub |> Ecto.Changeset.change(provider_schedule_ref: "sub_sched_1") |> Repo.update!()
    switch = scheduled_switch!(sub)
    remote!(sub, %{schedule_ref: nil})

    assert :ok = reconcile(sub)

    assert is_nil(Repo.get!(Subscription, sub.id).provider_schedule_ref)
    assert %PlanSwitch{state: :undone} = Repo.get!(PlanSwitch, switch.id)
  end

  test "the card and the period end the company holds are written", %{subscription: sub} do
    new_end = DateTime.add(sub.current_period_end, 30, :day)
    remote!(sub, %{card_brand: "mastercard", card_last4: "5454", current_period_end: new_end})

    assert :ok = reconcile(sub)

    assert %Subscription{
             card_brand: "mastercard",
             card_last4: "5454",
             current_period_end: ^new_end
           } =
             Repo.get!(Subscription, sub.id)
  end

  test "the company down is an error, so Oban retries, and nothing is written", %{
    user: user,
    subscription: sub
  } do
    remote!(sub, %{cancel_at_period_end: true})
    Store.set_down(true)

    assert {:error, :provider_unavailable} = reconcile(sub)
    assert is_nil(Repo.get!(Subscription, sub.id).cancel_effective_at)
    assert mismatches(user) == []
  end

  test "a subscription that is gone ends the job", %{subscription: sub} do
    assert :ok = perform_job(ReconcileSubscription, %{"subscription_id" => Ecto.UUID.generate()})
    assert Repo.get!(Subscription, sub.id)
  end

  test "unique per subscription for a minute", %{subscription: sub} do
    args = %{"subscription_id" => sub.id}

    assert {:ok, %Oban.Job{conflict?: false}} = Oban.insert(ReconcileSubscription.new(args))
    assert {:ok, %Oban.Job{conflict?: true}} = Oban.insert(ReconcileSubscription.new(args))
    assert [_one] = all_enqueued(worker: ReconcileSubscription)
  end
end
