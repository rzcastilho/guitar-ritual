defmodule Fretmonk.BillingFixtures do
  @moduledoc """
  Payment events as the company sends them, and the reduced form `Billing.apply_event/1` reads,
  for the billing tests (spec 070).
  """
  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Billing.{Event, ProEntitlement, Purchase, Signature, Subscription}
  alias Fretmonk.Repo

  @secret "whsec_simulated_payments"

  def secret, do: @secret

  @doc """
  Puts `user` on Free, as the billing tests start from an unpaid account. Its trial, if any, goes
  too, so an account made while sales were open is a plain Free one (spec 072, R-17).
  """
  def free!(user) do
    Repo.delete_all(from(t in Fretmonk.Billing.Trial, where: t.user_id == ^user.id))
    user |> Ecto.Changeset.change(tier: :free) |> Repo.update!()
  end

  def purchase_fixture(user, attrs \\ %{}) do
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

  @doc """
  Makes `user` a card subscriber: a paid purchase, an active subscription and the entitlement, the
  rows a verified first invoice leaves. Returns the subscription.
  """
  def subscribe!(user, attrs \\ []) do
    attrs = Map.new(attrs)
    plan = Map.get(attrs, :plan, :monthly)
    amount = Map.get(attrs, :amount, 500)
    currency = Map.get(attrs, :currency, :usd)
    period_end = Map.get(attrs, :period_end, DateTime.add(DateTime.utc_now(:second), 20, :day))

    purchase =
      purchase_fixture(user, %{plan: plan, amount: amount, currency: currency, state: :paid})

    Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: period_end, source: :card})
    user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()

    Repo.insert!(%Subscription{
      user_id: user.id,
      purchase_id: purchase.id,
      plan: plan,
      currency: currency,
      amount: amount,
      provider_subscription_ref: "sub_#{System.unique_integer([:positive])}",
      state: :active,
      current_period_end: period_end
    })
  end

  @doc """
  Makes `user` a Pix buyer whose Pro ends at `paid_until`: a paid Pix purchase and the entitlement.
  """
  def pix_period!(user, paid_until, attrs \\ []) do
    attrs = Map.new(attrs)

    purchase_fixture(user, %{
      plan: Map.get(attrs, :plan, :monthly),
      method: :pix,
      currency: :brl,
      amount: Map.get(attrs, :amount, 1900),
      state: :paid
    })

    Repo.insert!(%ProEntitlement{user_id: user.id, paid_until: paid_until, source: :pix})
    user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
  end

  def invoice_paid(purchase, attrs \\ []) do
    attrs = Map.new(attrs)
    start = Map.get(attrs, :period_start, 1_800_000_000)
    finish = Map.get(attrs, :period_end, start + 30 * 86_400)

    event(attrs, "invoice.paid", %{
      "id" => Map.get(attrs, :invoice, "in_1"),
      "subscription" => Map.get(attrs, :subscription, "sub_1"),
      "amount_paid" => Map.get(attrs, :amount, purchase.amount),
      "currency" => Map.get(attrs, :currency, "usd"),
      "lines" => %{"data" => [%{"period" => %{"start" => start, "end" => finish}}]},
      "subscription_details" => %{"metadata" => %{"purchase_id" => purchase.id}},
      "status_transitions" => %{"paid_at" => start}
    })
  end

  def pix_succeeded(purchase, attrs \\ []) do
    attrs = Map.new(attrs)

    event(attrs, "payment_intent.succeeded", %{
      "id" => Map.get(attrs, :intent, "pi_1"),
      "amount_received" => Map.get(attrs, :amount, purchase.amount),
      "currency" => Map.get(attrs, :currency, "brl"),
      "payment_method_types" => Map.get(attrs, :methods, ["pix"]),
      "metadata" => %{"purchase_id" => purchase.id},
      "created" => Map.get(attrs, :created, 1_800_000_000)
    })
  end

  def session_event(type, purchase, attrs \\ []) do
    attrs = Map.new(attrs)

    event(attrs, type, %{
      "id" => "cs_1",
      "subscription" => Map.get(attrs, :subscription),
      "payment_status" => "paid",
      "metadata" => %{"purchase_id" => purchase.id}
    })
  end

  def intent_event(type, purchase, attrs \\ []) do
    attrs = Map.new(attrs)
    event(attrs, type, %{"id" => "pi_1", "metadata" => %{"purchase_id" => purchase.id}})
  end

  def event(attrs, type, object),
    do: %{
      "id" => Map.get(attrs, :event_id, "evt_#{System.unique_integer([:positive])}"),
      "type" => type,
      "data" => %{"object" => object}
    }

  @doc "The reduced event `ApplyEvent` receives."
  def reduced(event) do
    {:ok, reduced} = Event.reduce(event)
    reduced
  end

  @doc "`{raw_body, signature_header}` of `event`, signed with the test secret."
  def signed(event, secret \\ @secret) do
    body = Jason.encode!(event)
    {body, Signature.sign(secret, body)}
  end
end
