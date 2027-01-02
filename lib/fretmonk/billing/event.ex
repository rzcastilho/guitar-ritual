defmodule Fretmonk.Billing.Event do
  @moduledoc """
  Reduces a verified confirmation to the fields `Billing.apply_event/1` reads
  (contracts/webhook.md § 2). Nothing else of the payload is kept: no card data, no email, no
  address (R-14). The result has string keys, so it goes through Oban args unchanged.
  """

  @types ~w(checkout.session.completed checkout.session.expired invoice.paid
            payment_intent.succeeded payment_intent.payment_failed payment_intent.canceled
            customer.subscription.deleted charge.refunded charge.dispute.created)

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
      "purchase_id" => purchase_id(object),
      "subscription" => str(object["subscription"]),
      "payment_status" => str(object["payment_status"])
    }
  end

  defp fields("checkout.session.expired", object),
    do: %{"purchase_id" => purchase_id(object)}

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
      "paid_at" => int(get_in(object, ["status_transitions", "paid_at"]))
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

  defp period(%{"period" => %{} = period}), do: period
  defp period(_line), do: %{}

  defp purchase_id(object), do: str(get_in(object, ["metadata", "purchase_id"]))

  defp str(value) when is_binary(value), do: value
  defp str(_value), do: nil

  defp int(value) when is_integer(value), do: value
  defp int(_value), do: nil
end
