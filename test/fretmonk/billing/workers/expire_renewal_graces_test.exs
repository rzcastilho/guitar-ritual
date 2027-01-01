defmodule Fretmonk.Billing.Workers.ExpireRenewalGracesTest do
  use Fretmonk.DataCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [free!: 1]
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Billing.{RenewalGrace, Subscription}

  alias Fretmonk.Billing.Workers.{
    CancelEndedSubscription,
    DeliverSubscriptionEmail,
    ExpireRenewalGraces
  }

  defp sweep, do: perform_job(ExpireRenewalGraces, %{})

  setup do
    %{user: free!(user_fixture())}
  end

  test "a grace still running is left alone", %{user: user} do
    {subscription, _grace} = grace_open_account!(user)

    assert :ok = sweep()

    assert %Subscription{state: :past_due} = Repo.get!(Subscription, subscription.id)
    refute_enqueued(worker: CancelEndedSubscription)
  end

  test "an expired grace ends the subscription: reason, company cancel and the email", %{
    user: user
  } do
    due_at = DateTime.add(DateTime.utc_now(:second), -8, :day)
    {subscription, grace} = grace_open_account!(user, due_at: due_at)

    assert :ok = sweep()

    assert %Subscription{state: :ended, ended_reason: :renewal_failed, ended_at: ended_at} =
             Repo.get!(Subscription, subscription.id)

    assert ended_at == grace.grace_ends_at
    assert %RenewalGrace{outcome: :expired} = Repo.get!(RenewalGrace, grace.id)

    assert [%{kind: :renewal_not_fixed}] =
             subscription |> events() |> Enum.filter(&(&1.kind == :renewal_not_fixed))

    assert_enqueued(
      worker: CancelEndedSubscription,
      args: %{"subscription_ref" => subscription.provider_subscription_ref}
    )

    assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)
  end

  test "the sweep is idempotent", %{user: user} do
    due_at = DateTime.add(DateTime.utc_now(:second), -8, :day)
    {subscription, _grace} = grace_open_account!(user, due_at: due_at)

    assert :ok = sweep()
    assert :ok = sweep()
    assert :ok = sweep()

    assert [_one] = all_enqueued(worker: CancelEndedSubscription)
    assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)
    assert [_one] = subscription |> events() |> Enum.filter(&(&1.kind == :renewal_not_fixed))
  end

  test "a subscription cancelled during its grace ends as cancelled when the grace ends", %{
    user: user
  } do
    due_at = DateTime.add(DateTime.utc_now(:second), -8, :day)
    {subscription, grace} = grace_open_account!(user, due_at: due_at)

    Repo.update!(Ecto.Changeset.change(grace, outcome: :cancelled, closed_at: due_at))

    Repo.update!(Ecto.Changeset.change(subscription, cancel_effective_at: grace.grace_ends_at))

    assert :ok = sweep()

    assert %Subscription{state: :ended, ended_reason: :cancelled} =
             Repo.get!(Subscription, subscription.id)

    assert [] = subscription |> events() |> Enum.filter(&(&1.kind == :renewal_not_fixed))
    assert [] = all_enqueued(worker: DeliverSubscriptionEmail)
    assert [_one] = all_enqueued(worker: CancelEndedSubscription)
  end
end
