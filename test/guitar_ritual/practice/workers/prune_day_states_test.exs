defmodule GuitarRitual.Practice.Workers.PruneDayStatesTest do
  use GuitarRitual.DataCase, async: true
  use Oban.Testing, repo: GuitarRitual.Repo

  alias GuitarRitual.Practice.{CompletedSession, DayState}
  alias GuitarRitual.Practice.Workers.PruneDayStates

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0]

  test "deletes day states older than three days and never touches sessions" do
    scope = scope_fixture()
    today = Date.utc_today()

    for {offset, weekday} <- [{-4, 1}, {-3, 2}, {-2, 3}, {0, 4}] do
      Repo.insert!(%DayState{
        user_id: scope.user.id,
        date: Date.add(today, offset),
        weekday: weekday,
        saved_at: DateTime.utc_now()
      })
    end

    old_session =
      Repo.insert!(%CompletedSession{
        id: Ecto.UUID.generate(),
        user_id: scope.user.id,
        date: Date.add(today, -30),
        weekday: 1,
        minutes: 10,
        block_count: 1
      })

    assert :ok = perform_job(PruneDayStates, %{})

    assert Repo.all(from(s in DayState, select: s.weekday, order_by: s.weekday)) == [2, 3, 4]
    assert Repo.get(CompletedSession, old_session.id)
  end
end
