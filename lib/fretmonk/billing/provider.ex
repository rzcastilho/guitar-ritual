defmodule Fretmonk.Billing.Provider do
  @moduledoc """
  The payment company behind one boundary (research R-01; contracts/webhook.md § 4).

  `config :fretmonk, Fretmonk.Billing, provider: Module` selects the adapter: `Fretmonk.Billing.Stripe`
  in production, `Fretmonk.Billing.SimulatedProvider` in dev, test and e2e. Each call has a 10 s
  timeout and no retry inside the request, so the page answers at once (FR-021); an error means
  nothing was made.
  """

  alias Fretmonk.Billing.Purchase

  @type error :: :provider_unavailable | :not_configured

  @type card_checkout_opts :: %{
          success_url: String.t(),
          cancel_url: String.t(),
          email: String.t(),
          defer_until: DateTime.t() | nil
        }

  @doc "Starts a hosted card checkout; the buyer is sent to `redirect_url`."
  @callback start_card_checkout(Purchase.t(), card_checkout_opts()) ::
              {:ok, %{session_ref: String.t(), redirect_url: String.t()}} | {:error, error()}

  @doc "Starts a Pix payment valid for `ttl_s` seconds and returns the code to show."
  @callback start_pix(Purchase.t(), ttl_s :: pos_integer()) ::
              {:ok,
               %{
                 payment_ref: String.t(),
                 code: String.t(),
                 qr_url: String.t(),
                 expires_at: DateTime.t()
               }}
              | {:error, error()}

  @doc "Card: expires the checkout session. Pix: cancels the payment."
  @callback void(Purchase.t()) :: :ok | {:error, term()}

  @doc "Cancels a subscription at once, with no further renewal."
  @callback cancel_subscription(subscription_ref :: String.t()) :: :ok | {:error, term()}

  @doc "The secret that signs confirmations, or `nil` when none is configured."
  @callback webhook_secret() :: String.t() | nil

  @doc "The configured adapter module."
  @spec adapter() :: module()
  def adapter do
    :fretmonk
    |> Application.get_env(Fretmonk.Billing, [])
    |> Keyword.get(:provider, Fretmonk.Billing.Stripe)
  end
end
