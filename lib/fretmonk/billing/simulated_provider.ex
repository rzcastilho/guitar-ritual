# Compiled only when the simulated payments are enabled (dev, test, e2e); a production build has
# no such module (R-01), like `Fretmonk.Accounts.SimulatedGoogle`.
if Application.compile_env(:fretmonk, :simulated_payments, false) do
  defmodule Fretmonk.Billing.SimulatedProvider do
    @moduledoc """
    A local stand-in for the payment company. It makes up session and payment references, a Pix
    code and a QR address, records the calls it receives in `SimulatedProvider.Store`, keeps its own
    copy of each subscription (the subscription management calls of spec 071 change it and
    `fetch_subscription/1` reads it), and can be switched "down" to answer
    `{:error, :provider_unavailable}` or made slow by an injected delay. Confirmations it sends are
    signed with `webhook_secret/0`.
    """
    @behaviour Fretmonk.Billing.Provider

    alias Fretmonk.Billing.SimulatedProvider.Store
    alias Fretmonk.Billing.Subscription
    alias Fretmonk.Repo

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
      with :ok <- check_up() do
        Store.record(:cancel_subscription, subscription_ref)
        :ok
      end
    end

    @impl true
    def cancel_at_period_end(ref) when is_binary(ref), do: set_cancel(ref, true)

    @impl true
    def resume(ref) when is_binary(ref), do: set_cancel(ref, false)

    @impl true
    def schedule_switch(ref, %{plan: plan} = switch) when is_binary(ref) do
      with :ok <- check_up() do
        schedule_ref = "sub_sched_sim_" <> token()
        Store.record(:schedule_switch, {ref, Map.take(switch, [:plan, :currency, :amount])})
        Store.put_subscription(ref, %{schedule_ref: schedule_ref, schedule_plan: plan})
        {:ok, %{schedule_ref: schedule_ref}}
      end
    end

    @impl true
    def unschedule_switch(ref, schedule_ref) when is_binary(ref) and is_binary(schedule_ref) do
      with :ok <- check_up() do
        Store.record(:unschedule_switch, {ref, schedule_ref})
        Store.put_subscription(ref, %{schedule_ref: nil, schedule_plan: nil})
        :ok
      end
    end

    @impl true
    def start_card_change(ref, %{success_url: _, cancel_url: _} = urls) when is_binary(ref) do
      with :ok <- check_up() do
        session_ref = "cs_setup_sim_" <> token()
        Store.record(:start_card_change, ref)
        Store.put_session(session_ref, %{kind: :setup, subscription_ref: ref, urls: urls})

        {:ok,
         %{
           session_ref: session_ref,
           redirect_url: "/__simulated_payments/checkout/" <> session_ref
         }}
      end
    end

    # The card the owner typed on the simulated page is kept in the setup session (`card:`); without
    # one the company's test card answers.
    @impl true
    def attach_card(ref, setup_ref) when is_binary(ref) and is_binary(setup_ref) do
      with :ok <- check_up() do
        session_ref = String.replace_prefix(setup_ref, "seti_", "")
        card = session_card(Store.get_session(session_ref))
        Store.record(:attach_card, {ref, setup_ref})
        Store.put_subscription(ref, %{card_brand: card.brand, card_last4: card.last4})
        {:ok, card}
      end
    end

    @impl true
    def retry_open_invoice(ref) when is_binary(ref) do
      with :ok <- check_up() do
        Store.record(:retry_open_invoice, ref)
        :ok
      end
    end

    @impl true
    def fetch_subscription(ref) when is_binary(ref) do
      with :ok <- check_up() do
        copy = Map.merge(default_copy(ref), Store.get_subscription(ref) || %{})

        {:ok,
         %{
           status: copy.status,
           cancel_at_period_end: copy.cancel_at_period_end,
           current_period_end: copy.current_period_end,
           schedule_ref: copy.schedule_ref,
           card_brand: copy.card_brand,
           card_last4: copy.card_last4
         }}
      end
    end

    @impl true
    def webhook_secret, do: @webhook_secret

    defp set_cancel(ref, value) do
      with :ok <- check_up() do
        Store.record(if(value, do: :cancel_at_period_end, else: :resume), ref)
        Store.put_subscription(ref, %{cancel_at_period_end: value})
        :ok
      end
    end

    defp session_card(%{card: %{brand: brand, last4: last4}}), do: %{brand: brand, last4: last4}
    defp session_card(_session), do: %{brand: "visa", last4: "4242"}

    # What the company holds for a subscription nobody described to it: what our own row says, as
    # if every confirmation had been applied, so a read finds no drift until a test makes one
    # (`state-mismatch`). A reference we have no row for is a running subscription renewing in a
    # month.
    defp default_copy(ref) do
      case Repo.get_by(Subscription, provider_subscription_ref: ref) do
        %Subscription{} = row -> copy_of(row)
        nil -> running_copy()
      end
    end

    defp copy_of(%Subscription{} = row) do
      %{
        status: status_of(row.state),
        cancel_at_period_end: not is_nil(row.cancel_effective_at),
        current_period_end: row.current_period_end,
        schedule_ref: row.provider_schedule_ref,
        card_brand: row.card_brand,
        card_last4: row.card_last4
      }
    end

    defp status_of(:past_due), do: "past_due"
    defp status_of(:ended), do: "canceled"
    defp status_of(:incomplete), do: "incomplete"
    defp status_of(_state), do: "active"

    defp running_copy do
      %{
        status: "active",
        cancel_at_period_end: false,
        current_period_end:
          DateTime.utc_now() |> DateTime.add(30 * 86_400, :second) |> DateTime.truncate(:second),
        schedule_ref: nil,
        card_brand: nil,
        card_last4: nil
      }
    end

    # Waits the injected delay (so a screen's bounded wait can be proven), then answers up or down.
    defp check_up do
      case Store.delay_ms() do
        0 -> :ok
        ms -> Process.sleep(ms)
      end

      if Store.down?(), do: {:error, :provider_unavailable}, else: :ok
    end

    defp token, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
  end
end
