defmodule FretmonkWeb.DataExportController do
  @moduledoc """
  Generates and downloads the signed-in user's data export (contracts/http-export.md § 2).

  The owner is only the session's scope: no parameter, path segment or body is read. The file
  is built, sent and forgotten; the body is never logged.
  """
  use FretmonkWeb, :controller

  require Logger

  alias Fretmonk.Clock
  alias Fretmonk.DataExport

  @doc "`POST /account/export`: the signed-in user's data as a JSON download."
  def create(%{assigns: %{current_scope: nil}} = conn, _params) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_status(:unauthorized)
    |> json(%{status: "unauthorized"})
  end

  def create(%{assigns: %{current_scope: scope}} = conn, _params) do
    started = System.monotonic_time(:millisecond)
    now = Clock.utc_now()
    user_id = scope.user.id

    case generate(scope, now) do
      {:ok, body} ->
        bytes = IO.iodata_length(body)

        Logger.info(
          "data_export generated user_id=#{user_id} bytes=#{bytes} ms=#{System.monotonic_time(:millisecond) - started}"
        )

        conn
        |> put_resp_content_type("application/json", "utf-8")
        |> put_resp_header(
          "content-disposition",
          ~s(attachment; filename="#{DataExport.filename(now)}")
        )
        |> put_resp_header("cache-control", "no-store, private")
        |> put_resp_header("x-content-type-options", "nosniff")
        |> send_resp(200, body)

      {:error, reason} ->
        Logger.error("data_export failed user_id=#{user_id} reason=#{reason}")

        conn
        |> put_resp_header("cache-control", "no-store")
        |> put_status(:internal_server_error)
        |> json(%{status: "unavailable"})
    end
  end

  # Only the failures the contract names (the injected one is a `DBConnection.ConnectionError`)
  # become the retryable 500; a programming error still crashes. The reason never carries
  # the document.
  defp generate(scope, now) do
    {:ok, scope |> DataExport.build(now) |> DataExport.encode()}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      {:error, inspect(error.__struct__)}
  end
end
