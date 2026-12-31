defmodule Fretmonk.FreeReadOnlyTest do
  # Moving from Pro to Free deletes nothing (068 US3): the editable set is derived, ordered by
  # `updated_at`; the rest is read-only for content writes and nothing else.
  use Fretmonk.DataCase, async: true

  import Ecto.Query, only: [from: 2]
  import Fretmonk.ExercisesFixtures
  import Fretmonk.FreeTierHelpers
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]
  import Fretmonk.PracticeFixtures, only: [session_fact: 2, tempo_entry_fixture: 2]
  import Fretmonk.PublicationsFixtures

  alias Fretmonk.{Entitlements, Exercises, Plans, Practice, Publications}
  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.Plans.Plan

  @free Entitlements.for_tier(:free)
  @plans_max Entitlements.limit(@free, :plans)
  @exercises_max Entitlements.limit(@free, :exercises)

  # A Pro account with `plans` plans and `exercises` own exercises, moved to Free afterwards.
  defp moved_to_free(plans, exercises) do
    scope = scope_fixture()
    seed_plans(scope, plans)
    seed_exercises(scope, exercises)
    set_tier(scope, :free)
  end

  defp ids(rows), do: MapSet.new(rows, & &1.id)

  defp updated_at(schema, id),
    do: Repo.one!(from(r in schema, where: r.id == ^id, select: r.updated_at))

  describe "the editable set (FR-009, FR-012)" do
    test "keeps the most recently changed plans and exercises" do
      scope = scope_fixture()
      plans = seed_plans(scope, @plans_max + 9)
      exercises = seed_exercises(scope, @exercises_max + 10)
      scope = set_tier(scope, :free)

      assert Plans.editable_plan_ids(scope) == plans |> Enum.take(-@plans_max) |> ids()

      assert Exercises.editable_exercise_ids(scope) ==
               exercises |> Enum.take(-@exercises_max) |> ids()

      assert Plans.read_only?(scope, hd(plans))
      refute Plans.read_only?(scope, List.last(plans))
      assert Exercises.read_only?(scope, hd(exercises))
      refute Exercises.read_only?(scope, List.last(exercises))
    end

    test "ties on updated_at follow inserted_at, then id, newest first" do
      scope = scope_fixture()
      plans = seed_plans(scope, @plans_max + 2)
      same = DateTime.utc_now()

      Repo.update_all(from(p in Plan, where: p.user_id == ^scope.user.id),
        set: [updated_at: same]
      )

      scope = set_tier(scope, :free)

      # `seed_plans/3` inserts later plans later, so `inserted_at` orders them like the list.
      assert Plans.editable_plan_ids(scope) == plans |> Enum.take(-@plans_max) |> ids()
    end

    test "deleting an editable item promotes the next read-only one (FR-012)" do
      scope = moved_to_free(@plans_max + 2, @exercises_max + 2)

      plans =
        Repo.all(from(p in Plan, where: p.user_id == ^scope.user.id, order_by: p.updated_at))

      [oldest, next | _] = plans
      newest = List.last(plans)

      assert Plans.read_only?(scope, next)
      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), newest.id)
      refute Plans.read_only?(scope, next)
      assert Plans.read_only?(scope, oldest)

      own =
        Repo.all(from(e in Exercise, where: e.user_id == ^scope.user.id, order_by: e.updated_at))

      [_oldest, second | _] = own
      assert Exercises.read_only?(scope, second)
      assert :ok = Exercises.delete_exercise(scope, List.last(own).id)
      refute Exercises.read_only?(scope, second)
    end

    test "at or under the limit everything is editable" do
      scope = moved_to_free(@plans_max, @exercises_max)

      assert Plans.editable_plan_ids(scope) == :all
      assert Exercises.editable_exercise_ids(scope) == :all
    end

    test "copied exercises are never read-only and are not in the set" do
      scope = scope_fixture()
      seed_exercises(scope, @exercises_max + 1)
      copied = exercise_fixture(scope, %{name: "Copied"})

      Repo.update_all(from(e in Exercise, where: e.id == ^copied.id),
        set: [
          source_key: "team/plan",
          source_title: "A plan",
          source_author: "team",
          updated_at: DateTime.add(DateTime.utc_now(), -3600)
        ]
      )

      scope = set_tier(scope, :free)
      copied = Repo.get!(Exercise, copied.id)

      refute Exercises.read_only?(scope, copied)
      refute MapSet.member?(Exercises.editable_exercise_ids(scope), copied.id)
    end

    test "Pro is unchanged: everything is editable" do
      scope = scope_fixture()
      seed_plans(scope, @plans_max + 5)
      seed_exercises(scope, @exercises_max + 5)

      assert Plans.editable_plan_ids(scope) == :all
      assert Exercises.editable_exercise_ids(scope) == :all
    end
  end

  describe "what does not touch updated_at (R-06)" do
    test "activating, deactivating and moving a plan leave plans.updated_at alone" do
      scope = scope_fixture()
      [a, b | _] = active_plans_fixture(scope, 3)
      c = plan_fixture(scope, name: "Plan Z", active: false)
      stamps = fn -> Map.new([a, b, c], &{&1.id, updated_at(Plan, &1.id)}) end
      before = stamps.()

      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), a.id)
      assert {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), c.id)
      assert {:ok, _} = Plans.move_plan(scope, Ecto.UUID.generate(), b.id, "down")
      assert stamps.() == before
    end

    test "tempo log, block completion, session and open leave both updated_at alone" do
      scope = scope_fixture()
      plan = plan_fixture(scope)
      exercise = exercise_fixture(scope)
      block = block_fixture(scope, plan, exercise, %{day: 1})
      plan_before = updated_at(Plan, plan.id)
      exercise_before = updated_at(Exercise, exercise.id)

      tempo_entry_fixture(scope, exercise)
      assert {:ok, :applied} = Practice.record_fact(scope, session_fact(plan.id, [block]))
      Practice.open(scope, Date.utc_today(), 1)

      assert updated_at(Plan, plan.id) == plan_before
      assert updated_at(Exercise, exercise.id) == exercise_before
    end
  end

  describe "what a read-only item refuses and allows (FR-010)" do
    setup do
      scope = moved_to_free(@plans_max + 1, @exercises_max + 1)

      plans =
        Repo.all(from(p in Plan, where: p.user_id == ^scope.user.id, order_by: p.updated_at))

      own =
        Repo.all(from(e in Exercise, where: e.user_id == ^scope.user.id, order_by: e.updated_at))

      %{scope: scope, plan: hd(plans), exercise: hd(own)}
    end

    test "a read-only plan refuses rename and every block op, and writes no ledger row",
         %{scope: scope, plan: plan} do
      assert {:read_only, :plan, %{limit: @plans_max}} =
               Plans.rename_plan(scope, Ecto.UUID.generate(), plan.id, "New name")

      pro = set_tier(scope, :pro)
      other = exercise_fixture(pro)
      scope = set_tier(scope, :free)

      change =
        change(
          scope,
          "add",
          %{"block_id" => Ecto.UUID.generate(), "exercise_id" => other.id, "day" => 1},
          plan
        )

      assert {:read_only, :plan, %{limit: @plans_max}} = Plans.apply_change(scope, change)
      assert Repo.get!(Plan, plan.id).name == plan.name
      assert Repo.aggregate(from(b in Plans.Block, where: b.plan_id == ^plan.id), :count) == 0
      # A refusal is not recorded: the same change is refused again, not acknowledged.
      assert {:read_only, :plan, _} = Plans.apply_change(scope, change)
    end

    test "a read-only plan still activates, deactivates, publishes, withdraws and deletes",
         %{scope: scope, plan: plan} do
      # Give the plan a block as it was on Pro, then put its `updated_at` back: the block edit
      # itself touches it, which would make the plan editable.
      pro = set_tier(scope, :pro)
      block_fixture(pro, plan, exercise_fixture(pro, %{name: "Block exercise"}), %{day: 1})

      Repo.update_all(from(p in Plan, where: p.id == ^plan.id),
        set: [updated_at: plan.updated_at]
      )

      scope = set_tier(scope, :free)
      assert Plans.read_only?(scope, plan)

      assert {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), plan.id)
      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), plan.id)

      publication = publication_fixture(scope, plan)
      assert publication.source_plan_id == plan.id
      assert {:ok, _} = Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)

      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)
    end

    test "a read-only exercise refuses update_exercise, keeps delete and practice facts",
         %{scope: scope, exercise: exercise} do
      assert {:read_only, :exercise, %{limit: @exercises_max}} =
               Exercises.update_exercise(scope, exercise.id, exercise.lock_version, %{
                 name: "Renamed",
                 category: :technique,
                 default_duration_minutes: 15,
                 default_start_bpm: 60,
                 default_target_bpm: 120,
                 instructions: ""
               })

      assert Repo.get!(Exercise, exercise.id).name == exercise.name

      tempo_entry_fixture(scope, exercise)
      assert :ok = Exercises.delete_exercise(scope, exercise.id)
    end

    test "an editable exercise still updates", %{scope: scope} do
      editable =
        Repo.one!(
          from(e in Exercise,
            where: e.user_id == ^scope.user.id,
            order_by: [desc: e.updated_at],
            limit: 1
          )
        )

      assert {:ok, %Exercise{name: "Renamed"}, _} =
               Exercises.update_exercise(scope, editable.id, editable.lock_version, %{
                 name: "Renamed",
                 category: :technique,
                 default_duration_minutes: 15,
                 default_start_bpm: 60,
                 default_target_bpm: 120,
                 instructions: ""
               })
    end

    test "Pro refuses nothing", %{scope: scope, plan: plan} do
      pro = set_tier(scope, :pro)

      assert {:ok, _} = Plans.rename_plan(pro, Ecto.UUID.generate(), plan.id, "Pro rename")
    end

    test "Pro updates the same exercise Free refuses (FR-019)", %{
      scope: scope,
      exercise: exercise
    } do
      pro = set_tier(scope, :pro)

      assert {:ok, %Exercise{name: "Pro rename"}, _} =
               Exercises.update_exercise(pro, exercise.id, exercise.lock_version, %{
                 name: "Pro rename",
                 category: :technique,
                 default_duration_minutes: 15,
                 default_start_bpm: 60,
                 default_target_bpm: 120,
                 instructions: ""
               })

      refute Exercises.read_only?(pro, exercise)
    end
  end

  describe "Pro → Free → Pro is identical (FR-016, SC-006)" do
    # Everything the account owns, as rows: plans with their blocks, exercises with clips and
    # tablatures, in a fixed order, so two snapshots compare with `==`.
    defp snapshot(scope) do
      user_id = scope.user.id

      %{
        plans:
          Repo.all(
            from(p in Plan, where: p.user_id == ^user_id, order_by: p.id, preload: :blocks)
          ),
        exercises:
          Repo.all(
            from(e in Exercise, where: e.user_id == ^user_id, order_by: e.id, preload: :clips)
          )
      }
    end

    # A Pro account past every Free limit: more plans, exercises, clips, tablatures and
    # stored-active plans than Free allows.
    defp rich_pro_account do
      scope = scope_fixture()
      plans = seed_plans(scope, @plans_max + 2, active: 3)
      seed_exercises(scope, @exercises_max + 2)

      clips = Entitlements.limit(@free, :clips_per_exercise) + 1
      tablatures = Entitlements.limit(@free, :tablatures_per_exercise) + 1

      {:ok, _exercise, _warnings} =
        Exercises.create_exercise(
          scope,
          clips
          |> exercise_attrs_with_clips()
          |> Map.put("name", "Rich exercise")
          |> Map.put(
            "tablatures",
            Jason.encode!(
              for n <- 1..tablatures, do: tablature_variation(%{"label" => "Tab #{n}"})
            )
          )
        )

      %{scope: scope, plans: plans}
    end

    test "nothing activated on Free: every row, clip, tablature and activation is identical" do
      %{scope: scope} = rich_pro_account()
      before = snapshot(scope)

      assert [%{active: true}, %{active: true}, %{active: true}] =
               Enum.filter(before.plans, & &1.active)

      free = set_tier(scope, :free)
      assert Plans.editable_plan_ids(free) != :all
      assert Enum.any?(snapshot(free).exercises, &(length(&1.tablatures) > 1))

      # The Free account only looks: opening and listing write nothing.
      assert length(Plans.list_active_plans(free)) == Entitlements.limit(@free, :active_plans)
      assert Plans.list_plans(free) != []
      Practice.open(free, Date.utc_today(), 1)

      pro = set_tier(free, :pro)
      assert snapshot(pro) == before
      assert length(Plans.list_active_plans(pro)) == 3
    end

    test "activation changed on Free: the stored activation applies back on Pro" do
      %{scope: scope, plans: [first | _]} = rich_pro_account()
      free = set_tier(scope, :free)

      # Hidden stored-active plans are stored as inactive with the plan (R-05).
      assert {:ok, _} = Plans.deactivate_plan(free, Ecto.UUID.generate(), first.id)
      assert Plans.list_active_plans(free) == []

      pro = set_tier(free, :pro)
      assert Plans.list_active_plans(pro) == []

      stored = Repo.all(from(p in Plan, where: p.user_id == ^scope.user.id and p.active))
      assert stored == []
    end
  end
end
