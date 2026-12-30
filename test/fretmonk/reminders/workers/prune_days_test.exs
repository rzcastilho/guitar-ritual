defmodule Fretmonk.Reminders.Workers.PruneDaysTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.Reminders.Day
  alias Fretmonk.Reminders.Workers.PruneDays
  alias FretmonkWeb.TestSupport.FixedClock

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]

  setup do
    FixedClock.set(~U[2026-12-29 04:00:00Z])
    on_exit(fn -> FixedClock.set(nil) end)
    %{scope: scope_fixture()}
  end

  defp insert_day(scope, date) do
    Repo.insert!(%Day{
      user_id: scope.user.id,
      date: date,
      status: :sent,
      due_at: DateTime.new!(date, ~T[22:00:00], "Etc/UTC")
    })
  end

  test "deletes rows older than 30 days and keeps newer ones", %{scope: scope} do
    insert_day(scope, ~D[2026-11-28])
    insert_day(scope, ~D[2026-11-29])
    insert_day(scope, ~D[2026-12-28])

    assert :ok = perform_job(PruneDays, %{})

    assert Repo.all(from(d in Day, select: d.date, order_by: d.date)) ==
             [~D[2026-11-29], ~D[2026-12-28]]
  end

  test "does nothing when there are no rows" do
    assert :ok = perform_job(PruneDays, %{})
    assert Repo.all(Day) == []
  end
end
