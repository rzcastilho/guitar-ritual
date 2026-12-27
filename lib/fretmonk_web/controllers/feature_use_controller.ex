defmodule FretmonkWeb.FeatureUseController do
  @moduledoc """
  `POST /metrics/feature-use`: one "this account used this feature on this day" fact from the
  device (contracts/feature-use-api.md). The account is always the signed-in one; the body is
  never logged and answers never tell "stored" from "ignored".
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics

  @max_body_bytes 1024

  def create(%{assigns: %{current_scope: nil}} = conn, _params),
    do: conn |> put_status(:unauthorized) |> json(%{status: "unauthorized"})

  def create(%{assigns: %{current_scope: scope}} = conn, params) do
    if oversized?(conn) do
      conn |> put_status(:request_entity_too_large) |> json(%{status: "invalid"})
    else
      FaultInjection.maybe_fail!(:feature_use_write, scope.user.id)
      _ = Metrics.record_feature_use(scope.user.id, params["feature"], params["date"])
      send_resp(conn, :no_content, "")
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error] ->
      conn |> put_status(:service_unavailable) |> json(%{status: "unavailable"})
  end

  defp oversized?(conn) do
    case get_req_header(conn, "content-length") do
      [length] -> match?({n, ""} when n > @max_body_bytes, Integer.parse(length))
      _ -> false
    end
  end
end
