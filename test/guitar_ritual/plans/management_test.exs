defmodule GuitarRitual.Plans.ManagementTest do
  use GuitarRitual.DataCase, async: true

  alias GuitarRitual.Plans
  alias GuitarRitual.Plans.Plan
  alias GuitarRitual.Repo

  import Ecto.Query, only: [from: 2]

  import GuitarRitual.ExercisesFixtures, only: [scope_fixture: 0, exercise_fixture: 1]
  import GuitarRitual.PlansFixtures, except: [change: 1, change: 2]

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
          GuitarRitual.Plans.Plan.copy_changeset(scope.user.id, "Copied", %{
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
    test "leaves exactly the target active", %{scope: scope, first: first, second: second} do
      assert active_ids(scope) == [first.id]

      assert {:ok, %{plan: plan, duplicate: false}} =
               Plans.activate_plan(scope, Ecto.UUID.generate(), second.id)

      assert plan.id == second.id
      assert active_ids(scope) == [second.id]
      assert Plans.get_active_plan(scope).id == second.id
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
      assert active_ids(scope) == [first.id]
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
      assert Plans.get_active_plan(scope).id == first.id
      assert Plans.snapshot(scope, second.id).blocks == []
    end

    test "becomes active when plans exist but none is active", %{scope: scope, first: first} do
      Repo.update_all(from(p in Plan, where: p.id == ^first.id), set: [active: false])

      assert {:ok, %{plan: plan, activated: true}} =
               Plans.create_plan(scope, Ecto.UUID.generate(), "New")

      assert Plans.get_active_plan(scope).id == plan.id
    end

    test ":default uses the catalog name" do
      scope = scope_fixture()
      assert {:ok, %{plan: plan}} = Plans.create_plan(scope, Ecto.UUID.generate(), :default)

      assert plan.name ==
               Gettext.dgettext(GuitarRitualWeb.Gettext, "default", "plan.default_name")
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
      for n <- 1..Plans.max_plans(), do: plan_fixture(scope, name: "P#{n}")

      assert {:limit, 100} = Plans.create_plan(scope, Ecto.UUID.generate(), "One more")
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
               Gettext.with_locale(GuitarRitualWeb.Gettext, "en", fn ->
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
        Gettext.with_locale(GuitarRitualWeb.Gettext, "en", fn ->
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
      for n <- 1..Plans.max_plans(), do: plan_fixture(scope, name: "P#{n}")
      source = hd(Plans.list_plans(scope))

      assert {:limit, 100} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), source.id)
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
    alias GuitarRitual.Practice
    alias GuitarRitual.Practice.{CompletedSession, DayState, TempoEntry}

    import GuitarRitual.ExercisesFixtures, only: [exercise_fixture: 1, scope_fixture: 0]

    import GuitarRitual.PracticeFixtures,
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

    test "deleting an inactive plan reports it and keeps the active one", %{
      scope: scope,
      first: first,
      second: second
    } do
      assert {:ok, %{was_active: false}} =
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
end
