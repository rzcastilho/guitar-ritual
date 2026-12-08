defmodule Mix.Tasks.Team.Identity.Revoke do
  @shortdoc "Revokes a team identity"
  @moduledoc """
  Revokes a team identity immediately (idempotent).

      mix team.identity.revoke <id>
  """
  use Mix.Task

  @impl Mix.Task
  def run([id]) do
    Mix.Task.run("app.start")

    case GuitarRitual.Release.revoke_team_identity(id) do
      :ok -> :ok
      _ -> Mix.raise("no such identity")
    end
  end

  def run(_args), do: Mix.raise("usage: mix team.identity.revoke <id>")
end
