defmodule Fretmonk.Metrics.Workers.RecordEvent do
  @moduledoc """
  Stores one usage event. Idempotent on the event id, and writes nothing when the account has
  been removed. Failures are retried with a capped backoff, keeping the original date.
  """

  use Oban.Worker, queue: :metrics, max_attempts: 500

  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Accounts.User
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics.UsageEvent
  alias Fretmonk.Repo

  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}), do: min(Integer.pow(2, attempt), 600)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"id" => id, "account_id" => account_id, "type" => type} = args}) do
    FaultInjection.maybe_fail!(:metrics_write)

    {:ok, :ok} =
      Repo.transaction(
        fn ->
          locked =
            Repo.one(
              from(u in User, where: u.id == ^account_id, select: u.id, lock: "FOR KEY SHARE"),
              log: false
            )

          if locked do
            Repo.insert_all(
              UsageEvent,
              [
                %{
                  id: id,
                  account_id: account_id,
                  type: String.to_existing_atom(type),
                  date: Date.from_iso8601!(args["date"])
                }
              ],
              on_conflict: :nothing,
              log: false
            )
          end

          :ok
        end,
        log: false
      )

    :ok
  end
end
