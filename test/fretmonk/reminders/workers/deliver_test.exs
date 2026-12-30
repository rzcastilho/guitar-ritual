defmodule Fretmonk.Reminders.Workers.DeliverTest do
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.Reminders
  alias Fretmonk.Practice.DayState

  alias Fretmonk.Reminders.{
    Day,
    Mailer,
    NotConfigured,
    RejectingMailer,
    Settings,
    Workers.Deliver,
    Workers.Dispatch
  }

  alias FretmonkWeb.TestSupport.FixedClock

  import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 0]
  import Fretmonk.PlansFixtures

  @tuesday 2

  setup do
    FixedClock.set(~U[2026-12-29 10:00:00Z])
    on_exit(fn -> FixedClock.set(nil) end)

    scope = scope_fixture()
    {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)
    FixedClock.set(~U[2026-12-29 22:05:00Z])
    %{scope: scope}
  end

  defp add_blocks(scope, plan, minutes) do
    for m <- minutes do
      block_fixture(scope, plan, exercise_fixture(scope), %{day: @tuesday, duration_minutes: m})
    end
  end

  defp run(scope),
    do: perform_job(Deliver, %{user_id: scope.user.id, date: "2026-12-29"})

  test "sends one email with the day's plan, blocks and minutes", %{scope: scope} do
    plan = plan_fixture(scope, name: "Warm up", active: true)
    add_blocks(scope, plan, [10, 15, 20])

    assert :ok = run(scope)

    assert_received {:email, email}
    assert email.to == [{"", scope.user.email}]
    assert email.text_body =~ "Warm up"
    assert email.text_body =~ "3 blocos · 45 min"

    # The Swoosh test adapter returns no message id
    assert %Day{status: :sent, date: ~D[2026-12-29], due_at: ~U[2026-12-29 22:00:00Z]} =
             Repo.get_by!(Day, user_id: scope.user.id)
  end

  test "two active plans are named once each with summed totals", %{scope: scope} do
    one = plan_fixture(scope, name: "Plan one", active: true)
    two = plan_fixture(scope, name: "Plan two", active: true)
    add_blocks(scope, one, [10, 10])
    add_blocks(scope, two, [25])

    assert :ok = run(scope)

    assert_received {:email, email}
    assert email.text_body =~ "Plan one"
    assert email.text_body =~ "Plan two"
    assert email.text_body =~ "3 blocos · 45 min"
  end

  test "the language is the account's at sending time", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    add_blocks(scope, plan, [10])

    {:ok, _} = Fretmonk.Accounts.update_locale(scope, "en-US")
    assert :ok = run(scope)

    assert_received {:email, email}
    assert email.subject == "Your practice for today"
  end

  test "a second run for the same date sends nothing more", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    add_blocks(scope, plan, [10])

    assert :ok = run(scope)
    assert :ok = run(scope)

    assert_received {:email, _}
    refute_received {:email, _}
  end

  test "a plan changed after saving is read again at sending", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    add_blocks(scope, plan, [10])
    add_blocks(scope, plan, [30])

    assert :ok = run(scope)
    assert_received {:email, email}
    assert email.text_body =~ "2 blocos · 40 min"
  end

  test "an account that turned reminders off sends nothing", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    add_blocks(scope, plan, [10])
    {:ok, _} = Reminders.save(scope, %{"enabled" => "false"}, nil)

    assert :ok = run(scope)
    refute_received {:email, _}
  end

  test "dispatch then deliver hands the email over inside the window", %{scope: scope} do
    plan = plan_fixture(scope, active: true)
    add_blocks(scope, plan, [10, 20, 15])

    :ok = perform_job(Dispatch, %{})
    assert [job] = all_enqueued(worker: Deliver)
    assert :ok = Deliver.perform(job)

    assert_received {:email, _}
  end

  describe "when there is nothing to remind" do
    defp complete_day(scope, plan, blocks) do
      Repo.insert!(%DayState{
        user_id: scope.user.id,
        plan_id: plan.id,
        date: ~D[2026-12-29],
        weekday: @tuesday,
        blocks: Map.new(blocks, &{&1.id, %{"remaining_ms" => 0, "completed" => true}}),
        saved_at: DateTime.utc_now()
      })
    end

    defp day_status(scope), do: Repo.get_by!(Day, user_id: scope.user.id).status

    test "a rest day is skipped and sends nothing", %{scope: scope} do
      plan = plan_fixture(scope, active: true)
      block_fixture(scope, plan, exercise_fixture(scope), %{day: 1, duration_minutes: 10})

      assert :ok = run(scope)

      refute_received {:email, _}
      assert day_status(scope) == :skipped
    end

    test "no active plan is skipped and sends nothing", %{scope: scope} do
      assert :ok = run(scope)

      refute_received {:email, _}
      assert day_status(scope) == :skipped
    end

    test "a plan deactivated before sending is skipped", %{scope: scope} do
      plan = plan_fixture(scope, active: true)
      add_blocks(scope, plan, [10])
      {:ok, _} = Fretmonk.Plans.deactivate_plan(scope, Ecto.UUID.generate(), plan.id)

      assert :ok = run(scope)

      refute_received {:email, _}
      assert day_status(scope) == :skipped
    end

    test "a day with every block completed is skipped", %{scope: scope} do
      plan = plan_fixture(scope, active: true)
      blocks = add_blocks(scope, plan, [10, 20])
      complete_day(scope, plan, blocks)

      assert :ok = run(scope)

      refute_received {:email, _}
      assert day_status(scope) == :skipped
    end

    test "a skipped date is not reminded later, even if blocks appear", %{scope: scope} do
      plan = plan_fixture(scope, active: true)
      assert :ok = run(scope)

      add_blocks(scope, plan, [10])
      assert :ok = run(scope)

      refute_received {:email, _}
      assert day_status(scope) == :skipped
    end

    test "a partial day sends with the totals of the whole day", %{scope: scope} do
      plan = plan_fixture(scope, active: true)
      [done, _open] = add_blocks(scope, plan, [10, 20])
      complete_day(scope, plan, [done])

      assert :ok = run(scope)

      assert_received {:email, email}
      assert email.text_body =~ "2 blocos · 30 min"
    end
  end

  describe "one email per date" do
    setup do
      mailer = Application.get_env(:fretmonk, Mailer)
      on_exit(fn -> Application.put_env(:fretmonk, Mailer, mailer) end)
      %{mailer: mailer}
    end

    # The same job id on every attempt, as Oban retries one job
    defp attempt(args, number) do
      job = %{build_job(Deliver, args) | id: 4242, attempt: number}
      Deliver.perform(job)
    end

    test "a retry after a temporary error sends one email", %{scope: scope, mailer: mailer} do
      plan = plan_fixture(scope, active: true)
      add_blocks(scope, plan, [10])
      args = %{user_id: scope.user.id, date: "2026-12-29"}

      Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)

      assert {:error, _} =
               attempt(args, 1)

      refute_received {:email, _}
      assert %Day{status: :sending, handover_at: nil} = Repo.get_by!(Day, user_id: scope.user.id)

      Application.put_env(:fretmonk, Mailer, mailer)
      assert :ok = attempt(args, 2)

      assert_received {:email, _}
      refute_received {:email, _}
      assert day_status(scope) == :sent
    end

    test "a time change and a zone change on the same date send once", %{scope: scope} do
      plan = plan_fixture(scope, active: true)
      add_blocks(scope, plan, [10])

      assert :ok = run(scope)
      {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "21:30"}, nil)

      Repo.update_all(Fretmonk.Reminders.Settings, set: [time_zone: "Asia/Tokyo"])
      assert :ok = run(scope)

      assert_received {:email, _}
      refute_received {:email, _}
    end

    test "double dispatch enqueues one job per date and sends once", %{scope: scope} do
      plan = plan_fixture(scope, active: true)
      add_blocks(scope, plan, [10])

      :ok = perform_job(Dispatch, %{})
      :ok = perform_job(Dispatch, %{})
      assert [job] = all_enqueued(worker: Deliver)
      assert :ok = Deliver.perform(job)
      assert :ok = Deliver.perform(job)

      assert_received {:email, _}
      refute_received {:email, _}
    end
  end

  describe "permanent rejections" do
    setup %{scope: scope} do
      mailer = Application.get_env(:fretmonk, Mailer)
      on_exit(fn -> Application.put_env(:fretmonk, Mailer, mailer) end)

      plan = plan_fixture(scope, active: true)
      add_blocks(scope, plan, [10])
      %{mailer: mailer}
    end

    defp reject_with(code),
      do: Application.put_env(:fretmonk, Mailer, adapter: RejectingMailer, code: code)

    defp settings(scope), do: Repo.get_by!(Settings, user_id: scope.user.id)

    # One reminder date a day, 29 Dec onward, all after the setting's `armed_at`
    defp reject_on(scope, date) do
      FixedClock.set(DateTime.new!(Date.from_iso8601!(date), ~T[22:05:00], "Etc/UTC"))

      block_fixture(scope, hd(Repo.all(Fretmonk.Plans.Plan)), exercise_fixture(scope), %{
        day: Date.day_of_week(Date.from_iso8601!(date)),
        duration_minutes: 10
      })

      perform_job(Deliver, %{user_id: scope.user.id, date: date})
    end

    test "a refused address drops the day and counts one", %{scope: scope} do
      reject_with(406)

      assert :ok = run(scope)

      refute_received {:email, _}
      day = Repo.get_by!(Day, user_id: scope.user.id)
      assert day.status == :dropped
      assert %DateTime{} = day.rejected_at
      assert %{rejection_count: 1, enabled: true, stopped_reason: nil} = settings(scope)
    end

    test "an invalid address (300) counts the same", %{scope: scope} do
      reject_with(300)
      assert :ok = run(scope)
      assert %{rejection_count: 1} = settings(scope)
    end

    test "the third rejection in a row stops the reminders", %{scope: scope} do
      reject_with(406)

      assert :ok = run(scope)
      assert :ok = reject_on(scope, "2026-12-30")
      assert %{rejection_count: 2, enabled: true} = settings(scope)

      assert :ok = reject_on(scope, "2026-12-31")

      assert %{rejection_count: 3, enabled: false, stopped_reason: :rejected} = settings(scope)
    end

    test "a stopped account is not dispatched or sent to", %{scope: scope, mailer: mailer} do
      reject_with(406)
      assert :ok = run(scope)
      Repo.update_all(Settings, set: [enabled: false, stopped_reason: :rejected])
      Application.put_env(:fretmonk, Mailer, mailer)
      Repo.delete_all(Day)

      assert :ok = run(scope)
      refute_received {:email, _}
      assert Repo.all(Day) == []
    end

    test "a temporary error leaves the count unchanged and is retried", %{scope: scope} do
      Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)

      assert {:error, _} = run(scope)

      assert %{rejection_count: 0, enabled: true} = settings(scope)
      assert %Day{status: :sending, rejected_at: nil} = Repo.get_by!(Day, user_id: scope.user.id)
    end

    test "turning reminders on again resets the count and the reason", %{scope: scope} do
      reject_with(406)

      Repo.update_all(Settings,
        set: [rejection_count: 3, enabled: false, stopped_reason: :rejected]
      )

      {:ok, _} = Reminders.save(scope, %{"enabled" => "true", "time_of_day" => "19:00"}, nil)

      assert %{rejection_count: 0, enabled: true, stopped_reason: nil} = settings(scope)
    end
  end

  describe "failures, lateness and account deletion" do
    setup %{scope: scope} do
      mailer = Application.get_env(:fretmonk, Mailer)
      on_exit(fn -> Application.put_env(:fretmonk, Mailer, mailer) end)

      plan = plan_fixture(scope, active: true)
      add_blocks(scope, plan, [10, 20])
      %{mailer: mailer, plan: plan, args: %{user_id: scope.user.id, date: "2026-12-29"}}
    end

    # The same job id on every attempt, as Oban retries one job
    defp attempt_at(args, number, now) do
      FixedClock.set(now)
      Deliver.perform(%{build_job(Deliver, args) | id: 4242, attempt: number})
    end

    defp day(scope), do: Repo.get_by!(Day, user_id: scope.user.id, date: ~D[2026-12-29])

    test "a failure that recovers within two hours sends once", %{
      scope: scope,
      mailer: mailer,
      args: args
    } do
      Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)
      assert {:error, _} = attempt_at(args, 1, ~U[2026-12-29 22:05:00Z])
      refute_received {:email, _}

      Application.put_env(:fretmonk, Mailer, mailer)
      assert :ok = attempt_at(args, 2, ~U[2026-12-29 23:30:00Z])
      assert :ok = attempt_at(args, 3, ~U[2026-12-29 23:40:00Z])

      assert_received {:email, _}
      refute_received {:email, _}
      assert day(scope).status == :sent
    end

    test "a retry after a crash mid-call drops the day and sends nothing", %{
      scope: scope,
      args: args
    } do
      Repo.insert!(%Day{
        user_id: scope.user.id,
        date: ~D[2026-12-29],
        status: :sending,
        due_at: ~U[2026-12-29 22:00:00Z],
        attempt_ref: 4242,
        handover_at: ~U[2026-12-29 22:05:00Z]
      })

      assert :ok = attempt_at(args, 2, ~U[2026-12-29 22:10:00Z])

      refute_received {:email, _}
      assert %Day{status: :dropped} = day(scope)
    end

    test "a failure lasting past two hours drops the day and never sends it", %{
      scope: scope,
      mailer: mailer,
      args: args
    } do
      Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)
      assert {:error, _} = attempt_at(args, 1, ~U[2026-12-29 22:05:00Z])

      Application.put_env(:fretmonk, Mailer, mailer)
      assert :ok = attempt_at(args, 2, ~U[2026-12-30 00:30:00Z])
      assert %Day{status: :dropped} = day(scope)

      # Neither the same job nor a later run on the date ever sends it
      assert :ok = attempt_at(args, 3, ~U[2026-12-29 22:30:00Z])
      assert :ok = attempt_at(%{args | user_id: scope.user.id}, 1, ~U[2026-12-30 01:00:00Z])
      refute_received {:email, _}
    end

    test "a first attempt past two hours records the day as dropped", %{scope: scope, args: args} do
      assert :ok = attempt_at(args, 1, ~U[2026-12-30 00:01:00Z])

      refute_received {:email, _}
      assert %Day{status: :dropped} = day(scope)
    end

    test "the next day is reminded normally after a dropped day", %{scope: scope, plan: plan} do
      FixedClock.set(~U[2026-12-30 00:30:00Z])
      assert :ok = perform_job(Deliver, %{user_id: scope.user.id, date: "2026-12-29"})
      refute_received {:email, _}

      block_fixture(scope, plan, exercise_fixture(scope), %{day: 3, duration_minutes: 10})
      FixedClock.set(~U[2026-12-30 22:05:00Z])
      assert :ok = perform_job(Deliver, %{user_id: scope.user.id, date: "2026-12-30"})

      assert_received {:email, _}
    end

    test "an account deleted after queueing ends silently", %{scope: scope, args: args} do
      {:ok, _} = Fretmonk.Accounts.delete_own_account(scope)

      assert :ok = attempt_at(args, 1, ~U[2026-12-29 22:05:00Z])

      refute_received {:email, _}
      assert Repo.all(Day) == []
    end

    test "an account deleted while a retry waits ends silently", %{
      scope: scope,
      args: args
    } do
      Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)
      assert {:error, _} = attempt_at(args, 1, ~U[2026-12-29 22:05:00Z])
      {:ok, _} = Fretmonk.Accounts.delete_own_account(scope)

      assert :ok = attempt_at(args, 2, ~U[2026-12-29 22:35:00Z])
      refute_received {:email, _}
    end

    test "reminders turned off before the retry send nothing", %{scope: scope, args: args} do
      Application.put_env(:fretmonk, Mailer, adapter: NotConfigured)
      assert {:error, _} = attempt_at(args, 1, ~U[2026-12-29 22:05:00Z])
      {:ok, _} = Reminders.save(scope, %{"enabled" => "false"}, nil)

      assert :ok = attempt_at(args, 2, ~U[2026-12-29 22:35:00Z])
      refute_received {:email, _}
    end

    test "Free and Pro accounts get the same email, with no metrics event", %{args: args} do
      assert :ok = attempt_at(args, 1, ~U[2026-12-29 22:05:00Z])
      assert_received {:email, pro_email}

      Repo.delete_all(Day)
      Repo.update_all(Fretmonk.Accounts.User, set: [tier: :free])
      assert :ok = attempt_at(args, 1, ~U[2026-12-29 22:10:00Z])
      assert_received {:email, free_email}

      assert free_email.subject == pro_email.subject
      assert free_email.text_body == pro_email.text_body
      assert Repo.aggregate(Fretmonk.Metrics.UsageEvent, :count) == 0
      assert Repo.aggregate(Fretmonk.Metrics.FeatureUse, :count) == 0
    end

    test "sending reads no tier and records no metric" do
      source = File.read!("lib/fretmonk/reminders/workers/deliver.ex")

      refute source =~ "Entitlements"
      refute source =~ "Metrics"
    end
  end
end
