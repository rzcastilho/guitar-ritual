defmodule Mix.Tasks.Team.Identity.Grant do
  @shortdoc "Grants a team identity and prints its token once"
  @moduledoc """
  Grants a personal identity for the team templates API.

      mix team.identity.grant "Ana Souza" --days 180

  The plaintext token is printed once; only its hash is stored. `--days` is 1–365 (default 180).
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    {opts, rest} = OptionParser.parse!(args, strict: [days: :integer])

    case rest do
      [label] ->
        Mix.Task.run("app.start")

        case GuitarRitual.Release.grant_team_identity(label, Keyword.get(opts, :days, 180)) do
          :ok -> :ok
          _ -> Mix.raise("identity not granted")
        end

      _ ->
        Mix.raise(~s(usage: mix team.identity.grant "Label" [--days N]))
    end
  end
end
