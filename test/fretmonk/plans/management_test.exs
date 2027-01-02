defmodule Fretmonk.Plans.ManagementTest do
  use Fretmonk.DataCase, async: true

  alias Fretmonk.Plans
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Repo

  import Ecto.Query, only: [from: 2]

  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0, exercise_fixture: 1]
  import Fretmonk.PlansFixtures, except: [change: 1, change: 2]

  setup do
    scope = scope_fixture()
    first = plan_fixture(scope, name: "First")
    second = plan_fixture(scope, name: "Second", active: false)
    {:ok, scope: scope, first: first, second: second}
  end

  defp active_ids(scope), do: for(p <- Plans.list_plans(scope), p.active, do: p.id)

  describe "list_plan_rows/1" do
    test "orders like list_plans/1 and reports 0 for a plan without blocks", %{
      scope: scope,
      first: first,
      second: second
    } do
      rows = Plans.list_plan_rows(scope)

      assert Enum.map(rows, & &1.id) == Enum.map(Plans.list_plans(scope), & &1.id)
      assert Enum.map(rows, & &1.id) == [first.id, second.id]
      assert Enum.all?(rows, &(&1.week_minutes == 0 and &1.study_days == 0))
      assert hd(rows).active
    end

    test "sums the week minutes and counts the study days", %{scope: scope, first: first} do
      exercise = exercise_fixture(scope)
      block_fixture(scope, first, exercise, day: 1, duration_minutes: 15)
      block_fixture(scope, first, exercise, day: 1, duration_minutes: 10)
      block_fixture(scope, first, exercise, day: 3, duration_minutes: 30)

      row = scope |> Plans.list_plan_rows() |> Enum.find(&(&1.id == first.id))

      assert row.week_minutes == 55
      assert row.study_days == 2
    end

    test "carries the provenance of a gallery copy", %{scope: scope} do
      copy =
        Repo.insert!(
          Fretmonk.Plans.Plan.copy_changeset(scope.user.id, "Copied", %{
            source_key: "starter",
            source_title: "Starter",
            source_author: "team"
          })
        )

      rows = Plans.list_plan_rows(scope)
      row = Enum.find(rows, &(&1.id == copy.id))
      own = Enum.find(rows, &(&1.name == "First"))

      assert row.origin == :gallery
      assert row.source_author == "team"
      assert own.origin == :own
      assert own.source_author == nil
    end

    test "never lists another user's plans", %{scope: scope} do
      other = scope_fixture()
      plan_fixture(other, name: "Not yours")

      names = scope |> Plans.list_plan_rows() |> Enum.map(& &1.name)
      refute "Not yours" in names
    end
  end

  describe "activate_plan/3" do
    test "adds the target to the active set and leaves the others", %{
      scope: scope,
      first: first,
      second: second
    } do
      assert active_ids(scope) == [first.id]

      assert {:ok, %{plan: plan, duplicate: false}} =
               Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)

      assert plan.id == second.id
      assert active_ids(scope) == [first.id, second.id]
      assert Enum.map(Plans.list_active_plans(scope), & &1.id) == [first.id, second.id]
      assert Plans.active_count(scope) == 2
    end

    test "a fourth activation is refused, not recorded, and succeeds after a deactivation", %{
      scope: scope,
      first: first,
      second: second
    } do
      third = plan_fixture(scope, name: "Third", active: true)
      fourth = plan_fixture(scope, name: "Fourth", active: false)
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)
      assert Plans.active_count(scope) == 3

      request_id = Ecto.UUID.generate()
      assert Plans.activate_plan(scope, request_id, fourth.id) == {:limit, :active_plans}
      assert Plans.active_count(scope) == 3
      refute Plans.get_plan(scope, fourth.id).active

      refute Repo.exists?(
               from(c in Fretmonk.Plans.Change, where: c.id == type(^request_id, :binary_id))
             )

      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), first.id)
      assert {:ok, %{duplicate: false}} = Plans.activate_plan(scope, request_id, fourth.id)
      assert active_ids(scope) |> Enum.sort() == Enum.sort([second.id, third.id, fourth.id])
    end

    test "activating an active plan at the limit is a no-op success", %{
      scope: scope,
      first: first,
      second: second
    } do
      plan_fixture(scope, name: "Third", active: true)
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)
      before = Plans.get_plan(scope, first.id).updated_at

      assert {:ok, %{plan: %{id: id}}} =
               Plans.activate_plan(scope, Ecto.UUID.generate(), first.id)

      assert id == first.id
      assert Plans.active_count(scope) == 3
      assert Plans.get_plan(scope, first.id).updated_at == before
    end

    test "re-activating the active plan is ok", %{scope: scope, first: first} do
      assert {:ok, %{plan: %{id: id}}} =
               Plans.activate_plan(scope, Ecto.UUID.generate(), first.id)

      assert id == first.id
      assert active_ids(scope) == [first.id]
    end

    test "does not touch updated_at", %{scope: scope, second: second} do
      before = Plans.get_plan(scope, second.id).updated_at
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)
      assert Plans.get_plan(scope, second.id).updated_at == before
    end

    test "foreign, missing and malformed ids are :gone and change nothing", %{
      scope: scope,
      first: first
    } do
      other = plan_fixture(scope_fixture(), name: "Other")

      for id <- [other.id, Ecto.UUID.generate(), "malformed", nil] do
        assert Plans.activate_plan(scope, Ecto.UUID.generate(), id) == :gone
      end

      assert active_ids(scope) == [first.id]
      assert Plans.get_plan(scope_fixture(), other.id) == nil
    end

    test "a refused request does not burn the request id", %{scope: scope, second: second} do
      request_id = Ecto.UUID.generate()
      assert Plans.activate_plan(scope, request_id, Ecto.UUID.generate()) == :gone
      assert {:ok, %{duplicate: false}} = Plans.activate_plan(scope, request_id, second.id)
    end

    test "a request-id replay returns the first result with duplicate: true", %{
      scope: scope,
      first: first,
      second: second
    } do
      request_id = Ecto.UUID.generate()
      assert {:ok, %{duplicate: false}} = Plans.activate_plan(scope, request_id, second.id)
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), first.id)

      assert {:ok, %{plan: plan, duplicate: true}} =
               Plans.activate_plan(scope, request_id, second.id)

      assert plan.id == second.id
      # The replay changed nothing.
      assert active_ids(scope) == [first.id, second.id]
    end

    test "a request id reused for another action or by another user is :gone", %{
      scope: scope,
      second: second
    } do
      request_id = Ecto.UUID.generate()
      assert {:ok, _} = Plans.create_plan(scope, request_id, "Created")
      assert Plans.activate_plan(scope, request_id, second.id) == :gone

      used = Ecto.UUID.generate()
      assert {:ok, _} = Plans.activate_plan(scope, used, second.id)

      stranger = scope_fixture()
      mine = plan_fixture(stranger, name: "Mine")
      assert Plans.activate_plan(stranger, used, mine.id) == :gone
    end

    test "a malformed request id is invalid", %{scope: scope, second: second} do
      assert {:invalid, %{request_id: _}} = Plans.activate_plan(scope, "nope", second.id)
    end
  end

  describe "deactivate_plan/3" do
    test "removes the plan from the active set and leaves the others", %{
      scope: scope,
      first: first,
      second: second
    } do
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)

      assert {:ok, %{plan: %{id: id, active: false}, duplicate: false}} =
               Plans.deactivate_plan(scope, Ecto.UUID.generate(), first.id)

      assert id == first.id
      assert active_ids(scope) == [second.id]
    end

    test "the only active plan can be deactivated, leaving none", %{scope: scope, first: first} do
      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), first.id)
      assert active_ids(scope) == []
      assert Plans.practice_status(scope) == :no_active
    end

    test "deactivating an inactive plan is a no-op success", %{
      scope: scope,
      first: first,
      second: second
    } do
      assert {:ok, %{plan: %{id: id}}} =
               Plans.deactivate_plan(scope, Ecto.UUID.generate(), second.id)

      assert id == second.id
      assert active_ids(scope) == [first.id]
    end

    test "foreign, missing and malformed ids are :gone", %{scope: scope, first: first} do
      other = plan_fixture(scope_fixture(), name: "Other")

      for id <- [other.id, Ecto.UUID.generate(), "malformed", nil] do
        assert Plans.deactivate_plan(scope, Ecto.UUID.generate(), id) == :gone
      end

      assert active_ids(scope) == [first.id]
    end

    test "a repeated request id replays with duplicate: true", %{
      scope: scope,
      first: first,
      second: second
    } do
      request_id = Ecto.UUID.generate()
      assert {:ok, %{duplicate: false}} = Plans.deactivate_plan(scope, request_id, first.id)
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), first.id)

      assert {:ok, %{plan: %{id: id}, duplicate: true}} =
               Plans.deactivate_plan(scope, request_id, first.id)

      assert id == first.id
      assert active_ids(scope) == [first.id, second.id]
    end

    test "a request id used for another action is :gone", %{scope: scope, second: second} do
      request_id = Ecto.UUID.generate()
      {:ok, _} = Plans.activate_plan(scope, request_id, second.id)
      assert Plans.deactivate_plan(scope, request_id, second.id) == :gone
    end
  end

  describe "create_plan/3" do
    test "creates a named plan; active only when the user had none" do
      scope = scope_fixture()

      assert {:ok, %{plan: first, activated: true, duplicate: false}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "  Warm-up  ")

      assert first.name == "Warm-up"
      assert first.origin == :own

      assert {:ok, %{plan: second, activated: false}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "Gigs")

      refute second.active
      assert List.first(Plans.list_active_plans(scope)).id == first.id
      assert Plans.snapshot(scope, second.id).blocks == []
    end

    test "becomes active when plans exist but none is active", %{scope: scope, first: first} do
      Repo.update_all(from(p in Plan, where: p.id == ^first.id), set: [active: false])

      assert {:ok, %{plan: plan, activated: true}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "New")

      assert List.first(Plans.list_active_plans(scope)).id == plan.id
    end

    test ":default uses the catalog name" do
      scope = scope_fixture()
      assert {:ok, %{plan: plan}} = Plans.create_plan(scope, Ecto.UUID.generate(), :default)

      assert plan.name ==
               Gettext.dgettext(FretmonkWeb.Gettext, "default", "plan.default_name")
    end

    test "validates the name; repeated names are allowed", %{scope: scope} do
      for blank <- ["", "   ", "\n\t"] do
        assert {:invalid, %{name: "plan.error.name_required"}} =
                 Plans.create_plan(scope, Ecto.UUID.generate(), blank)
      end

      assert {:ok, %{plan: plan}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), String.duplicate("é", 100))

      assert String.length(plan.name) == 100

      assert {:invalid, %{name: "plan.error.name_too_long"}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), String.duplicate("a", 101))

      # 101 only before trimming is fine.
      assert {:ok, _} =
               Plans.create_plan(scope, Ecto.UUID.generate(), " " <> String.duplicate("a", 100))

      assert {:ok, _} = Plans.create_plan(scope, Ecto.UUID.generate(), "First")
      assert {:ok, _} = Plans.create_plan(scope, Ecto.UUID.generate(), "First")
    end

    test "refuses past the limit and creates nothing" do
      scope = scope_fixture()

      for n <- 1..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: plan_fixture(scope, name: "P#{n}")

      assert {:limit, %{limit: 100}} = Plans.create_plan(scope, Ecto.UUID.generate(), "One more")
      assert length(Plans.list_plans(scope)) == 100
    end

    test "a request-id replay returns the same plan with duplicate: true", %{scope: scope} do
      request_id = Ecto.UUID.generate()
      assert {:ok, %{plan: plan, duplicate: false}} = Plans.create_plan(scope, request_id, "Once")

      assert {:ok, %{plan: same, duplicate: true}} = Plans.create_plan(scope, request_id, "Once")
      assert same.id == plan.id
      assert length(Enum.filter(Plans.list_plans(scope), &(&1.name == "Once"))) == 1
    end

    test "a replay after the created plan was deleted is :gone", %{scope: scope} do
      request_id = Ecto.UUID.generate()
      {:ok, %{plan: plan}} = Plans.create_plan(scope, request_id, "Gone soon")
      Repo.delete!(plan)
      assert Plans.create_plan(scope, request_id, "Gone soon") == :gone
    end
  end

  describe "rename_plan/4" do
    test "renames, keeping blocks and active, and touches updated_at", %{
      scope: scope,
      first: first
    } do
      blocks_with_tools_and_notes_fixture(scope, first)
      before = Plans.get_plan(scope, first.id).updated_at

      assert {:ok, %{plan: plan, duplicate: false}} =
               Plans.rename_plan(scope, Ecto.UUID.generate(), first.id, " Renamed ")

      assert plan.name == "Renamed"
      assert plan.active
      assert DateTime.compare(Plans.get_plan(scope, first.id).updated_at, before) == :gt
      assert length(Plans.snapshot(scope, first.id).blocks) == 2
    end

    test "validates the name and changes nothing", %{scope: scope, first: first} do
      assert {:invalid, %{name: "plan.error.name_required"}} =
               Plans.rename_plan(scope, Ecto.UUID.generate(), first.id, "  ")

      assert {:invalid, %{name: "plan.error.name_too_long"}} =
               Plans.rename_plan(
                 scope,
                 Ecto.UUID.generate(),
                 first.id,
                 String.duplicate("a", 101)
               )

      assert Plans.get_plan(scope, first.id).name == "First"
    end

    test "allows a name another plan already has", %{scope: scope, first: first} do
      assert {:ok, _} = Plans.rename_plan(scope, Ecto.UUID.generate(), first.id, "Second")
    end

    test "foreign, missing and malformed ids are :gone", %{scope: scope} do
      other = plan_fixture(scope_fixture(), name: "Other")

      for id <- [other.id, Ecto.UUID.generate(), "malformed", nil] do
        assert Plans.rename_plan(scope, Ecto.UUID.generate(), id, "X") == :gone
      end

      assert Plans.get_plan(scope_fixture(), other.id) == nil
    end

    test "a request-id replay returns the first result and changes nothing", %{
      scope: scope,
      first: first
    } do
      request_id = Ecto.UUID.generate()
      assert {:ok, %{duplicate: false}} = Plans.rename_plan(scope, request_id, first.id, "A")
      {:ok, _} = Plans.rename_plan(scope, Ecto.UUID.generate(), first.id, "B")

      assert {:ok, %{duplicate: true}} = Plans.rename_plan(scope, request_id, first.id, "A")
      assert Plans.get_plan(scope, first.id).name == "B"
    end
  end

  describe "duplicate_plan/3" do
    setup %{scope: scope, first: first} do
      blocks = blocks_with_tools_and_notes_fixture(scope, first, 2, 2)
      {:ok, blocks: blocks}
    end

    defp block_values(scope, plan_id) do
      scope
      |> Plans.snapshot(plan_id)
      |> Map.fetch!(:blocks)
      |> Enum.map(&Map.drop(&1, [:id, :block_id]))
    end

    defp block_rows(plan_id),
      do:
        Repo.all(
          from(b in "plan_blocks",
            where: b.plan_id == type(^plan_id, :binary_id),
            order_by: [b.day, b.position],
            select:
              {b.id, b.exercise_id, b.day, b.position, b.duration_minutes, b.start_bpm,
               b.target_bpm, b.tools, b.notes}
          )
        )

    test "copies every block column, inactive and own, leaving the original active", %{
      scope: scope,
      first: first
    } do
      assert {:ok, %{plan: copy, duplicate: false}} =
               Gettext.with_locale(FretmonkWeb.Gettext, "en", fn ->
                 Plans.duplicate_plan(scope, Ecto.UUID.generate(), first.id)
               end)

      refute copy.active
      assert copy.origin == :own
      assert copy.name == "Copy of First"
      assert active_ids(scope) == [first.id]

      source_rows = block_rows(first.id)
      copy_rows = block_rows(copy.id)
      assert length(copy_rows) == 2
      strip = fn rows -> Enum.map(rows, &Tuple.delete_at(&1, 0)) end
      assert strip.(copy_rows) == strip.(source_rows)

      assert Enum.any?(copy_rows, fn {_, _, _, _, _, _, _, tools, notes} ->
               tools == ["metronome"] and notes != ""
             end)

      source_ids = Enum.map(source_rows, &elem(&1, 0))
      assert Enum.all?(copy_rows, &(elem(&1, 0) not in source_ids))
    end

    test "edits stay independent in both directions", %{
      scope: scope,
      first: first,
      blocks: blocks
    } do
      {:ok, %{plan: copy}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), first.id)
      original_values = block_values(scope, first.id)
      copy_values = block_values(scope, copy.id)
      [block | _] = blocks
      {copy_block_id, _, _, _, _, _, _, _, _} = hd(block_rows(copy.id))
      copy_block_id = Ecto.UUID.cast!(copy_block_id)

      {:ok, _} =
        Plans.apply_change(
          scope,
          change(
            scope,
            "update",
            %{"block_id" => block.id, "field" => "notes", "value" => "changed in original"},
            first
          )
        )

      assert block_values(scope, copy.id) == copy_values

      {:ok, _} =
        Plans.apply_change(
          scope,
          change(
            scope,
            "remove",
            %{"block_id" => copy_block_id},
            copy
          )
        )

      assert length(block_values(scope, first.id)) == length(original_values)
      assert length(block_values(scope, copy.id)) == 1
    end

    test "copies no sessions", %{scope: scope, first: first} do
      Repo.insert_all("practice_sessions", [
        %{
          id: Ecto.UUID.bingenerate(),
          user_id: Ecto.UUID.dump!(scope.user.id),
          plan_id: Ecto.UUID.dump!(first.id),
          date: Date.utc_today(),
          weekday: 1,
          minutes: 30,
          block_count: 1,
          inserted_at: DateTime.utc_now()
        }
      ])

      {:ok, %{plan: copy}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), first.id)

      assert Repo.aggregate(
               from(s in "practice_sessions", where: s.plan_id == type(^copy.id, :binary_id)),
               :count
             ) == 0

      assert Repo.aggregate(
               from(s in "practice_sessions", where: s.plan_id == type(^first.id, :binary_id)),
               :count
             ) == 1
    end

    test "shortens the copy name by whole graphemes to the name limit", %{scope: scope} do
      name = String.duplicate("é", 100)
      source = plan_fixture(scope, name: name, active: false)

      {:ok, %{plan: copy}} =
        Gettext.with_locale(FretmonkWeb.Gettext, "en", fn ->
          Plans.duplicate_plan(scope, Ecto.UUID.generate(), source.id)
        end)

      assert String.starts_with?("Copy of " <> name, copy.name)
      assert length(String.to_charlist(copy.name)) <= 100
      assert String.length(copy.name) == 100

      # a combining sequence is never split
      combined = String.duplicate("e\u0301", 50)
      source = plan_fixture(scope, name: combined, active: false)
      {:ok, %{plan: copy}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), source.id)
      assert length(String.to_charlist(copy.name)) <= 100
      assert String.valid?(copy.name)
      assert copy.name == String.trim(copy.name)
      assert String.ends_with?(copy.name, "\u0301")
    end

    test "refuses past the limit and creates nothing" do
      scope = scope_fixture()

      for n <- 1..Fretmonk.Entitlements.limit(Fretmonk.Entitlements.for_tier(:pro), :plans),
          do: plan_fixture(scope, name: "P#{n}")

      source = hd(Plans.list_plans(scope))

      assert {:limit, %{limit: 100}} =
               Plans.duplicate_plan(scope, Ecto.UUID.generate(), source.id)

      assert length(Plans.list_plans(scope)) == 100
    end

    test "foreign, missing and malformed ids are :gone", %{scope: scope} do
      other = plan_fixture(scope_fixture(), name: "Other")

      for id <- [other.id, Ecto.UUID.generate(), "malformed", nil] do
        assert Plans.duplicate_plan(scope, Ecto.UUID.generate(), id) == :gone
      end

      assert length(Plans.list_plans(scope)) == 2
    end

    test "a request-id replay returns the first copy and creates no other", %{
      scope: scope,
      first: first
    } do
      request_id = Ecto.UUID.generate()
      {:ok, %{plan: copy, duplicate: false}} = Plans.duplicate_plan(scope, request_id, first.id)

      assert {:ok, %{plan: same, duplicate: true}} =
               Plans.duplicate_plan(scope, request_id, first.id)

      assert same.id == copy.id
      assert length(Plans.list_plans(scope)) == 3
    end

    test "a replay after the copy was deleted is :gone", %{scope: scope, first: first} do
      request_id = Ecto.UUID.generate()
      {:ok, %{plan: copy}} = Plans.duplicate_plan(scope, request_id, first.id)
      Repo.delete!(copy)

      assert Plans.duplicate_plan(scope, request_id, first.id) == :gone
    end
  end

  describe "delete_plan/3" do
    alias Fretmonk.Practice
    alias Fretmonk.Practice.{CompletedSession, DayState, TempoEntry}

    import Fretmonk.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 0]

    import Fretmonk.PracticeFixtures,
      only: [save_state!: 4, session_fact: 3, tempo_entry_fixture: 2]

    test "deletes the plan with its blocks, keeps the others and activates none", %{
      scope: scope,
      first: first,
      second: second
    } do
      [block | _] = blocks_with_tools_and_notes_fixture(scope, first, 2, 2)

      assert {:ok, %{plan_id: plan_id, was_active: true, duplicate: false}} =
               Plans.delete_plan(scope, Ecto.UUID.generate(), first.id)

      assert plan_id == first.id
      assert Plans.get_plan(scope, first.id) == nil
      refute Repo.exists?(from(b in "plan_blocks", where: b.id == type(^block.id, :binary_id)))
      assert Plans.get_plan(scope, second.id)
      assert active_ids(scope) == []
      assert Plans.practice_status(scope) == :no_active
    end

    test "deleting one of three active plans keeps the others active and reports the rest", %{
      scope: scope,
      first: first,
      second: second
    } do
      third = plan_fixture(scope, name: "Third", active: true)
      {:ok, _} = Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)

      assert {:ok, %{was_active: true, active_left: 2}} =
               Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)

      assert active_ids(scope) |> Enum.sort() == Enum.sort([first.id, third.id])
    end

    test "deleting an inactive plan reports it and keeps the active one", %{
      scope: scope,
      first: first,
      second: second
    } do
      assert {:ok, %{was_active: false, active_left: 1}} =
               Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)

      assert active_ids(scope) == [first.id]
    end

    test "the last plan leaves the user with none", %{scope: scope, first: first, second: second} do
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), first.id)
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), second.id)
      assert Plans.practice_status(scope) == :no_plans
    end

    test "keeps sessions and day states with a NULL plan and tempo entries untouched", %{
      scope: scope,
      first: first
    } do
      exercise = exercise_fixture(scope)
      block = block_fixture(scope, first, exercise, %{day: 1, duration_minutes: 15})
      date = Date.utc_today()

      {:ok, :applied} = Practice.record_fact(scope, session_fact(first.id, [block], %{}))
      save_state!(scope, first.id, %{block.id => {1000, false}}, weekday: 2)
      entry_id = tempo_entry_fixture(scope, exercise)

      assert {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), first.id)

      session = Repo.one!(from(c in CompletedSession, where: c.user_id == ^scope.user.id))
      assert session.plan_id == nil
      assert session.date == date
      assert session.weekday == 1
      assert session.minutes == 15
      assert session.block_count == 1

      day_state =
        Repo.one!(from(d in DayState, where: d.user_id == ^scope.user.id and d.weekday == 2))

      assert day_state.plan_id == nil
      assert day_state.weekday == 2

      assert Repo.get!(TempoEntry, entry_id)
    end

    test "a repeated or foreign plan is :gone", %{scope: scope, first: first} do
      other = plan_fixture(scope_fixture(), name: "Other")
      {:ok, _} = Plans.delete_plan(scope, Ecto.UUID.generate(), first.id)

      for id <- [first.id, other.id, Ecto.UUID.generate(), "malformed", nil] do
        assert Plans.delete_plan(scope, Ecto.UUID.generate(), id) == :gone
      end

      assert Plans.get_plan(scope_fixture(), other.id) == nil
      assert Repo.get(Plan, other.id)
    end

    test "replaying a request id returns the first result", %{
      scope: scope,
      first: first,
      second: second
    } do
      request_id = Ecto.UUID.generate()
      {:ok, %{was_active: true}} = Plans.delete_plan(scope, request_id, first.id)

      assert {:ok, %{plan_id: plan_id, was_active: true, duplicate: true}} =
               Plans.delete_plan(scope, request_id, first.id)

      assert plan_id == first.id
      assert Plans.get_plan(scope, second.id)
    end
  end

  describe "history and the other active plans when one of three changes" do
    import Fretmonk.PracticeFixtures, only: [completed_session_fixture: 4]

    setup %{scope: scope, first: first} do
      # The shared setup's first plan is active; free its slot for the three under test.
      {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), first.id)
      [a, b, c] = active_plans_fixture(scope, 3)
      for plan <- [a, b, c], do: seed_blocks(scope, plan, 2, 1)
      %{trio: [a, b, c]}
    end

    test "deleting one leaves the others active and unlinks only its sessions", ctx do
      %{scope: scope, trio: [a, b, c]} = ctx
      today = Date.utc_today()
      kept = completed_session_fixture(scope, today, 20, plan_id: a.id)
      gone = completed_session_fixture(scope, today, 15, plan_id: b.id)

      assert {:ok, %{was_active: true, active_left: 2}} =
               Plans.delete_plan(scope, Ecto.UUID.generate(), b.id)

      assert Enum.sort(active_ids(scope)) == Enum.sort([a.id, c.id])

      sessions = Repo.all(from(s in Fretmonk.Practice.CompletedSession, order_by: s.minutes))

      assert Enum.map(sessions, &{&1.id, &1.plan_id, &1.minutes}) == [
               {gone.id, nil, 15},
               {kept.id, a.id, 20}
             ]
    end

    test "deactivating one leaves the others active and history untouched", ctx do
      %{scope: scope, trio: [a, b, c]} = ctx
      session = completed_session_fixture(scope, Date.utc_today(), 25, plan_id: b.id)

      assert {:ok, _} = Plans.deactivate_plan(scope, Ecto.UUID.generate(), b.id)

      assert Enum.sort(active_ids(scope)) == Enum.sort([a.id, c.id])
      assert Repo.reload!(session).plan_id == b.id
      assert Repo.get!(Plan, b.id).active == false
    end
  end
end
