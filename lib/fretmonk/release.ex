defmodule Fretmonk.Release do
  @moduledoc """
  Tasks run from a release, where Mix is not available (`bin/migrate`).
  """
  @app :fretmonk

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  @doc "Grants a team identity and prints its token once (`days` 1–365, default 180)."
  def grant_team_identity(label, days \\ 180) do
    with_repo(fn ->
      case Fretmonk.Templates.grant_identity(label, days) do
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
      for i <- Fretmonk.Templates.list_identities() do
        IO.puts("#{i.id}\t#{i.label}\texpires_at=#{i.expires_at}\trevoked_at=#{i.revoked_at}")
      end

      :ok
    end)
  end

  @doc "Revokes an identity; the next request with its token is refused. Idempotent."
  def revoke_team_identity(id) do
    with_repo(fn ->
      case Fretmonk.Templates.revoke_identity(id) do
        :ok ->
          IO.puts("Revoked #{id}")
          :ok

        {:error, :not_found} ->
          IO.puts("No identity #{id}")
          {:error, :not_found}
      end
    end)
  end

  @doc """
  Opens sales (spec 072, contracts/launch-action.md): `open_sales(by: "Name", terms_published: true,
  test_purchase_passed: true)`. Prints the result; returns `:ok`, or `{:error, :refused}` when an
  item is missing (nothing changed). Idempotent: a second run reports "already open".
  """
  def open_sales(opts) do
    with_repo(fn ->
      ensure_oban()

      case Fretmonk.Billing.Launch.open(opts) do
        {:opened, info} ->
          IO.puts(
            "Sales opened at #{DateTime.to_iso8601(info.at)} (#{info.kind}). " <>
              "Trials granted: #{info.trials_granted}. Trials resumed: #{info.trials_resumed}. " <>
              "Announcement emails queued: #{info.announcements_enqueued}."
          )

          :ok

        {:already_open, info} ->
          since = info.since && DateTime.to_iso8601(info.since)

          IO.puts(
            "Sales already open since #{since}. " <>
              "Completed now: #{info.trials_granted} trials, #{info.announcements_enqueued} emails."
          )

          :ok

        {:refused, missing} ->
          IO.puts("Refused, nothing changed. Missing: #{Enum.join(missing, ", ")}.")
          {:error, :refused}
      end
    end)
  end

  @doc "Closes sales again (`close_sales(by: \"Name\")`): running trials pause. Idempotent."
  def close_sales(opts \\ []) do
    with_repo(fn ->
      case Fretmonk.Billing.Launch.close(opts) do
        {:closed, info} ->
          IO.puts(
            "Sales closed at #{DateTime.to_iso8601(info.at)}. Trials paused: #{info.trials_paused}."
          )

        {:already_closed, _} ->
          IO.puts("Sales already closed.")
      end

      :ok
    end)
  end

  @doc "Prints whether sales are open, when they first opened, and the trials and emails per state."
  def sales_status do
    with_repo(fn ->
      status = Fretmonk.Billing.Launch.status()
      first = status.first_opened_at && DateTime.to_iso8601(status.first_opened_at)

      IO.puts(
        "Sales: #{if status.open, do: "open", else: "closed"}. First opened: #{first || "never"}."
      )

      IO.puts("Trials: #{format_counts(status.trials)}")
      IO.puts("Announcement emails: #{format_counts(status.announcement_emails)}")
      IO.puts("Ending emails: #{format_counts(status.ending_emails)}")
      :ok
    end)
  end

  # The announcement jobs are queued by this node and run by the server's own Oban; an `eval`
  # node starts only the repo, so it gets an insert-only Oban (no queues, no plugins, no peer).
  defp ensure_oban do
    {:ok, _} = Application.ensure_all_started(:oban)

    if is_nil(Oban.whereis(Oban)) do
      config =
        @app
        |> Application.fetch_env!(Oban)
        |> Keyword.merge(queues: false, plugins: false, peer: false)

      {:ok, _pid} = Oban.start_link(config)
    end

    :ok
  end

  defp format_counts(counts) when map_size(counts) == 0, do: "none"

  defp format_counts(counts),
    do: counts |> Enum.sort() |> Enum.map_join(", ", fn {state, n} -> "#{state} #{n}" end)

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
