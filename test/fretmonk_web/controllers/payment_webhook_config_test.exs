defmodule FretmonkWeb.PaymentWebhookConfigTest do
  # Changes the payment provider and its keys, which are global application env: never concurrent
  use FretmonkWeb.ConnCase, async: false

  import Fretmonk.BillingFixtures

  @path "/webhooks/payments/stripe"

  setup do
    user = user_fixture()
    %{purchase: purchase_fixture(user)}
  end

  defp deliver(conn, body, header) do
    conn
    |> put_req_header("content-type", "application/json")
    |> put_req_header("stripe-signature", header)
    |> post(@path, body)
  end

  test "no secret configured answers 404", %{conn: conn, purchase: purchase} do
    original = Application.get_env(:fretmonk, Fretmonk.Billing)
    Application.put_env(:fretmonk, Fretmonk.Billing, provider: Fretmonk.Billing.Stripe)

    stripe = Application.get_env(:fretmonk, Fretmonk.Billing.Stripe)

    Application.put_env(
      :fretmonk,
      Fretmonk.Billing.Stripe,
      Keyword.delete(stripe, :webhook_secret)
    )

    on_exit(fn ->
      Application.put_env(:fretmonk, Fretmonk.Billing, original)
      Application.put_env(:fretmonk, Fretmonk.Billing.Stripe, stripe)
    end)

    {body, header} = signed(invoice_paid(purchase))
    assert conn |> deliver(body, header) |> response(404) == ""
  end
end
