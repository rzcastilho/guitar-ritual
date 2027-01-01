defmodule Fretmonk.Billing.Event do
  @moduledoc """
  Reduces a verified confirmation to the fields `Billing.apply_event/1` reads
  (contracts/webhook.md § 2). Nothing else of the payload is kept: no card data, no email, no
  address (R-14). The result has string keys, so it goes through Oban args unchanged.

  Spec 071 adds `invoice.payment_failed`, `customer.subscription.updated` and the `setup` mode of
  the checkout session events (contracts/billing-api.md § Event application). The only card
  facts kept are the brand and the last four digits, and only when they have that shape.
  """

  @types ~w(checkout.session.completed checkout.session.expired invoice.paid invoice.payment_failed
            payment_intent.succeeded payment_intent.payment_failed payment_intent.canceled
            customer.subscription.updated customer.subscription.deleted charge.refunded
            charge.dispute.created)

  @doc "The event types that reach `ApplyEvent`."
  @spec types() :: [String.t()]
  def types, do: @types

  @doc "`{:ok, reduced}` for a handled type, `:ignore` for anything else or a malformed event."
  @spec reduce(term()) :: {:ok, map()} | :ignore
  def reduce(%{"id" => id, "type" => type, "data" => %{"object" => %{} = object}})
      when is_binary(id) and type in @types,
      do: {:ok, Map.merge(%{"event_id" => id, "type" => type}, fields(type, object))}

  def reduce(_event), do: :ignore

  defp fields("checkout.session.completed", object) do
    %{
      "object_id" => str(object["id"]),
      "mode" => str(object["mode"]),
      "purchase_id" => purchase_id(object),
      "subscription" => session_subscription(object),
      "setup_ref" => str(object["setup_intent"]),
      "payment_status" => str(object["payment_status"])
    }
  end

  defp fields("checkout.session.expired", object) do
    %{
      "object_id" => str(object["id"]),
      "mode" => str(object["mode"]),
      "purchase_id" => purchase_id(object),
      "subscription" => session_subscription(object)
    }
  end

  defp fields("invoice.paid", object) do
    period = object |> get_in(["lines", "data"]) |> List.wrap() |> List.first() |> period()

    %{
      "object_id" => str(object["id"]),
      "subscription" => str(object["subscription"]),
      "amount" => int(object["amount_paid"]),
      "currency" => str(object["currency"]),
      "period_start" => int(period["start"]),
      "period_end" => int(period["end"]),
      "purchase_id" => str(get_in(object, ["subscription_details", "metadata", "purchase_id"])),
      "paid_at" => int(get_in(object, ["status_transitions", "paid_at"])),
      "billing_reason" => str(object["billing_reason"])
    }
    |> Map.merge(card(object))
  end

  defp fields("invoice.payment_failed", object) do
    period = object |> get_in(["lines", "data"]) |> List.wrap() |> List.first() |> period()

    %{
      "object_id" => str(object["id"]),
      "subscription" => str(object["subscription"]),
      "due_at" => int(period["start"]) || int(object["period_start"]),
      "attempt" => int(object["attempt_count"]),
      "billing_reason" => str(object["billing_reason"])
    }
  end

  defp fields("customer.subscription.updated", object) do
    %{
      "object_id" => str(object["id"]),
      "status" => str(object["status"]),
      "cancel_at_period_end" => object["cancel_at_period_end"] == true,
      "current_period_end" => int(object["current_period_end"]) || item_period_end(object),
      "schedule_ref" => schedule_ref(object["schedule"])
    }
  end

  defp fields("payment_intent.succeeded", object) do
    %{
      "object_id" => str(object["id"]),
      "amount" => int(object["amount_received"]),
      "currency" => str(object["currency"]),
      "methods" => object["payment_method_types"] |> List.wrap() |> Enum.filter(&is_binary/1),
      "purchase_id" => purchase_id(object),
      "created" => int(object["created"])
    }
  end

  defp fields(type, object)
       when type in ["payment_intent.payment_failed", "payment_intent.canceled"],
       do: %{"object_id" => str(object["id"]), "purchase_id" => purchase_id(object)}

  defp fields("customer.subscription.deleted", object),
    do: %{"object_id" => str(object["id"])}

  defp fields(type, object) when type in ["charge.refunded", "charge.dispute.created"] do
    %{
      "object_id" => str(object["payment_intent"]) || str(object["invoice"]),
      "amount" => int(object["amount"]),
      "currency" => str(object["currency"])
    }
  end

  # The card that paid, as the short form only (R-04): brand in the company's lower-case words and
  # four digits. Anything else is dropped, so no other card fact can reach a job's args.
  defp card(object) do
    card =
      get_in(object, ["charge", "payment_method_details", "card"]) ||
        get_in(object, ["payment_method_details", "card"]) || %{}

    %{"card_brand" => brand(card["brand"]), "card_last4" => last4(card["last4"])}
  end

  defp brand(value) when is_binary(value) do
    value = String.downcase(value)
    if value =~ ~r/\A[a-z_]{1,16}\z/, do: value
  end

  defp brand(_value), do: nil

  defp last4(value) when is_binary(value), do: if(value =~ ~r/\A[0-9]{4}\z/, do: value)
  defp last4(_value), do: nil

  # A setup session has no subscription of its own: the product put its reference in the metadata.
  defp session_subscription(object),
    do: str(object["subscription"]) || str(get_in(object, ["metadata", "subscription_ref"]))

  defp item_period_end(object) do
    object |> get_in(["items", "data"]) |> List.wrap() |> List.first() |> item_end()
  end

  defp item_end(%{"current_period_end" => value}), do: int(value)
  defp item_end(_item), do: nil

  defp schedule_ref(value) when is_binary(value), do: value
  defp schedule_ref(%{"id" => value}) when is_binary(value), do: value
  defp schedule_ref(_value), do: nil

  defp period(%{"period" => %{} = period}), do: period
  defp period(_line), do: %{}

  defp purchase_id(object), do: str(get_in(object, ["metadata", "purchase_id"]))

  defp str(value) when is_binary(value), do: value
  defp str(_value), do: nil

  defp int(value) when is_integer(value), do: value
  defp int(_value), do: nil
end
