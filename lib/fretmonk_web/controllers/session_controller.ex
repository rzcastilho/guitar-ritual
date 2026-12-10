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
end
