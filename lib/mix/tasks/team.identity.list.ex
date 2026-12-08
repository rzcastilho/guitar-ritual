defmodule Mix.Tasks.Team.Identity.List do
  @shortdoc "Lists team identities"
  @moduledoc """
  Lists team identities: id, label, expires_at and revoked_at (never the token hash).

      mix team.identity.list
  """
  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")
    GuitarRitual.Release.list_team_identities()
    :ok
  end
end
