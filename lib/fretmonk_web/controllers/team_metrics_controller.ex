defmodule FretmonkWeb.TeamMetricsController do
  @moduledoc "Read-only usage signals for the team (contracts/team-metrics-api.md)."
  use FretmonkWeb, :controller

  alias Fretmonk.Metrics

  plug :put_view, json: FretmonkWeb.TeamMetricsJSON

  @doc "`GET /team/metrics`: consistency, tempo progress, retention and growth."
  def index(conn, _params) do
    render(conn, :index, signals: Metrics.signals())
  rescue
    _ in [DBConnection.ConnectionError, DBConnection.OwnershipError, Postgrex.Error] ->
      conn |> put_status(:service_unavailable) |> render(:unavailable)
  end
end
