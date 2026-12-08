defmodule GuitarRitual.Release do
  @moduledoc """
  Tasks run from a release, where Mix is not available (`bin/migrate`).
  """
  @app :guitar_ritual

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  @doc "Grants a team identity and prints its token once (`days` 1–365, default 180)."
  def grant_team_identity(label, days \\ 180) do
    with_repo(fn ->
      case GuitarRitual.Templates.grant_identity(label, days) do
        {:ok, identity, token} ->
          IO.puts("Identity #{identity.id} (#{identity.label}), expires #{identity.expires_at}")
          IO.puts("Token (shown once): #{token}")
          :ok

        {:error, changeset} ->
          IO.puts("Not granted: #{inspect(changeset_errors(changeset))}")
          {:error, :invalid}
      end
    end)
  end

  @doc "Prints id, label, expires_at and revoked_at of every identity (never the token hash)."
  def list_team_identities do
    with_repo(fn ->
      for i <- GuitarRitual.Templates.list_identities() do
        IO.puts("#{i.id}\t#{i.label}\texpires_at=#{i.expires_at}\trevoked_at=#{i.revoked_at}")
      end

      :ok
    end)
  end

  @doc "Revokes an identity; the next request with its token is refused. Idempotent."
  def revoke_team_identity(id) do
    with_repo(fn ->
      case GuitarRitual.Templates.revoke_identity(id) do
        :ok ->
          IO.puts("Revoked #{id}")
          :ok

        {:error, :not_found} ->
          IO.puts("No identity #{id}")
          {:error, :not_found}
      end
    end)
  end

  defp with_repo(fun) do
    load_app()
    [repo | _] = repos()
    {:ok, result, _} = Ecto.Migrator.with_repo(repo, fn _repo -> fun.() end)
    result
  end

  defp changeset_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, _opts} -> message end)
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
