defmodule GuitarRitualWeb.TeamTemplateController do
  @moduledoc "Machine-facing load/update of template exercises (contracts/team-api.md)."
  use GuitarRitualWeb, :controller

  alias GuitarRitual.{TeamContent, Templates}

  plug :put_view, json: GuitarRitualWeb.TeamTemplateJSON

  @doc "`PUT /team/templates`: all-or-nothing load/update."
  def update(conn, params) do
    case TeamContent.apply_templates(conn.assigns.team_identity, params) do
      {:ok, results} ->
        render(conn, :update, results: results)

      {:error, errors} ->
        conn |> put_status(:unprocessable_entity) |> render(:errors, errors: errors)
    end
  end

  @doc "`GET /team/templates/changes?key=`: the permanent record of one key."
  def changes(conn, params) do
    case Templates.list_changes(params["key"]) do
      {:ok, changes} -> render(conn, :changes, changes: changes)
      {:error, :key_invalid} -> conn |> put_status(:unprocessable_entity) |> render(:key_invalid)
    end
  end
end
