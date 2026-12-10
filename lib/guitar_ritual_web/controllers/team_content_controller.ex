defmodule GuitarRitualWeb.TeamContentController do
  @moduledoc "Machine-facing load/update of templates and ready-made plans (contracts/team-api.md)."
  use GuitarRitualWeb, :controller

  alias GuitarRitual.{Gallery, TeamContent}

  plug :put_view, json: GuitarRitualWeb.TeamContentJSON

  @doc "`PUT /team/content`: all-or-nothing load/update of templates and plans."
  def update(conn, params) do
    case TeamContent.apply(conn.assigns.team_identity, params) do
      {:ok, results} ->
        render(conn, :update, results: results)

      {:error, errors} ->
        conn |> put_status(:unprocessable_entity) |> render(:errors, errors: errors)
    end
  end

  @doc "`GET /team/plans/changes?key=`: the permanent record of one plan key."
  def plan_changes(conn, params) do
    case Gallery.list_changes(params["key"]) do
      {:ok, changes} -> render(conn, :changes, changes: changes)
      {:error, :key_invalid} -> conn |> put_status(:unprocessable_entity) |> render(:key_invalid)
    end
  end
end
