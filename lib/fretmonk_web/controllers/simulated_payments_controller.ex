# Compiled only with the simulated payments (dev, test, e2e; spec 070, R-01).
if Application.compile_env(:fretmonk, :simulated_payments, false) do
  defmodule FretmonkWeb.SimulatedPaymentsController do
    @moduledoc """
    The simulated payment company's hosted card page: the stand-in for the company's page the buyer
    is sent to. The buyer pays, has the card refused or leaves; paying and refusing send a signed
    confirmation to the webhook, leaving sends nothing.
    """
    use FretmonkWeb, :controller

    alias Fretmonk.Billing.{Purchase, Subscription}
    alias Fretmonk.Billing.SimulatedProvider.{Store, Webhook}
    alias Fretmonk.Repo

    @doc "`GET /__simulated_payments/checkout/:session`."
    def checkout(conn, %{"session" => session}) do
      case Store.get_session(session) do
        %{kind: :setup} -> card_page(conn, session)
        _purchase_or_unknown -> purchase_page(conn, session)
      end
    end

    defp purchase_page(conn, session) do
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

    # The company's page where a card is changed (setup mode): no amount, a card to accept, refuse
    # or leave. The card is the company's own test card, its last four digits the only thing typed.
    defp card_page(conn, session) do
      case setup_session(session) do
        {:ok, _purchase, _urls} ->
          conn
          |> put_resp_header("cache-control", "no-store")
          |> assign(:current_scope, nil)
          |> render(:card_change, session: session)

        :error ->
          conn |> put_status(:not_found) |> text("unknown checkout session")
      end
    end

    @doc "`POST /__simulated_payments/checkout/:session/decide`: `action` is pay, refuse or leave."
    def decide(conn, %{"session" => session, "action" => action} = params) do
      case Store.get_session(session) do
        %{kind: :setup} -> decide_card(conn, session, action, params)
        _purchase_or_unknown -> decide_purchase(conn, session, action)
      end
    end

    defp decide_purchase(conn, session, action) do
      case session_purchase(session) do
        {:ok, purchase, opts} -> redirect(conn, external: answer(action, purchase, opts))
        :error -> conn |> put_status(:not_found) |> text("unknown checkout session")
      end
    end

    defp decide_card(conn, session, action, params) do
      case setup_session(session) do
        {:ok, purchase, urls} ->
          redirect(conn, external: answer_card(action, purchase, session, urls, params))

        :error ->
          conn |> put_status(:not_found) |> text("unknown checkout session")
      end
    end

    defp answer_card("pay", purchase, session, urls, params) do
      last4 =
        if is_binary(params["last4"]) and params["last4"] =~ ~r/\A[0-9]{4}\z/,
          do: params["last4"],
          else: "4242"

      stored = Store.get_session(session)
      Store.put_session(session, Map.put(stored, :card, %{brand: "visa", last4: last4}))
      Webhook.setup_completed(purchase, session)
      String.replace(urls.success_url, "{CHECKOUT_SESSION_ID}", session)
    end

    defp answer_card("refuse", purchase, session, urls, _params) do
      Webhook.setup_expired(purchase, session)
      String.replace(urls.success_url, "{CHECKOUT_SESSION_ID}", session)
    end

    defp answer_card(_leave, _purchase, _session, urls, _params), do: urls.cancel_url

    defp answer("pay", purchase, opts) do
      Webhook.pay_card(purchase)
      opts.success_url
    end

    defp answer("refuse", purchase, opts) do
      Webhook.refuse(purchase)
      opts.success_url
    end

    defp answer(_leave, _purchase, opts), do: opts.cancel_url

    defp setup_session(session) do
      with %{kind: :setup, subscription_ref: ref, urls: %{} = urls} <- Store.get_session(session),
           %Subscription{purchase_id: purchase_id} <-
             Repo.get_by(Subscription, provider_subscription_ref: ref),
           %Purchase{} = purchase <- Repo.get(Purchase, purchase_id) do
        {:ok, purchase, urls}
      else
        _unknown -> :error
      end
    end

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
