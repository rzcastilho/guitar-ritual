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

        # Only this answer carries the marker, so only this tab shows the notice (FR-016).
        marker = AccountDeletion.sign_notice(locale)

        conn
        |> configure_session(renew: true)
        |> clear_session()
        |> reply(:ok, %{status: "deleted", redirect: ~p"/sign-in?#{[deleted: marker]}"})

      # Already deleted by another request, which also cleared the session.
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
