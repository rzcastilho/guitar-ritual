defmodule FretmonkWeb.PaymentWebhookController do
  @moduledoc """
  Receives the payment company's confirmations (spec 070, contracts/http-routes.md § 4, webhook.md).

  No session, no CSRF, and never the sales state (FR-017). The body is trusted only when its
  `Stripe-Signature` verifies over the raw bytes; an unverifiable one is `400` with an empty body
  and one `forged` issue. A verified one is reduced to the fields the apply rules read, recorded
  once per event id, queued, and answered `200 {}`. With no signing secret configured the route
  does not exist as far as callers can tell (`404`). Nothing of the body is logged or stored.
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Event, Provider, Signature}

  @doc "`POST /webhooks/payments/stripe`."
  def create(conn, _params) do
    case Provider.adapter().webhook_secret() do
      secret when is_binary(secret) and secret != "" -> verify(conn, secret)
      _unset -> send_resp(conn, :not_found, "")
    end
  end

  defp verify(conn, secret) do
    raw_body = conn.assigns[:raw_body] || ""
    [header | _] = get_req_header(conn, "stripe-signature") ++ [nil]

    case Signature.verify(header, raw_body, secret) do
      :ok -> accept(conn, raw_body)
      {:error, _reason} -> reject(conn, raw_body)
    end
  end

  defp accept(conn, raw_body) do
    with {:ok, event} <- Jason.decode(raw_body),
         {:ok, reduced} <- Event.reduce(event) do
      {:ok, _result} = Billing.receive_event(reduced)
    end

    json(conn, %{})
  end

  defp reject(conn, raw_body) do
    Billing.record_issue(%{kind: :forged, provider_ref: event_id(raw_body)})
    send_resp(conn, :bad_request, "")
  end

  defp event_id(raw_body) do
    case Jason.decode(raw_body) do
      {:ok, %{"id" => id}} when is_binary(id) -> String.slice(id, 0, 255)
      _other -> nil
    end
  end
end
