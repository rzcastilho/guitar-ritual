defmodule Fretmonk.Metrics.RecordEventTest do
  # Fault seams are global (persistent_term), so this file does not run async.
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.AccountsFixtures
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.Metrics
  alias Fretmonk.Metrics.UsageEvent
  alias Fretmonk.Metrics.Workers.RecordEvent
  alias Fretmonk.Repo

  setup do
    user = AccountsFixtures.user_fixture()
    # Creating the account scheduled its `account_created`; the tests below count jobs.
    Repo.delete_all(Oban.Job)
    %{user: user}
  end

  defp job_args(user, type, date \\ ~D[2026-12-11]) do
    %{
      "id" => Ecto.UUID.generate(),
      "account_id" => user.id,
      "type" => type,
      "date" => Date.to_iso8601(date)
    }
  end

  defp events, do: Repo.all(UsageEvent)

  test "record/3 enqueues one job carrying only id, account, type and date", %{user: user} do
    assert :ok = Metrics.record(user.id, :session_completed, ~D[2026-12-11])

    assert [job] = all_enqueued(worker: RecordEvent)
    assert job.queue == "metrics"
    assert job.max_attempts == 500

    assert job.args |> Map.keys() |> Enum.sort() == ["account_id", "date", "id", "type"]
    assert %{"account_id" => id, "type" => "session_completed", "date" => "2026-12-11"} = job.args
    assert id == user.id
  end

  test "perform_job/2 stores the event", %{user: user} do
    args = job_args(user, "tempo_logged")
    assert :ok = perform_job(RecordEvent, args)

    assert [%UsageEvent{id: id, account_id: account_id, type: :tempo_logged, date: date}] =
             events()

    assert id == args["id"]
    assert account_id == user.id
    assert date == ~D[2026-12-11]
  end

  test "running the same job twice stores one row", %{user: user} do
    args = job_args(user, "session_completed")
    assert :ok = perform_job(RecordEvent, args)
    assert :ok = perform_job(RecordEvent, args)

    assert [_] = Repo.all(from(e in UsageEvent, where: e.account_id == ^user.id))
  end

  test "a removed account writes nothing and the job succeeds", %{user: user} do
    args = job_args(user, "session_completed")
    Repo.delete!(user)

    assert :ok = perform_job(RecordEvent, args)
    assert events() == []
  end

  test "a second account_created for one account writes nothing", %{user: user} do
    assert :ok = perform_job(RecordEvent, job_args(user, "account_created"))
    assert :ok = perform_job(RecordEvent, job_args(user, "account_created"))

    assert [_] = Repo.all(from(e in UsageEvent, where: e.type == :account_created))
  end

  test "a :metrics_write failure raises, then a retry stores the original date", %{user: user} do
    args = job_args(user, "session_completed", ~D[2026-01-05])

    FaultInjection.fail_next!(:metrics_write)
    assert_raise DBConnection.ConnectionError, fn -> perform_job(RecordEvent, args) end
    assert events() == []

    assert :ok = perform_job(RecordEvent, args)
    assert [%UsageEvent{date: ~D[2026-01-05]}] = events()
  end

  test "a :metrics_enqueue failure leaves record/3 returning :ok", %{user: user} do
    FaultInjection.fail_next!(:metrics_enqueue)

    assert :ok = Metrics.record(user.id, :plan_copied, ~D[2026-12-11])
    refute_enqueued(worker: RecordEvent)
  end

  test "the type check constraint rejects an unknown type", %{user: user} do
    assert_raise Postgrex.Error, ~r/usage_events_type_valid/, fn ->
      Ecto.Adapters.SQL.query!(
        Repo,
        "INSERT INTO usage_events (id, account_id, type, date) VALUES (gen_random_uuid(), $1, 'bogus', now()::date)",
        [Ecto.UUID.dump!(user.id)]
      )
    end
  end
end
