defmodule Fretmonk.PlansProToolsTest do
  @moduledoc """
  Feature 069, FR-006 and FR-013 (R-04): a Free account that copies, duplicates or imports a plan
  receives every Pro part (audio entries, region, marks, tablature variations) and every block tool
  unchanged, because the copy paths write rows and never go through `Exercise.changeset/3` with the
  user's entitlements.
  """
  use Fretmonk.DataCase, async: false

  import Ecto.Query
  import Fretmonk.ExercisesFixtures, only: [scope_fixture: 0]
  import Fretmonk.FreeTierHelpers
  import Fretmonk.GalleryFixtures
  import Fretmonk.PlansFixtures, only: [change: 4]
  import Fretmonk.PublicationsFixtures
  import Fretmonk.TemplateMaterialFixtures

  alias Fretmonk.Exercises
  alias Fretmonk.Exercises.{AudioItem, Exercise}
  alias Fretmonk.Plans
  alias Fretmonk.Plans.Block
  alias Fretmonk.Repo

  defp free_scope, do: set_tier(scope_fixture(), :free)

  defp audio_rows(exercise_id) do
    Repo.all(from(a in AudioItem, where: a.exercise_id == ^exercise_id, order_by: a.position))
  end

  defp audio_parts(rows),
    do:
      Enum.map(
        rows,
        &Map.take(&1, [:url, :start_seconds, :end_seconds, :name, :kind, :loop, :position])
      )

  defp blocks_of(plan) do
    Repo.all(from(b in Block, where: b.plan_id == ^plan.id, order_by: [b.day, b.position]))
  end

  describe "plan duplicate" do
    test "a Free account's duplicate carries the exercise and the block tools unchanged" do
      scope = free_scope()
      %{exercise: exercise, plan: plan} = seed_pro_material(scope)
      assert Repo.reload!(scope.user).tier == :free

      assert {:ok, %{plan: copy}} = Plans.duplicate_plan(scope, Ecto.UUID.generate(), plan.id)

      assert [block] = blocks_of(copy)
      assert block.exercise_id == exercise.id
      assert block.tools == [:note_reader]

      stored = Exercises.get_exercise(scope, exercise.id)
      assert length(stored.audio_items) == 3
      assert stored.fretboard["region"]["kind"] == "caged"
      assert length(stored.tablatures) == 3
    end
  end

  describe "ready-made plan copy" do
    setup do
      template_key = "pro-material-#{System.unique_integer([:positive])}"

      fretboard =
        fretboard_attrs(%{
          "region" =>
            Fretmonk.ExercisesFixtures.default_region(%{"kind" => "caged", "position" => 2}),
          "marks" => [
            %{"string" => 6, "fret" => 3, "type" => "root"},
            %{"string" => 5, "fret" => 5, "type" => "note"}
          ]
        })

      template =
        template_with_material_attrs(%{
          "key" => template_key,
          "audio_items" => [
            audio_attrs(%{"name" => "One"}),
            audio_attrs(%{"name" => "Two", "kind" => "reference", "start_seconds" => 5}),
            audio_attrs(%{"name" => "Three", "loop" => true, "end_seconds" => 90})
          ],
          "tablatures" =>
            tablatures_attrs([%{"label" => "A"}, %{"label" => "B"}, %{"label" => "C"}]),
          "fretboard" => fretboard
        })
        |> Map.delete("tablature")

      block = %{
        "template" => template_key,
        "day" => 1,
        "position" => 1,
        "duration_minutes" => 10,
        "start_bpm" => 60,
        "target_bpm" => 80,
        "tools" => ["metronome"]
      }

      input = plan_input(%{blocks: [block]})
      load_plans!([input], templates: [template])

      scope = free_scope()
      assert scope.user.tier == :free
      %{scope: scope, key: input["key"], template_key: template_key, fretboard: fretboard}
    end

    test "a Free account's copy arrives whole", %{
      scope: scope,
      key: key,
      template_key: template_key,
      fretboard: fretboard
    } do
      {:ok, %{plan: plan}} = Plans.copy_ready_plan(scope, Ecto.UUID.generate(), key)

      template = Repo.one!(from(e in Exercise, where: e.team_key == ^template_key))
      assert [block] = blocks_of(plan)
      assert block.tools == [:metronome]

      copy = Repo.get!(Exercise, block.exercise_id)
      assert copy.fretboard["region"]["kind"] == "caged"
      assert copy.fretboard["region"]["position"] == 2
      assert length(copy.fretboard["marks"]) == length(fretboard["marks"])
      assert copy.fretboard == template.fretboard
      assert Enum.map(copy.tablatures, & &1.label) == ["A", "B", "C"]
      assert Enum.map(copy.tablatures, & &1.notes) == Enum.map(template.tablatures, & &1.notes)

      rows = audio_rows(copy.id)
      assert length(rows) == 3
      assert audio_parts(rows) == audio_parts(audio_rows(template.id))
    end
  end

  describe "publication copy" do
    test "a Free reader's copy carries every Pro part of the exercise and the readable tools" do
      author = free_scope()
      %{exercise: exercise, plan: plan, block: block} = seed_pro_material(author)

      {:ok, _} =
        Plans.apply_change(
          author,
          change(
            author,
            "set_tool",
            %{"block_id" => block.id, "tool" => "metronome", "on" => true},
            plan
          )
        )

      publication = publication_fixture(author, plan)
      reader = free_scope()
      assert reader.user.tier == :free

      assert {:ok, %{plan: copy}} =
               Plans.copy_publication(reader, Ecto.UUID.generate(), publication.id)

      assert [copied_block] = blocks_of(copy)
      assert :metronome in copied_block.tools

      copied = Repo.get!(Exercise, copied_block.exercise_id)
      assert copied.user_id == reader.user.id
      assert copied.fretboard["region"] == exercise.fretboard["region"]
      assert copied.fretboard["marks"] == exercise.fretboard["marks"]
      assert Enum.map(copied.tablatures, & &1.label) == Enum.map(exercise.tablatures, & &1.label)
      assert length(copied.tablatures) == 3
      assert audio_parts(audio_rows(copied.id)) == audio_parts(audio_rows(exercise.id))
    end
  end

  describe "Note Reader on a block (US2-7, US2-8, FR-011)" do
    setup do
      scope = free_scope()
      %{plan: plan, block: block} = seed_pro_material(scope)
      assert Repo.reload!(scope.user).tier == :free
      %{scope: scope, plan: plan, block: block}
    end

    test "stays on after renaming the plan and editing another block", %{
      scope: scope,
      plan: plan,
      block: block
    } do
      other =
        Fretmonk.PlansFixtures.block_fixture(
          scope,
          plan,
          Fretmonk.ExercisesFixtures.exercise_fixture(scope)
        )

      assert {:ok, %{plan: _}} =
               Plans.rename_plan(scope, Ecto.UUID.generate(), plan.id, "Renamed plan")

      assert {:ok, _} =
               Plans.apply_change(
                 scope,
                 change(
                   scope,
                   "update",
                   %{"block_id" => other.id, "field" => "notes", "value" => "x"},
                   plan
                 )
               )

      assert Repo.get!(Block, block.id).tools == [:note_reader]
    end

    test "can be turned off", %{scope: scope, plan: plan, block: block} do
      assert {:ok, _} =
               Plans.apply_change(
                 scope,
                 change(
                   scope,
                   "set_tool",
                   %{"block_id" => block.id, "tool" => "note_reader", "on" => false},
                   plan
                 )
               )

      assert Repo.get!(Block, block.id).tools == []
    end
  end

  describe "turning Note Reader on (US4, FR-011, R-05)" do
    setup do
      scope = free_scope()
      %{plan: plan} = seed_pro_material(scope)

      block =
        Fretmonk.PlansFixtures.block_fixture(
          scope,
          plan,
          Fretmonk.ExercisesFixtures.exercise_fixture(scope)
        )

      assert Repo.reload!(scope.user).tier == :free
      %{scope: scope, plan: plan, block: block}
    end

    defp set_tool(scope, plan, block, tool, on, extra \\ %{}) do
      attrs = Map.merge(%{"block_id" => block.id, "tool" => tool, "on" => on}, extra)
      Plans.apply_change(scope, change(scope, "set_tool", attrs, plan))
    end

    test "Free refuses it and writes nothing", %{scope: scope, plan: plan, block: block} do
      assert {:invalid, %{tool: "pro.error.note_reader"}} =
               set_tool(scope, plan, block, "note_reader", true)

      assert Repo.get!(Block, block.id).tools == []
    end

    test "a tier param does not change the stored tier's answer", %{
      scope: scope,
      plan: plan,
      block: block
    } do
      assert {:invalid, %{tool: "pro.error.note_reader"}} =
               set_tool(scope, plan, block, "note_reader", true, %{
                 "tier" => "pro",
                 "capabilities" => ["note_reader"],
                 "locked_tools" => []
               })

      assert Repo.get!(Block, block.id).tools == []
    end

    test "turning it on again when already on is idempotent", %{scope: scope} do
      %{block: on_block, plan: plan} = seed_pro_material(scope)
      assert on_block.tools == [:note_reader]

      assert {:ok, %{}} = set_tool(scope, plan, on_block, "note_reader", true)
      assert Repo.get!(Block, on_block.id).tools == [:note_reader]
    end

    test "turning it off is allowed", %{scope: scope} do
      %{block: on_block, plan: plan} = seed_pro_material(scope)
      assert {:ok, %{}} = set_tool(scope, plan, on_block, "note_reader", false)
      assert Repo.get!(Block, on_block.id).tools == []
    end

    test "metronome, tuner and recorder toggles are unchanged on Free", %{
      scope: scope,
      plan: plan,
      block: block
    } do
      for tool <- ~w(metronome tuner recorder) do
        assert {:ok, %{}} = set_tool(scope, plan, block, tool, true)
      end

      assert Enum.sort(Repo.get!(Block, block.id).tools) == [:metronome, :recorder, :tuner]

      for tool <- ~w(metronome tuner recorder) do
        assert {:ok, %{}} = set_tool(scope, plan, block, tool, false)
      end

      assert Repo.get!(Block, block.id).tools == []
    end

    test "Pro turns it on", %{scope: scope, plan: plan, block: block} do
      pro = set_tier(scope, :pro)
      assert {:ok, %{}} = set_tool(pro, plan, block, "note_reader", true)
      assert Repo.get!(Block, block.id).tools == [:note_reader]
    end

    test "two simultaneous toggles end in one consistent state", %{
      scope: scope,
      plan: plan,
      block: block
    } do
      results =
        [true, false]
        |> Task.async_stream(
          fn on ->
            Ecto.Adapters.SQL.Sandbox.allow(Repo, self(), self())
            set_tool(scope, plan, block, "note_reader", on)
          end,
          timeout: :infinity
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.all?(results, &(match?({:ok, %{}}, &1) or match?({:invalid, _}, &1)))
      assert Repo.get!(Block, block.id).tools in [[], [:note_reader]]
      # Free never ends with Note Reader on from an "on" refused for lack of the capability.
      assert Repo.get!(Block, block.id).tools == []
    end
  end
end
