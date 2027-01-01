defmodule Fretmonk.Billing.Signature do
  @moduledoc """
  Verifies the `Stripe-Signature` header of a payment confirmation (contracts/webhook.md § 1).

  The header is `t=<unix>,v1=<hex>[,v1=<hex>...]`. A confirmation is accepted when `t` is an
  integer within 300 s of now and any `v1` equals `HMAC-SHA256(secret, "<t>.<raw_body>")` in hex,
  compared in constant time. Nothing here logs or stores the body.
  """

  @tolerance_s 300

  @type reason :: :missing | :bad_timestamp | :stale | :mismatch

  @doc """
  `:ok` when `header` signs `raw_body` with `secret`, else `{:error, reason}`. `now` is a Unix
  time in seconds, for tests.
  """
  @spec verify(String.t() | nil, binary(), String.t(), integer()) :: :ok | {:error, reason()}
  def verify(header, raw_body, secret, now \\ System.os_time(:second))

  def verify(header, raw_body, secret, now)
      when is_binary(header) and is_binary(raw_body) and is_binary(secret) and is_integer(now) do
    parts = parse(header)

    with {:ok, timestamp} <- timestamp(parts),
         :ok <- check_fresh(timestamp, now) do
      expected = hmac(secret, timestamp, raw_body)

      if parts
         |> signatures()
         |> Enum.reduce(false, &(Plug.Crypto.secure_compare(&1, expected) or &2)),
         do: :ok,
         else: {:error, :mismatch}
    end
  end

  def verify(_header, _raw_body, _secret, _now), do: {:error, :missing}

  @doc "The header a correct sender puts on `raw_body` (the simulator and the tests)."
  @spec sign(String.t(), binary(), integer()) :: String.t()
  def sign(secret, raw_body, timestamp \\ System.os_time(:second)),
    do: "t=#{timestamp},v1=#{hmac(secret, timestamp, raw_body)}"

  defp hmac(secret, timestamp, raw_body),
    do:
      :hmac
      |> :crypto.mac(:sha256, secret, "#{timestamp}.#{raw_body}")
      |> Base.encode16(case: :lower)

  defp parse(header) do
    for pair <- String.split(header, ","),
        [key, value] <- [String.split(String.trim(pair), "=", parts: 2)],
        do: {key, value}
  end

  defp signatures(parts), do: for({"v1", value} <- parts, do: value)

  defp timestamp(parts) do
    with {_, value} <- List.keyfind(parts, "t", 0),
         {timestamp, ""} <- Integer.parse(value) do
      {:ok, timestamp}
    else
      nil -> {:error, :missing}
      _malformed -> {:error, :bad_timestamp}
    end
  end

  defp check_fresh(timestamp, now) when abs(now - timestamp) > @tolerance_s, do: {:error, :stale}
  defp check_fresh(_timestamp, _now), do: :ok
end
