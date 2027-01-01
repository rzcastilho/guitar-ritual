defmodule Fretmonk.Billing.SubscriptionManagementTest do
  # The company simulator's down switch and reset are global, so this file runs alone.
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [event: 3, free!: 1, reduced: 1]
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{PlanSwitch, Sales, Subscription}
  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Billing.Workers.DeliverSubscriptionEmail

  setup do
    user = free!(user_fixture())
    %{user: user, scope: %Scope{user: user}}
  end

  describe "ever_paid?/1 and subscription_access/1" do
    test "a never-paid account: plans page while sales are open, not found when closed", %{
      scope: scope
    } do
      refute Billing.ever_paid?(scope)

      Sales.put(true, "test")
      assert Billing.subscription_access(scope) == :plans_page

      Sales.put(false, "test")
      assert Billing.subscription_access(scope) == :not_found
    end

    test "an account that paid gets the screen whatever the sales state", %{
      user: user,
      scope: scope
    } do
      card_account!(user)
      assert Billing.ever_paid?(scope)

      for open? <- [true, false] do
        Sales.put(open?, "test")
        assert Billing.subscription_access(scope) == :screen
      end
    end
  end

  describe "subscription_view/2" do
    test "a card subscriber: plan, price, short card form, next charge and one payment", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user, plan: :yearly, amount: 4900, currency: :usd)
      view = Billing.subscription_view(scope)

      assert %{kind: :card, state: :active, plan: :yearly, amount: 4900, currency: :usd} = view
      assert view.method == :card
      assert view.method_label == "Visa •••• 4242"
      assert view.next_charge_at == sub.current_period_end
      assert view.ends_at == nil
      assert view.last_known == false
      assert [%{amount: 4900, state: :paid, plan: :yearly}] = view.payments
      assert :cancel in view.actions
    end

    test "a cancelled subscription shows when Pro ends and offers to undo", %{
      user: user,
      scope: scope
    } do
      sub = user |> card_account!() |> cancel_at_period_end!()
      view = Billing.subscription_view(scope)

      assert %{kind: :card, state: :cancelled, next_charge_at: nil} = view
      assert view.ends_at == sub.current_period_end
      assert :undo_cancel in view.actions
      refute :cancel in view.actions
    end

    test "a Pix account: Pro until the period end, no renewal, buy again while sales are open",
         %{user: user, scope: scope} do
      Sales.put(true, "test")
      until = DateTime.add(DateTime.utc_now(:second), 10, :day)
      pix_account!(user, until)
      view = Billing.subscription_view(scope)

      assert %{kind: :pix, method: :pix, method_label: "Pix", next_charge_at: nil} = view
      assert view.ends_at == until
      assert view.actions == [:buy_again]

      Sales.put(false, "test")
      assert Billing.subscription_view(scope).actions == []
    end

    test "an ended subscription gives the reason and the date", %{user: user, scope: scope} do
      sub = ended_account!(user, :renewal_failed)
      view = Billing.subscription_view(scope)

      assert %{kind: :ended, state: :ended, ended_reason: :renewal_failed} = view
      assert view.ended_at
      assert view.next_charge_at == nil
      assert view.last_period_end == sub.current_period_end
    end

    test "a failed renewal in its grace shows the grace", %{user: user, scope: scope} do
      {_sub, grace} = grace_open_account!(user)
      view = Billing.subscription_view(scope)

      assert %{kind: :card, state: :past_due, next_charge_at: nil} = view
      assert view.grace.id == grace.id
    end

    test "payments are newest first and another account's are never listed", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      now = DateTime.utc_now(:second)
      newer = payment_fixture(sub, %{paid_at: DateTime.add(now, 1, :day)})
      other = free!(user_fixture())
      card_account!(other)

      view = Billing.subscription_view(scope)
      assert [%{id: first}, _older] = view.payments
      assert first == newer.id
      assert length(view.payments) == 2
    end
  end

  describe "get_receipt/2" do
    test "the owner gets the payment, the seller and the method", %{user: user, scope: scope} do
      sub = card_account!(user)
      payment = payment_fixture(sub)

      assert %{payment: %{id: id}, seller: seller, method_label: "Visa •••• 4242", state: :paid} =
               Billing.get_receipt(scope, payment.id)

      assert id == payment.id
      assert seller == Fretmonk.Entitlements.seller()
    end

    test "another owner, an unknown id and a malformed id all answer nil", %{
      user: user,
      scope: scope
    } do
      payment = user |> card_account!() |> payment_fixture()
      other = %Scope{user: free!(user_fixture())}

      assert Billing.get_receipt(other, payment.id) == nil
      assert Billing.get_receipt(scope, Ecto.UUID.generate()) == nil
      assert Billing.get_receipt(scope, "not-a-uuid") == nil
      assert Billing.get_receipt(scope, nil) == nil
    end
  end

  describe "cancel/1 and undo_cancel/1" do
    test "cancel stops the renewal at the period end, once: one event, one email job", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)

      assert {:ok, %{ends_at: ends_at}} = Billing.cancel(scope)
      assert ends_at == sub.current_period_end

      row = Repo.get!(Subscription, sub.id)
      assert row.cancel_effective_at == sub.current_period_end
      assert row.cancel_requested_at
      assert row.state == :active
      assert %{cancel_at_period_end: true} = Store.get_subscription(sub.provider_subscription_ref)

      assert [%{kind: :cancelled}] = events(sub)
      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)

      assert {:ok, :already} = Billing.cancel(scope)
      assert [_one] = events(sub)
      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)
    end

    test "cancel is allowed with sales closed (FR-017)", %{user: user, scope: scope} do
      card_account!(user)
      Sales.put(false, "test")

      assert {:ok, %{ends_at: %DateTime{}}} = Billing.cancel(scope)
    end

    test "cancel during a grace keeps Pro to the grace end (FR-008)", %{user: user, scope: scope} do
      {sub, grace} = grace_open_account!(user)

      assert {:ok, %{ends_at: ends_at}} = Billing.cancel(scope)
      assert ends_at == grace.grace_ends_at
      assert Repo.get!(Subscription, sub.id).cancel_effective_at == grace.grace_ends_at
    end

    test "undo_cancel takes it back and the next charge date is unchanged", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      {:ok, _} = Billing.cancel(scope)

      assert {:ok, %{next_charge_at: next}} = Billing.undo_cancel(scope)
      assert next == sub.current_period_end

      row = Repo.get!(Subscription, sub.id)
      assert row.cancel_effective_at == nil
      assert row.cancel_requested_at == nil
      assert row.current_period_end == sub.current_period_end

      assert %{cancel_at_period_end: false} =
               Store.get_subscription(sub.provider_subscription_ref)

      assert [:cancelled, :cancellation_undone] = Enum.map(events(sub), & &1.kind)

      assert {:ok, :already} = Billing.undo_cancel(scope)
      assert length(events(sub)) == 2
    end

    test "a second cancellation after an undo is a new effect with its own email", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      {:ok, _} = Billing.cancel(scope)
      {:ok, _} = Billing.undo_cancel(scope)
      assert {:ok, %{ends_at: _}} = Billing.cancel(scope)

      assert [:cancelled, :cancellation_undone, :cancelled] = Enum.map(events(sub), & &1.kind)
    end

    test "a scheduled switch is discarded by cancel, with no email of its own", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      switch = scheduled_switch!(sub)
      {:ok, _} = Billing.cancel(scope)

      assert Repo.get!(PlanSwitch, switch.id).state == :discarded
      assert [:cancelled, :switch_discarded] = events(sub) |> Enum.map(& &1.kind) |> Enum.sort()
      assert [event] = events(sub) |> Enum.filter(&(&1.kind == :cancelled))
      assert event.data["switch_discarded"] == true
      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)
    end

    test "not allowed without a live card subscription", %{user: user, scope: scope} do
      assert {:error, :not_allowed} = Billing.cancel(scope)
      assert {:error, :not_allowed} = Billing.undo_cancel(scope)

      ended_account!(user)
      assert {:error, :not_allowed} = Billing.cancel(scope)
      assert {:error, :not_allowed} = Billing.undo_cancel(scope)
    end

    test "a Pix payer has nothing to cancel", %{user: user, scope: scope} do
      pix_account!(user, DateTime.add(DateTime.utc_now(:second), 10, :day))
      assert {:error, :not_allowed} = Billing.cancel(scope)
    end

    test "undo is not allowed once the last Pro instant has passed", %{user: user, scope: scope} do
      sub = card_account!(user)

      sub
      |> Ecto.Changeset.change(
        cancel_requested_at: DateTime.add(DateTime.utc_now(:second), -2, :day),
        cancel_effective_at: DateTime.add(DateTime.utc_now(:second), -1, :day)
      )
      |> Repo.update!()

      assert {:error, :not_allowed} = Billing.undo_cancel(scope)
    end
  end

  describe "switch_summary/1" do
    test "shows the other plan at its full price in the subscription's currency and the date",
         %{user: user, scope: scope} do
      sub = card_account!(user, plan: :monthly, amount: 500, currency: :usd)

      assert {:ok, summary} = Billing.switch_summary(scope)

      assert summary == %{
               to_plan: :yearly,
               amount: 3900,
               currency: :usd,
               effective_at: sub.current_period_end
             }
    end

    test "a yearly subscriber is offered monthly", %{user: user, scope: scope} do
      card_account!(user, plan: :yearly, amount: 3900, currency: :brl)

      assert {:ok, %{to_plan: :monthly, amount: 1990, currency: :brl}} =
               Billing.switch_summary(scope)
    end

    test "not allowed for Pix, a cancelled subscription, a grace or an ended one", %{
      user: user,
      scope: scope
    } do
      assert {:error, {:not_allowed, :no_card_subscription}} = Billing.switch_summary(scope)

      pix_account!(user, DateTime.add(DateTime.utc_now(:second), 10, :day))
      assert {:error, {:not_allowed, :no_card_subscription}} = Billing.switch_summary(scope)
    end

    test "not allowed while cancelled", %{user: user, scope: scope} do
      user |> card_account!() |> cancel_at_period_end!()
      assert {:error, {:not_allowed, :cancelled}} = Billing.switch_summary(scope)
    end

    test "not allowed during a grace", %{user: user, scope: scope} do
      grace_open_account!(user)
      assert {:error, {:not_allowed, :past_due}} = Billing.switch_summary(scope)
    end

    test "not allowed once ended", %{user: user, scope: scope} do
      ended_account!(user)
      assert {:error, {:not_allowed, :no_card_subscription}} = Billing.switch_summary(scope)
    end
  end

  describe "confirm_switch/2 and undo_switch/1" do
    test "schedules at the company, captures the amount, one event and one email", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)

      assert {:ok, %PlanSwitch{} = switch} = Billing.confirm_switch(scope, 3900)
      assert %{state: :scheduled, from_plan: :monthly, to_plan: :yearly, amount: 3900} = switch
      assert switch.effective_at == sub.current_period_end

      row = Repo.get!(Subscription, sub.id)
      assert row.provider_schedule_ref
      assert row.plan == :monthly and row.amount == 500

      assert %{schedule_ref: schedule_ref} = Store.get_subscription(sub.provider_subscription_ref)
      assert schedule_ref == row.provider_schedule_ref

      assert [%{kind: :switch_scheduled}] = events(sub)
      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)

      assert {:ok, :already} = Billing.confirm_switch(scope, 3900)
      assert [_one] = events(sub)
      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)
      assert [_one] = Repo.all(PlanSwitch)
    end

    test "the amount shown as text (a button value) is accepted", %{user: user, scope: scope} do
      card_account!(user)
      assert {:ok, %PlanSwitch{amount: 3900}} = Billing.confirm_switch(scope, "3900")
    end

    test "a price that moved since the summary writes nothing and returns the new summary", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)

      assert {:error, {:price_changed, %{amount: 3900, to_plan: :yearly}}} =
               Billing.confirm_switch(scope, 3500)

      assert Repo.all(PlanSwitch) == []
      assert events(sub) == []
      assert [] = all_enqueued(worker: DeliverSubscriptionEmail)
    end

    test "not allowed for Pix, a cancelled subscription and a grace", %{user: user, scope: scope} do
      assert {:error, :not_allowed} = Billing.confirm_switch(scope, 3900)

      sub = card_account!(user)
      cancel_at_period_end!(sub)
      assert {:error, :not_allowed} = Billing.confirm_switch(scope, 3900)
    end

    test "not allowed during a grace", %{user: user, scope: scope} do
      grace_open_account!(user)
      assert {:error, :not_allowed} = Billing.confirm_switch(scope, 3900)
    end

    test "only one scheduled switch can exist per subscription (unique index)", %{user: user} do
      sub = card_account!(user)
      scheduled_switch!(sub)
      assert_raise Ecto.ConstraintError, fn -> scheduled_switch!(sub) end
    end

    test "undo drops the company's schedule, keeps plan and price, one event and email", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      {:ok, switch} = Billing.confirm_switch(scope, 3900)

      assert {:ok, :undone} = Billing.undo_switch(scope)

      assert Repo.get!(PlanSwitch, switch.id).state == :undone
      row = Repo.get!(Subscription, sub.id)
      assert row.provider_schedule_ref == nil
      assert row.plan == :monthly and row.amount == 500
      assert %{schedule_ref: nil} = Store.get_subscription(sub.provider_subscription_ref)

      assert [:switch_scheduled, :switch_undone] =
               events(sub) |> Enum.map(& &1.kind) |> Enum.sort()

      assert [_, _] = all_enqueued(worker: DeliverSubscriptionEmail)

      assert {:ok, :already} = Billing.undo_switch(scope)
      assert [_, _] = events(sub)
    end

    test "after an undo a new switch is a new effect with its own email", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      {:ok, _} = Billing.confirm_switch(scope, 3900)
      {:ok, :undone} = Billing.undo_switch(scope)
      assert {:ok, %PlanSwitch{state: :scheduled}} = Billing.confirm_switch(scope, 3900)

      assert [:switch_scheduled, :switch_scheduled, :switch_undone] =
               events(sub) |> Enum.map(& &1.kind) |> Enum.sort()
    end
  end

  describe "invoice.paid at the switch's effective_at" do
    test "applies the switch: new plan and amount, state applied, the payment is of the new plan",
         %{user: user, scope: scope} do
      sub = card_account!(user)
      {:ok, switch} = Billing.confirm_switch(scope, 3900)
      purchase = Repo.get!(Fretmonk.Billing.Purchase, sub.purchase_id)
      start = DateTime.to_unix(sub.current_period_end)

      event =
        Fretmonk.BillingFixtures.invoice_paid(purchase,
          invoice: "in_switch",
          subscription: sub.provider_subscription_ref,
          amount: 3900,
          period_start: start,
          period_end: start + 365 * 86_400
        )

      assert :ok = event |> Fretmonk.BillingFixtures.reduced() |> Billing.apply_event()

      assert Repo.get!(PlanSwitch, switch.id).state == :applied
      row = Repo.get!(Subscription, sub.id)
      assert %{plan: :yearly, amount: 3900, provider_schedule_ref: nil, state: :active} = row
      assert DateTime.to_unix(row.current_period_end) == start + 365 * 86_400

      view = Billing.subscription_view(scope)
      assert %{plan: :yearly, amount: 3900, switch: nil} = view
      assert :switch in view.actions
    end

    test "a renewal at the old amount while a switch is scheduled is a mismatch, not applied", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)
      {:ok, switch} = Billing.confirm_switch(scope, 3900)
      purchase = Repo.get!(Fretmonk.Billing.Purchase, sub.purchase_id)
      start = DateTime.to_unix(sub.current_period_end)

      event =
        Fretmonk.BillingFixtures.invoice_paid(purchase,
          invoice: "in_old",
          subscription: sub.provider_subscription_ref,
          amount: 500,
          period_start: start,
          period_end: start + 30 * 86_400
        )

      assert :ok = event |> Fretmonk.BillingFixtures.reduced() |> Billing.apply_event()
      assert Repo.get!(PlanSwitch, switch.id).state == :scheduled
      assert Repo.get!(Subscription, sub.id).plan == :monthly
    end
  end

  describe "start_card_change/2" do
    @urls %{
      success_url:
        "https://app.test/account/subscription/card/return?session_id={CHECKOUT_SESSION_ID}",
      cancel_url: "https://app.test/account/subscription/card/return?canceled=1"
    }

    test "sends the owner to the company's page and writes nothing", %{user: user, scope: scope} do
      sub = card_account!(user)

      assert {:ok, "/__simulated_payments/checkout/cs_setup_sim_" <> _} =
               Billing.start_card_change(scope, @urls)

      # The call log is shared with the other async modules: ours is in it, once.
      assert Enum.count(Store.calls(:start_card_change), &(&1 == sub.provider_subscription_ref)) ==
               1

      assert Repo.get!(Subscription, sub.id).card_last4 == "4242"
      assert Fretmonk.SubscriptionFixtures.events(sub) == []
    end

    test "also during a grace", %{user: user, scope: scope} do
      {_sub, _grace} = grace_open_account!(user)
      assert {:ok, _url} = Billing.start_card_change(scope, @urls)
    end

    test "not allowed for Pix or an ended subscription", %{user: user, scope: scope} do
      assert {:error, :not_allowed} = Billing.start_card_change(scope, @urls)

      pix_account!(user, DateTime.add(DateTime.utc_now(:second), 10, :day))
      assert {:error, :not_allowed} = Billing.start_card_change(scope, @urls)
    end

    test "not allowed once ended", %{user: user, scope: scope} do
      ended_account!(user, :cancelled)
      assert {:error, :not_allowed} = Billing.start_card_change(scope, @urls)
    end

    test "the company down: unavailable, nothing written", %{user: user, scope: scope} do
      sub = card_account!(user)
      Store.set_down(true)
      on_exit(fn -> Store.set_down(false) end)

      assert {:error, :provider_unavailable} = Billing.start_card_change(scope, @urls)
      assert Fretmonk.SubscriptionFixtures.events(sub) == []
    end
  end

  describe "checkout.session.completed / expired (mode=setup)" do
    setup %{user: user, scope: scope} do
      Store.reset()
      %{sub: card_account!(user), scope: scope}
    end

    defp setup_event(type, sub, attrs) do
      attrs = Map.new(attrs)

      event(attrs, type, %{
        "id" => "cs_setup_1",
        "mode" => "setup",
        "setup_intent" => "seti_cs_setup_1",
        "metadata" => %{"subscription_ref" => sub.provider_subscription_ref}
      })
    end

    defp apply_setup(type, sub, attrs \\ []),
      do: :ok = type |> setup_event(sub, attrs) |> reduced() |> Billing.apply_event()

    test "stores the short form, records card_changed once and sends one email", %{sub: sub} do
      Store.put_session("cs_setup_1", %{card: %{brand: "mastercard", last4: "5100"}})

      apply_setup("checkout.session.completed", sub)

      assert %{card_brand: "mastercard", card_last4: "5100"} = Repo.get!(Subscription, sub.id)

      assert [%{kind: :card_changed, data: %{"card_last4" => "5100"}}] =
               Fretmonk.SubscriptionFixtures.events(sub)

      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)

      assert Billing.subscription_view(%Scope{
               user: Repo.get!(Fretmonk.Accounts.User, sub.user_id)
             }).method_label =~ "5100"
    end

    test "the same confirmation twice changes and tells once", %{sub: sub} do
      apply_setup("checkout.session.completed", sub, event_id: "evt_a")
      apply_setup("checkout.session.completed", sub, event_id: "evt_b")

      assert [%{kind: :card_changed}] = Fretmonk.SubscriptionFixtures.events(sub)
      assert [_one] = all_enqueued(worker: DeliverSubscriptionEmail)
      assert [_one] = Store.calls(:attach_card)
    end

    test "active: the open invoice is not retried", %{sub: sub} do
      apply_setup("checkout.session.completed", sub)
      assert Store.calls(:retry_open_invoice) == []
    end

    test "past_due: the open invoice is retried with the new card" do
      {sub, _grace} = grace_open_account!(free!(user_fixture()))

      apply_setup("checkout.session.completed", sub)

      assert Store.calls(:retry_open_invoice) == [sub.provider_subscription_ref]
      assert [%{kind: :card_changed}] = Fretmonk.SubscriptionFixtures.events(sub)
    end

    test "expired: card_change_failed, no email, card unchanged", %{sub: sub} do
      apply_setup("checkout.session.expired", sub)

      assert [%{kind: :card_change_failed}] = Fretmonk.SubscriptionFixtures.events(sub)
      assert all_enqueued(worker: DeliverSubscriptionEmail) == []
      assert %{card_last4: "4242", card_brand: "visa"} = Repo.get!(Subscription, sub.id)
    end

    test "the company down: the job raises so Oban retries, nothing is written", %{sub: sub} do
      Store.set_down(true)
      on_exit(fn -> Store.set_down(false) end)

      assert_raise RuntimeError, fn -> apply_setup("checkout.session.completed", sub) end
      assert Fretmonk.SubscriptionFixtures.events(sub) == []
    end

    test "an ended subscription or an unknown one is ignored" do
      ended = ended_account!(free!(user_fixture()))
      apply_setup("checkout.session.completed", ended)
      assert Fretmonk.SubscriptionFixtures.events(ended) == []

      apply_setup("checkout.session.completed", %{provider_subscription_ref: "sub_nobody"})
    end

    test "card_change_outcome/2 follows the events by session reference", %{sub: sub, user: user} do
      scope = %Scope{user: user}
      assert Billing.card_change_outcome(scope, "cs_setup_1") == :pending

      apply_setup("checkout.session.completed", sub)
      assert Billing.card_change_outcome(scope, "cs_setup_1") == :changed
      assert Billing.card_change_outcome(scope, "cs_other") == :pending

      other = %Scope{user: free!(user_fixture())}
      assert Billing.card_change_outcome(other, "cs_setup_1") == :pending
    end
  end

  describe "refresh/1 (R-09)" do
    alias Fretmonk.Billing.PaymentIssue

    defp mismatch_issues(sub),
      do:
        Repo.all(
          from i in PaymentIssue,
            where: i.kind == :mismatch and i.provider_ref == ^sub.provider_subscription_ref
        )

    test "a company that agrees with the row changes nothing and records nothing", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)

      assert {:ok, view} = Billing.refresh(scope)
      assert view.state == :active
      assert view.last_known == false
      assert mismatch_issues(sub) == []
      assert Repo.get!(Subscription, sub.id).updated_at == sub.updated_at
    end

    test "a cancellation the row does not know is written, once, with one mismatch issue", %{
      user: user,
      scope: scope
    } do
      sub = card_account!(user)

      Store.put_subscription(sub.provider_subscription_ref, %{
        cancel_at_period_end: true,
        current_period_end: sub.current_period_end
      })

      assert {:ok, %{state: :cancelled}} = Billing.refresh(scope)
      assert Repo.get!(Subscription, sub.id).cancel_effective_at == sub.current_period_end
      assert [_one] = mismatch_issues(sub)

      assert {:ok, %{state: :cancelled}} = Billing.refresh(scope)
      assert [_one] = mismatch_issues(sub)
    end

    test "an answer older than a change of the row is not written over it", %{user: user} do
      sub = card_account!(user)
      seen = Map.take(sub, [:state, :cancel_effective_at, :current_period_end])
      seen = Map.merge(seen, Map.take(sub, [:provider_schedule_ref, :card_brand, :card_last4]))

      # The owner cancelled while the company was being read.
      cancelled = cancel_at_period_end!(sub)

      remote = %{
        status: "active",
        cancel_at_period_end: false,
        current_period_end: sub.current_period_end,
        schedule_ref: nil,
        card_brand: "visa",
        card_last4: "4242"
      }

      assert Billing.correct_drift(sub.id, remote, seen) == :same
      assert Repo.get!(Subscription, sub.id).cancel_effective_at == cancelled.cancel_effective_at
      assert mismatch_issues(sub) == []
    end

    test "an owner with no live subscription has nothing to read", %{user: user, scope: scope} do
      ended_account!(user)

      assert {:ok, %{kind: :ended}} = Billing.refresh(scope)
      assert all_enqueued(worker: Fretmonk.Billing.Workers.ReconcileSubscription) == []
    end

    test "ReconcileSubscription writes what the company really holds", %{user: user} do
      sub = card_account!(user)

      Store.put_subscription(sub.provider_subscription_ref, %{
        cancel_at_period_end: true,
        current_period_end: sub.current_period_end
      })

      assert :ok =
               perform_job(Fretmonk.Billing.Workers.ReconcileSubscription, %{
                 "subscription_id" => sub.id
               })

      assert Repo.get!(Subscription, sub.id).cancel_effective_at == sub.current_period_end
      assert [_one] = mismatch_issues(sub)
    end
  end

  describe "delete_notice/1 and end_for_deleted_account!/1" do
    alias Fretmonk.Billing.{RenewalGrace, SubscriptionEvent}
    alias Fretmonk.Billing.Workers.CancelDeletedSubscription

    test "the notice is shown for a subscription that has not ended, in any live form", %{
      user: user,
      scope: scope
    } do
      assert Billing.delete_notice(scope) == :none

      sub = card_account!(user)
      assert Billing.delete_notice(scope) == :subscription_ends

      cancel_at_period_end!(sub)
      assert Billing.delete_notice(scope) == :subscription_ends
    end

    test "no notice for an ended subscription, a Pix period or a missing scope", %{
      user: user,
      scope: scope
    } do
      ended_account!(user)
      assert Billing.delete_notice(scope) == :none

      pix = %Scope{user: free!(user_fixture())}
      pix_account!(pix.user, DateTime.add(DateTime.utc_now(:second), 10, :day))
      assert Billing.delete_notice(pix) == :none

      assert Billing.delete_notice(nil) == :none
    end

    test "ends the subscription for the deletion, drops the switch and queues the cancellation",
         %{user: user} do
      sub = card_account!(user)
      switch = scheduled_switch!(sub)

      assert :ok = Billing.end_for_deleted_account!(user.id)

      assert %{state: :ended, ended_reason: :account_deleted, ended_at: %DateTime{}} =
               Repo.get!(Subscription, sub.id)

      assert Repo.get!(PlanSwitch, switch.id).state == :discarded

      assert_enqueued(
        worker: CancelDeletedSubscription,
        args: %{"provider" => "simulated", "subscription_ref" => sub.provider_subscription_ref}
      )
    end

    test "the job holds no account id", %{user: user} do
      sub = card_account!(user)
      :ok = Billing.end_for_deleted_account!(user.id)

      [job] = all_enqueued(worker: CancelDeletedSubscription)
      assert Map.keys(job.args) |> Enum.sort() == ["provider", "subscription_ref"]
      refute inspect(job.args) =~ user.id
      assert job.args["subscription_ref"] == sub.provider_subscription_ref
    end

    test "closes an open grace as deleted", %{user: user} do
      {sub, grace} = grace_open_account!(user)

      assert :ok = Billing.end_for_deleted_account!(user.id)

      assert %{outcome: :deleted, closed_at: %DateTime{}} = Repo.get!(RenewalGrace, grace.id)
      assert Repo.get!(Subscription, sub.id).state == :ended
    end

    test "a subscription cancelled at period end is ended at once", %{user: user} do
      sub = user |> card_account!() |> cancel_at_period_end!()

      assert :ok = Billing.end_for_deleted_account!(user.id)
      assert Repo.get!(Subscription, sub.id).ended_reason == :account_deleted
    end

    test "sends no email and records one ended event", %{user: user} do
      sub = card_account!(user)
      :ok = Billing.end_for_deleted_account!(user.id)

      refute_enqueued(worker: DeliverSubscriptionEmail)

      assert [%SubscriptionEvent{kind: :ended, data: %{"reason" => "account_deleted"}}] =
               Fretmonk.SubscriptionFixtures.events(sub)
    end

    test "does nothing for an account without a live subscription", %{user: user} do
      assert :ok = Billing.end_for_deleted_account!(user.id)
      ended = ended_account!(free!(user_fixture()))
      assert :ok = Billing.end_for_deleted_account!(ended.user_id)

      assert Repo.get!(Subscription, ended.id).ended_reason == :cancelled
      assert all_enqueued(worker: CancelDeletedSubscription) == []
    end
  end
end
