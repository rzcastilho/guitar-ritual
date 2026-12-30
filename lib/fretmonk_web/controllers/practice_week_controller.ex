defmodule FretmonkWeb.PracticeWeekController do
  @moduledoc """
  `GET /practice/week`: the signed-in account's plan for the week that holds the device's today,
  for the device to keep and start practice from with no connection
  (contracts/http-practice-week.md). The body is never logged and never cached.
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Practice

  # Puts the session's CSRF token in the session, so the `csrf_token` of the answer is accepted
  # by `POST /practice/facts` (research R-06). A GET is never rejected by this plug.
  plug :protect_from_forgery

  @schema 1

  def show(%{assigns: %{current_scope: nil}} = conn, _params),
    do: conn |> put_status(:unauthorized) |> json(%{status: "signed_out"})

  def show(%{assigns: %{current_scope: scope}} = conn, params) do
    with {:ok, date} <- parse_date(params["date"]),
         {:ok, week} <- Practice.open_week(scope, date, params["tz"]) do
      json(conn, body(week))
    else
      _ -> conn |> put_status(:unprocessable_entity) |> json(%{status: "invalid"})
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      conn |> put_status(:service_unavailable) |> json(%{status: "retry"})
  end

  defp body(week) do
    week
    |> Map.merge(%{
      status: "ok",
      schema: @schema,
      csrf_token: Plug.CSRFProtection.get_csrf_token()
    })
  end

  defp parse_date(date) when is_binary(date) do
    case Date.from_iso8601(date) do
      {:ok, date} -> {:ok, date}
      _ -> :error
    end
  end

  defp parse_date(_date), do: :error
end
