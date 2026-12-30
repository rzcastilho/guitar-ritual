defmodule FretmonkWeb.EmailWebhookController do
  @moduledoc """
  Receives the sending service's reports (spec 063, contracts/http-routes.md § 4): a permanent
  bounce or spam complaint counts a rejection, a delivery resets the count.

  Reached with HTTP basic auth only; the password is `POSTMARK_WEBHOOK_SECRET`. With no secret
  configured the route does not exist as far as callers can tell (`404`). Once authenticated the
  answer is always `200 {}`, so the service never retries forever on an unknown message.
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Reminders

  plug :authenticate

  @doc "`POST /webhooks/email/postmark`."
  def create(conn, params) do
    :ok = Reminders.record_report(params)
    json(conn, %{})
  end

  defp authenticate(conn, _opts) do
    case secret() do
      nil -> conn |> send_resp(:not_found, "") |> halt()
      secret -> check_password(conn, secret)
    end
  end

  defp check_password(conn, secret) do
    with {_user, password} <- Plug.BasicAuth.parse_basic_auth(conn),
         true <- Plug.Crypto.secure_compare(password, secret) do
      conn
    else
      _refused ->
        conn
        |> put_resp_header("www-authenticate", ~s|Basic realm="webhook"|)
        |> send_resp(:unauthorized, "")
        |> halt()
    end
  end

  defp secret do
    case :fretmonk |> Application.get_env(Reminders, []) |> Keyword.get(:webhook_secret) do
      secret when is_binary(secret) and secret != "" -> secret
      _unset -> nil
    end
  end
end
