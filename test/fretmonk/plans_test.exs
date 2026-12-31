defmodule Fretmonk.PlansTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Plans
  alias Fretmonk.Plans.{Block, Change, Plan}

  import Fretmonk.AccountsFixtures, only: [user_fixture: 1]
  import Fretmonk.ExercisesFixtures
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]
  import Fretmonk.PublicationsFixtures

  alias Fretmonk.PlansFixtures

  setup do
    scope = scope_fixture()
    {:ok, scope: scope, plan: plan_fixture(scope), exercise: exercise_fixture(scope)}
  end

  defp add(scope, exercise, day, extra \\ %{}) do
    Plans.apply_change(
      scope,
      PlansFixtures.change(
        scope,
        "add",
        Map.merge(
          %{"block_id" => Ecto.UUID.generate(), "exercise_id" => exercise.id, "day" => day},
          extra
        )
      )
    )
  end

  describe "create_plan/3" do
    test "the first plan becomes active, later ones do not" do
      scope = scope_fixture()
      assert Plans.practice_status(scope) == :no_plans

      assert {:ok, %{plan: %Plan{origin: :own, active: true} = first, activated: true}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), :default)

      assert {:ok, %{plan: %Plan{active: false}, activated: false}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "Second")

      assert List.first(Plans.list_active_plans(scope)).id == first.id
      assert %{plan_id: id, blocks: []} = PlansFixtures.active_snapshot(scope)
      assert id == first.id
    end

    test "a repeated request id returns the first plan and creates nothing" do
      scope = scope_fixture()
      request_id = Ecto.UUID.generate()

      assert {:ok, %{plan: %Plan{id: id}, duplicate: false}} =
               Plans.create_plan(scope, request_id, "Once")

      assert {:ok, %{plan: %Plan{id: ^id}, duplicate: true}} =
               Plans.create_plan(scope, request_id, "Once")

      assert Repo.aggregate(from(p in Plan, where: p.user_id == ^scope.user.id), :count) == 1
    end

    test "refuses bad names, bad request ids and the 101st plan" do
      scope = scope_fixture()

      assert {:invalid, %{name: "plan.error.name_required"}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "   ")

      assert {:invalid, %{name: "plan.error.name_too_long"}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), String.duplicate("n", 101))

      assert {:invalid, %{request_id: _}} = Plans.create_plan(scope, "nope", "Name")

      for n <- 1..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: plan_fixture(scope, name: "Plan #{n}")

      assert {:limit, %{limit: 100}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "One too many")
    end
  end

  describe "the plan limit follows the stored tier (057)" do
    alias Fretmonk.Entitlements

    defp set_tier(scope, tier) do
      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
        set: [tier: tier]
      )
    end

    defp fill_to(scope, count) do
      missing =
        count - Repo.aggregate(from(p in Plan, where: p.user_id == ^scope.user.id), :count)

      for n <- 1..missing//1, do: plan_fixture(scope, name: "Fill #{n}", active: false)
    end

    test "Pro: create and duplicate succeed one below the limit and are refused at it", %{
      scope: scope,
      plan: plan
    } do
      max = Entitlements.limit(Entitlements.for_tier(:pro), :plans)

      fill_to(scope, max - 2)
      assert {:ok, %{plan: _}} = Plans.create_plan(scope, Ecto.UUID.generate(), "Last but one")
      assert {:ok, %{plan: _}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), plan.id)

      assert {:limit, %{limit: ^max}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "One too many")

      assert {:limit, %{limit: ^max}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), plan.id)
    end

    test "Free: the check reads the stored tier", %{scope: scope, plan: plan} do
      set_tier(scope, :free)
      max = Entitlements.limit(Entitlements.for_tier(:free), :plans)
      assert max < Entitlements.limit(Entitlements.for_tier(:pro), :plans)

      fill_to(scope, max - 1)
      assert {:ok, %{plan: _}} = Plans.create_plan(scope, Ecto.UUID.generate(), "Last allowed")

      assert {:limit, %{limit: ^max}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "One too many")

      assert {:limit, %{limit: ^max}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), plan.id)
    end

    test "a stale struct in the scope does not decide: the stored tier does", %{scope: scope} do
      assert scope.user.tier == :pro
      set_tier(scope, :free)
      max = Entitlements.limit(Entitlements.for_tier(:free), :plans)
      fill_to(scope, max)

      assert {:limit, %{limit: ^max}} = Plans.create_plan(scope, Ecto.UUID.generate(), "Refused")
    end
  end

  describe "reads" do
    test "list_plans orders active first, then accent- and case-free name, then creation" do
      scope = scope_fixture()
      plan_fixture(scope, name: "Zeta", active: false)
      plan_fixture(scope, name: "água", active: false)
      active = plan_fixture(scope, name: "Mid", active: true)
      plan_fixture(scope, name: "Beta", active: false)

      assert [first | rest] = Plans.list_plans(scope)
      assert first.id == active.id and first.active
      assert Enum.map(rest, & &1.name) == ["água", "Beta", "Zeta"]
    end

    test "get_plan/2 returns only own plans" do
      scope = scope_fixture()
      plan = plan_fixture(scope)
      other = plan_fixture(scope_fixture())

      assert %Plan{id: id} = Plans.get_plan(scope, plan.id)
      assert id == plan.id
      assert Plans.get_plan(scope, other.id) == nil
      assert Plans.get_plan(scope, Ecto.UUID.generate()) == nil
      assert Plans.get_plan(scope, "malformed") == nil
      refute Plans.owns_plan?(scope, other.id)
      assert Plans.owns_plan?(scope, plan.id)
      refute Plans.owns_plan?(scope, "malformed")
    end

    test "default_plan is the active one, else the most recently changed" do
      scope = scope_fixture()
      assert Plans.default_plan(scope) == nil
      older = plan_fixture(scope, name: "Older", active: false)
      newer = plan_fixture(scope, name: "Newer", active: false)

      assert Plans.default_plan(scope).id == newer.id
      assert Plans.practice_status(scope) == :no_active

      Repo.update_all(from(p in Plan, where: p.id == ^older.id), set: [active: true])
      assert Plans.default_plan(scope).id == older.id
      assert Plans.practice_status(scope) == :active
    end

    test "default_plan with several active plans is the first in plan order" do
      scope = scope_fixture()
      plan_fixture(scope, name: "Zebra", active: true)
      plan_fixture(scope, name: "Árvore", active: true)
      plan_fixture(scope, name: "inactive", active: false)

      assert Plans.default_plan(scope).name == "Árvore"
    end

    test "list_active_plans/1 and active_count/1 cover only the user's active plans, in order" do
      scope = scope_fixture()
      assert Plans.list_active_plans(scope) == []
      assert Plans.active_count(scope) == 0

      [a, b, c] = active_plans_fixture(scope, 3)
      plan_fixture(scope, name: "Off", active: false)
      plan_fixture(scope_fixture(), name: "Stranger", active: true)

      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [a.id, b.id, c.id]
      assert Plans.active_count(scope) == 3
    end

    test "plan order breaks name ties by creation time, then id" do
      scope = scope_fixture()
      first = plan_fixture(scope, name: "Same", active: true)
      second = plan_fixture(scope, name: "same", active: true)

      Repo.update_all(from(p in Plan, where: p.id == ^second.id),
        set: [inserted_at: DateTime.add(first.inserted_at, -60, :second)]
      )

      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [second.id, first.id]
      assert Plans.plan_order_key(first) < Plans.plan_order_key(%{first | id: "zzz"})
    end

    test "list_plans keeps active plans first, then plan order" do
      scope = scope_fixture()
      plan_fixture(scope, name: "Alpha", active: false)
      plan_fixture(scope, name: "Gamma", active: true)
      plan_fixture(scope, name: "Beta", active: true)

      assert Enum.map(Plans.list_plans(scope), & &1.name) == ["Beta", "Gamma", "Alpha"]
    end

    test "create, duplicate and copy never change another plan's active flag" do
      scope = scope_fixture()
      [a, b] = active_plans_fixture(scope, 2)

      assert {:ok, %{plan: %{active: false}}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "Brand new")

      assert {:ok, %{plan: %{active: false}}} =
               Plans.duplicate_plan(scope, Ecto.UUID.generate(), a.id)

      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [a.id, b.id]
    end
  end

  describe "plan order without a saved order (default)" do
    test "every read follows name order and inactive plans come last by name" do
      scope = scope_fixture()
      zeta = plan_fixture(scope, name: "Zeta", active: true)
      acute = plan_fixture(scope, name: "Árvore", active: true)
      mid = plan_fixture(scope, name: "mid", active: true)
      plan_fixture(scope, name: "Aaa off", active: false)
      plan_fixture(scope, name: "Zzz off", active: false)

      refute Plans.custom_plan_order?(scope)

      expected = [acute.id, mid.id, zeta.id]
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == expected
      assert Plans.plan_ranks(scope) == %{acute.id => 1, mid.id => 2, zeta.id => 3}

      assert Enum.map(Plans.list_plans(scope), & &1.name) ==
               ["Árvore", "mid", "Zeta", "Aaa off", "Zzz off"]

      assert Enum.map(Plans.list_plan_rows(scope), & &1.name) ==
               ["Árvore", "mid", "Zeta", "Aaa off", "Zzz off"]

      refute Enum.any?(Plans.list_plans(scope), &Map.has_key?(&1, :order_position))
      refute Enum.any?(Plans.list_plan_rows(scope), &Map.has_key?(&1, :order_position))
    end

    test "plan_ranks is empty without active plans" do
      scope = scope_fixture()
      plan_fixture(scope, name: "Off", active: false)

      assert Plans.plan_ranks(scope) == %{}
    end

    test "name ties fall back to creation time, then id" do
      scope = scope_fixture()
      first = plan_fixture(scope, name: "Same", active: true)
      second = plan_fixture(scope, name: "same", active: true)

      Repo.update_all(from(p in Plan, where: p.id == ^second.id),
        set: [inserted_at: DateTime.add(first.inserted_at, -60, :second)]
      )

      assert Plans.plan_ranks(scope) == %{second.id => 1, first.id => 2}
    end

    test "a rename changes the order, as without any saved order before" do
      scope = scope_fixture()
      alpha = plan_fixture(scope, name: "Alpha", active: true)
      beta = plan_fixture(scope, name: "Beta", active: true)
      assert Plans.plan_ranks(scope) == %{alpha.id => 1, beta.id => 2}

      assert {:ok, _} = Plans.rename_plan(scope, Ecto.UUID.generate(), alpha.id, "Zulu")

      assert Plans.plan_ranks(scope) == %{beta.id => 1, alpha.id => 2}
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [beta.id, alpha.id]
    end
  end

  describe "plan order with a saved order (read path)" do
    test "active plans follow the saved positions; inactive plans stay by name" do
      scope = scope_fixture()
      alpha = plan_fixture(scope, name: "Alpha", active: true)
      beta = plan_fixture(scope, name: "Beta", active: true)
      gamma = plan_fixture(scope, name: "Gamma", active: true)
      off = plan_fixture(scope, name: "Aaa off", active: false)

      Repo.update_all(from(p in Plan, where: p.id == ^gamma.id), set: [order_position: 1])
      Repo.update_all(from(p in Plan, where: p.id == ^alpha.id), set: [order_position: 5])
      Repo.update_all(from(p in Plan, where: p.id == ^beta.id), set: [order_position: 9])

      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
        set: [custom_plan_order: true]
      )

      # `scope.user` is stale on purpose: the flag is read from the database.
      assert Plans.custom_plan_order?(scope)
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [gamma.id, alpha.id, beta.id]
      assert Plans.plan_ranks(scope) == %{gamma.id => 1, alpha.id => 2, beta.id => 3}

      assert Enum.map(Plans.list_plans(scope), & &1.id) == [gamma.id, alpha.id, beta.id, off.id]

      assert Enum.map(Plans.list_plan_rows(scope), & &1.id) == [
               gamma.id,
               alpha.id,
               beta.id,
               off.id
             ]
    end
  end

  describe "plan-scoped changes" do
    test "a change to plan A never touches plan B", %{scope: scope, plan: a, exercise: exercise} do
      b = plan_fixture(scope, name: "B", active: false)

      assert {:ok, %{block: _}} =
               Plans.apply_change(
                 scope,
                 PlansFixtures.change(
                   scope,
                   "add",
                   %{
                     "block_id" => Ecto.UUID.generate(),
                     "exercise_id" => exercise.id,
                     "day" => 2
                   },
                   a
                 )
               )

      assert length(Plans.snapshot(scope, a.id).blocks) == 1
      assert Plans.snapshot(scope, b.id).blocks == []
    end

    test "a change without plan_id is plan_gone and leaves no ledger row", %{
      scope: scope,
      exercise: exercise
    } do
      change =
        PlansFixtures.change("add", %{
          "block_id" => Ecto.UUID.generate(),
          "exercise_id" => exercise.id,
          "day" => 1
        })

      assert :plan_gone = Plans.apply_change(scope, change)
      assert Repo.aggregate(Change, :count) == 0
    end

    test "plan_gone once the plan is deleted", %{scope: scope, plan: plan, exercise: exercise} do
      change =
        PlansFixtures.change(
          scope,
          "add",
          %{"block_id" => Ecto.UUID.generate(), "exercise_id" => exercise.id, "day" => 1},
          plan
        )

      Repo.delete!(plan)
      assert :plan_gone = Plans.apply_change(scope, change)
    end
  end

  describe "add" do
    test "appends at the end of the day seeded from the exercise defaults",
         %{scope: scope, exercise: exercise} do
      other = exercise_fixture(scope, %{default_duration_minutes: 30, default_start_bpm: 80})

      assert {:ok, %{block: first}} = add(scope, exercise, 3)
      assert {:ok, %{block: second}} = add(scope, other, 3)

      assert first.position == 0
      assert second.position == 1
      assert first.duration_minutes == 15
      assert first.start_bpm == 60
      assert first.target_bpm == 120
      assert first.tools == []
      assert first.notes == ""
      assert second.duration_minutes == 30
      assert second.start_bpm == 80
      assert second.exercise_name == other.name
      assert second.category == other.category
    end

    test "the same exercise can fill several blocks", %{scope: scope, exercise: exercise} do
      for _ <- 1..3, do: assert({:ok, _} = add(scope, exercise, 2))
      assert %{blocks: blocks} = PlansFixtures.active_snapshot(scope)
      assert Enum.map(blocks, & &1.position) == [0, 1, 2]
      assert Enum.all?(blocks, &(&1.exercise_id == exercise.id))
    end

    test "positions stay contiguous per day", %{scope: scope, exercise: exercise} do
      add(scope, exercise, 1)
      add(scope, exercise, 2)
      add(scope, exercise, 1)

      %{blocks: blocks} = PlansFixtures.active_snapshot(scope)
      assert Enum.map(blocks, &{&1.day, &1.position}) == [{1, 0}, {1, 1}, {2, 0}]
    end

    test "a repeated change id is applied once", %{scope: scope, exercise: exercise} do
      change =
        PlansFixtures.change(scope, "add", %{
          "block_id" => Ecto.UUID.generate(),
          "exercise_id" => exercise.id,
          "day" => 4
        })

      assert {:ok, %{block: _}} = Plans.apply_change(scope, change)
      assert {:ok, %{duplicate: true}} = Plans.apply_change(scope, change)
      assert length(PlansFixtures.active_snapshot(scope).blocks) == 1
      assert Repo.aggregate(Change, :count) == 1
    end

    test "a foreign or missing exercise is gone", %{scope: scope} do
      foreign = exercise_fixture(scope_fixture())

      assert :gone = add(scope, foreign, 1)
      assert :gone = add(scope, %{id: Ecto.UUID.generate()}, 1)
      assert PlansFixtures.active_snapshot(scope).blocks == []
    end

    test "without a plan is plan_gone" do
      scope = scope_fixture()
      exercise = exercise_fixture(scope)

      change =
        PlansFixtures.change("add", %{
          "plan_id" => Ecto.UUID.generate(),
          "block_id" => Ecto.UUID.generate(),
          "exercise_id" => exercise.id,
          "day" => 1
        })

      assert :plan_gone = Plans.apply_change(scope, change)
    end

    test "malformed values are invalid", %{scope: scope, exercise: exercise} do
      assert {:invalid, _} = add(scope, exercise, 8)
      assert {:invalid, _} = add(scope, exercise, "3")
      assert {:invalid, _} = add(scope, exercise, 1, %{"block_id" => "nope"})
      assert {:invalid, _} = add(scope, %{id: "nope"}, 1)

      assert {:invalid, _} =
               Plans.apply_change(scope, PlansFixtures.change(scope, "explode", %{}))

      assert {:invalid, _} = Plans.apply_change(scope, %{"op" => "add"})
      assert PlansFixtures.active_snapshot(scope).blocks == []
    end

    test "a block id used elsewhere is never overwritten", %{scope: scope, exercise: exercise} do
      {:ok, %{block: block}} = add(scope, exercise, 1)
      assert :gone = add(scope, exercise, 2, %{"block_id" => block.id})
      assert length(PlansFixtures.active_snapshot(scope).blocks) == 1
    end

    test "the 31st block of a day is full", %{scope: scope, plan: plan, exercise: exercise} do
      seed_blocks(scope, plan, 5, 30)
      assert {:full, 5} = add(scope, exercise, 5)
      assert {:ok, _} = add(scope, exercise, 6)
      assert Enum.count(PlansFixtures.active_snapshot(scope).blocks, &(&1.day == 5)) == 30
      assert Plans.max_blocks_per_day() == 30
    end

    test "a refused change leaves no ledger row to block a corrected resend",
         %{scope: scope, exercise: exercise} do
      bad =
        PlansFixtures.change(scope, "add", %{
          "block_id" => Ecto.UUID.generate(),
          "exercise_id" => exercise.id,
          "day" => 9
        })

      assert {:invalid, _} = Plans.apply_change(scope, bad)
      assert {:invalid, _} = Plans.apply_change(scope, bad)
    end

    test "touches the plan", %{scope: scope, plan: plan, exercise: exercise} do
      add(scope, exercise, 1)

      assert DateTime.compare(Plans.get_plan(scope, plan.id).updated_at, plan.updated_at) in [
               :gt,
               :eq
             ]
    end
  end

  describe "totals/1" do
    test "sums minutes per day, study days and the days over four hours",
         %{scope: scope, plan: plan, exercise: exercise} do
      block = fn day, minutes -> %{day: day, duration_minutes: minutes} end

      assert %{week_minutes: 0, study_days: 0, over_limit: []} =
               Plans.totals(%{blocks: []})

      totals =
        Plans.totals(%{
          blocks: [block.(1, 120), block.(1, 120), block.(3, 245), block.(5, 15)]
        })

      assert totals.week_minutes == 500
      assert totals.study_days == 3
      assert totals.days == %{1 => 240, 2 => 0, 3 => 245, 4 => 0, 5 => 15, 6 => 0, 7 => 0}
      assert totals.over_limit == [3]

      add(scope, exercise, 2)
      assert Plans.totals(PlansFixtures.active_snapshot(scope)).week_minutes == 15
      assert %Plan{} = plan
    end
  end

  describe "update and set_tool" do
    setup %{scope: scope, plan: plan, exercise: exercise} do
      {:ok, block: block_fixture(scope, plan, exercise, %{day: 2})}
    end

    defp update(scope, block, field, value),
      do:
        Plans.apply_change(
          scope,
          PlansFixtures.change(scope, "update", %{
            "block_id" => block.id,
            "field" => field,
            "value" => value
          })
        )

    defp set_tool(scope, block, tool, on),
      do:
        Plans.apply_change(
          scope,
          PlansFixtures.change(scope, "set_tool", %{
            "block_id" => block.id,
            "tool" => tool,
            "on" => on
          })
        )

    defp stored(block), do: Repo.get!(Block, block.id)

    test "accepts valid values and refuses the rest keeping the previous one",
         %{scope: scope, block: block} do
      assert {:ok, _} = update(scope, block, "duration_minutes", 120)
      assert stored(block).duration_minutes == 120

      for value <- [0, 3, 7, 125] do
        assert {:invalid, %{duration_minutes: "exercise.error.duration_invalid"}} =
                 update(scope, block, "duration_minutes", value)
      end

      assert stored(block).duration_minutes == 120

      assert {:ok, _} = update(scope, block, "start_bpm", 40)
      assert {:ok, _} = update(scope, block, "target_bpm", 240)

      for value <- [39, 241] do
        assert {:invalid, %{start_bpm: "exercise.error.tempo_range"}} =
                 update(scope, block, "start_bpm", value)
      end

      assert {:invalid, %{target_bpm: "exercise.error.tempo_whole_number"}} =
               update(scope, block, "target_bpm", 60.5)

      assert %{start_bpm: 40, target_bpm: 240} = stored(block)
    end

    test "accepts a start tempo above the target", %{scope: scope, block: block} do
      assert {:ok, _} = update(scope, block, "start_bpm", 200)
      assert {:ok, _} = update(scope, block, "target_bpm", 100)
      assert %{start_bpm: 200, target_bpm: 100} = stored(block)
    end

    test "notes up to 2,000 code points", %{scope: scope, block: block} do
      assert {:ok, _} = update(scope, block, "notes", String.duplicate("é", 2000))
      assert String.length(stored(block).notes) == 2000

      assert {:invalid, %{notes: "plan.error.notes_too_long"}} =
               update(scope, block, "notes", String.duplicate("é", 2001))

      assert String.length(stored(block).notes) == 2000
      assert {:ok, _} = update(scope, block, "notes", "")
      assert stored(block).notes == ""
    end

    test "refuses unknown fields and ops without changing the block",
         %{scope: scope, block: block} do
      assert {:invalid, %{field: _}} = update(scope, block, "position", 3)
      assert {:invalid, %{field: _}} = update(scope, block, "exercise_id", Ecto.UUID.generate())
      assert stored(block).position == 0
    end

    test "last write wins per field", %{scope: scope, block: block} do
      assert {:ok, _} = update(scope, block, "duration_minutes", 30)
      assert {:ok, _} = update(scope, block, "duration_minutes", 45)
      assert {:ok, _} = update(scope, block, "notes", "primeiro")
      assert {:ok, _} = update(scope, block, "notes", "segundo")
      assert %{duration_minutes: 45, notes: "segundo"} = stored(block)
    end

    test "metronome toggles on and off, other tools are refused", %{scope: scope, block: block} do
      assert {:ok, _} = set_tool(scope, block, "metronome", true)
      assert {:ok, _} = set_tool(scope, block, "metronome", true)
      assert stored(block).tools == [:metronome]

      for tool <- ["fretboard_scales", "bogus", nil] do
        assert {:invalid, %{tool: "plan.error.tool_unavailable"}} =
                 set_tool(scope, block, tool, true)
      end

      assert {:invalid, %{on: _}} = set_tool(scope, block, "metronome", "yes")
      assert stored(block).tools == [:metronome]

      assert {:ok, _} = set_tool(scope, block, "metronome", false)
      assert stored(block).tools == []
    end

    test "tuner and recorder toggle on and off", %{scope: scope, block: block} do
      for {tool, atom} <- [{"tuner", :tuner}, {"recorder", :recorder}] do
        assert {:ok, _} = set_tool(scope, block, tool, true)
        assert stored(block).tools == [atom]
        assert {:ok, _} = set_tool(scope, block, tool, false)
        assert stored(block).tools == []
      end
    end

    test "note_reader toggles on and off and is stored once when set twice",
         %{scope: scope, block: block} do
      assert {:ok, _} = set_tool(scope, block, "note_reader", true)
      assert {:ok, _} = set_tool(scope, block, "note_reader", true)
      assert stored(block).tools == [:note_reader]

      assert {:ok, _} = set_tool(scope, block, "metronome", true)
      assert stored(block).tools == [:note_reader, :metronome]

      assert {:ok, _} = set_tool(scope, block, "note_reader", false)
      assert stored(block).tools == [:metronome]
    end

    test "two blocks of one exercise are independent and the exercise is unchanged",
         %{scope: scope, plan: plan, exercise: exercise, block: block} do
      other = block_fixture(scope, plan, exercise, %{day: 2})
      before = Repo.get!(Fretmonk.Exercises.Exercise, exercise.id)

      assert {:ok, _} = update(scope, block, "duration_minutes", 60)
      assert {:ok, _} = update(scope, block, "notes", "só aqui")
      assert {:ok, _} = set_tool(scope, block, "metronome", true)

      assert %{duration_minutes: 15, notes: "", tools: []} = stored(other)
      assert Repo.get!(Fretmonk.Exercises.Exercise, exercise.id) == before
    end

    test "a removed, foreign or malformed block is gone", %{scope: scope, block: block} do
      Repo.delete!(block |> then(&stored/1))
      assert :gone = update(scope, block, "duration_minutes", 20)
      assert :gone = set_tool(scope, block, "metronome", true)

      assert {:invalid, %{block_id: _}} =
               update(scope, %{id: "nope"}, "duration_minutes", 20)

      assert :gone = update(scope, %{id: Ecto.UUID.generate()}, "notes", "x")
    end

    test "another user's block is gone and untouched", %{block: block} do
      stranger = scope_fixture()
      plan_fixture(stranger)
      assert :gone = update(stranger, block, "notes", "invasão")
      assert :gone = set_tool(stranger, block, "metronome", true)
      assert %{notes: "", tools: []} = stored(block)
    end
  end

  describe "move, duplicate and remove" do
    setup %{scope: scope, plan: plan} do
      blocks = seed_blocks(scope, plan, 2, 3)
      {:ok, blocks: blocks}
    end

    defp move(scope, block, direction),
      do:
        Plans.apply_change(
          scope,
          PlansFixtures.change(scope, "move", %{"block_id" => block.id, "direction" => direction})
        )

    defp duplicate(scope, block, new_id \\ Ecto.UUID.generate()),
      do:
        Plans.apply_change(
          scope,
          PlansFixtures.change(scope, "duplicate", %{
            "block_id" => block.id,
            "new_block_id" => new_id
          })
        )

    defp remove(scope, block),
      do:
        Plans.apply_change(
          scope,
          PlansFixtures.change(scope, "remove", %{"block_id" => block.id})
        )

    defp order(scope, day),
      do:
        for(
          b <- PlansFixtures.active_snapshot(scope).blocks,
          b.day == day,
          do: {b.id, b.position}
        )

    test "up and down swap with the neighbour", %{scope: scope, blocks: [a, b, c]} do
      assert {:ok, _} = move(scope, b, "up")
      assert order(scope, 2) == [{b.id, 0}, {a.id, 1}, {c.id, 2}]
      assert {:ok, _} = move(scope, b, "down")
      assert {:ok, _} = move(scope, b, "down")
      assert order(scope, 2) == [{a.id, 0}, {c.id, 1}, {b.id, 2}]
    end

    test "first up, last down, Monday prev and Sunday next are unavailable",
         %{scope: scope, plan: plan, blocks: [a, _b, c]} do
      assert {:unavailable, "up"} = move(scope, a, "up")
      assert {:unavailable, "down"} = move(scope, c, "down")

      monday = block_fixture(scope, plan, exercise_fixture(scope), %{day: 1})
      sunday = block_fixture(scope, plan, exercise_fixture(scope), %{day: 7})
      assert {:unavailable, "prev_day"} = move(scope, monday, "prev_day")
      assert {:unavailable, "next_day"} = move(scope, sunday, "next_day")
      assert {:unavailable, "up"} = move(scope, monday, "up")
      assert {:unavailable, "down"} = move(scope, monday, "down")
    end

    test "prev and next day append at the end and renumber both days",
         %{scope: scope, plan: plan, blocks: [a, b, c]} do
      other = block_fixture(scope, plan, exercise_fixture(scope), %{day: 3})

      assert {:ok, _} = move(scope, a, "next_day")
      assert order(scope, 2) == [{b.id, 0}, {c.id, 1}]
      assert order(scope, 3) == [{other.id, 0}, {a.id, 1}]

      assert {:ok, _} = move(scope, other, "prev_day")
      assert order(scope, 2) == [{b.id, 0}, {c.id, 1}, {other.id, 2}]
      assert order(scope, 3) == [{a.id, 0}]
    end

    test "moving or duplicating into a full day is refused",
         %{scope: scope, plan: plan, blocks: [a | _]} do
      seed_blocks(scope, plan, 3, Plans.max_blocks_per_day())
      assert {:full, 3} = move(scope, a, "next_day")
      assert length(order(scope, 2)) == 3

      [full | _] = Enum.filter(PlansFixtures.active_snapshot(scope).blocks, &(&1.day == 3))
      assert {:full, 3} = duplicate(scope, full)
    end

    test "duplicate copies the values just below the source and shifts the rest",
         %{scope: scope, plan: plan, exercise: exercise} do
      source =
        block_fixture(scope, plan, exercise, %{day: 5, duration_minutes: 25, notes: "nota"})

      after_source = block_fixture(scope, plan, exercise_fixture(scope), %{day: 5})
      {:ok, _} = set_tool(scope, source, "metronome", true)
      new_id = Ecto.UUID.generate()

      assert {:ok, %{block: copy}} = duplicate(scope, source, new_id)

      assert %{id: ^new_id, day: 5, position: 1, exercise_id: exercise_id} = copy
      assert exercise_id == exercise.id
      assert copy.duration_minutes == 25
      assert copy.notes == "nota"
      assert copy.tools == [:metronome]
      assert copy.start_bpm == source.start_bpm
      assert copy.exercise_name == exercise.name
      assert order(scope, 5) == [{source.id, 0}, {new_id, 1}, {after_source.id, 2}]
    end

    test "duplicate keeps note_reader", %{scope: scope, plan: plan, exercise: exercise} do
      source = block_fixture(scope, plan, exercise, %{day: 6})
      {:ok, _} = set_tool(scope, source, "note_reader", true)

      assert {:ok, %{block: copy}} = duplicate(scope, source)
      assert copy.tools == [:note_reader]
    end

    test "remove renumbers the day", %{scope: scope, blocks: [a, b, c]} do
      assert {:ok, _} = remove(scope, a)
      assert order(scope, 2) == [{b.id, 0}, {c.id, 1}]
    end

    test "positional operations use the stored order", %{scope: scope, blocks: [a, b, c]} do
      assert {:ok, _} = remove(scope, a)
      # the client still believes `b` is second; stored it is first
      assert {:unavailable, "up"} = move(scope, b, "up")
      assert {:ok, _} = move(scope, b, "down")
      assert order(scope, 2) == [{c.id, 0}, {b.id, 1}]
    end

    test "missing, foreign and colliding ids are gone", %{scope: scope, blocks: [a | _]} do
      missing = %{id: Ecto.UUID.generate()}
      assert :gone = move(scope, missing, "up")
      assert :gone = remove(scope, missing)
      assert :gone = duplicate(scope, missing)
      assert :gone = duplicate(scope, a, a.id)

      stranger = scope_fixture()
      plan_fixture(stranger)
      assert :gone = remove(stranger, a)
      assert :gone = move(stranger, a, "down")
      assert length(order(scope, 2)) == 3
    end

    test "an unknown direction is invalid", %{scope: scope, blocks: [a | _]} do
      assert {:invalid, %{direction: _}} = move(scope, a, "sideways")
    end

    test "a replayed change id is applied once", %{scope: scope, blocks: [a, b, _]} do
      change = PlansFixtures.change(scope, "move", %{"block_id" => b.id, "direction" => "up"})
      assert {:ok, _} = Plans.apply_change(scope, change)
      assert {:ok, %{duplicate: true}} = Plans.apply_change(scope, change)
      assert [{first, 0}, {second, 1} | _] = order(scope, 2)
      assert {first, second} == {b.id, a.id}
    end
  end

  test "snapshot reads exercise names at read time", %{scope: scope, exercise: exercise} do
    add(scope, exercise, 1)

    Repo.update_all(from(e in Fretmonk.Exercises.Exercise, where: e.id == ^exercise.id),
      set: [name: "Renamed"]
    )

    assert [%{exercise_name: "Renamed"}] = PlansFixtures.active_snapshot(scope).blocks
    assert %Block{} = Repo.one(Block)
  end

  describe "active_day_blocks/2 and day_counts/1" do
    test "without a plan: nil and all zeros" do
      scope = scope_fixture()
      assert PlansFixtures.day_blocks(scope, 1) == nil
      assert Plans.day_counts(scope) == Map.new(1..7, &{&1, 0})
    end

    test "returns each block's start_bpm and target_bpm", ctx do
      %{scope: scope, plan: plan, exercise: exercise} = ctx
      block = block_fixture(scope, plan, exercise, %{day: 4, start_bpm: 70, target_bpm: 130})

      assert %{blocks: [%{id: id, start_bpm: 70, target_bpm: 130}]} =
               PlansFixtures.day_blocks(scope, 4)

      assert id == block.id
    end

    test "carries the exercise tablature, nil without notes", ctx do
      %{scope: scope, plan: plan} = ctx
      plain = exercise_fixture(scope, %{name: "Plain"})

      {:ok, tabbed, _warnings} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            [
              signature: "3/4",
              measures: 2,
              tuning: "drop_d",
              notes: [[1, 5, 7, "h"], [6, 1, "x", nil]]
            ],
            %{name: "Tabbed"}
          )
        )

      block_fixture(scope, plan, plain, %{day: 6})
      block_fixture(scope, plan, tabbed, %{day: 6})

      assert %{blocks: [a, b]} = PlansFixtures.day_blocks(scope, 6)
      assert a.tablatures == nil
      assert b.tuning == :drop_d

      assert b.tablatures == [
               %{
                 label: nil,
                 signature: "3/4",
                 measures: 2,
                 tempo_hint: nil,
                 notes: [[6, 1, "x", nil], [1, 5, 7, "h"]]
               }
             ]

      refute Map.has_key?(b, :tablature)
      refute Map.has_key?(b, :tab_notes)
    end

    test "carries every tablature in order, blank variations kept; nil when none has a note",
         ctx do
      %{scope: scope, plan: plan} = ctx

      {:ok, several, _warnings} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            [
              tablatures: [
                %{"label" => "Position 5", "notes" => [[1, 5, 7, nil]]},
                %{"label" => "Blank", "tempo_hint" => 80},
                %{"label" => "Legato", "tempo_hint" => 96, "notes" => [[2, 1, 3, "h"]]}
              ]
            ],
            %{name: "Several"}
          )
        )

      {:ok, blanks, _warnings} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_tablature(
            [tablatures: [%{"label" => "A"}, %{"label" => "B"}]],
            %{name: "Blanks"}
          )
        )

      block_fixture(scope, plan, several, %{day: 6})
      block_fixture(scope, plan, blanks, %{day: 6})

      assert %{blocks: [a, b]} = PlansFixtures.day_blocks(scope, 6)

      assert [
               %{label: "Position 5", tempo_hint: nil, notes: [[1, 5, 7, nil]]},
               %{label: "Blank", tempo_hint: 80, notes: []},
               %{label: "Legato", tempo_hint: 96, notes: [[2, 1, 3, "h"]]}
             ] = a.tablatures

      assert b.tablatures == nil
    end

    test "carries the exercise tuning on every block, standard by default", ctx do
      %{scope: scope, plan: plan} = ctx
      plain = exercise_fixture(scope, %{name: "Plain tuning"})
      dropped = exercise_fixture(scope, %{name: "Dropped", tuning: :drop_d})

      block_fixture(scope, plan, plain, %{day: 6})
      block_fixture(scope, plan, dropped, %{day: 6})

      assert %{blocks: [a, b]} = PlansFixtures.day_blocks(scope, 6)
      assert b.tablatures == nil and b.fretboard == nil
      assert a.tuning == :standard
      assert b.tuning == :drop_d
    end

    test "carries the exercise fretboard with its tuning, nil for Blank", ctx do
      %{scope: scope, plan: plan} = ctx
      plain = exercise_fixture(scope, %{name: "Plain"})

      {:ok, drawn, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_fretboard(%{"extras" => [3]}, [tuning: "drop_d"], %{name: "Drawn"})
        )

      block_fixture(scope, plan, plain, %{day: 5})
      block_fixture(scope, plan, drawn, %{day: 5})

      assert %{blocks: [a, b]} = PlansFixtures.day_blocks(scope, 5)
      assert a.fretboard == nil
      assert b.fretboard == Fretmonk.Exercises.Fretboard.to_payload(drawn.fretboard, "drop_d")
      assert %{"tuning" => "drop_d", "extras" => [3], "mode" => "scale"} = b.fretboard
    end

    test "carries the exercise chords beside the fretboard, [] when none", ctx do
      %{scope: scope, plan: plan} = ctx
      plain = exercise_fixture(scope, %{name: "Plain"})

      {:ok, chorded, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_chords([chord_fixture(), barre_chord_fixture()], %{name: "Chorded"})
        )

      block_fixture(scope, plan, plain, %{day: 5})
      block_fixture(scope, plan, chorded, %{day: 5})

      assert %{blocks: [a, b]} = PlansFixtures.day_blocks(scope, 5)
      assert a.chords == []
      assert Enum.map(b.chords, & &1["name"]) == ["Am", "F"]
      assert b.chords == chorded.chords
    end

    test "the practice payload carries the manual marks and name", ctx do
      %{scope: scope, plan: plan} = ctx
      marks = [%{"string" => 6, "fret" => 5, "type" => "root"}]

      {:ok, drawn, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_fretboard(
            %{"mode" => "manual", "marks" => marks, "name" => "Lick"},
            [],
            %{name: "Manual"}
          )
        )

      block_fixture(scope, plan, drawn, %{day: 5})

      assert %{blocks: [block]} = PlansFixtures.day_blocks(scope, 5)
      assert %{"mode" => "manual", "marks" => ^marks, "name" => "Lick"} = block.fretboard
    end

    test "the practice payload carries the exercise region", ctx do
      %{scope: scope, plan: plan} = ctx
      region = %{"kind" => "frets", "from" => 5, "to" => 8, "shape" => "E", "position" => 1}

      {:ok, drawn, _} =
        Fretmonk.Exercises.create_exercise(
          scope,
          exercise_attrs_with_fretboard(%{"region" => region}, [], %{name: "Cropped"})
        )

      block_fixture(scope, plan, drawn, %{day: 5})

      assert %{blocks: [block]} = PlansFixtures.day_blocks(scope, 5)
      assert block.fretboard["region"] == region
    end

    test "tablature is not exposed across owners", ctx do
      %{plan: plan} = ctx
      other = scope_fixture()
      assert PlansFixtures.day_blocks(other, 6) == nil
      assert plan.id
    end

    test "returns the weekday's blocks in position order with exercise data", ctx do
      %{scope: scope, plan: plan} = ctx
      one = exercise_fixture(scope, %{name: "One", instructions: "Do one"})
      two = exercise_fixture(scope, %{name: "Two", category: :repertoire})
      first = block_fixture(scope, plan, one, %{day: 2, duration_minutes: 10, notes: "n1"})
      second = block_fixture(scope, plan, two, %{day: 2, duration_minutes: 20})
      _other_day = block_fixture(scope, plan, one, %{day: 3})

      plan_id = plan.id
      assert %{plan_id: ^plan_id, blocks: [a, b]} = PlansFixtures.day_blocks(scope, 2)
      assert [a.id, b.id] == [first.id, second.id]
      assert [a.position, b.position] == [0, 1]

      assert %{
               duration_minutes: 10,
               notes: "n1",
               tools: [],
               exercise_name: "One",
               category: :technique,
               instructions: "Do one"
             } = a

      assert %{exercise_name: "Two", category: :repertoire, duration_minutes: 20} = b

      assert PlansFixtures.day_blocks(scope, 5) == %{plan_id: plan_id, blocks: []}
    end

    test "uses the current exercise values after an edit", ctx do
      %{scope: scope, plan: plan, exercise: exercise} = ctx
      block_fixture(scope, plan, exercise, %{day: 1})
      assert [%{exercise_name: name}] = PlansFixtures.day_blocks(scope, 1).blocks
      assert name == exercise.name

      Repo.update_all(from(e in Fretmonk.Exercises.Exercise, where: e.id == ^exercise.id),
        set: [name: "Renamed", instructions: "New steps"]
      )

      assert [%{exercise_name: "Renamed", instructions: "New steps"}] =
               PlansFixtures.day_blocks(scope, 1).blocks
    end

    test "carries exercise_id and exactly the clip keys, ordered by position", ctx do
      %{scope: scope, plan: plan} = ctx
      {exercise, _block} = block_with_clips_fixture(scope, plan, 3, %{day: 1})
      plain = exercise_fixture(scope)
      block_fixture(scope, plan, plain, %{day: 1})

      assert %{blocks: [with_clips, without]} = PlansFixtures.day_blocks(scope, 1)
      assert with_clips.exercise_id == exercise.id
      assert without.exercise_id == plain.id
      assert without.clips == []

      assert [
               %{video_id: "vid00000001", name: "Clip 1"},
               %{video_id: "vid00000002", name: "Clip 2"},
               %{video_id: "vid00000003", name: "Clip 3"}
             ] = with_clips.clips

      for clip <- with_clips.clips do
        assert clip |> Map.keys() |> Enum.sort() ==
                 [:end_seconds, :id, :loop, :name, :start_seconds, :video_id]

        assert %{start_seconds: 0, end_seconds: 60, loop: false} = clip
      end
    end

    test "shares one exercise's clips between blocks and is [] when none", ctx do
      %{scope: scope, plan: plan} = ctx
      {exercise, _} = block_with_clips_fixture(scope, plan, 1, %{day: 4})
      block_fixture(scope, plan, exercise, %{day: 4})

      assert %{blocks: [a, b]} = PlansFixtures.day_blocks(scope, 4)
      assert a.clips == b.clips
      assert [_one] = a.clips
      assert PlansFixtures.day_blocks(scope, 6).blocks == []
    end

    test "returns fresh clip values after an edit", ctx do
      %{scope: scope, plan: plan} = ctx
      {_exercise, _block} = block_with_clips_fixture(scope, plan, 1, %{day: 1})

      assert %{blocks: [%{clips: [%{id: id, name: "Clip 1"}]}]} =
               PlansFixtures.day_blocks(scope, 1)

      Repo.update_all(from(c in Fretmonk.Exercises.VideoClip, where: c.id == ^id),
        set: [name: "Edited", start_seconds: 5, end_seconds: 20, loop: true]
      )

      assert %{
               blocks: [
                 %{clips: [%{name: "Edited", start_seconds: 5, end_seconds: 20, loop: true}]}
               ]
             } = PlansFixtures.day_blocks(scope, 1)
    end

    test "carries each block's audio ordered by position with its domain", ctx do
      %{scope: scope, plan: plan} = ctx

      {:ok, exercise, _} =
        Fretmonk.Exercises.create_exercise(scope, exercise_attrs_with_audio(3))

      block_fixture(scope, plan, exercise, %{day: 1})
      plain = exercise_fixture(scope)
      block_fixture(scope, plan, plain, %{day: 1})

      assert %{blocks: [with_audio, without]} = PlansFixtures.day_blocks(scope, 1)
      assert without.audio == []

      assert [
               %{url: "https://audio.fretmonk.test/track-1.mp3", name: "Audio 1"},
               %{name: "Audio 2"},
               %{name: "Audio 3"}
             ] = with_audio.audio

      for item <- with_audio.audio do
        assert item |> Map.keys() |> Enum.sort() ==
                 [:domain, :end_seconds, :id, :kind, :loop, :name, :start_seconds, :url]

        assert %{domain: "audio.fretmonk.test", kind: :backing, loop: false} = item
      end
    end

    test "never carries another user's audio", ctx do
      %{scope: scope, plan: plan} = ctx
      other = scope_fixture()

      {:ok, theirs, _} =
        Fretmonk.Exercises.create_exercise(other, exercise_attrs_with_audio(2))

      assert theirs.id
      mine = exercise_fixture(scope)
      block_fixture(scope, plan, mine, %{day: 1})

      assert %{blocks: [%{audio: []}]} = PlansFixtures.day_blocks(scope, 1)
    end

    test "counts per weekday", ctx do
      %{scope: scope, plan: plan} = ctx
      seed_blocks(scope, plan, 1, 3)
      seed_blocks(scope, plan, 7, 1)

      assert Plans.day_counts(scope) == %{1 => 3, 2 => 0, 3 => 0, 4 => 0, 5 => 0, 6 => 0, 7 => 1}
    end

    test "counts add up over every active plan and skip inactive ones" do
      scope = scope_fixture()
      [a, b, c] = active_plans_fixture(scope, 3)
      seed_blocks(scope, a, 1, 3)
      seed_blocks(scope, b, 1, 4)
      seed_blocks(scope, b, 3, 2)
      seed_blocks(scope, c, 3, 5)

      assert Plans.day_counts(scope) == %{1 => 7, 2 => 0, 3 => 7, 4 => 0, 5 => 0, 6 => 0, 7 => 0}

      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), c.id)
      assert Plans.day_counts(scope) == %{1 => 7, 2 => 0, 3 => 2, 4 => 0, 5 => 0, 6 => 0, 7 => 0}
    end

    test "never reads a foreign user's plan", ctx do
      %{scope: scope, plan: plan} = ctx
      seed_blocks(scope, plan, 1, 2)
      other = scope_fixture()

      assert PlansFixtures.day_blocks(other, 1) == nil
      assert Plans.day_counts(other) == Map.new(1..7, &{&1, 0})

      other_plan = plan_fixture(other)
      assert PlansFixtures.day_blocks(other, 1) == %{plan_id: other_plan.id, blocks: []}
    end
  end

  describe "templates in plan blocks" do
    import Fretmonk.TemplatesFixtures
    alias Fretmonk.{Exercises, Templates}

    test "add accepts a visible template and copies its defaults", %{scope: scope} do
      template =
        template_fixture(%{
          default_duration_minutes: 25,
          default_start_bpm: 70,
          default_target_bpm: 110
        })

      assert {:ok, %{block: block}} = add(scope, template, 2)

      assert %{
               exercise_id: id,
               exercise_name: name,
               origin: "template",
               duration_minutes: 25,
               start_bpm: 70,
               target_bpm: 110
             } = block

      assert id == template.id
      assert name == template.name
    end

    test "a hidden template and another user's exercise are not found", %{scope: scope} do
      hidden = hidden_template_fixture()
      foreign = exercise_fixture(scope_fixture())

      assert :gone = add(scope, hidden, 1)
      assert :gone = add(scope, foreign, 1)
    end

    test "own blocks carry origin own and snapshots and days carry origins", %{
      scope: scope,
      exercise: exercise
    } do
      template = template_fixture()
      {:ok, %{block: own}} = add(scope, exercise, 4)
      {:ok, %{block: tpl}} = add(scope, template, 4)

      assert own.origin == "own"
      assert tpl.origin == "template"

      assert %{blocks: blocks} = PlansFixtures.active_snapshot(scope)
      assert Enum.map(blocks, & &1.origin) == ["own", "template"]

      assert %{blocks: day} = PlansFixtures.day_blocks(scope, 4)
      assert Enum.map(day, & &1.origin) == ["own", "template"]
    end

    test "an unlisted template still renders its last pt copy", %{scope: scope} do
      template = template_fixture()
      {:ok, %{block: _}} = add(scope, template, 5)

      template |> Ecto.Changeset.change(listed: false) |> Repo.update!()

      assert %{blocks: [block]} = PlansFixtures.active_snapshot(scope)
      assert block.exercise_name == template.name
      assert block.origin == "template"
    end

    test "a template update shows in blocks but keeps block values and customized copies", %{
      scope: scope
    } do
      identity = team_identity_fixture()
      template = template_fixture(%{:identity => identity, "default_duration_minutes" => 20})
      {:ok, %{block: block}} = add(scope, template, 3, %{"duration_minutes" => 12})

      {:ok, copy, _warnings} =
        Exercises.create_exercise(scope, %{
          name: template.name,
          category: template.category,
          default_start_bpm: 60,
          default_target_bpm: 100,
          default_duration_minutes: 20,
          instructions: template.instructions
        })

      item =
        template_attrs(%{
          "key" => template.team_key,
          "category" => "theory",
          "default_duration_minutes" => 45,
          "texts" => %{"pt" => %{"name" => "Nome novo", "instructions" => "Texto novo"}}
        })

      assert {:ok, [%{status: :updated}]} =
               Templates.apply_batch(identity, %{"templates" => [item]})

      assert %{blocks: [seen]} = PlansFixtures.active_snapshot(scope)
      assert seen.exercise_name == "Nome novo"
      assert seen.category == :theory
      assert seen.duration_minutes == block.duration_minutes
      assert seen.start_bpm == block.start_bpm
      assert seen.target_bpm == block.target_bpm

      assert %{blocks: [day]} = PlansFixtures.day_blocks(scope, 3)
      assert day.instructions == "Texto novo"

      kept = Repo.get!(Fretmonk.Exercises.Exercise, copy.id)
      assert kept.name == template.name
      assert kept.instructions == template.instructions
      assert kept.default_duration_minutes == 20
    end
  end

  describe "region in a team copy" do
    test "the copy carries the region and later edits stay independent", %{scope: scope} do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      region = %{"kind" => "caged", "from" => 0, "to" => 17, "shape" => "A", "position" => 1}
      config = fretboard_config(%{"region" => region})

      template =
        Repo.one!(
          from(e in Fretmonk.Exercises.Exercise,
            where: is_nil(e.user_id) and e.team_key == ^source.shared_key
          )
        )

      template |> Ecto.Changeset.change(fretboard: config) |> Repo.update!()

      {:ok, %{plan: _}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      copy =
        Repo.one!(
          from(e in Fretmonk.Exercises.Exercise,
            where:
              e.user_id == ^scope.user.id and e.source_key == ^source.key and
                not is_nil(e.fretboard)
          )
        )

      assert copy.fretboard["region"] == region

      other = Map.put(region, "shape", "G")

      template
      |> Ecto.Changeset.change(fretboard: %{config | "region" => other})
      |> Repo.update!()

      assert Repo.get!(Fretmonk.Exercises.Exercise, copy.id).fretboard["region"] == region
    end
  end

  describe "chords in a team copy" do
    test "the copy carries the chords in order and later template edits stay out", %{scope: scope} do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      chords = Fretmonk.Exercises.Chords.normalize([chord_fixture(), barre_chord_fixture()])

      template =
        Repo.one!(
          from(e in Fretmonk.Exercises.Exercise,
            where: is_nil(e.user_id) and e.team_key == ^source.shared_key
          )
        )

      template |> Ecto.Changeset.change(chords: chords) |> Repo.update!()

      {:ok, %{plan: _}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      copy =
        Repo.one!(
          from(e in Fretmonk.Exercises.Exercise,
            where:
              e.user_id == ^scope.user.id and e.source_key == ^source.key and
                e.template_id == ^template.id
          )
        )

      assert copy.chords == chords

      template |> Ecto.Changeset.change(chords: []) |> Repo.update!()
      assert Repo.get!(Fretmonk.Exercises.Exercise, copy.id).chords == chords
    end
  end

  describe "manual drawing in a team copy" do
    test "the copy carries marks and name and later edits stay independent", %{scope: scope} do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      marks = [%{"string" => 6, "fret" => 5, "type" => "root"}]
      config = fretboard_config(%{"mode" => "manual", "marks" => marks, "name" => "Lick"})

      template =
        Repo.one!(
          from(e in Fretmonk.Exercises.Exercise,
            where: is_nil(e.user_id) and e.team_key == ^source.shared_key
          )
        )

      template |> Ecto.Changeset.change(fretboard: config) |> Repo.update!()

      {:ok, %{plan: _}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      copy =
        Repo.one!(
          from(e in Fretmonk.Exercises.Exercise,
            where:
              e.user_id == ^scope.user.id and e.source_key == ^source.key and
                not is_nil(e.fretboard)
          )
        )

      assert copy.fretboard["marks"] == marks
      assert copy.fretboard["name"] == "Lick"

      template
      |> Ecto.Changeset.change(fretboard: %{config | "marks" => [], "name" => "Other"})
      |> Repo.update!()

      kept = Repo.get!(Fretmonk.Exercises.Exercise, copy.id)
      assert kept.fretboard["marks"] == marks
      assert kept.fretboard["name"] == "Lick"
    end
  end

  describe "template material in copies and blocks (033)" do
    import Fretmonk.TemplatesFixtures
    import Fretmonk.TemplateMaterialFixtures
    alias Fretmonk.Exercises.Exercise
    alias Fretmonk.Templates

    defp push_material(key, attrs \\ %{}) do
      item = template_with_material_attrs(Map.put(attrs, "key", key))
      {:ok, _} = Templates.apply_batch(team_identity_fixture(), %{"templates" => [item]})
      Repo.get_by!(Exercise, team_key: key)
    end

    test "a plan copy carries the material and later pushes leave it untouched", %{scope: scope} do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      template = push_material(source.shared_key)

      {:ok, %{plan: _}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      load = fn ->
        Exercise
        |> where([e], e.user_id == ^scope.user.id and e.source_key == ^source.key)
        |> where([e], e.tuning == :drop_d)
        |> Repo.one!()
        |> Repo.preload([:clips, :audio_items])
      end

      copy = load.()
      assert length(copy.clips) == 2
      assert length(copy.audio_items) == 2
      assert [%{notes: notes}] = copy.tablatures
      assert length(notes) == 4
      assert is_map(copy.fretboard)
      assert copy.tablatures == template.tablatures

      # A later push with different material changes the template but not the copy.
      push_material(source.shared_key, %{
        "tuning" => "standard",
        "clips" => [],
        "audio_items" => []
      })

      assert Repo.get!(Exercise, template.id).tuning == :standard

      again = load.()
      assert again.id == copy.id
      assert length(again.clips) == 2
      assert length(again.audio_items) == 2
    end

    test "a direct template block shows the current material and tab only with notes", %{
      scope: scope
    } do
      plain = template_fixture()
      {:ok, %{block: plain_block}} = add(scope, plain, 3)
      assert plain_block.origin == "template"

      template = push_material("direct-#{System.unique_integer([:positive])}")
      {:ok, _} = add(scope, template, 3)

      assert %{blocks: blocks} = PlansFixtures.day_blocks(scope, 3)
      [plain_row, row] = blocks
      assert plain_row.tablatures == nil
      assert length(row.clips) == 2
      assert length(row.audio) == 2
      assert row.tuning == :drop_d
      assert [%{notes: [_ | _]}] = row.tablatures

      push_material(template.team_key, %{"clips" => [], "tuning" => "standard"})

      assert %{blocks: [_, updated]} = PlansFixtures.day_blocks(scope, 3)
      assert updated.clips == []
      assert updated.tuning == :standard
    end
  end

  describe "copy in the copier's language (034)" do
    import Fretmonk.AccountsFixtures

    defp copied_exercises(scope, key) do
      Repo.all(
        from(e in Fretmonk.Exercises.Exercise,
          where: e.user_id == ^scope.user.id and e.source_key == ^key,
          order_by: e.name_key
        )
      )
    end

    test "an English user gets English names, instructions and title" do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      scope = scope_fixture(user_fixture(locale: "en-US"))

      {:ok, %{plan: plan}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      assert plan.name =~ "Plan "
      assert plan.source_title =~ "Plan "

      assert [%{name: "Other " <> _, instructions: "Other instructions" <> _, name_key: key} | _] =
               copied_exercises(scope, source.key)

      assert key == String.downcase(key)
      assert Enum.all?(copied_exercises(scope, source.key), &(&1.name =~ ~r/^(Shared|Other)/))
    end

    test "a Portuguese user still gets the Portuguese copy" do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      scope = scope_fixture(user_fixture(locale: "pt-BR"))

      {:ok, %{plan: plan}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)

      assert plan.source_title == source.title

      assert Enum.map(copied_exercises(scope, source.key), & &1.name) |> Enum.sort() ==
               Enum.sort([source.shared_name, source.other_name])
    end

    test "an item with no English text falls back to Portuguese as a whole" do
      template =
        Fretmonk.TemplatesFixtures.template_attrs(%{
          texts: %{"pt" => %{"name" => "Só pt", "instructions" => "Instrução pt"}}
        })

      input =
        Fretmonk.GalleryFixtures.plan_input(%{
          template: template["key"],
          texts: %{"pt" => %{"title" => "Plano só pt", "description" => ""}}
        })

      Fretmonk.GalleryFixtures.load_plans!([input], templates: [template])
      scope = scope_fixture(user_fixture(locale: "en-US"))

      {:ok, %{plan: plan}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), input["key"])

      assert plan.name == "Plano só pt"

      assert [%{name: "Só pt", instructions: "Instrução pt"}] =
               copied_exercises(scope, input["key"])
    end

    test "name clashes are resolved on the English names" do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      scope = scope_fixture(user_fixture(locale: "en-US"))
      {:ok, shared} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key)
      assert shared.exercises_count == 2

      {:ok, again} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), source.key, again: true)
      assert again.exercises_count == 2

      names = scope |> copied_exercises(source.key) |> Enum.map(& &1.name)
      assert length(Enum.uniq(names)) == 4
      assert Enum.all?(names, &(&1 =~ ~r/^(Shared|Other)/))
    end

    test "template names in plan blocks follow the account language" do
      source = Fretmonk.GalleryFixtures.shared_template_plan!()
      scope = scope_fixture(user_fixture(locale: "en-US"))
      plan = plan_fixture(scope)
      template = Repo.get_by!(Fretmonk.Exercises.Exercise, team_key: source.shared_key)

      {:ok, %{block: block}} = add(scope, template, 1)
      assert block.exercise_name =~ "Shared"

      assert [%{exercise_name: "Shared" <> _}] =
               Plans.snapshot(scope, plan.id).blocks |> Enum.filter(&(&1.origin == "template"))
    end
  end

  describe "delete_plan/3 and publications (US4)" do
    alias Fretmonk.Publications.Publication

    test "withdraws a published publication in the same transaction", %{scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication = publication_fixture(scope, plan)

      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)

      reloaded = Repo.get!(Publication, publication.id)
      assert reloaded.status == :withdrawn_by_author
      assert reloaded.withdrawn_at
      assert reloaded.source_plan_id == nil
      refute Repo.get(Plan, plan.id)
    end

    test "a rolled back deletion leaves plan and publication as they were", %{scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication = publication_fixture(scope, plan)

      assert {:error, :abort} =
               Repo.transaction(fn ->
                 {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)
                 Repo.rollback(:abort)
               end)

      assert Repo.get(Plan, plan.id)
      assert Repo.get!(Publication, publication.id).status == :published
    end

    test "an already withdrawn publication is left unchanged", %{scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication = publication_fixture(scope, plan)
      {:ok, _} = Fretmonk.Publications.withdraw(scope, Ecto.UUID.generate(), plan.id)
      before = Repo.get!(Publication, publication.id)

      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)

      assert Repo.get!(Publication, publication.id).withdrawn_at == before.withdrawn_at
      assert Repo.get!(Publication, publication.id).status == :withdrawn_by_author
    end

    test "other users' copies stay intact with their origin", %{scope: scope} do
      plan = publishable_plan_fixture(scope)
      publication = publication_fixture(scope, plan)
      reader = scope_fixture()
      {:ok, %{plan: copy}} = Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id)

      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), plan.id)

      assert %Plan{origin: :community} = Repo.get!(Plan, copy.id)
    end

    test "publications_published_has_source rejects a published row without a plan", %{
      scope: scope
    } do
      plan = publishable_plan_fixture(scope)
      publication = publication_fixture(scope, plan)

      assert_raise Postgrex.Error, ~r/publications_published_has_source/, fn ->
        Repo.query!("UPDATE publications SET source_plan_id = NULL WHERE id = $1", [
          Ecto.UUID.dump!(publication.id)
        ])
      end

      assert Repo.get!(Plan, plan.id)
    end
  end

  describe "copy_publication/4" do
    alias Fretmonk.Exercises
    alias Fretmonk.Exercises.{AudioItem, Exercise, VideoClip}

    setup do
      author = scope_fixture(user_fixture(%{name: "Ana Souza"}))
      plan = plan_fixture(author, name: "Week one")

      attrs =
        3
        |> exercise_attrs_with_clips(%{name: "Shared scale"})
        |> Map.put("audio_items", audio_attrs(2))

      {:ok, exercise, _} = Exercises.create_exercise(author, attrs)
      block_fixture(author, plan, exercise, %{day: 1})
      block_fixture(author, plan, exercise_fixture(author, %{name: "Second"}), %{day: 3})

      publication = publication_fixture(author, plan)
      {:ok, publication: publication, reader: scope_fixture()}
    end

    defp copy_p(scope, publication, opts \\ []),
      do: Plans.copy_publication(scope, Ecto.UUID.generate(), publication.id, opts)

    defp user_exercises(scope) do
      Repo.all(from(e in Exercise, where: e.user_id == ^scope.user.id, order_by: e.name))
    end

    test "creates an inactive community plan with its origin", %{
      publication: publication,
      reader: reader
    } do
      assert {:ok, %{plan: plan, exercises_count: 2, duplicate: false}} =
               copy_p(reader, publication)

      assert %Plan{
               origin: :community,
               active: false,
               name: "Week of scales",
               source_key: key,
               source_title: "Week of scales",
               source_author: "Ana Souza"
             } = plan

      assert key == publication.id
      assert length(Repo.all(from(b in Block, where: b.plan_id == ^plan.id))) == 2
    end

    test "copies exercises without a template, with their clips and audio", %{
      publication: publication,
      reader: reader
    } do
      {:ok, _} = copy_p(reader, publication)

      assert [second, shared] = user_exercises(reader)
      assert shared.name == "Shared scale"
      assert second.name == "Second"
      assert is_nil(shared.template_id) and is_nil(second.template_id)
      assert shared.source_key == publication.id
      assert shared.source_author == "Ana Souza"
      assert Repo.aggregate(from(c in VideoClip, where: c.exercise_id == ^shared.id), :count) == 3
      assert Repo.aggregate(from(a in AudioItem, where: a.exercise_id == ^shared.id), :count) == 2
    end

    test "a community copy carries every tablature and stays independent of the original",
         %{reader: reader} do
      author = scope_fixture(user_fixture(%{name: "Bia Lima"}))
      plan = plan_fixture(author, name: "Variations week")

      {:ok, original, _} =
        Exercises.create_exercise(
          author,
          exercise_attrs_with_tablature(
            [
              tablatures: [
                %{"label" => "Position 5", "tempo_hint" => 90, "notes" => [[1, 5, 7, nil]]},
                %{"label" => "Legato", "signature" => "6/8", "measures" => 1},
                %{"label" => "Alternate", "tempo_hint" => 120, "notes" => [[2, 1, 3, "h"]]}
              ]
            ],
            %{name: "Three ways"}
          )
        )

      block_fixture(author, plan, original, %{day: 1})
      publication = publication_fixture(author, plan)

      {:ok, _} = copy_p(reader, publication)
      assert [copy] = user_exercises(reader)

      assert [
               %{label: "Position 5", tempo_hint: 90, notes: [%{string: 1, fret: 7}]},
               %{label: "Legato", signature: "6/8", measures: 1, tempo_hint: nil, notes: []},
               %{label: "Alternate", tempo_hint: 120, notes: [%{technique: "h"}]}
             ] = copy.tablatures

      assert copy.tablatures == original.tablatures

      assert {:ok, _, _} =
               Exercises.update_exercise(
                 reader,
                 copy.id,
                 copy.lock_version,
                 exercise_attrs_with_tablature([tablatures: [%{"label" => "Mine"}]], %{
                   name: "Three ways"
                 })
               )

      assert [%{label: "Mine"}] = Repo.get!(Exercise, copy.id).tablatures

      assert ["Position 5", "Legato", "Alternate"] ==
               Enum.map(Repo.get!(Exercise, original.id).tablatures, & &1.label)
    end

    test "marks a name clash with the community mark", %{publication: publication, reader: reader} do
      exercise_fixture(reader, %{name: "Shared scale"})
      {:ok, _} = copy_p(reader, publication)

      names = reader |> user_exercises() |> Enum.map(& &1.name)
      assert length(Enum.uniq(names)) == 3
      assert Enum.any?(names, &(&1 =~ ~r/^Shared scale .+/))
    end

    test "the same request id twice makes one copy", %{publication: publication, reader: reader} do
      id = Ecto.UUID.generate()

      assert {:ok, %{duplicate: false, plan: first}} =
               Plans.copy_publication(reader, id, publication.id)

      assert {:ok, %{duplicate: true, plan: second}} =
               Plans.copy_publication(reader, id, publication.id)

      assert first.id == second.id
      assert length(user_exercises(reader)) == 2
    end

    test "copying again warns, and again: true copies once more", %{
      publication: publication,
      reader: reader
    } do
      {:ok, _} = copy_p(reader, publication)

      assert {:already_copied, %{title: "Week of scales"}} = copy_p(reader, publication)
      assert {:ok, %{plan: _}} = copy_p(reader, publication, again: true)
      assert length(user_exercises(reader)) == 4
    end

    test "a withdrawn publication is refused and nothing is created",
         %{reader: reader, publication: publication} do
      Repo.update_all("publications",
        set: [status: "withdrawn_by_author", withdrawn_at: DateTime.utc_now()]
      )

      assert {:error, :not_found} = copy_p(reader, publication)
      assert user_exercises(reader) == []
      assert Plans.list_plans(reader) == []
    end

    test "unknown and malformed ids are not found and write nothing", %{reader: reader} do
      assert {:error, :not_found} =
               Plans.copy_publication(reader, Ecto.UUID.generate(), Ecto.UUID.generate())

      assert {:error, :not_found} = Plans.copy_publication(reader, Ecto.UUID.generate(), "nope")
      assert user_exercises(reader) == []
    end

    test "an erased publication is not found", %{publication: publication, reader: reader} do
      Repo.delete!(publication)
      assert {:error, :not_found} = copy_p(reader, publication)
    end

    test "shares the copy rate limit with team copies", %{
      publication: publication,
      reader: reader
    } do
      for _ <- 1..10, do: {:ok, _} = copy_p(reader, publication, again: true)

      assert {:rate_limited, minutes} = copy_p(reader, publication, again: true)
      assert minutes in 59..60
    end

    test "the plan limit refuses the copy", %{publication: publication, reader: reader} do
      for n <- 1..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: {:ok, _} = Plans.create_plan(reader, Ecto.UUID.generate(), "P #{n}")

      assert {:limit, %{limit: 100}} = copy_p(reader, publication)
      assert user_exercises(reader) == []
    end

    test "on Free, the refusal names the limit and the count and creates nothing", %{
      publication: publication,
      reader: reader
    } do
      max = Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:free), :plans)
      set_tier(reader, :free)
      Fretmonk.FreeTierHelpers.seed_plans(reader, max)

      assert {:limit, %{limit: ^max, count: ^max}} = copy_p(reader, publication)
      assert Repo.aggregate(from(p in Plan, where: p.user_id == ^reader.user.id), :count) == max
      assert user_exercises(reader) == []
    end

    test "another user's request id is gone", %{publication: publication, reader: reader} do
      id = Ecto.UUID.generate()
      {:ok, _} = Plans.copy_publication(reader, id, publication.id)
      assert :gone = Plans.copy_publication(scope_fixture(), id, publication.id)
    end

    test "a failure rolls everything back and the retry succeeds", %{
      publication: publication,
      reader: reader
    } do
      id = Ecto.UUID.generate()
      Fretmonk.Exercises.FaultInjection.fail_next!(:plan_copy_plan, reader.user.id)

      assert :failed = Plans.copy_publication(reader, id, publication.id)
      assert user_exercises(reader) == []
      assert Repo.aggregate(from(p in Plan, where: p.user_id == ^reader.user.id), :count) == 0

      assert {:ok, %{duplicate: false}} = Plans.copy_publication(reader, id, publication.id)
    end

    test "the copy survives the erasure of the publication", %{
      publication: publication,
      reader: reader
    } do
      {:ok, %{plan: plan}} = copy_p(reader, publication)
      Repo.delete!(publication)

      assert Repo.get!(Plan, plan.id).source_author == "Ana Souza"
      assert length(user_exercises(reader)) == 2
    end
  end

  describe "legacy fretboard_scales tool" do
    setup %{scope: scope, plan: plan, exercise: exercise} do
      %{legacy: legacy_fretboard_block_fixture(scope, plan, exercise)}
    end

    test "is filtered from the practice and plan payloads", %{scope: scope, legacy: legacy} do
      assert %{blocks: [%{tools: [:metronome]}]} = PlansFixtures.active_snapshot(scope)
      assert %{blocks: [%{id: id, tools: [:metronome]}]} = PlansFixtures.day_blocks(scope, 1)
      assert id == legacy.id
    end

    test "is not carried by a block duplicate", %{scope: scope, legacy: legacy} do
      assert {:ok, _} = duplicate(scope, legacy)
      assert %{blocks: blocks} = PlansFixtures.active_snapshot(scope)
      assert Enum.map(blocks, & &1.tools) == [[:metronome], [:metronome]]

      stored = Repo.all(from(b in Block, select: b.tools))
      assert Enum.any?(stored, &(:fretboard_scales in &1))
      assert Enum.count(stored, &(:fretboard_scales in &1)) == 1
    end

    test "is not copied by a plan duplicate", %{scope: scope, plan: plan} do
      request_id = Ecto.UUID.generate()
      assert {:ok, %{plan: copy}} = Plans.duplicate_plan(scope, request_id, plan.id)

      assert [[:metronome]] =
               Repo.all(from(b in Block, where: b.plan_id == ^copy.id, select: b.tools))
    end

    test "a plan duplicate keeps note_reader and still drops the legacy value", %{
      scope: scope,
      plan: plan,
      exercise: exercise
    } do
      block = legacy_fretboard_block_fixture(scope, plan, exercise, ["note_reader"])
      assert Enum.sort(block.tools) == [:fretboard_scales, :note_reader]

      assert {:ok, %{plan: copy}} =
               Plans.duplicate_plan(scope, Ecto.UUID.generate(), plan.id)

      copied = Repo.all(from(b in Block, where: b.plan_id == ^copy.id, select: b.tools))
      assert [:note_reader] in copied
      refute Enum.any?(copied, &(:fretboard_scales in &1))
    end
  end

  describe "Free limit refusals carry the limit and the count (068)" do
    alias Fretmonk.Entitlements
    import Fretmonk.FreeTierHelpers, only: [seed_plans: 3]

    defp free_at_plan_limit do
      scope = scope_fixture()

      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
        set: [tier: :free]
      )

      max = Entitlements.limit(Entitlements.for_tier(:free), :plans)
      plans = seed_plans(scope, max, active: 1)
      {scope, max, plans}
    end

    defp plan_count(scope),
      do: Repo.aggregate(from(p in Plan, where: p.user_id == ^scope.user.id), :count)

    test "create is refused at the limit with {limit, count}; nothing is created" do
      {scope, max, _plans} = free_at_plan_limit()

      assert {:limit, %{limit: ^max, count: ^max}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "Over")

      assert plan_count(scope) == max
    end

    test "duplicate is refused at the limit with {limit, count}; nothing is created" do
      {scope, max, [first | _]} = free_at_plan_limit()

      assert {:limit, %{limit: ^max, count: ^max}} =
               Plans.duplicate_plan(scope, Ecto.UUID.generate(), first.id)

      assert plan_count(scope) == max
    end

    test "creation works again after deleting one" do
      {scope, max, [first | _]} = free_at_plan_limit()
      assert {:limit, _} = Plans.create_plan(scope, Ecto.UUID.generate(), "Over")

      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), first.id)
      assert {:ok, %{plan: _}} = Plans.create_plan(scope, Ecto.UUID.generate(), "Fits now")
      assert plan_count(scope) == max
    end

    test "activate is refused with {limit, :active_plans} at one active plan" do
      {scope, _max, [_active, second | _]} = free_at_plan_limit()

      assert {:limit, :active_plans} = Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)
      assert Plans.active_count(scope) == 1
    end

    test "Pro is not refused at the Free limit" do
      scope = scope_fixture()
      max = Entitlements.limit(Entitlements.for_tier(:free), :plans)
      seed_plans(scope, max, [])

      assert {:ok, %{plan: _}} = Plans.create_plan(scope, Ecto.UUID.generate(), "Pro room")
    end
  end

  describe "the active-plan limit follows the stored tier (057)" do
    alias Fretmonk.Entitlements

    test "max_active_plans/1 is the scope's tier value", %{scope: scope} do
      assert Plans.max_active_plans(scope) ==
               Entitlements.limit(Entitlements.for_tier(:pro), :active_plans)

      free_scope = scope_fixture()
      set_tier(free_scope, :free)
      free_scope = %{free_scope | user: %{free_scope.user | tier: :free}}

      assert Plans.max_active_plans(free_scope) ==
               Entitlements.limit(Entitlements.for_tier(:free), :active_plans)
    end

    test "Pro: activation succeeds one below the limit and is refused at it" do
      scope = scope_fixture()
      max = Entitlements.limit(Entitlements.for_tier(:pro), :active_plans)
      active_plans_fixture(scope, max - 1)
      one = plan_fixture(scope, name: "Last allowed", active: false)
      over = plan_fixture(scope, name: "One too many", active: false)

      assert {:ok, %{plan: %{active: true}}} =
               Plans.activate_plan(scope, Ecto.UUID.generate(), one.id)

      assert {:limit, :active_plans} = Plans.activate_plan(scope, Ecto.UUID.generate(), over.id)
      assert Plans.active_count(scope) == max
    end

    test "Free: the check reads the stored tier, not the struct in the scope" do
      scope = scope_fixture()
      max = Entitlements.limit(Entitlements.for_tier(:free), :active_plans)
      active_plans_fixture(scope, max)
      extra = plan_fixture(scope, name: "Extra", active: false)

      assert scope.user.tier == :pro
      set_tier(scope, :free)

      assert {:limit, :active_plans} = Plans.activate_plan(scope, Ecto.UUID.generate(), extra.id)
      assert Plans.active_count(scope) == max
    end

    test "an active plan stays a no-op success at the limit" do
      scope = scope_fixture()
      [first | _] = active_plans_fixture(scope, Plans.max_active_plans(scope))

      assert {:ok, %{plan: %{active: true}}} =
               Plans.activate_plan(scope, Ecto.UUID.generate(), first.id)
    end

    test "a modified entitlements entry moves threshold and number together (R-12)" do
      pro = Entitlements.for_tier(:pro)
      two = put_in(pro.limits.active_plans, 2)

      assert Entitlements.limit(two, :active_plans) == 2
      assert Entitlements.within?(1, Entitlements.limit(two, :active_plans))
      refute Entitlements.within?(2, Entitlements.limit(two, :active_plans))
      assert Entitlements.within?(2, Entitlements.limit(pro, :active_plans))
    end
  end

  describe "effective activation after a move from Pro to Free (068 FR-013)" do
    alias Fretmonk.Entitlements
    alias Fretmonk.FreeTierHelpers

    @free_active Entitlements.limit(Entitlements.for_tier(:free), :active_plans)

    # A Pro account with three stored-active plans A, B, C (in that practice order) and a
    # fourth inactive one, moved to Free.
    defp downgraded_with_three_active do
      scope = scope_fixture()
      [a, b, c] = active_plans_fixture(scope, 3)
      d = plan_fixture(scope, name: "Plan D", active: false)
      scope = FreeTierHelpers.set_tier(scope, :free)
      %{scope: scope, a: a, b: b, c: c, d: d}
    end

    defp stored_plan(plan), do: Repo.get!(Plan, plan.id)

    test "only the first plans in practice order are effectively active; stored values are kept" do
      %{scope: scope, a: a, b: b, c: c} = downgraded_with_three_active()

      assert Enum.map(Plans.list_active_plans(scope), & &1.id) ==
               [a, b, c] |> Enum.take(@free_active) |> Enum.map(& &1.id)

      assert Plans.active_count(scope) == @free_active
      assert Plans.effectively_active?(scope, a)
      refute Plans.effectively_active?(scope, c)
      assert Plans.plan_ranks(scope) |> map_size() == @free_active
      # No tier change writes anything (FR-016).
      assert Enum.all?([a, b, c], &stored_plan(&1).active)
    end

    test "the effective set follows a saved practice order" do
      %{scope: scope, a: a, b: b, c: c} = downgraded_with_three_active()
      # C first: a saved order puts it ahead of A.
      Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^scope.user.id),
        set: [custom_plan_order: true]
      )

      Repo.update_all(from(p in Plan, where: p.id == ^c.id), set: [order_position: 1])
      Repo.update_all(from(p in Plan, where: p.id == ^b.id), set: [order_position: 2])
      Repo.update_all(from(p in Plan, where: p.id == ^a.id), set: [order_position: 3])

      assert [%{id: first}] = Enum.take(Plans.list_active_plans(scope), 1)
      assert first == c.id
    end

    test "returning to Pro restores the stored set when nothing changed on Free" do
      %{scope: scope, a: a, b: b, c: c} = downgraded_with_three_active()
      assert Plans.active_count(scope) == @free_active

      pro = FreeTierHelpers.set_tier(scope, :pro)

      assert Plans.list_active_plans(pro) |> Enum.map(& &1.id) |> Enum.sort() ==
               Enum.sort([a.id, b.id, c.id])
    end

    test "activate on Free is refused while the effective set is full; nothing is written" do
      %{scope: scope, d: d, c: c} = downgraded_with_three_active()

      assert {:limit, :active_plans} = Plans.activate_plan(scope, Ecto.UUID.generate(), d.id)
      # A hidden stored-active plan is not effective: activating it is refused as well.
      assert {:limit, :active_plans} = Plans.activate_plan(scope, Ecto.UUID.generate(), c.id)
      assert stored_plan(c).active
      refute stored_plan(d).active
    end

    test "the first deactivation stores the activation as seen: hidden plans become inactive" do
      %{scope: scope, a: a, b: b, c: c, d: d} = downgraded_with_three_active()

      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), a.id)

      for plan <- [a, b, c] do
        refute stored_plan(plan).active
        assert stored_plan(plan).order_position == nil
      end

      assert Plans.list_active_plans(scope) == []

      # And a later activation fits: the effective set is empty.
      assert {:ok, %{plan: %{active: true}}} =
               Plans.activate_plan(scope, Ecto.UUID.generate(), d.id)

      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [d.id]
    end

    test "deactivating a hidden stored-active plan stores the shown set" do
      %{scope: scope, a: a, c: c} = downgraded_with_three_active()

      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), c.id)

      refute stored_plan(c).active
      # The effective plan was not changed by that: it is still shown active.
      assert Plans.effectively_active?(scope, a)
    end

    test "Pro: the effective set equals the stored set" do
      scope = scope_fixture()
      plans = active_plans_fixture(scope, 3)

      assert Plans.list_active_plans(scope) |> Enum.map(& &1.id) == Enum.map(plans, & &1.id)
      assert Plans.active_count(scope) == 3
    end
  end
end
