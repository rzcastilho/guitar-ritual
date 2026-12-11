defmodule Fretmonk.Metrics.EmissionTest do
  # Fault seams are global (persistent_term), so this file does not run async.
  use Fretmonk.DataCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  alias Fretmonk.Accounts
  alias Fretmonk.AccountsFixtures
  alias Fretmonk.Exercises.FaultInjection
  alias Fretmonk.GalleryFixtures
  alias Fretmonk.Metrics.UsageEvent
  alias Fretmonk.Metrics.Workers.RecordEvent
  alias Fretmonk.Plans
  alias Fretmonk.Practice

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.PracticeFixtures

  setup do
    scope = scope_fixture()
    # Creating the account scheduled its `account_created`; each test starts with none.
    Repo.delete_all(Oban.Job)
    %{scope: scope, user: scope.user}
  end

  defp drain, do: Oban.drain_queue(queue: :metrics)
  defp events, do: Repo.all(UsageEvent)
  defp types, do: events() |> Enum.map(& &1.type) |> Enum.sort()

  defp setup_session(scope) do
    %{plan: plan, blocks: %{1 => [block]}} = practice_plan_fixture(scope, %{1 => [10]})
    {plan, block}
  end

  describe "account_created" do
    test "first sign-in emits one event, a second emits nothing" do
      identity = AccountsFixtures.valid_identity()

      assert {:ok, user} = Accounts.sign_in_with_identity(identity)
      assert [_] = all_enqueued(worker: RecordEvent)
      drain()

      assert [%UsageEvent{type: :account_created, date: date, account_id: id}] = events()
      assert date == Date.utc_today()
      assert id == user.id

      # "Newly created" is `inserted_at == now` at second resolution (R-04); a real second
      # sign-in comes later, and the worker's unique index drops a same-second repeat.
      Repo.update_all(Fretmonk.Accounts.User,
        set: [inserted_at: DateTime.add(user.inserted_at, -86_400)]
      )

      assert {:ok, _} = Accounts.sign_in_with_identity(identity)
      assert [] = all_enqueued(worker: RecordEvent)
      drain()
      assert [_] = events()
    end
  end

  describe "session_completed" do
    test "a new session emits one event with the fact date, a resend emits none", %{scope: scope} do
      {plan, block} = setup_session(scope)
      Repo.delete_all(Oban.Job)

      fact = session_fact(plan.id, [block])
      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      drain()
      assert [%UsageEvent{type: :session_completed, date: date}] = events()
      assert date == Date.utc_today()

      assert {:ok, :duplicate} = Practice.record_fact(scope, fact)
      assert [] = all_enqueued(worker: RecordEvent)
    end

    test "a day_state fact emits nothing", %{scope: scope} do
      {plan, block} = setup_session(scope)
      Repo.delete_all(Oban.Job)

      save_state!(scope, plan.id, %{block.id => {1000, false}})
      assert [] = all_enqueued(worker: RecordEvent)
    end
  end

  describe "tempo_logged" do
    test "a new entry emits one event, resend, delete and invalid fact emit none", %{scope: scope} do
      Repo.delete_all(Oban.Job)

      fact = tempo_fact("tempo_logged", nil)
      assert {:ok, :applied} = Practice.record_fact(scope, fact)
      drain()
      assert [%UsageEvent{type: :tempo_logged, date: date}] = events()
      assert date == Date.utc_today()

      assert {:ok, :duplicate} = Practice.record_fact(scope, fact)

      assert {:ok, :applied} =
               Practice.record_fact(
                 scope,
                 tempo_fact("tempo_deleted", nil, %{"id" => fact["entry"]["id"]})
               )

      assert {:invalid, _} = Practice.record_fact(scope, %{"kind" => "nope"})
      assert [] = all_enqueued(worker: RecordEvent)
    end
  end

  describe "plan_copied" do
    setup do
      %{source: GalleryFixtures.shared_template_plan!()}
    end

    test "a ready-made copy emits one event; a replay and a repeat emit none", ctx do
      %{scope: scope, source: source} = ctx
      Repo.delete_all(Oban.Job)
      request_id = Ecto.UUID.generate()

      assert {:ok, %{duplicate: false}} = Plans.copy_ready_plan(scope, request_id, source.key)
      drain()
      assert [%UsageEvent{type: :plan_copied}] = events()

      assert {:ok, %{duplicate: true}} = Plans.copy_ready_plan(scope, request_id, source.key)

      assert {:already_copied, _} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      assert {:error, :not_found} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), "no-such-key")

      assert [] = all_enqueued(worker: RecordEvent)
    end

    test "duplicate_plan/3 emits nothing", %{scope: scope} do
      plan = Fretmonk.PlansFixtures.plan_fixture(scope)
      Repo.delete_all(Oban.Job)

      assert {:ok, _} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), plan.id)
      assert [] = all_enqueued(worker: RecordEvent)
    end
  end

  test "stored events hold only the usage_events columns", %{scope: scope} do
    :ok = Fretmonk.Metrics.record(scope.user.id, :plan_copied, Date.utc_today())
    drain()
    assert [:plan_copied] = types()
    assert %UsageEvent{} = event = hd(events())

    assert event |> Map.from_struct() |> Map.keys() |> Enum.sort() ==
             [:__meta__, :account_id, :date, :id, :type]
  end

  describe "failure isolation" do
    test ":metrics_enqueue failing leaves the actions unchanged", %{scope: scope} do
      source = GalleryFixtures.shared_template_plan!()
      {plan, block} = setup_session(scope)
      Repo.delete_all(UsageEvent)

      FaultInjection.fail_next!(:metrics_enqueue)
      assert {:ok, _user} = Accounts.sign_in_with_identity(AccountsFixtures.valid_identity())

      FaultInjection.fail_next!(:metrics_enqueue)
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan.id, [block]))

      FaultInjection.fail_next!(:metrics_enqueue)

      assert {:ok, %{duplicate: false}} =
               Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      assert [_] = Practice.list_sessions(scope, Date.utc_today())
      assert Repo.aggregate(Fretmonk.Plans.Plan, :count) >= 2
    end

    test ":metrics_write failing stores the event on a retry with the original date", %{
      scope: scope
    } do
      {plan, block} = setup_session(scope)
      Repo.delete_all(Oban.Job)

      FaultInjection.fail_next!(:metrics_write)
      date = Date.utc_today()
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan.id, [block]))
      assert [_] = Practice.list_sessions(scope, date)

      assert %{failure: 1} = drain()
      assert events() == []

      assert %{success: 1} = Oban.drain_queue(queue: :metrics, with_scheduled: true)
      assert [%UsageEvent{type: :session_completed, date: ^date}] = events()
    end
  end
end
