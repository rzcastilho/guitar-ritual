defmodule FretmonkWeb.EmailSignInSession do
  @moduledoc """
  The two session keys of the email sign-in flow (data-model.md § 4).

  `"email_link_device"` holds a random nonce whose hash is saved on the link row, so a link opened
  in the browser that asked for it signs in at once and any other browser is asked to confirm
  (research R-05). `"email_request"` holds the typed address for the "check your email" screen and
  "Send again". Both live in the encrypted session cookie.
  """
  import Plug.Conn

  alias Fretmonk.Clock

  @device_key "email_link_device"
  @request_key "email_request"
  @device_max_age 15 * 60

  @doc """
  Writes the device `nonce` (from `new_nonce/0`) and the request into the session.
  """
  @spec put_request(Plug.Conn.t(), String.t(), binary()) :: Plug.Conn.t()
  def put_request(conn, address, nonce) when is_binary(nonce) do
    now = unix_now()

    conn
    |> put_session(@device_key, %{"nonce" => Base.encode64(nonce), "at" => now})
    |> put_session(@request_key, %{"email" => address, "sent_at" => now})
  end

  @doc "A new random device nonce."
  @spec new_nonce() :: binary()
  def new_nonce, do: :crypto.strong_rand_bytes(16)

  @doc "The value saved as `device_hash` on the link row for `nonce`."
  @spec device_hash(binary()) :: binary()
  def device_hash(nonce), do: :crypto.hash(:sha256, nonce)

  @doc "The address of the last accepted request of this browser, or `nil`."
  @spec requested_address(Plug.Conn.t()) :: String.t() | nil
  def requested_address(conn) do
    case get_session(conn, @request_key) do
      %{"email" => email} when is_binary(email) -> email
      _ -> nil
    end
  end

  @doc """
  Seconds left of the `resend_after` rule for this browser's last accepted request, `0` when it has
  passed or there is no request. The server enforces the rule; this only drives the screen.
  """
  @spec resend_wait(Plug.Conn.t(), non_neg_integer()) :: non_neg_integer()
  def resend_wait(conn, resend_after) do
    case get_session(conn, @request_key) do
      %{"sent_at" => sent_at} when is_integer(sent_at) ->
        max(sent_at + resend_after - unix_now(), 0)

      _ ->
        0
    end
  end

  @doc "Whether this browser's nonce is the one of `device_hash` and is under 15 minutes old."
  @spec same_device?(Plug.Conn.t(), binary()) :: boolean()
  def same_device?(conn, device_hash) when is_binary(device_hash) do
    with %{"nonce" => encoded, "at" => at} when is_integer(at) <- get_session(conn, @device_key),
         {:ok, nonce} <- Base.decode64(encoded),
         true <- unix_now() - at < @device_max_age do
      Plug.Crypto.secure_compare(device_hash(nonce), device_hash)
    else
      _ -> false
    end
  end

  def same_device?(_conn, _device_hash), do: false

  @doc "Removes both keys (sign-in renews the session; this keeps them from outliving their use)."
  @spec drop(Plug.Conn.t()) :: Plug.Conn.t()
  def drop(conn), do: conn |> delete_session(@device_key) |> delete_session(@request_key)

  defp unix_now, do: DateTime.to_unix(Clock.utc_now())
end
