defmodule Fretmonk.BillingTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures
  import Fretmonk.SubscriptionFixtures
  import Fretmonk.TrialFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{PaymentIssue, ProEntitlement, Purchase, Sales, Subscription}
  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Billing.Workers.VoidPurchase

  defp scope_for(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}

  defp purchase_for(user, attrs \\ %{}) do
    Repo.insert!(
      struct!(
        %Purchase{
          user_id: user.id,
          plan: :monthly,
          method: :card,
          currency: :usd,
          amount: 500,
          state: :awaiting_payment,
          age_confirmed_at: DateTime.utc_now(:second),
          provider: "simulated"
        },
        attrs
      )
    )
  end

  describe "get_purchase/2" do
    test "returns the account's own purchase" do
      user = user_fixture()
      purchase = purchase_for(user)

      assert %Purchase{id: id} = Billing.get_purchase(scope_for(user), purchase.id)
      assert id == purchase.id
    end

    test "another account's purchase is nil" do
      owner = user_fixture()
      other = user_fixture()
      purchase = purchase_for(owner)

      assert Billing.get_purchase(scope_for(other), purchase.id) == nil
    end

    test "an unknown, malformed or missing id is nil" do
      scope = scope_for(user_fixture())

      assert Billing.get_purchase(scope, Ecto.UUID.generate()) == nil
      assert Billing.get_purchase(scope, "not-a-uuid") == nil
      assert Billing.get_purchase(scope, nil) == nil
      assert Billing.get_purchase(nil, Ecto.UUID.generate()) == nil
    end

    test "a purchase whose account was deleted belongs to nobody" do
      user = user_fixture()
      purchase = purchase_for(user)
      Repo.delete!(user)

      assert Repo.get!(Purchase, purchase.id).user_id == nil
      assert Billing.get_purchase(scope_for(user), purchase.id) == nil
    end
  end

  describe "topic/1 and subscribe/1" do
    test "the topic names the account" do
      assert Billing.topic("abc") == "billing:user:abc"
    end

    test "a subscriber receives what is broadcast on the account topic" do
      user = user_fixture()
      assert :ok = Billing.subscribe(scope_for(user))

      Phoenix.PubSub.broadcast(Fretmonk.PubSub, Billing.topic(user.id), {:tier_changed, :pro})
      assert_receive {:tier_changed, :pro}
    end
  end

  describe "list_issues/1" do
    defp issue!(kind, inserted_at) do
      Repo.insert!(%PaymentIssue{
        kind: kind,
        inserted_at: inserted_at,
        provider_ref: "ref-#{kind}"
      })
    end

    test "lists newest first and filters by kind and date" do
      older = issue!(:forged, ~U[2027-01-01 10:00:00Z])
      newer = issue!(:mismatch, ~U[2027-01-03 10:00:00Z])

      assert Enum.map(Billing.list_issues(), & &1.id) == [newer.id, older.id]
      assert Enum.map(Billing.list_issues(kind: :forged), & &1.id) == [older.id]
      assert Enum.map(Billing.list_issues(since: ~D[2027-01-02]), & &1.id) == [newer.id]
      assert Enum.map(Billing.list_issues(limit: 1), & &1.id) == [newer.id]
    end
  end

  describe "record_issue/1" do
    test "stores the kind, the reference, the amount and the currency" do
      user = user_fixture()

      issue =
        Billing.record_issue(%{
          kind: :mismatch,
          user_id: user.id,
          provider_ref: "in_1",
          amount: 500,
          currency: :usd
        })

      assert %PaymentIssue{
               kind: :mismatch,
               user_id: user_id,
               provider_ref: "in_1",
               amount: 500,
               currency: :usd
             } =
               Repo.get!(PaymentIssue, issue.id)

      assert user_id == user.id
    end

    test "needs no account" do
      assert %PaymentIssue{kind: :forged, user_id: nil} = Billing.record_issue(%{kind: :forged})
    end
  end

  describe "summary/3" do
    @now ~U[2027-03-15 10:30:00Z]

    defp choice(plan, currency, method), do: %{plan: plan, currency: currency, method: method}

    test "yearly in dollars shows 3900 and the next charge one year out" do
      user = user_fixture()

      assert {:ok, summary} =
               Billing.summary(choice(:yearly, :usd, :card), scope_for(user), @now)

      assert summary.amount == 3900
      assert summary.currency == :usd
      assert summary.renews?
      assert summary.starts_at == @now
      assert summary.next_charge_at == ~U[2028-03-15 10:30:00Z]
      assert summary.ends_at == nil
    end

    test "monthly clamps the day to a shorter month" do
      user = user_fixture()
      now = ~U[2027-01-31 08:00:00Z]

      assert {:ok, %{amount: 500, next_charge_at: ~U[2027-02-28 08:00:00Z]}} =
               Billing.summary(choice(:monthly, :usd, :card), scope_for(user), now)
    end

    test "Pix does not renew and shows when Pro ends" do
      user = user_fixture()

      assert {:ok, summary} = Billing.summary(choice(:monthly, :brl, :pix), scope_for(user), @now)

      refute summary.renews?
      assert summary.currency == :brl
      assert summary.next_charge_at == nil
      assert summary.ends_at == ~U[2027-04-15 10:30:00Z]
      assert summary.starts_at == @now
    end

    test "BRL card renews at the reais price" do
      user = user_fixture()

      assert {:ok, %{amount: amount, renews?: true, currency: :brl}} =
               Billing.summary(choice(:yearly, :brl, :card), scope_for(user), @now)

      assert {:ok, ^amount} = Fretmonk.Entitlements.price(:brl, :yearly)
    end

    test "card inside the last 7 days of a Pix period starts when that period ends" do
      user = user_fixture()
      paid_until = DateTime.add(@now, 3, :day)
      Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix})

      assert {:ok, summary} =
               Billing.summary(choice(:monthly, :brl, :card), scope_for(user), @now)

      assert summary.starts_at == paid_until
      assert summary.next_charge_at == Fretmonk.Billing.Period.add(paid_until, :monthly)

      assert {:ok, pix} = Billing.summary(choice(:monthly, :brl, :pix), scope_for(user), @now)
      assert pix.starts_at == paid_until
      assert pix.ends_at == Fretmonk.Billing.Period.add(paid_until, :monthly)
    end

    test "a Pix period with more than 7 days left is not a tail, nor is a live subscription" do
      far = user_fixture()
      far_end = DateTime.add(@now, 20, :day)
      Repo.insert!(%ProEntitlement{user_id: far.id, paid_until: far_end, source: :pix})
      assert {:current, %{ends_at: ^far_end}} = Billing.plan_view(scope_for(far), @now)

      subscribed = user_fixture()
      near = DateTime.add(@now, 2, :day)
      Repo.insert!(%ProEntitlement{user_id: subscribed.id, paid_until: near, source: :pix})

      purchase = purchase_for(subscribed)

      Repo.insert!(%Subscription{
        user_id: subscribed.id,
        purchase_id: purchase.id,
        plan: :monthly,
        currency: :usd,
        amount: 500,
        provider_subscription_ref: "sub_1",
        state: :active,
        current_period_end: near
      })

      assert {:current, %{renews?: true, next_charge_at: ^near}} =
               Billing.plan_view(scope_for(subscribed), @now)
    end

    test "Pix in dollars and unknown values are refused" do
      scope = scope_for(user_fixture())

      assert {:error, :invalid_choice} =
               Billing.summary(choice(:monthly, :usd, :pix), scope, @now)

      assert {:error, :invalid_choice} =
               Billing.summary(choice(:weekly, :usd, :card), scope, @now)
    end
  end

  describe "start_purchase/2 by card" do
    setup do
      Sales.put(true, "test")
      on_exit(&Store.reset/0)
      %{user: Fretmonk.BillingFixtures.free!(user_fixture())}
    end

    defp card_choice(attrs \\ %{}),
      do: Map.merge(%{plan: :yearly, currency: :usd, method: :card, age_confirmed: true}, attrs)

    test "without the age box nothing is started", %{user: user} do
      assert {:error, :age_not_confirmed} =
               Billing.start_purchase(scope_for(user), card_choice(%{age_confirmed: false}))

      assert {:error, :age_not_confirmed} =
               Billing.start_purchase(scope_for(user), Map.delete(card_choice(), :age_confirmed))

      assert Repo.all(Purchase) == []
    end

    test "with sales closed nothing is started", %{user: user} do
      Sales.put(false, "test")
      assert {:error, :sales_closed} = Billing.start_purchase(scope_for(user), card_choice())
      assert Repo.all(Purchase) == []
      assert Store.calls() == []
    end

    test "an account on Pro with a live subscription is refused" do
      subscribed = Fretmonk.BillingFixtures.free!(user_fixture())
      existing = purchase_for(subscribed, %{state: :paid})

      Repo.insert!(%Subscription{
        user_id: subscribed.id,
        purchase_id: existing.id,
        plan: :monthly,
        currency: :usd,
        amount: 500,
        provider_subscription_ref: "sub_live",
        state: :active,
        current_period_end: DateTime.add(DateTime.utc_now(:second), 10, :day)
      })

      assert {:error, :already_pro} =
               Billing.start_purchase(scope_for(subscribed), card_choice())
    end

    test "the provider being down leaves no purchase behind", %{user: user} do
      Store.set_down(true)

      assert {:error, :provider_unavailable} =
               Billing.start_purchase(scope_for(user), card_choice())

      assert Repo.all(Purchase) == []
      refute_enqueued(worker: VoidPurchase)
    end

    test "success returns the company's page and keeps one awaiting purchase", %{user: user} do
      assert {:ok, %{redirect_url: "/__simulated_payments/checkout/" <> session}} =
               Billing.start_purchase(scope_for(user), card_choice())

      assert [purchase] = Repo.all(Purchase)
      assert purchase.state == :awaiting_payment
      assert purchase.user_id == user.id
      assert purchase.method == :card
      assert purchase.plan == :yearly
      assert purchase.currency == :usd
      assert purchase.amount == 3900
      assert purchase.provider == "simulated"
      assert purchase.provider_session_ref == session
      assert purchase.age_confirmed_at
      assert purchase.starts_at == nil

      assert Store.get_session(session).opts.success_url =~
               "/account/pro/return?purchase=#{purchase.id}"
    end

    test "a second call voids the first and leaves one payable purchase", %{user: user} do
      assert {:ok, _} = Billing.start_purchase(scope_for(user), card_choice())
      [first] = Repo.all(Purchase)
      assert {:ok, _} = Billing.start_purchase(scope_for(user), card_choice())

      assert_enqueued(worker: VoidPurchase, args: %{"purchase_id" => first.id})
      assert [_, _] = Repo.all(Purchase)
      assert [%{id: id}] = Repo.all(from p in Purchase, where: p.id != ^first.id)
      refute_enqueued(worker: VoidPurchase, args: %{"purchase_id" => id})
    end

    test "inside the last 7 days of a Pix period the first charge waits for the period's end" do
      user = Fretmonk.BillingFixtures.free!(user_fixture())
      paid_until = DateTime.add(DateTime.utc_now(:second), 3, :day)
      Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix})

      assert {:ok, _} =
               Billing.start_purchase(
                 scope_for(user),
                 card_choice(%{currency: :brl, plan: :monthly})
               )

      assert [%Purchase{starts_at: starts_at}] = Repo.all(Purchase)
      assert starts_at == paid_until
    end
  end

  describe "start_purchase/2 and new_pix_code/1 by Pix" do
    setup do
      Sales.put(true, "test")
      on_exit(&Store.reset/0)
      %{user: Fretmonk.BillingFixtures.free!(user_fixture())}
    end

    defp pix_choice(attrs \\ %{}),
      do: Map.merge(%{plan: :monthly, currency: :brl, method: :pix, age_confirmed: true}, attrs)

    defp awaiting, do: Repo.all(from p in Purchase, where: p.state == :awaiting_payment)

    test "starts one awaiting purchase that expires 30 minutes later and holds the code", %{
      user: user
    } do
      before = DateTime.utc_now(:second)
      assert {:ok, %Purchase{} = purchase} = Billing.start_purchase(scope_for(user), pix_choice())

      assert purchase.state == :awaiting_payment
      assert purchase.method == :pix
      assert purchase.currency == :brl
      assert is_binary(purchase.pix_code)
      assert String.starts_with?(purchase.pix_qr_url, "https://")
      assert purchase.provider_payment_ref
      assert DateTime.diff(purchase.expires_at, before) in 1800..1802
      assert [%Purchase{id: id}] = Repo.all(Purchase)
      assert id == purchase.id
    end

    test "the reminder box is stored as given and is off by default", %{user: user} do
      assert {:ok, %Purchase{pix_reminder_opt_in: false}} =
               Billing.start_purchase(scope_for(user), pix_choice())

      assert {:ok, %Purchase{pix_reminder_opt_in: true}} =
               Billing.start_purchase(scope_for(user), pix_choice(%{pix_reminder_opt_in: true}))
    end

    test "a card purchase never stores the reminder choice", %{user: user} do
      assert {:ok, %{redirect_url: _}} =
               Billing.start_purchase(
                 scope_for(user),
                 card_choice(%{pix_reminder_opt_in: true})
               )

      assert [%Purchase{pix_reminder_opt_in: false}] = Repo.all(Purchase)
    end

    test "Pix in dollars is refused and starts nothing", %{user: user} do
      assert {:error, :invalid_choice} =
               Billing.start_purchase(scope_for(user), pix_choice(%{currency: :usd}))

      assert Repo.all(Purchase) == []
    end

    test "the age box, the sales state and the company are checked before anything is made", %{
      user: user
    } do
      assert {:error, :age_not_confirmed} =
               Billing.start_purchase(scope_for(user), pix_choice(%{age_confirmed: false}))

      Store.set_down(true)

      assert {:error, :provider_unavailable} =
               Billing.start_purchase(scope_for(user), pix_choice())

      Store.set_down(false)
      Sales.put(false, "test")
      assert {:error, :sales_closed} = Billing.start_purchase(scope_for(user), pix_choice())
      assert Repo.all(Purchase) == []
    end

    test "an account already on Pro with more than 7 days left is refused" do
      user = Fretmonk.BillingFixtures.free!(user_fixture())
      user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
      paid_until = DateTime.add(DateTime.utc_now(:second), 20, :day)
      Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix})

      assert {:error, :already_pro} = Billing.start_purchase(scope_for(user), pix_choice())
      assert Repo.all(Purchase) == []
    end

    test "asking for a new code voids every earlier unpaid one, so one is usable", %{user: user} do
      assert {:ok, first} = Billing.start_purchase(scope_for(user), pix_choice())
      assert {:ok, second} = Billing.new_pix_code(scope_for(user))
      assert {:ok, third} = Billing.new_pix_code(scope_for(user))

      assert_enqueued(worker: VoidPurchase, args: %{"purchase_id" => first.id})
      assert_enqueued(worker: VoidPurchase, args: %{"purchase_id" => second.id})
      refute_enqueued(worker: VoidPurchase, args: %{"purchase_id" => third.id})
      assert third.pix_code != first.pix_code

      assert :ok = perform_job(VoidPurchase, %{"purchase_id" => first.id})
      assert :ok = perform_job(VoidPurchase, %{"purchase_id" => second.id})
      assert [%Purchase{id: id}] = awaiting()
      assert id == third.id
    end

    test "a new code repeats the last choice, reminder box included", %{user: user} do
      {:ok, _} =
        Billing.start_purchase(
          scope_for(user),
          pix_choice(%{plan: :yearly, pix_reminder_opt_in: true})
        )

      assert {:ok, %Purchase{plan: :yearly, method: :pix, pix_reminder_opt_in: true}} =
               Billing.new_pix_code(scope_for(user))
    end

    test "a new code with no earlier Pix purchase is refused", %{user: user} do
      assert {:error, :invalid_choice} = Billing.new_pix_code(scope_for(user))
    end

    test "plan_view shows the running code, and the offers once it is gone", %{user: user} do
      assert {:offers, %{tail_of: nil}} = Billing.plan_view(scope_for(user))
      assert {:ok, purchase} = Billing.start_purchase(scope_for(user), pix_choice())

      assert {:pix_pending, %Purchase{id: id}} = Billing.plan_view(scope_for(user))
      assert id == purchase.id

      later = DateTime.add(DateTime.utc_now(:second), 31, :minute)
      assert {:offers, _} = Billing.plan_view(scope_for(user), later)
    end

    test "inside the last 7 days of a Pix period a card purchase waits for the end, Pix starts at it" do
      user = Fretmonk.BillingFixtures.free!(user_fixture())
      paid_until = DateTime.add(DateTime.utc_now(:second), 3, :day)
      Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix})

      assert {:offers, %{tail_of: ^paid_until}} = Billing.plan_view(scope_for(user))

      assert {:ok, %Purchase{starts_at: starts_at}} =
               Billing.start_purchase(scope_for(user), pix_choice())

      assert starts_at == paid_until

      assert {:ok, %{redirect_url: _}} =
               Billing.start_purchase(
                 scope_for(user),
                 card_choice(%{currency: :brl, plan: :monthly})
               )

      assert [%{starts_at: ^paid_until}, %{starts_at: ^paid_until}] =
               Repo.all(from p in Purchase, order_by: p.inserted_at)
    end

    test "a payment of a purchase in the tail covers the end of the period to one period later" do
      user = Fretmonk.BillingFixtures.free!(user_fixture())
      user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
      paid_until = DateTime.add(DateTime.utc_now(:second), 3, :day)
      Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix})
      assert {:ok, purchase} = Billing.start_purchase(scope_for(user), pix_choice())

      created = DateTime.to_unix(DateTime.utc_now(:second))

      :ok =
        purchase
        |> Fretmonk.BillingFixtures.pix_succeeded(created: created, amount: purchase.amount)
        |> Fretmonk.BillingFixtures.reduced()
        |> Billing.apply_event()

      assert [%{covers_from: from, covers_until: until}] = Repo.all(Fretmonk.Billing.Payment)
      assert from == paid_until
      assert until == Fretmonk.Billing.Period.add(paid_until, :monthly)
      assert Repo.get!(ProEntitlement, user.id).paid_until == until
    end
  end

  describe "one purchase at a time (US5)" do
    import Fretmonk.BillingFixtures, only: [free!: 1, subscribe!: 1, pix_period!: 2, reduced: 1]

    setup do
      Sales.put(true, "test")
      on_exit(&Store.reset/0)
      %{user: free!(user_fixture())}
    end

    defp open_choice(method),
      do: %{
        plan: :monthly,
        currency: if(method == :pix, do: :brl, else: :usd),
        method: method,
        age_confirmed: true
      }

    defp payable(user_id),
      do:
        Repo.all(
          from p in Purchase, where: p.user_id == ^user_id and p.state == :awaiting_payment
        )

    test "two starts at the same moment leave one answer to pay and void the other", %{user: user} do
      results =
        1..2
        |> Task.async_stream(
          fn _ -> Billing.start_purchase(scope_for(user), open_choice(:card)) end,
          max_concurrency: 2,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.all?(results, &match?({:ok, %{redirect_url: _}}, &1))
      assert [_, _] = Repo.all(Purchase)

      for %Purchase{id: id, state: :awaiting_payment} <- Repo.all(Purchase),
          Repo.exists?(from(j in Oban.Job, where: j.args["purchase_id"] == ^id)),
          do: assert(:ok = Billing.void_purchase(id))

      assert [_only] = payable(user.id)
      assert [%{state: :voided}] = Repo.all(from p in Purchase, where: p.state == :voided)
    end

    test "starting by card voids an open Pix code", %{user: user} do
      assert {:ok, pix} = Billing.start_purchase(scope_for(user), open_choice(:pix))

      assert {:ok, %{redirect_url: _}} =
               Billing.start_purchase(scope_for(user), open_choice(:card))

      assert_enqueued(worker: VoidPurchase, args: %{"purchase_id" => pix.id})
      assert :ok = Billing.void_purchase(pix.id)

      assert %Purchase{state: :voided, pix_code: nil} = Repo.get!(Purchase, pix.id)
      assert [%Purchase{method: :card}] = payable(user.id)
      assert pix.id in Store.calls(:void)
    end

    test "starting by Pix voids an open card session", %{user: user} do
      assert {:ok, %{redirect_url: _}} =
               Billing.start_purchase(scope_for(user), open_choice(:card))

      [card] = payable(user.id)
      assert {:ok, %Purchase{} = pix} = Billing.start_purchase(scope_for(user), open_choice(:pix))

      assert_enqueued(worker: VoidPurchase, args: %{"purchase_id" => card.id})
      assert :ok = Billing.void_purchase(card.id)

      assert %Purchase{state: :voided} = Repo.get!(Purchase, card.id)
      assert [%Purchase{id: id}] = payable(user.id)
      assert id == pix.id
    end

    test "once one purchase is paid the other start is stopped before payment", %{user: user} do
      assert {:ok, %{redirect_url: _}} =
               Billing.start_purchase(scope_for(user), open_choice(:card))

      [first] = payable(user.id)
      assert :ok = Billing.apply_event(reduced(Fretmonk.BillingFixtures.invoice_paid(first)))

      assert {:error, :already_pro} =
               Billing.start_purchase(scope_for(user), open_choice(:card))

      assert {:error, :already_pro} =
               Billing.start_purchase(scope_for(user), open_choice(:pix))

      assert payable(user.id) == []
    end

    test "a subscriber and a Pix buyer with more than 7 days left are stopped", %{user: user} do
      subscribe!(user)
      assert {:error, :already_pro} = Billing.start_purchase(scope_for(user), open_choice(:card))
      assert payable(user.id) == []

      pix_user = free!(user_fixture())
      pix_period!(pix_user, DateTime.add(DateTime.utc_now(:second), 20, :day))

      assert {:error, :already_pro} =
               Billing.start_purchase(scope_for(pix_user), open_choice(:pix))

      assert payable(pix_user.id) == []
    end

    test "a second card payment that still succeeds is recorded, cancelled at the company, never renewed",
         %{user: user} do
      assert {:ok, %{redirect_url: _}} =
               Billing.start_purchase(scope_for(user), open_choice(:card))

      [first] = payable(user.id)
      assert :ok = Billing.apply_event(reduced(Fretmonk.BillingFixtures.invoice_paid(first)))

      second = Fretmonk.BillingFixtures.purchase_fixture(user, %{state: :voided})

      assert :ok =
               Billing.apply_event(
                 reduced(
                   Fretmonk.BillingFixtures.invoice_paid(second,
                     invoice: "in_second",
                     subscription: "sub_second"
                   )
                 )
               )

      assert [%PaymentIssue{kind: :duplicate_paid}] =
               Enum.filter(Billing.list_issues(), &(&1.kind == :duplicate_paid))

      assert [_one] = Repo.all(Subscription)
      assert [_, _] = Repo.all(Fretmonk.Billing.Payment)

      assert_enqueued(
        worker: Fretmonk.Billing.Workers.CancelDuplicateSubscription,
        args: %{"subscription_ref" => "sub_second"}
      )
    end

    test "a second Pix payment that still succeeds is recorded as duplicate_paid", %{user: user} do
      assert {:ok, %Purchase{} = first} =
               Billing.start_purchase(scope_for(user), open_choice(:pix))

      assert :ok = Billing.apply_event(reduced(Fretmonk.BillingFixtures.pix_succeeded(first)))

      late =
        Fretmonk.BillingFixtures.purchase_fixture(user, %{
          method: :pix,
          currency: :brl,
          amount: first.amount,
          state: :voided
        })

      assert :ok =
               Billing.apply_event(
                 reduced(Fretmonk.BillingFixtures.pix_succeeded(late, intent: "pi_late"))
               )

      assert [%PaymentIssue{kind: :duplicate_paid}] =
               Enum.filter(Billing.list_issues(), &(&1.kind == :duplicate_paid))

      assert [_, _] = Repo.all(Fretmonk.Billing.Payment)
    end

    test "a trial account buys and paid_until counts from the payment, with no gap", %{user: user} do
      user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
      assert {:offers, %{tail_of: nil}} = Billing.plan_view(scope_for(user))

      assert {:ok, %{redirect_url: _}} =
               Billing.start_purchase(scope_for(user), open_choice(:card))

      [purchase] = payable(user.id)
      event = Fretmonk.BillingFixtures.invoice_paid(purchase)
      assert :ok = Billing.apply_event(reduced(event))

      entitlement = Repo.get!(ProEntitlement, user.id)
      assert entitlement.paid_until == DateTime.from_unix!(1_800_000_000 + 30 * 86_400)
      assert Repo.get!(Fretmonk.Accounts.User, user.id).tier == :pro
    end
  end

  describe "return_view/2" do
    test "maps each purchase state to what the page after the company's page shows" do
      user = user_fixture()
      scope = scope_for(user)

      assert {:confirming, _} = Billing.return_view(scope, purchase_for(user).id)
      assert {:refused, _} = Billing.return_view(scope, purchase_for(user, %{state: :refused}).id)
      assert :offers = Billing.return_view(scope, purchase_for(user, %{state: :cancelled}).id)
      assert :offers = Billing.return_view(scope, purchase_for(user, %{state: :expired}).id)
      assert :offers = Billing.return_view(scope, Ecto.UUID.generate())
      assert :offers = Billing.return_view(scope, nil)
      assert :offers = Billing.return_view(scope_for(user_fixture()), purchase_for(user).id)
    end

    test "a paid purchase shows plan, amount, currency and the next charge" do
      user = user_fixture()
      purchase = purchase_for(user, %{state: :paid})
      until = ~U[2027-04-15 10:00:00Z]

      Repo.insert!(%Fretmonk.Billing.Payment{
        user_id: user.id,
        purchase_id: purchase.id,
        provider: "simulated",
        provider_ref: "in_x",
        method: :card,
        amount: 500,
        currency: :usd,
        paid_at: ~U[2027-03-15 10:00:00Z],
        covers_from: ~U[2027-03-15 10:00:00Z],
        covers_until: until
      })

      assert {:paid, %{plan: :monthly, amount: 500, currency: :usd, next_charge_at: ^until}} =
               Billing.return_view(scope_for(user), purchase.id)
    end
  end

  describe "end_paid_periods/1 with trials (spec 072, FR-017)" do
    @now ~U[2027-03-10 12:00:00Z]

    setup do
      Sales.put(true, "test")
      :ok
    end

    defp tier_of(user), do: Repo.reload!(user).tier
    defp later(seconds), do: DateTime.add(@now, seconds, :second)

    test "a paid period that ends inside a running trial keeps Pro" do
      user = user_fixture()
      pix_period!(user, later(-60))
      trial_fixture(user, state: :running, starts_at: later(-5 * 86_400))

      assert Billing.end_paid_periods(@now) == 0
      assert tier_of(user) == :pro
    end

    test "a paid period that ends after the trial ended moves to Free" do
      user = user_fixture()
      pix_period!(user, later(-60))
      trial_fixture(user, state: :ended, starts_at: later(-15 * 86_400))

      assert Billing.end_paid_periods(@now) == 1
      assert tier_of(user) == :free
    end

    test "a paid period ending while a converted trial still runs keeps Pro" do
      user = user_fixture()
      pix_period!(user, later(-60))
      trial_fixture(user, state: :converted, starts_at: later(-5 * 86_400))

      assert Billing.end_paid_periods(@now) == 0
      assert tier_of(user) == :pro
    end

    test "a renewal grace that ends while the trial is still running keeps Pro" do
      user = user_fixture()
      {_subscription, grace} = grace_open_account!(user, due_at: later(-8 * 86_400 + 3_600))
      trial_fixture(user, state: :running, starts_at: later(-5 * 86_400))

      assert Billing.end_paid_periods(grace.grace_ends_at) == 0
      assert tier_of(user) == :pro
    end

    test "a renewal grace that ends after the trial ended moves to Free" do
      user = user_fixture()
      {_subscription, grace} = grace_open_account!(user, due_at: later(-8 * 86_400 + 3_600))
      trial_fixture(user, state: :ended, starts_at: later(-16 * 86_400))

      assert Billing.end_paid_periods(grace.grace_ends_at) == 1
      assert tier_of(user) == :free
    end
  end
end
