# Compiled only when the simulated payments are enabled (dev, test, e2e); a production build has
# no such module (R-01), like `Fretmonk.Accounts.SimulatedGoogle`.
if Application.compile_env(:fretmonk, :simulated_payments, false) do
  defmodule Fretmonk.Billing.SimulatedProvider do
    @moduledoc """
    A local stand-in for the payment company. It makes up session and payment references, a Pix
    code and a QR address, records the `void/1` and `cancel_subscription/1` calls in
    `SimulatedProvider.Store`, and can be switched "down" to answer `{:error, :provider_unavailable}`.
    Confirmations it sends are signed with `webhook_secret/0`.
    """
    @behaviour Fretmonk.Billing.Provider

    alias Fretmonk.Billing.SimulatedProvider.Store

    @webhook_secret "whsec_simulated_payments"

    @impl true
    def start_card_checkout(purchase, opts) when is_map(opts) do
      with :ok <- check_up() do
        session_ref = "cs_sim_" <> token()
        Store.put_session(session_ref, %{purchase_id: purchase.id, opts: opts})

        {:ok,
         %{
           session_ref: session_ref,
           redirect_url: "/__simulated_payments/checkout/" <> session_ref
         }}
      end
    end

    @impl true
    def start_pix(purchase, ttl_s) when is_integer(ttl_s) and ttl_s > 0 do
      with :ok <- check_up() do
        payment_ref = "pi_sim_" <> token()

        expires_at =
          DateTime.utc_now() |> DateTime.add(ttl_s, :second) |> DateTime.truncate(:second)

        Store.put_session(payment_ref, %{purchase_id: purchase.id, ttl_s: ttl_s})

        {:ok,
         %{
           payment_ref: payment_ref,
           code: "00020126SIMULATEDPIX" <> String.upcase(token()),
           qr_url: "https://simulated.payments.test/pix/" <> payment_ref <> ".png",
           expires_at: expires_at
         }}
      end
    end

    @impl true
    def void(purchase) do
      Store.record(:void, purchase.id)
      :ok
    end

    @impl true
    def cancel_subscription(subscription_ref) when is_binary(subscription_ref) do
      Store.record(:cancel_subscription, subscription_ref)
      :ok
    end

    @impl true
    def webhook_secret, do: @webhook_secret

    defp check_up do
      if Store.down?(), do: {:error, :provider_unavailable}, else: :ok
    end

    defp token, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
  end
end
