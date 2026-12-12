defmodule FretmonkWeb.AccountDeleteController do
  @moduledoc """
  Erases the signed-in user's account and data (contracts/http-delete.md § 2).

  The owner is only the session's scope: no account identifier is read from the request. The
  typed word is checked before any write and never logged.
  """
  use FretmonkWeb, :controller

  require Logger

  alias Fretmonk.Accounts
  alias FretmonkWeb.AccountDeletion
  alias FretmonkWeb.Endpoint

  @doc "`POST /account/delete`: erases the account when the confirmation word matches."
  def create(%{assigns: %{current_scope: nil}} = conn, _params), do: unauthorized(conn)

  def create(%{assigns: %{current_scope: scope}} = conn, params) do
    if AccountDeletion.confirmation_matches?(params["confirmation"], scope.user.locale) do
      delete(conn, scope)
    else
      reply(conn, :unprocessable_entity, %{status: "confirmation_mismatch"})
    end
  end

  defp delete(conn, scope) do
    user_id = scope.user.id

    case Accounts.delete_own_account(scope) do
      {:ok, %{locale: locale, socket_ids: socket_ids}} ->
        own = get_session(conn, "live_socket_id")
        for id <- socket_ids, id != own, do: Endpoint.broadcast(id, "disconnect", %{})
        Logger.info("account_deleted user_id=#{user_id}")

        # The flash is written to the session by hand: Phoenix persists it only for redirects,
        # and this answer is JSON the client follows with a navigation (FR-008).
        conn
        |> configure_session(renew: true)
        |> clear_session()
        |> put_session("phoenix_flash", %{"account_deleted" => locale})
        |> reply(:ok, %{status: "deleted", redirect: ~p"/sign-in"})

      # Already deleted by another request. The session is left untouched: a cleared one would be
      # sent back as a cookie and could overwrite the first request's "account deleted" flash.
      {:error, :not_found} ->
        unauthorized(conn)

      {:error, :failed} ->
        Logger.error("account_delete failed user_id=#{user_id}")
        reply(conn, :service_unavailable, %{status: "failed"})
    end
  end

  defp unauthorized(conn),
    do: reply(conn, :unauthorized, %{status: "unauthorized", redirect: ~p"/sign-in"})

  defp reply(conn, status, body) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_status(status)
    |> json(body)
  end
end
