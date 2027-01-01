defmodule Fretmonk.Billing.Stripe do
  @moduledoc """
  The production `Fretmonk.Billing.Provider`: Stripe, called with Req (research R-01, R-02).

  Card buyers are sent to a hosted Checkout Session in `subscription` mode, so no card field
  exists in the product. Pix is a PaymentIntent confirmed server-side; only the copy-paste code and
  the QR address come back. Every call has a 10 s timeout and no retry. Without `STRIPE_SECRET_KEY`
  every start answers `{:error, :not_configured}` and nothing is called. Failures are logged by
  status only, never with a body.

  Settings (`config :fretmonk, Fretmonk.Billing.Stripe`): `:secret_key`, `:webhook_secret`,
  `:api_base` (default `https://api.stripe.com`) and `:req_options` (tests).
  """
  @behaviour Fretmonk.Billing.Provider

  require Logger

  @default_base "https://api.stripe.com"
  @timeout_ms 10_000
  @product_name "Fretmonk Pro"

  @impl true
  def start_card_checkout(purchase, opts) when is_map(opts) do
    with {:ok, key} <- secret_key(),
         {:ok, body} <-
           post(
             key,
             "/v1/checkout/sessions",
             checkout_params(purchase, opts),
             idempotency(purchase, "checkout")
           ) do
      case body do
        %{"id" => id, "url" => url} when is_binary(id) and is_binary(url) ->
          {:ok, %{session_ref: id, redirect_url: url}}

        _ ->
          unavailable(:unexpected_body)
      end
    end
  end

  @impl true
  def start_pix(purchase, ttl_s) when is_integer(ttl_s) and ttl_s > 0 do
    with {:ok, key} <- secret_key(),
         {:ok, body} <-
           post(
             key,
             "/v1/payment_intents",
             pix_params(purchase, ttl_s),
             idempotency(purchase, "pix")
           ) do
      case body do
        %{
          "id" => id,
          "next_action" => %{
            "pix_display_qr_code" => %{"data" => code, "image_url_png" => qr_url} = display
          }
        }
        when is_binary(id) and is_binary(code) and is_binary(qr_url) ->
          {:ok,
           %{
             payment_ref: id,
             code: code,
             qr_url: qr_url,
             expires_at: pix_expiry(display, ttl_s)
           }}

        _ ->
          unavailable(:unexpected_body)
      end
    end
  end

  @impl true
  def void(%{method: :card, provider_session_ref: ref}) when is_binary(ref),
    do: call_ok("/v1/checkout/sessions/#{ref}/expire")

  def void(%{method: :pix, provider_payment_ref: ref}) when is_binary(ref),
    do: call_ok("/v1/payment_intents/#{ref}/cancel")

  def void(_purchase), do: {:error, :no_reference}

  @impl true
  def cancel_subscription(ref) when is_binary(ref) do
    with {:ok, key} <- secret_key(),
         {:ok, _body} <- request(key, :delete, "/v1/subscriptions/#{ref}", nil, nil) do
      :ok
    end
  end

  @impl true
  def webhook_secret, do: config(:webhook_secret) |> presence()

  defp call_ok(path) do
    with {:ok, key} <- secret_key(),
         {:ok, _body} <- post(key, path, %{}, nil) do
      :ok
    end
  end

  defp checkout_params(purchase, opts) do
    recurring_line = %{
      "quantity" => 1,
      "price_data" => %{
        "currency" => Atom.to_string(purchase.currency),
        "unit_amount" => purchase.amount,
        "recurring" => %{"interval" => interval(purchase.plan)},
        "product_data" => %{"name" => @product_name}
      }
    }

    base = %{
      "mode" => "subscription",
      "client_reference_id" => purchase.id,
      "customer_email" => opts.email,
      "success_url" => opts.success_url,
      "cancel_url" => opts.cancel_url,
      "metadata" => %{"purchase_id" => purchase.id},
      "subscription_data" => %{"metadata" => %{"purchase_id" => purchase.id}}
    }

    case Map.get(opts, :defer_until) do
      %DateTime{} = defer_until ->
        # Inside the last days of a Pix period (R-06, FR-019): the first period is charged now as a
        # one-time line and the subscription's own first charge waits for the end of the Pix period.
        one_time_line = %{
          "quantity" => 1,
          "price_data" => %{
            "currency" => Atom.to_string(purchase.currency),
            "unit_amount" => purchase.amount,
            "product_data" => %{"name" => @product_name}
          }
        }

        base
        |> Map.put("line_items", [recurring_line, one_time_line])
        |> put_in(["subscription_data", "trial_end"], DateTime.to_unix(defer_until))

      _ ->
        Map.put(base, "line_items", [recurring_line])
    end
  end

  defp pix_params(purchase, ttl_s) do
    %{
      "amount" => purchase.amount,
      "currency" => Atom.to_string(purchase.currency),
      "payment_method_types" => ["pix"],
      "payment_method_data" => %{"type" => "pix"},
      "payment_method_options" => %{"pix" => %{"expires_after_seconds" => ttl_s}},
      "confirm" => true,
      "metadata" => %{"purchase_id" => purchase.id}
    }
  end

  defp interval(:monthly), do: "month"
  defp interval(:yearly), do: "year"

  defp pix_expiry(%{"expires_at" => unix}, _ttl_s) when is_integer(unix),
    do: DateTime.from_unix!(unix)

  defp pix_expiry(_display, ttl_s),
    do: DateTime.utc_now() |> DateTime.add(ttl_s, :second) |> DateTime.truncate(:second)

  defp idempotency(purchase, kind), do: "fretmonk-#{kind}-#{purchase.id}"

  defp post(key, path, params, idempotency_key),
    do: request(key, :post, path, params, idempotency_key)

  defp request(key, method, path, params, idempotency_key) do
    headers = if idempotency_key, do: [{"idempotency-key", idempotency_key}], else: []

    options =
      [
        method: method,
        url: base() <> path,
        auth: {:bearer, key},
        headers: headers,
        receive_timeout: @timeout_ms,
        connect_options: [timeout: @timeout_ms],
        retry: false
      ] ++ form_option(params) ++ Keyword.get(config(), :req_options, [])

    case Req.request(options) do
      {:ok, %Req.Response{status: status, body: body}} when status in 200..299 ->
        {:ok, if(is_map(body), do: body, else: %{})}

      {:ok, %Req.Response{status: status}} ->
        Logger.warning("stripe_call_failed", event: "stripe_call_failed", status: status)
        {:error, :provider_unavailable}

      {:error, exception} ->
        Logger.warning("stripe_call_failed",
          event: "stripe_call_failed",
          reason: inspect(exception.__struct__)
        )

        {:error, :provider_unavailable}
    end
  end

  defp form_option(nil), do: []
  defp form_option(params) when map_size(params) == 0, do: []
  defp form_option(params), do: [form: flatten(params)]

  # Stripe reads nested params as `a[b][0][c]=v`.
  defp flatten(params), do: params |> Enum.flat_map(fn {key, value} -> flatten(key, value) end)

  defp flatten(prefix, %{} = map),
    do: Enum.flat_map(map, fn {key, value} -> flatten("#{prefix}[#{key}]", value) end)

  defp flatten(prefix, list) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.flat_map(fn {value, index} -> flatten("#{prefix}[#{index}]", value) end)
  end

  defp flatten(prefix, value), do: [{prefix, value}]

  defp unavailable(reason) do
    Logger.warning("stripe_call_failed", event: "stripe_call_failed", reason: reason)
    {:error, :provider_unavailable}
  end

  defp secret_key do
    case config(:secret_key) |> presence() do
      nil -> {:error, :not_configured}
      key -> {:ok, key}
    end
  end

  defp base, do: config(:api_base) |> presence() || @default_base

  defp presence(value) when is_binary(value) and value != "", do: value
  defp presence(_value), do: nil

  defp config, do: Application.get_env(:fretmonk, __MODULE__, [])
  defp config(key), do: Keyword.get(config(), key)
end
