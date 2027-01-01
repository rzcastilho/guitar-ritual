defmodule Fretmonk.Billing.Provider do
  @moduledoc """
  The payment company behind one boundary (research R-01; contracts/webhook.md § 4).

  `config :fretmonk, Fretmonk.Billing, provider: Module` selects the adapter: `Fretmonk.Billing.Stripe`
  in production, `Fretmonk.Billing.SimulatedProvider` in dev, test and e2e. Each call has a 10 s
  timeout and no retry inside the request, so the page answers at once (FR-021); an error means
  nothing was made.

  The subscription callbacks of spec 071 (contracts/billing-api.md) are called from screens through
  `call/2`, which bounds the wait by `Fretmonk.Entitlements.provider_wait_ms/0` (FR-022).
  """

  alias Fretmonk.Entitlements

  alias Fretmonk.Billing.Purchase

  @type plan :: :monthly | :yearly
  @type currency :: :usd | :brl

  @type subscription_state :: %{
          status: String.t(),
          cancel_at_period_end: boolean(),
          current_period_end: DateTime.t(),
          schedule_ref: String.t() | nil,
          card_brand: String.t() | nil,
          card_last4: String.t() | nil
        }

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

  @doc "Stops the renewal at the end of the paid period (spec 071, R-01)."
  @callback cancel_at_period_end(subscription_ref :: String.t()) :: :ok | {:error, error()}

  @doc "Undoes `cancel_at_period_end/1` while the paid period has not ended."
  @callback resume(subscription_ref :: String.t()) :: :ok | {:error, error()}

  @doc "Schedules the change to `plan` at `effective_at`, the current period end (R-02)."
  @callback schedule_switch(subscription_ref :: String.t(), %{
              plan: plan(),
              currency: currency(),
              amount: pos_integer(),
              effective_at: DateTime.t()
            }) :: {:ok, %{schedule_ref: String.t()}} | {:error, error()}

  @doc "Releases a scheduled switch, leaving the subscription on its current plan."
  @callback unschedule_switch(subscription_ref :: String.t(), schedule_ref :: String.t()) ::
              :ok | {:error, error()}

  @doc "Starts the hosted page where the card is replaced; no card field is in the product (R-03)."
  @callback start_card_change(subscription_ref :: String.t(), %{
              success_url: String.t(),
              cancel_url: String.t()
            }) :: {:ok, %{session_ref: String.t(), redirect_url: String.t()}} | {:error, error()}

  @doc "Makes the card saved by the setup session the subscription's card; returns its short form."
  @callback attach_card(subscription_ref :: String.t(), setup_ref :: String.t()) ::
              {:ok, %{brand: String.t(), last4: String.t()}} | {:error, error()}

  @doc """
  Asks the company to charge the open invoice now. `ref` is the failed invoice
  (`renewal_graces.provider_invoice_ref`) or the subscription whose latest invoice is open.
  """
  @callback retry_open_invoice(ref :: String.t()) :: :ok | {:error, error()}

  @doc "Reads the subscription as the company holds it (R-09)."
  @callback fetch_subscription(subscription_ref :: String.t()) ::
              {:ok, subscription_state()} | {:error, error()}

  @doc "The secret that signs confirmations, or `nil` when none is configured."
  @callback webhook_secret() :: String.t() | nil

  @doc "The configured adapter module."
  @spec adapter() :: module()
  def adapter do
    :fretmonk
    |> Application.get_env(Fretmonk.Billing, [])
    |> Keyword.get(:provider, Fretmonk.Billing.Stripe)
  end

  @doc """
  Calls `fun` of the configured adapter with `args`, waiting at most
  `Fretmonk.Entitlements.provider_wait_ms/0`. A timeout, an exit or an exception answers
  `{:error, :provider_unavailable}`: the caller writes nothing and lets the company be read later
  (FR-022, R-09).
  """
  @spec call(atom(), [term()]) :: term() | {:error, :provider_unavailable}
  def call(fun, args) when is_atom(fun) and is_list(args) do
    adapter = adapter()

    task =
      Task.async(fn ->
        try do
          apply(adapter, fun, args)
        rescue
          _exception -> {:error, :provider_unavailable}
        catch
          _kind, _reason -> {:error, :provider_unavailable}
        end
      end)

    case Task.yield(task, Entitlements.provider_wait_ms()) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      _timeout_or_exit -> {:error, :provider_unavailable}
    end
  end
end
