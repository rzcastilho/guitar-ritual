defmodule Fretmonk.Billing.ApplyEventTest do
  # Parallel applies need the sandbox in shared mode.
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures, only: [user_fixture: 0]
  import Fretmonk.BillingFixtures

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Payment, ProEntitlement, Purchase, Subscription}

  alias Fretmonk.Billing.Workers.{
    CancelDuplicateSubscription,
    VoidPurchase
  }

  @confirmation "Fretmonk.Billing.Workers.DeliverPaymentConfirmation"
  @t0 1_800_000_000
  @day 86_400

  setup do
    Fretmonk.Billing.SimulatedProvider.Store.reset()
    user = user_fixture() |> free!()
    %{user: user, purchase: purchase_fixture(user)}
  end

  defp apply!(event), do: :ok = event |> reduced() |> Billing.apply_event()
  defp tier(user), do: Repo.get!(User, user.id).tier
  defp payments, do: Repo.all(Payment)
  defp entitlement(user), do: Repo.get(ProEntitlement, user.id)
  defp purchase(p), do: Repo.get!(Purchase, p.id)
  defp issues(kind), do: Enum.filter(Billing.list_issues(), &(&1.kind == kind))
  defp unix(seconds), do: DateTime.from_unix!(seconds)
  defp confirmations, do: all_enqueued(worker: @confirmation)

  describe "paid card invoice" do
    test "grants Pro once: payment, subscription, period, purchase, one email job", %{
      user: user,
      purchase: purchase
    } do
      apply!(invoice_paid(purchase))

      assert tier(user) == :pro
      assert [%Payment{method: :card, amount: 500, currency: :usd}] = payments()
      assert %Subscription{state: :active, amount: 500} = Repo.one(Subscription)
      assert entitlement(user).paid_until == unix(@t0 + 30 * @day)
      assert entitlement(user).source == :card
      assert purchase(purchase).state == :paid
      assert [_one] = confirmations()
    end

    test "broadcasts the purchase update and the tier change after commit", %{
      user: user,
      purchase: purchase
    } do
      Phoenix.PubSub.subscribe(Fretmonk.PubSub, Billing.topic(user.id))
      apply!(invoice_paid(purchase))
      id = purchase.id
      assert_receive {:purchase_updated, ^id}
      assert_receive {:tier_changed, :pro}
    end

    test "the same payment in another event counts once", %{user: user, purchase: purchase} do
      apply!(invoice_paid(purchase, event_id: "evt_a"))
      apply!(invoice_paid(purchase, event_id: "evt_b"))

      assert [_one] = payments()
      assert entitlement(user).paid_until == unix(@t0 + 30 * @day)
      assert [_one] = confirmations()
    end

    test "a renewal extends Pro and checks the subscription amount, not the current price", %{
      user: user,
      purchase: purchase
    } do
      apply!(invoice_paid(purchase, invoice: "in_1"))

      apply!(
        invoice_paid(purchase,
          invoice: "in_2",
          period_start: @t0 + 30 * @day,
          period_end: @t0 + 60 * @day
        )
      )

      assert [_, _] = payments()
      assert entitlement(user).paid_until == unix(@t0 + 60 * @day)
      assert Repo.one(Subscription).current_period_end == unix(@t0 + 60 * @day)

      # A renewal at another amount is a mismatch, whatever the price is now.
      apply!(
        invoice_paid(purchase,
          invoice: "in_3",
          amount: 900,
          period_start: @t0 + 60 * @day,
          period_end: @t0 + 90 * @day
        )
      )

      assert [_, _] = payments()
      assert [%{kind: :mismatch, amount: 900}] = issues(:mismatch)
    end

    test "a renewal before the first payment ends at the same paid_until in both orders", %{
      user: user,
      purchase: purchase
    } do
      first = invoice_paid(purchase, invoice: "in_1")

      renewal =
        invoice_paid(purchase,
          invoice: "in_2",
          period_start: @t0 + 30 * @day,
          period_end: @t0 + 60 * @day
        )

      apply!(renewal)
      apply!(first)

      assert [_, _] = payments()
      assert entitlement(user).paid_until == unix(@t0 + 60 * @day)
      assert purchase(purchase).state == :paid
      assert [_] = Repo.all(Subscription)

      # The other order ends at the same instant.
      other = user_fixture() |> free!()
      other_purchase = purchase_fixture(other)
      apply!(invoice_paid(other_purchase, invoice: "in_b1", subscription: "sub_2"))

      apply!(
        invoice_paid(other_purchase,
          invoice: "in_b2",
          subscription: "sub_2",
          period_start: @t0 + 30 * @day,
          period_end: @t0 + 60 * @day
        )
      )

      assert entitlement(other).paid_until == entitlement(user).paid_until
    end

    test "a deferred purchase covers paid_until → paid_until + one period", %{
      user: user,
      purchase: purchase
    } do
      starts = unix(@t0 + 3 * @day)
      purchase |> Ecto.Changeset.change(starts_at: starts) |> Repo.update!()

      apply!(invoice_paid(purchase))

      assert [%Payment{covers_from: ^starts} = payment] = payments()
      assert payment.covers_until == Fretmonk.Billing.Period.add(starts, :monthly)
      assert entitlement(user).paid_until == payment.covers_until
    end
  end

  describe "refusals of the apply rules" do
    test "an unknown purchase is an unknown_account issue and nothing else", %{user: user} do
      ghost = %Purchase{id: Ecto.UUID.generate(), amount: 500}
      apply!(invoice_paid(ghost))

      assert [%{kind: :unknown_account, provider_ref: "in_1"}] = issues(:unknown_account)
      assert payments() == []
      assert entitlement(user) == nil
      assert tier(user) == :free
    end

    test "a deleted account (purchase without owner) is an unknown_account issue", %{
      user: user,
      purchase: purchase
    } do
      purchase |> Ecto.Changeset.change(user_id: nil) |> Repo.update!()
      apply!(invoice_paid(purchase))

      assert [_] = issues(:unknown_account)
      assert payments() == []
      assert tier(user) == :free
    end

    test "an amount mismatch is an issue and nothing else", %{user: user, purchase: purchase} do
      apply!(invoice_paid(purchase, amount: 499))

      assert [%{kind: :mismatch, amount: 499, currency: :usd}] = issues(:mismatch)
      assert payments() == []
      assert tier(user) == :free
      assert purchase(purchase).state == :awaiting_payment
    end

    test "a currency mismatch is an issue and nothing else", %{user: user, purchase: purchase} do
      apply!(invoice_paid(purchase, currency: "brl"))

      assert [%{kind: :mismatch}] = issues(:mismatch)
      assert payments() == []
      assert tier(user) == :free
    end

    test "a refund or a dispute is an issue only: tier and paid_until unchanged", %{
      user: user,
      purchase: purchase
    } do
      apply!(invoice_paid(purchase))
      before = entitlement(user)

      apply!(
        event(%{}, "charge.refunded", %{"invoice" => "in_1", "amount" => 500, "currency" => "usd"})
      )

      apply!(
        event(%{}, "charge.dispute.created", %{
          "payment_intent" => "pi_9",
          "amount" => 500,
          "currency" => "usd"
        })
      )

      assert [%{kind: :refund, user_id: user_id}] = issues(:refund)
      assert user_id == user.id
      assert [%{kind: :chargeback}] = issues(:chargeback)
      assert tier(user) == :pro
      assert entitlement(user).paid_until == before.paid_until
    end
  end

  describe "Pix" do
    setup %{user: user} do
      %{pix: purchase_fixture(user, %{method: :pix, currency: :brl, amount: 1990})}
    end

    test "a Pix payment grants one period from the payment, even after expiry", %{
      user: user,
      pix: pix
    } do
      pix |> Ecto.Changeset.change(state: :expired) |> Repo.update!()
      apply!(pix_succeeded(pix))

      assert tier(user) == :pro
      assert [%Payment{method: :pix, currency: :brl}] = payments()
      assert entitlement(user).source == :pix
      assert entitlement(user).paid_until == Fretmonk.Billing.Period.add(unix(@t0), :monthly)
      assert purchase(pix).state == :paid
      assert [_] = confirmations()
      assert issues(:duplicate_paid) == []
    end

    test "Pix paid after the purchase was voided is honored with a duplicate_paid issue", %{
      user: user,
      pix: pix
    } do
      pix |> Ecto.Changeset.change(state: :voided) |> Repo.update!()
      apply!(pix_succeeded(pix))

      assert tier(user) == :pro
      assert [_] = payments()
      assert [%{kind: :duplicate_paid}] = issues(:duplicate_paid)
    end

    test "a second Pix payment adds a period after the current end, in any order", %{
      user: user,
      pix: pix
    } do
      second = purchase_fixture(user, %{method: :pix, currency: :brl, amount: 1990})

      apply!(pix_succeeded(pix, intent: "pi_1", created: @t0))
      apply!(pix_succeeded(second, intent: "pi_2", created: @t0 + 3 * @day))

      first_end = Fretmonk.Billing.Period.add(unix(@t0), :monthly)
      assert entitlement(user).paid_until == Fretmonk.Billing.Period.add(first_end, :monthly)
      assert [_, _] = payments()
    end

    test "the Pix reminder choice follows the paid purchase", %{user: user, pix: pix} do
      pix |> Ecto.Changeset.change(pix_reminder_opt_in: true) |> Repo.update!()
      apply!(pix_succeeded(pix))
      assert %{pix_reminders_on_at: %DateTime{}, pix_reminders_off_at: nil} = entitlement(user)

      again = purchase_fixture(user, %{method: :pix, currency: :brl, amount: 1990})
      apply!(pix_succeeded(again, intent: "pi_2", created: @t0 + 40 * @day))
      assert %{pix_reminders_on_at: nil} = entitlement(user)
    end

    test "a card-only PaymentIntent is ignored in favour of invoice.paid", %{user: user, pix: pix} do
      apply!(pix_succeeded(pix, methods: ["card"]))

      assert payments() == []
      assert tier(user) == :free
    end

    test "a Pix amount mismatch is an issue", %{user: user, pix: pix} do
      apply!(pix_succeeded(pix, amount: 1))
      assert [%{kind: :mismatch}] = issues(:mismatch)
      assert payments() == []
      assert tier(user) == :free
    end

    test "Pix paid with more than 7 days left is a duplicate_paid issue, still honored", %{
      user: user,
      pix: pix
    } do
      apply!(pix_succeeded(pix, intent: "pi_1", created: @t0))
      second = purchase_fixture(user, %{method: :pix, currency: :brl, amount: 1990})
      apply!(pix_succeeded(second, intent: "pi_2", created: @t0 + @day))

      assert [_, _] = payments()
      assert [%{kind: :duplicate_paid}] = issues(:duplicate_paid)
    end
  end

  describe "duplicate card subscription (US5-3)" do
    test "a second card purchase paid while a subscription is active makes no second row", %{
      user: user,
      purchase: first
    } do
      apply!(invoice_paid(first))
      second = purchase_fixture(user)

      apply!(
        invoice_paid(second,
          invoice: "in_9",
          subscription: "sub_2",
          period_start: @t0 + @day,
          period_end: @t0 + 31 * @day
        )
      )

      assert [_one] = Repo.all(Subscription)
      assert [_, _] = payments()
      assert [%{kind: :duplicate_paid}] = issues(:duplicate_paid)
      assert_enqueued(worker: CancelDuplicateSubscription, args: %{"subscription_ref" => "sub_2"})
      assert purchase(second).state == :paid
      # the money is not lost: one more period after the current end
      assert entitlement(user).paid_until ==
               Fretmonk.Billing.Period.add(unix(@t0 + 30 * @day), :monthly)
    end

    test "CancelDuplicateSubscription cancels at the company and never retries on the index", %{
      purchase: first,
      user: user
    } do
      apply!(invoice_paid(first))
      second = purchase_fixture(user)
      apply!(invoice_paid(second, invoice: "in_9", subscription: "sub_2"))

      assert :ok =
               perform_job(CancelDuplicateSubscription, %{"subscription_ref" => "sub_2"})

      assert {:cancel_subscription, "sub_2"} in Fretmonk.Billing.SimulatedProvider.Store.calls()
    end
  end

  describe "other unpaid purchases" do
    test "a paid purchase voids the account's other awaiting purchases of both methods", %{
      user: user,
      purchase: purchase
    } do
      other_card = purchase_fixture(user)
      other_pix = purchase_fixture(user, %{method: :pix, currency: :brl, amount: 1990})
      done = purchase_fixture(user, %{state: :refused})

      apply!(invoice_paid(purchase))

      assert_enqueued(worker: VoidPurchase, args: %{"purchase_id" => other_card.id})
      assert_enqueued(worker: VoidPurchase, args: %{"purchase_id" => other_pix.id})
      refute_enqueued(worker: VoidPurchase, args: %{"purchase_id" => done.id})
      refute_enqueued(worker: VoidPurchase, args: %{"purchase_id" => purchase.id})
    end

    test "VoidPurchase voids at the company and marks the purchase voided, never a paid one", %{
      user: user,
      purchase: purchase
    } do
      other = purchase_fixture(user)
      apply!(invoice_paid(purchase))

      assert :ok = perform_job(VoidPurchase, %{"purchase_id" => other.id})
      assert purchase(other).state == :voided
      assert {:void, other.id} in Fretmonk.Billing.SimulatedProvider.Store.calls()

      assert :ok = perform_job(VoidPurchase, %{"purchase_id" => purchase.id})
      assert purchase(purchase).state == :paid
    end
  end

  describe "state-only events" do
    test "session expired, payment failed and canceled move only the purchase", %{
      user: user,
      purchase: purchase
    } do
      apply!(session_event("checkout.session.expired", purchase))
      assert purchase(purchase).state == :expired

      other = purchase_fixture(user)
      apply!(intent_event("payment_intent.payment_failed", other))
      assert purchase(other).state == :refused

      third = purchase_fixture(user)
      apply!(intent_event("payment_intent.canceled", third))
      assert purchase(third).state == :cancelled

      assert payments() == []
      assert tier(user) == :free
    end

    test "the company's own cancellation of a voided purchase changes nothing", %{
      user: user
    } do
      voided = purchase_fixture(user, %{state: :voided})
      apply!(intent_event("payment_intent.canceled", voided))
      assert purchase(voided).state == :voided
    end

    test "checkout.session.completed links the subscription to the purchase", %{
      purchase: purchase
    } do
      apply!(session_event("checkout.session.completed", purchase, subscription: "sub_1"))
      assert purchase(purchase).provider_subscription_ref == "sub_1"
    end

    test "subscription deleted ends the subscription but not the paid period", %{
      user: user,
      purchase: purchase
    } do
      apply!(invoice_paid(purchase))
      apply!(event(%{}, "customer.subscription.deleted", %{"id" => "sub_1"}))

      assert %Subscription{state: :ended} = Repo.one(Subscription)
      assert tier(user) == :pro
      assert entitlement(user).paid_until == unix(@t0 + 30 * @day)
    end
  end

  describe "a cancelled subscription (spec 071)" do
    setup %{purchase: purchase} do
      apply!(invoice_paid(purchase))
      %{subscription: Repo.one!(Subscription)}
    end

    defp cancel!(subscription) do
      subscription
      |> Ecto.Changeset.change(
        cancel_requested_at: DateTime.utc_now(:second),
        cancel_effective_at: subscription.current_period_end
      )
      |> Repo.update!()
    end

    test "subscription.deleted records when it ended and that it was a cancellation", %{
      subscription: subscription
    } do
      cancel!(subscription)
      apply!(event(%{}, "customer.subscription.deleted", %{"id" => "sub_1"}))

      assert %Subscription{state: :ended, ended_reason: :cancelled, ended_at: %DateTime{}} =
               Repo.one(Subscription)
    end

    test "a reason already set is kept, and a repeat changes nothing", %{
      subscription: subscription
    } do
      subscription |> Ecto.Changeset.change(ended_reason: :renewal_failed) |> Repo.update!()
      apply!(event(%{}, "customer.subscription.deleted", %{"id" => "sub_1"}))
      %Subscription{ended_at: ended_at} = Repo.one(Subscription)

      apply!(event(%{}, "customer.subscription.deleted", %{"id" => "sub_1"}))

      assert %Subscription{state: :ended, ended_reason: :renewal_failed, ended_at: ^ended_at} =
               Repo.one(Subscription)
    end

    test "EndPaidPeriods records why and when Pro ended, with sales open", %{
      user: user,
      subscription: subscription
    } do
      cancel!(subscription)
      apply!(event(%{}, "customer.subscription.deleted", %{"id" => "sub_1"}))
      Fretmonk.Billing.Sales.put(true, "test")

      past = DateTime.add(DateTime.utc_now(:second), -60, :second)

      Repo.update_all(from(e in ProEntitlement, where: e.user_id == ^user.id),
        set: [paid_until: past]
      )

      assert Billing.end_paid_periods() == 1

      assert tier(user) == :free

      assert %ProEntitlement{pro_ended_reason: :cancelled, pro_ended_at: %DateTime{}} =
               entitlement(user)
    end

    test "with sales closed the subscription ends but Pro stays (R-13)", %{
      user: user,
      subscription: subscription
    } do
      cancel!(subscription)
      apply!(event(%{}, "customer.subscription.deleted", %{"id" => "sub_1"}))

      assert Billing.end_paid_periods() == 0
      assert tier(user) == :pro
      assert %ProEntitlement{pro_ended_at: nil, pro_ended_reason: nil} = entitlement(user)
      assert %Subscription{state: :ended} = Repo.one(Subscription)
    end

    test "subscription.updated corrects a row that disagrees with the company", %{
      subscription: subscription
    } do
      apply!(
        event(%{}, "customer.subscription.updated", %{
          "id" => "sub_1",
          "status" => "active",
          "cancel_at_period_end" => true,
          "current_period_end" => DateTime.to_unix(subscription.current_period_end)
        })
      )

      assert %Subscription{cancel_effective_at: at} = Repo.one(Subscription)
      assert at == subscription.current_period_end
      assert [_mismatch] = issues(:mismatch)
    end

    test "subscription.updated that agrees with the row writes nothing", %{
      subscription: subscription
    } do
      apply!(
        event(%{}, "customer.subscription.updated", %{
          "id" => "sub_1",
          "status" => "active",
          "cancel_at_period_end" => false,
          "current_period_end" => DateTime.to_unix(subscription.current_period_end)
        })
      )

      assert [] = issues(:mismatch)
    end
  end

  describe "sales state" do
    test "applies with sales closed (US4-6)", %{user: user, purchase: purchase} do
      refute Fretmonk.Billing.Sales.open?()
      apply!(invoice_paid(purchase))
      assert tier(user) == :pro
    end
  end

  describe "concurrent and shuffled deliveries (SC-003)" do
    test "100 deliveries of the same payments give one grant, one payment, one email job each", %{
      user: user,
      purchase: purchase
    } do
      first = invoice_paid(purchase, invoice: "in_1")

      renewal =
        invoice_paid(purchase,
          invoice: "in_2",
          period_start: @t0 + 30 * @day,
          period_end: @t0 + 60 * @day
        )

      deliveries =
        [first, renewal]
        |> Stream.cycle()
        |> Enum.take(100)
        |> Enum.with_index()
        |> Enum.map(fn {event, n} -> Map.put(event, "id", "evt_#{n}") end)
        |> Enum.shuffle()

      deliveries
      |> Task.async_stream(&apply!/1, max_concurrency: 4, timeout: :infinity)
      |> Enum.each(fn {:ok, :ok} -> :ok end)

      assert [_, _] = payments()
      assert [_one] = Repo.all(Subscription)
      assert [_] = Repo.all(ProEntitlement)
      assert entitlement(user).paid_until == unix(@t0 + 60 * @day)
      assert tier(user) == :pro
      assert length(confirmations()) == 2
    end

    test "100 deliveries of one Pix payment give one payment and one email job", %{user: user} do
      pix = purchase_fixture(user, %{method: :pix, currency: :brl, amount: 1990})

      1..100
      |> Enum.map(&pix_succeeded(pix, event_id: "evt_#{&1}"))
      |> Task.async_stream(&apply!/1, max_concurrency: 4, timeout: :infinity)
      |> Enum.each(fn {:ok, :ok} -> :ok end)

      assert [_one] = payments()
      assert length(confirmations()) == 1
      assert entitlement(user).paid_until == Fretmonk.Billing.Period.add(unix(@t0), :monthly)
    end
  end
end
