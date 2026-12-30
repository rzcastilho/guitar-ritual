defmodule FretmonkWeb.SessionController do
  use FretmonkWeb, :controller

  require Logger

  alias FretmonkWeb.UserAuth

  @doc "Ends this browser's session and returns to the sign-in screen, without a notice."
  def delete(conn, _params) do
    case conn.assigns[:current_scope] do
      %{user: user} -> Logger.info("sign_out", event: "sign_out", user_id: user.id)
      _ -> :ok
    end

    UserAuth.log_out_user(conn)
  end

  @doc """
  Finishes a sign-out the device made offline (065, contracts/http-sign-out-owed.md). Called by
  the service worker, which has no CSRF token: the custom header and a same-origin
  `Sec-Fetch-Site` stand in for it. `204` whether or not a session was still there.
  """
  def owed_sign_out(conn, _params) do
    if owed_request?(conn) do
      case conn.assigns[:current_scope] do
        %{user: user} -> Logger.info("sign_out", event: "sign_out", user_id: user.id, owed: true)
        _ -> :ok
      end

      conn
      |> UserAuth.end_session()
      |> put_resp_header("cache-control", "no-store")
      |> send_resp(:no_content, "")
    else
      conn
      |> put_resp_header("cache-control", "no-store")
      |> send_resp(:forbidden, "")
    end
  end

  defp owed_request?(conn) do
    get_req_header(conn, "x-fretmonk-sign-out") == ["owed"] and
      get_req_header(conn, "sec-fetch-site") in [[], ["same-origin"]]
  end
end
