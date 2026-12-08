defmodule GuitarRitualWeb.PracticeFactController do
  @moduledoc """
  `POST /practice/facts`: one pending fact from the device outbox
  (contracts/practice-protocol.md § 2). Payloads are never logged.
  """
  use GuitarRitualWeb, :controller

  alias GuitarRitual.Practice

  @max_body_bytes 64 * 1024

  def create(%{assigns: %{current_scope: nil}} = conn, _params),
    do: conn |> put_status(:unauthorized) |> json(%{status: "unauthorized"})

  def create(%{assigns: %{current_scope: scope}} = conn, params) do
    if oversized?(conn) do
      conn |> put_status(:request_entity_too_large) |> json(%{status: "invalid", field: "body"})
    else
      reply(conn, Practice.record_fact(scope, params))
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      conn |> put_status(:service_unavailable) |> json(%{status: "unavailable"})
  end

  defp reply(conn, {:ok, :applied}), do: json(conn, %{status: "ok"})
  defp reply(conn, {:ok, :duplicate}), do: json(conn, %{status: "duplicate"})

  defp reply(conn, {:invalid, field}),
    do: conn |> put_status(:unprocessable_entity) |> json(%{status: "invalid", field: field})

  defp oversized?(conn) do
    case get_req_header(conn, "content-length") do
      [length] -> match?({n, ""} when n > @max_body_bytes, Integer.parse(length))
      _ -> false
    end
  end
end
