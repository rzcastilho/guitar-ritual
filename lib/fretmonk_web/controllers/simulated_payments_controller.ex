# Compiled only with the simulated payments (dev, test, e2e; spec 070, R-01).
if Application.compile_env(:fretmonk, :simulated_payments, false) do
  defmodule FretmonkWeb.SimulatedPaymentsController do
    @moduledoc """
    The simulated payment company's hosted card page: the stand-in for the company's page the buyer
    is sent to. The buyer pays, has the card refused or leaves; paying and refusing send a signed
    confirmation to the webhook, leaving sends nothing.
    """
    use FretmonkWeb, :controller

    alias Fretmonk.Billing.Purchase
    alias Fretmonk.Billing.SimulatedProvider.{Store, Webhook}
    alias Fretmonk.Repo

    @doc "`GET /__simulated_payments/checkout/:session`."
    def checkout(conn, %{"session" => session}) do
      case session_purchase(session) do
        {:ok, purchase, _opts} ->
          conn
          |> put_resp_header("cache-control", "no-store")
          |> assign(:current_scope, nil)
          |> render(:checkout, session: session, purchase: purchase)

        :error ->
          conn |> put_status(:not_found) |> text("unknown checkout session")
      end
    end

    @doc "`POST /__simulated_payments/checkout/:session/decide`: `action` is pay, refuse or leave."
    def decide(conn, %{"session" => session, "action" => action}) do
      case session_purchase(session) do
        {:ok, purchase, opts} -> redirect(conn, external: answer(action, purchase, opts))
        :error -> conn |> put_status(:not_found) |> text("unknown checkout session")
      end
    end

    defp answer("pay", purchase, opts) do
      Webhook.pay_card(purchase)
      opts.success_url
    end

    defp answer("refuse", purchase, opts) do
      Webhook.refuse(purchase)
      opts.success_url
    end

    defp answer(_leave, _purchase, opts), do: opts.cancel_url

    defp session_purchase(session) do
      with %{purchase_id: purchase_id, opts: %{} = opts} <- Store.get_session(session),
           %Purchase{} = purchase <- Repo.get(Purchase, purchase_id) do
        {:ok, purchase, opts}
      else
        _unknown -> :error
      end
    end
  end

  defmodule FretmonkWeb.SimulatedPaymentsHTML do
    @moduledoc false
    use FretmonkWeb, :html

    embed_templates "simulated_payments_html/*"
  end
end
