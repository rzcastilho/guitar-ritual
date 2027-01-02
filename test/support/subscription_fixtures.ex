defmodule Fretmonk.SubscriptionFixtures do
  @moduledoc """
  Accounts in each state the subscription screen and its actions meet (spec 071): a card payer,
  a Pix payer, an ended subscription, an open renewal grace, a cancellation at period end. They
  build on the billing fixtures of spec 070 (`Fretmonk.BillingFixtures`) and write the rows a
  verified event would have left, so a test starts from a known state without going through the
  company.
  """
  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Billing.{
    Payment,
    PlanSwitch,
    ProEntitlement,
    Purchase,
    RenewalGrace,
    Subscription,
    SubscriptionEvent
  }

  alias Fretmonk.{BillingFixtures, Repo}

  @doc "A paid card payer: active subscription, a Visa 4242 on it, one receipt."
  @spec card_account!(Fretmonk.Accounts.User.t(), keyword()) :: Subscription.t()
  def card_account!(user, attrs \\ []) do
    attrs = Map.new(attrs)

    subscription =
      user
      |> BillingFixtures.subscribe!(attrs)
      |> set!(%{card_brand: "visa", card_last4: "4242"})

    started = DateTime.add(subscription.current_period_end, -period_days(subscription.plan), :day)
    payment_fixture(subscription, %{paid_at: started, covers_from: started})

    subscription
  end

  @doc "A Pix payer whose Pro ends at `paid_until`, with one receipt and no subscription."
  @spec pix_account!(Fretmonk.Accounts.User.t(), DateTime.t(), keyword()) :: Payment.t()
  def pix_account!(user, paid_until, attrs \\ []) do
    plan = Keyword.get(attrs, :plan, :monthly)
    amount = Keyword.get(attrs, :amount, 1900)

    BillingFixtures.pix_period!(user, paid_until, attrs)

    purchase = Repo.one!(from p in Purchase, where: p.user_id == ^user.id and p.method == :pix)
    started = DateTime.add(paid_until, -period_days(plan), :day)

    Repo.insert!(
      struct!(%Payment{user_id: user.id, purchase_id: purchase.id}, %{
        provider: "simulated",
        provider_ref: "pi_#{System.unique_integer([:positive])}",
        method: :pix,
        amount: amount,
        currency: :brl,
        plan: plan,
        paid_at: started,
        covers_from: started,
        covers_until: paid_until
      })
    )
  end

  @doc """
  An account whose subscription ended for `reason` (`:cancelled`, `:renewal_failed`,
  `:account_deleted`) and whose Pro ended with it: Free tier, `pro_ended_*` on the entitlement.
  """
  @spec ended_account!(Fretmonk.Accounts.User.t(), atom(), keyword()) :: Subscription.t()
  def ended_account!(user, reason \\ :cancelled, attrs \\ []) do
    ended_at = Keyword.get(attrs, :ended_at, DateTime.add(DateTime.utc_now(:second), -1, :day))
    subscription = card_account!(user, Keyword.put_new(attrs, :period_end, ended_at))

    Repo.update_all(from(e in ProEntitlement, where: e.user_id == ^user.id),
      set: [pro_ended_at: ended_at, pro_ended_reason: pro_reason(reason)]
    )

    Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
      set: [tier: :free]
    )

    set!(subscription, %{
      state: :ended,
      ended_at: ended_at,
      ended_reason: reason,
      cancel_effective_at: if(reason == :cancelled, do: ended_at)
    })
  end

  @doc """
  An account in the grace of a failed renewal: `past_due`, one open `renewal_graces` row and Pro
  paid until the grace ends. `due_at` defaults to one day ago, the grace lasts the configured days.
  """
  @spec grace_open_account!(Fretmonk.Accounts.User.t(), keyword()) ::
          {Subscription.t(), RenewalGrace.t()}
  def grace_open_account!(user, attrs \\ []) do
    due_at = Keyword.get(attrs, :due_at, DateTime.add(DateTime.utc_now(:second), -1, :day))
    grace_ends_at = DateTime.add(due_at, Fretmonk.Entitlements.renewal_grace_days(), :day)

    subscription =
      user
      |> card_account!(Keyword.put(attrs, :period_end, due_at))
      |> set!(%{state: :past_due, current_period_end: due_at})

    Repo.update_all(from(e in ProEntitlement, where: e.user_id == ^user.id),
      set: [paid_until: grace_ends_at]
    )

    grace =
      Repo.insert!(
        struct!(%RenewalGrace{subscription_id: subscription.id}, %{
          due_at: due_at,
          grace_ends_at: grace_ends_at,
          attempts: Keyword.get(attrs, :attempts, 1),
          provider_invoice_ref: "in_failed_#{System.unique_integer([:positive])}"
        })
      )

    {subscription, grace}
  end

  @doc "Marks the subscription as cancelled at the end of its paid period."
  @spec cancel_at_period_end!(Subscription.t()) :: Subscription.t()
  def cancel_at_period_end!(%Subscription{} = subscription) do
    set!(subscription, %{
      cancel_requested_at: DateTime.utc_now(:second),
      cancel_effective_at: subscription.current_period_end
    })
  end

  @doc "A scheduled switch of `subscription` to the other plan at its period end."
  @spec scheduled_switch!(Subscription.t(), keyword()) :: PlanSwitch.t()
  def scheduled_switch!(%Subscription{} = subscription, attrs \\ []) do
    to_plan = Keyword.get(attrs, :to_plan, other_plan(subscription.plan))

    Repo.insert!(
      struct!(%PlanSwitch{subscription_id: subscription.id}, %{
        from_plan: subscription.plan,
        to_plan: to_plan,
        currency: subscription.currency,
        amount: Keyword.get(attrs, :amount, 3900),
        effective_at: subscription.current_period_end,
        state: :scheduled
      })
    )
  end

  @doc "A receipt for `subscription`: one paid payment of its plan and card."
  @spec payment_fixture(Subscription.t(), map()) :: Payment.t()
  def payment_fixture(%Subscription{} = subscription, attrs \\ %{}) do
    paid_at = Map.get(attrs, :paid_at, DateTime.utc_now(:second))
    covers_from = Map.get(attrs, :covers_from, paid_at)

    Repo.insert!(
      struct!(
        %Payment{
          user_id: subscription.user_id,
          purchase_id: subscription.purchase_id,
          subscription_id: subscription.id
        },
        Map.merge(
          %{
            provider: "simulated",
            provider_ref: "in_#{System.unique_integer([:positive])}",
            method: :card,
            amount: subscription.amount,
            currency: subscription.currency,
            plan: subscription.plan,
            card_brand: subscription.card_brand,
            card_last4: subscription.card_last4,
            paid_at: paid_at,
            covers_from: covers_from,
            covers_until: DateTime.add(covers_from, period_days(subscription.plan), :day)
          },
          Map.drop(attrs, [:paid_at, :covers_from])
        )
      )
    )
  end

  @doc "The events recorded for `subscription`, oldest first."
  @spec events(Subscription.t()) :: [SubscriptionEvent.t()]
  def events(%Subscription{id: id}),
    do: Repo.all(from e in SubscriptionEvent, where: e.subscription_id == ^id, order_by: e.id)

  defp set!(%Subscription{} = subscription, changes),
    do: subscription |> Ecto.Changeset.change(changes) |> Repo.update!()

  defp period_days(:monthly), do: 30
  defp period_days(:yearly), do: 365

  defp other_plan(:monthly), do: :yearly
  defp other_plan(:yearly), do: :monthly

  defp pro_reason(:cancelled), do: :cancelled
  defp pro_reason(:renewal_failed), do: :renewal_failed
  defp pro_reason(_other), do: nil
end
