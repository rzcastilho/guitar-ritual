defmodule FretmonkWeb.TeamModerationController do
  @moduledoc "Team moderation of the gallery (contracts/team-moderation-api.md)."
  use FretmonkWeb, :controller

  alias Fretmonk.Moderation

  plug :put_view, json: FretmonkWeb.TeamModerationJSON

  @actions %{
    reports: :read_reports,
    withdraw: :withdraw,
    restore: :restore,
    records: :read_records
  }

  @doc """
  `TeamAuth` callback: records a refused credential, then returns the conn for the 401. A
  database failure never changes the answer to the caller.
  """
  def record_refused(conn, kind) do
    action = Map.fetch!(@actions, route_action(conn))
    target = conn.path_params["id"] || conn.query_params["publication_id"]

    try do
      Moderation.record_refused(action, kind, target)
    rescue
      _ in [DBConnection.ConnectionError, DBConnection.OwnershipError, Postgrex.Error] -> :ok
    end

    conn
  end

  # The auth plug runs in the router pipeline, before the controller sets `phoenix_action`.
  defp route_action(conn) do
    case Phoenix.Router.route_info(
           conn.private.phoenix_router,
           conn.method,
           conn.request_path,
           conn.host
         ) do
      %{plug_opts: action} -> action
      :error -> raise ArgumentError, "no moderation route for #{conn.request_path}"
    end
  end

  @doc "`POST /team/publications/:id/withdraw`."
  def withdraw(conn, %{"id" => id} = params) do
    identity = conn.assigns.team_identity

    respond(conn, fn -> Moderation.withdraw(identity, id, Map.delete(params, "id")) end)
  end

  @doc "`POST /team/publications/:id/restore`."
  def restore(conn, %{"id" => id} = params) do
    identity = conn.assigns.team_identity

    respond(conn, fn -> Moderation.restore(identity, id, Map.delete(params, "id")) end)
  end

  @doc "`GET /team/publications/:id/reports`."
  def reports(conn, %{"id" => id}) do
    identity = conn.assigns.team_identity

    respond(conn, fn ->
      case Moderation.read_reports(identity, id) do
        {:ok, data} -> {:ok, {:reports, data}}
        {:error, _} = error -> error
      end
    end)
  end

  @doc "`GET /team/moderation/records`."
  def records(conn, params) do
    identity = conn.assigns.team_identity

    respond(conn, fn ->
      case Moderation.list_records(identity, params) do
        {:ok, page} -> {:ok, {:records, page}}
        {:error, _} = error -> error
      end
    end)
  end

  defp respond(conn, fun) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    try do
      case fun.() do
        {:ok, {:records, page}} ->
          render(conn, :records, page: page)

        {:ok, {:reports, data}} ->
          render(conn, :reports, data: data)

        {:ok, result} ->
          render(conn, :operation, result: result)

        {:error, :publication_not_found} ->
          conn |> put_status(:not_found) |> render(:not_found)

        {:error, {:invalid_input, errors}} ->
          conn |> put_status(:unprocessable_entity) |> render(:errors, errors: errors)
      end
    rescue
      _ in [DBConnection.ConnectionError, DBConnection.OwnershipError, Postgrex.Error] ->
        unavailable(conn)
    end
  end

  @doc false
  def unavailable(conn) do
    conn |> put_status(:service_unavailable) |> render(:unavailable)
  end
end
