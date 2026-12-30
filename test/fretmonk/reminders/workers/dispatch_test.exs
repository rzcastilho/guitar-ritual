defmodule Fretmonk.Reminders.Workers.DispatchTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.Reminders
  alias Fretmonk.Reminders.Workers.{Deliver, Dispatch}
  alias FretmonkWeb.TestSupport.FixedClock

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]

  # 2026-12-29 is a Tuesday; 19:00 in America/Sao_Paulo (UTC-3) is 22:00 UTC.
  @saved_at ~U[2026-12-29 10:00:00Z]

  setup do
    FixedClock.set(@saved_at)
    on_exit(fn -> FixedClock.set(nil) end)

    scope = scope_fixture()
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)
    %{scope: scope}
  end

  defp dispatch(now) do
    FixedClock.set(now)
    :ok = perform_job(Dispatch, %{})
  end

  test "enqueues one job when due, inside the two-hour window", %{scope: scope} do
    dispatch(~U[2026-12-29 22:05:00Z])

    assert [job] = all_enqueued(worker: Deliver)
    assert job.args["user_id"] == scope.user.id
    assert job.args["date"] == "2026-12-29"
  end

  test "enqueues nothing before the due time" do
    dispatch(~U[2026-12-29 21:59:00Z])
    assert all_enqueued(worker: Deliver) == []
  end

  test "enqueues nothing two hours after the due time" do
    dispatch(~U[2026-12-30 00:00:00Z])
    assert all_enqueued(worker: Deliver) == []
  end

  test "a setting saved after the due time waits for the next day", %{scope: scope} do
    FixedClock.set(~U[2026-12-29 22:30:00Z])
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:15"}, nil)
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)

    dispatch(~U[2026-12-29 22:45:00Z])
    assert all_enqueued(worker: Deliver) == []

    dispatch(~U[2026-12-30 22:05:00Z])
    assert [%{args: %{"date" => "2026-12-30"}}] = all_enqueued(worker: Deliver)
  end

  test "a setting that is off enqueues nothing", %{scope: scope} do
    {:ok, _} = Reminders.save(scope, %{"enabled" => "false"}, nil)
    dispatch(~U[2026-12-29 22:05:00Z])
    assert all_enqueued(worker: Deliver) == []
  end

  test "skips a date that already has a day row", %{scope: scope} do
    Repo.insert!(%Fretmonk.Reminders.Day{
      user_id: scope.user.id,
      date: ~D[2026-12-29],
      status: :sent,
      due_at: ~U[2026-12-29 22:00:00Z]
    })

    dispatch(~U[2026-12-29 22:05:00Z])
    assert all_enqueued(worker: Deliver) == []
  end

  test "the date and due instant follow the saved zone, not UTC" do
    # 02:00 UTC on the 30th is still the 29th in Sao Paulo, but the window closed at 00:00 UTC.
    dispatch(~U[2026-12-30 02:00:00Z])
    assert all_enqueued(worker: Deliver) == []
  end

  test "a time change drops the pending old-time reminder and sends the new time still ahead",
       %{scope: scope} do
    dispatch(~U[2026-12-29 22:05:00Z])
    assert [%{args: %{"date" => "2026-12-29"}}] = all_enqueued(worker: Deliver)

    FixedClock.set(~U[2026-12-29 22:10:00Z])
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:30"}, nil)

    # The queued job was for 19:00; the saved time is now 19:30, so it ends without sending.
    FixedClock.set(~U[2026-12-29 22:20:00Z])
    assert %{success: 1} = Oban.drain_queue(queue: :reminders)
    assert Repo.all(Fretmonk.Reminders.Day) == []
    refute_received {:email, _}

    dispatch(~U[2026-12-29 22:20:00Z])
    assert all_enqueued(worker: Deliver) == []

    dispatch(~U[2026-12-29 22:35:00Z])
    assert [job] = all_enqueued(worker: Deliver)
    assert job.args["date"] == "2026-12-29"
    assert job.args["due_at"] =~ "22:30:00"
  end

  test "the saved zone alone decides the date and the due instant", %{scope: scope} do
    {:ok, _} = Reminders.use_zone(scope, "Asia/Tokyo")

    # 19:00 Tokyo on the 30th is 10:00 UTC on the 30th; the 29th's 10:00 UTC is already past the
    # armed instant of the zone change at 10:00 UTC, so nothing is due on the 29th.
    dispatch(~U[2026-12-29 10:05:00Z])
    assert all_enqueued(worker: Deliver) == []

    dispatch(~U[2026-12-30 10:05:00Z])
    assert [%{args: %{"date" => "2026-12-30"}}] = all_enqueued(worker: Deliver)
  end

  test "a zone change drops a job queued for the old zone", %{scope: scope} do
    dispatch(~U[2026-12-29 22:05:00Z])
    assert [%{args: args}] = all_enqueued(worker: Deliver)

    FixedClock.set(~U[2026-12-29 22:10:00Z])
    {:ok, _} = Reminders.use_zone(scope, "Asia/Tokyo")

    assert :ok = perform_job(Deliver, args)
    assert Repo.all(Fretmonk.Reminders.Day) == []
  end
end
