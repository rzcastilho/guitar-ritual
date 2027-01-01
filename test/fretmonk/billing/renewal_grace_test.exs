defmodule Fretmonk.Billing.RenewalGraceTest do
  # The simulated company's store is one process for the whole node (reset in `setup`).
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.BillingFixtures

  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Payment, ProEntitlement, RenewalGrace, Sales, Subscription}
  alias Fretmonk.Billing.Workers.{CancelEndedSubscription, DeliverSubscriptionEmail}

  @t0 1_800_000_000
  @day 86_400
  # The first invoice pays 30 days: the renewal is due at the end of that period.
  @due @t0 + 30 * @day

  setup do
    Fretmonk.Billing.SimulatedProvider.Store.reset()
    user = user_fixture() |> free!()
    purchase = purchase_fixture(user)
    apply!(invoice_paid(purchase))
    %{user: user, scope: %Scope{user: user}, purchase: purchase}
  end

  defp apply!(event), do: :ok = event |> reduced() |> Billing.apply_event()
  defp unix(seconds), do: DateTime.from_unix!(seconds)
  defp subscription, do: Repo.one!(Subscription)
  defp grace, do: Repo.one!(RenewalGrace)
  defp entitlement(user), do: Repo.get!(ProEntitlement, user.id)
  defp tier(user), do: Repo.get!(User, user.id).tier
  defp kinds(kind), do: Enum.filter(fixture_events(), &(&1.kind == kind))
  defp fixture_events, do: Fretmonk.SubscriptionFixtures.events(subscription())
  defp email_jobs, do: all_enqueued(worker: DeliverSubscriptionEmail)

  defp payment_failed(due, attrs \\ []) do
    attrs = Map.new(attrs)

    event(attrs, "invoice.payment_failed", %{
      "id" => "in_renewal",
      "subscription" => "sub_1",
      "attempt_count" => Map.get(attrs, :attempt, 1),
      "billing_reason" => "subscription_cycle",
      "lines" => %{"data" => [%{"period" => %{"start" => due, "end" => due + 30 * @day}}]}
    })
  end

  defp renewal_paid(purchase, due, attrs \\ []) do
    invoice_paid(
      purchase,
      [invoice: "in_renewal", period_start: due, period_end: due + 30 * @day] ++ attrs
    )
  end

  describe "opening the grace" do
    test "a failed renewal opens one grace: past_due, Pro paid to its end, one notice", %{
      user: user
    } do
      apply!(payment_failed(@due))

      assert %RenewalGrace{outcome: nil, attempts: 1} = grace = grace()
      assert grace.due_at == unix(@due)
      assert grace.grace_ends_at == unix(@due + 7 * @day)
      assert grace.provider_invoice_ref == "in_renewal"
      assert subscription().state == :past_due
      assert entitlement(user).paid_until == unix(@due + 7 * @day)
      assert tier(user) == :pro
      assert [_one] = kinds(:renewal_failed)
      assert [%{args: %{"event_id" => _}}] = email_jobs()
    end

    test "later failures of the same renewal only count: one grace, one event, one email", %{} do
      apply!(payment_failed(@due, attempt: 1))
      apply!(payment_failed(@due, attempt: 2))
      apply!(payment_failed(@due, attempt: 2))
      apply!(payment_failed(@due, attempt: 3))

      assert [%RenewalGrace{attempts: 3}] = Repo.all(RenewalGrace)
      assert [_one] = kinds(:renewal_failed)
      assert [_one] = email_jobs()
    end

    test "the grace ends at the due instant plus 7 calendar days, same instant of day", %{} do
      # Month end, leap-year-free February, and the last second of a year.
      for {due, ends} <- [
            {~U[2027-01-31 23:59:59Z], ~U[2027-02-07 23:59:59Z]},
            {~U[2027-02-25 08:30:00Z], ~U[2027-03-04 08:30:00Z]},
            {~U[2027-12-28 00:00:01Z], ~U[2028-01-04 00:00:01Z]}
          ] do
        user = user_fixture() |> free!()
        purchase = purchase_fixture(user)
        ref = "sub_#{System.unique_integer([:positive])}"
        due_unix = DateTime.to_unix(due)

        apply!(
          invoice_paid(purchase,
            subscription: ref,
            invoice: "in_#{ref}",
            period_start: due_unix - 30 * @day,
            period_end: due_unix
          )
        )

        apply!(%{payment_failed(due_unix) | "id" => "evt_#{ref}"} |> put_ref(ref))

        sub = Repo.get_by!(Subscription, provider_subscription_ref: ref)

        assert %RenewalGrace{grace_ends_at: ^ends} =
                 Repo.get_by!(RenewalGrace, subscription_id: sub.id)

        assert entitlement(user).paid_until == ends
      end
    end

    test "a failure that arrives after the period was paid opens nothing", %{
      purchase: purchase
    } do
      apply!(renewal_paid(purchase, @due))
      apply!(payment_failed(@due))
      assert Repo.all(RenewalGrace) == []
      assert subscription().state == :active
    end
  end

  describe "fixing it" do
    setup do
      apply!(payment_failed(@due))
      :ok
    end

    test "a retry that succeeds: Pro without a gap, counted from the due date, charged once", %{
      user: user,
      purchase: purchase
    } do
      apply!(renewal_paid(purchase, @due))
      apply!(renewal_paid(purchase, @due))

      assert %RenewalGrace{outcome: :fixed, closed_at: %DateTime{}} = grace()
      assert %Subscription{state: :active} = sub = subscription()
      assert sub.current_period_end == unix(@due + 30 * @day)
      assert entitlement(user).paid_until == unix(@due + 30 * @day)
      assert tier(user) == :pro

      assert [first, renewal] = Repo.all(from p in Payment, order_by: p.covers_from)
      assert first.covers_from == unix(@t0)
      assert renewal.covers_from == unix(@due)
      assert [_one] = kinds(:renewal_fixed)
      # The fix sends no email of its own: only the failure did.
      assert [_one] = email_jobs()
    end

    test "the owner's screen is told, after the commit", %{user: user, purchase: purchase} do
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))
      apply!(renewal_paid(purchase, @due))

      id = subscription().id
      assert_receive {:subscription_changed, ^id}
    end

    test "after a new card: the card's short form is stored on the subscription and the payment",
         %{purchase: purchase} do
      paid =
        renewal_paid(purchase, @due)
        |> put_in(["data", "object", "charge"], %{
          "payment_method_details" => %{"card" => %{"brand" => "visa", "last4" => "1111"}}
        })

      apply!(paid)

      assert %Subscription{state: :active, card_brand: "visa", card_last4: "1111"} =
               subscription()

      assert %Payment{card_last4: "1111", plan: :monthly} =
               Repo.get_by!(Payment, provider_ref: "in_renewal")

      assert %RenewalGrace{outcome: :fixed} = grace()
    end
  end

  describe "not fixing it" do
    setup do
      apply!(payment_failed(@due))
      %{ends_at: unix(@due + 7 * @day)}
    end

    test "nothing happens before the exact instant, then the subscription ends", %{
      user: user,
      ends_at: ends_at
    } do
      assert Billing.expire_renewal_graces(DateTime.add(ends_at, -1, :second)) == 0
      assert subscription().state == :past_due

      assert Billing.expire_renewal_graces(ends_at) == 1

      assert %Subscription{state: :ended, ended_reason: :renewal_failed, ended_at: ended_at} =
               subscription()

      assert ended_at == ends_at
      assert %RenewalGrace{outcome: :expired, closed_at: %DateTime{}} = grace()
      assert [_one] = kinds(:renewal_not_fixed)
      assert [_failed, _not_fixed] = email_jobs()

      assert [%{args: %{"subscription_ref" => "sub_1"}}] =
               all_enqueued(worker: CancelEndedSubscription)

      assert entitlement(user).pro_ended_reason == :renewal_failed

      # A second run changes nothing.
      assert Billing.expire_renewal_graces(ends_at) == 0
      assert [_one] = kinds(:renewal_not_fixed)
      assert [_one] = all_enqueued(worker: CancelEndedSubscription)
    end

    test "Pro ends at the same instant with the reason kept and nothing deleted", %{
      user: user,
      ends_at: ends_at
    } do
      Sales.put(true, "test")
      assert Billing.expire_renewal_graces(ends_at) == 1
      assert Billing.end_paid_periods(ends_at) == 1

      assert tier(user) == :free
      assert %ProEntitlement{pro_ended_reason: :renewal_failed} = entitlement(user)
      assert [_payment] = Repo.all(Payment)
    end

    test "a payment confirmed after the end is honored once and the subscription stays ended", %{
      user: user,
      purchase: purchase,
      ends_at: ends_at
    } do
      Sales.put(true, "test")
      Billing.expire_renewal_graces(ends_at)
      Billing.end_paid_periods(ends_at)
      assert tier(user) == :free

      apply!(renewal_paid(purchase, @due))
      apply!(renewal_paid(purchase, @due))

      assert [_first, late] = Repo.all(from p in Payment, order_by: p.covers_from)
      assert late.covers_from == unix(@due)
      assert %Subscription{state: :ended, ended_reason: :renewal_failed} = subscription()
      assert %RenewalGrace{outcome: :expired} = grace()
      assert entitlement(user).paid_until == unix(@due + 30 * @day)
      assert entitlement(user).pro_ended_reason == nil
      assert tier(user) == :pro
    end

    test "a refund or a dispute only sets the payment's state", %{user: user} do
      paid_until = entitlement(user).paid_until

      apply!(
        event(%{}, "charge.refunded", %{"invoice" => "in_1", "amount" => 500, "currency" => "usd"})
      )

      assert %Payment{state: :refunded, covers_until: until} =
               Repo.get_by!(Payment, provider_ref: "in_1")

      assert until == unix(@due)

      apply!(
        event(%{}, "charge.dispute.created", %{
          "invoice" => "in_1",
          "amount" => 500,
          "currency" => "usd"
        })
      )

      assert %Payment{state: :disputed} = Repo.get_by!(Payment, provider_ref: "in_1")
      assert entitlement(user).paid_until == paid_until
      assert subscription().state == :past_due
    end
  end

  describe "cancelling during the grace" do
    setup %{scope: scope} do
      apply!(payment_failed(@due))
      %{ends_at: unix(@due + 7 * @day), scope: scope}
    end

    test "keeps Pro to the grace end, stops the retries, and ends then as cancelled", %{
      scope: scope,
      user: user,
      ends_at: ends_at
    } do
      assert {:ok, %{ends_at: ^ends_at}} = Billing.cancel(scope)

      assert %RenewalGrace{outcome: :cancelled} = grace()
      assert %Subscription{state: :past_due, cancel_effective_at: ^ends_at} = subscription()
      assert entitlement(user).paid_until == ends_at

      assert Billing.expire_renewal_graces(DateTime.add(ends_at, -1, :second)) == 0
      assert Billing.expire_renewal_graces(ends_at) == 1
      assert %Subscription{state: :ended, ended_reason: :cancelled} = subscription()
      assert [] = kinds(:renewal_not_fixed)
      assert [_one] = all_enqueued(worker: CancelEndedSubscription)
    end

    test "taking the cancellation back gives the grace back", %{scope: scope} do
      {:ok, _} = Billing.cancel(scope)
      assert {:ok, _} = Billing.undo_cancel(scope)

      assert %RenewalGrace{outcome: nil} = grace()
      assert %Subscription{cancel_effective_at: nil, state: :past_due} = subscription()
    end
  end

  defp put_ref(event, ref), do: put_in(event, ["data", "object", "subscription"], ref)
end
